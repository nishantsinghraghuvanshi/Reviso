import Foundation
import zlib

/// Reads the main WordprocessingML part without flattening paragraph and table boundaries.
enum WordDocumentReader {
    enum ReadError: LocalizedError {
        case invalidDocument
        var errorDescription: String? {
            "Could not read this Word document. Try saving it as a new .docx file or exporting it as PDF."
        }
    }

    static func extractText(from data: Data) throws -> String {
        let xml = try documentXML(in: data)
        let delegate = TextParser()
        let parser = XMLParser(data: xml)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { throw ReadError.invalidDocument }
        return delegate.text
    }

    private static func documentXML(in data: Data) throws -> Data {
        guard data.count >= 22 else { throw ReadError.invalidDocument }
        // ZIP's end record is at most 65,557 bytes from the end (including its comment).
        let minimumOffset = max(0, data.count - 65_557)
        guard let end = stride(from: data.count - 22, through: minimumOffset, by: -1).first(where: {
            uint32(data, $0) == 0x06054b50 && $0 + 22 + Int(uint16(data, $0 + 20)) == data.count
        }), uint16(data, end + 4) == 0, uint16(data, end + 6) == 0 else {
            throw ReadError.invalidDocument
        }
        var offset = Int(uint32(data, end + 16))
        let entryCount = Int(uint16(data, end + 10))
        for _ in 0..<entryCount {
            guard offset + 46 <= data.count, uint32(data, offset) == 0x02014b50 else {
                throw ReadError.invalidDocument
            }
            let nameLength = Int(uint16(data, offset + 28))
            let extraLength = Int(uint16(data, offset + 30))
            let commentLength = Int(uint16(data, offset + 32))
            let entryEnd = offset + 46 + nameLength + extraLength + commentLength
            guard entryEnd <= data.count else { throw ReadError.invalidDocument }
            let name = String(data: data.subdata(in: offset + 46..<offset + 46 + nameLength), encoding: .utf8)
            if name == "word/document.xml" {
                let flags = uint16(data, offset + 8)
                let method = uint16(data, offset + 10)
                let compressedSize = Int(uint32(data, offset + 20))
                let uncompressedSize = Int(uint32(data, offset + 24))
                let localOffset = Int(uint32(data, offset + 42))
                guard flags & 1 == 0, uncompressedSize <= 128 * 1024 * 1024,
                      localOffset + 30 <= data.count, uint32(data, localOffset) == 0x04034b50 else {
                    throw ReadError.invalidDocument
                }
                let start = localOffset + 30 + Int(uint16(data, localOffset + 26)) + Int(uint16(data, localOffset + 28))
                guard start <= data.count, compressedSize <= data.count - start else { throw ReadError.invalidDocument }
                let compressed = data.subdata(in: start..<start + compressedSize)
                let result: Data
                switch method {
                case 0: result = compressed
                case 8: result = try inflateXML(compressed, expectedSize: uncompressedSize)
                default: throw ReadError.invalidDocument
                }
                guard result.count == uncompressedSize else { throw ReadError.invalidDocument }
                return result
            }
            offset = entryEnd
        }
        throw ReadError.invalidDocument
    }

    private static func inflateXML(_ compressed: Data, expectedSize: Int) throws -> Data {
        guard expectedSize > 0 else { throw ReadError.invalidDocument }
        var stream = z_stream()
        guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw ReadError.invalidDocument
        }
        defer { inflateEnd(&stream) }
        var output = Data(count: expectedSize)
        let status: Int32 = compressed.withUnsafeBytes { input in
            output.withUnsafeMutableBytes { destination in
                stream.next_in = UnsafeMutablePointer(mutating: input.bindMemory(to: Bytef.self).baseAddress)
                stream.avail_in = uInt(compressed.count)
                stream.next_out = destination.bindMemory(to: Bytef.self).baseAddress
                stream.avail_out = uInt(expectedSize)
                return inflate(&stream, Z_FINISH)
            }
        }
        guard status == Z_STREAM_END, Int(stream.total_out) == expectedSize else { throw ReadError.invalidDocument }
        return output
    }

    private static func uint16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | UInt16(data[offset + 1]) << 8
    }

    private static func uint32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(uint16(data, offset)) | UInt32(uint16(data, offset + 2)) << 16
    }

    private final class TextParser: NSObject, XMLParserDelegate {
        var text = ""
        private var inText = false
        private var paragraph = ""
        private var inParagraph = false
        private var headingLevel: Int?
        private var explicitPage = 1
        private static let wordNamespace = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        private static let strictNamespace = "http://purl.oclc.org/ooxml/wordprocessingml/main"

        private func isWord(_ namespace: String?) -> Bool {
            namespace == Self.wordNamespace || namespace == Self.strictNamespace
        }

        private func append(_ value: String) {
            if inParagraph { paragraph += value } else { text += value }
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            // Word equations use Office Math's m:t, rather than w:t.
            if namespaceURI == "http://schemas.openxmlformats.org/officeDocument/2006/math", elementName == "t" {
                inText = true
                return
            }
            guard isWord(namespaceURI) else { return }
            switch elementName {
            case "p": inParagraph = true; paragraph = ""; headingLevel = nil
            case "pStyle":
                let style = attributeDict["w:val"] ?? attributeDict["val"] ?? ""
                if style.lowercased() == "title" { headingLevel = 1 }
                if let digit = style.last?.wholeNumberValue, style.lowercased().contains("heading") { headingLevel = max(1, min(6, digit)) }
            case "outlineLvl":
                if let value = Int(attributeDict["w:val"] ?? attributeDict["val"] ?? ""), value < 6 { headingLevel = value + 1 }
            case "t": inText = true
            case "tab": append("\t")
            case "br":
                if (attributeDict["w:type"] ?? attributeDict["type"]) == "page" {
                    explicitPage += 1
                    append("\n[[Page \(explicitPage)]]\n")
                } else { append("\n") }
            case "cr": append("\n")
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inText { append(string) }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            if namespaceURI == "http://schemas.openxmlformats.org/officeDocument/2006/math", elementName == "t" { inText = false; return }
            guard isWord(namespaceURI) else { return }
            if elementName == "t" { inText = false }
            if elementName == "p" {
                let marker = headingLevel.map { String(repeating: "#", count: $0) + " " } ?? ""
                text += marker + paragraph + "\n\n"
                inParagraph = false
            }
            if elementName == "tr" { text += "\n" }
            if elementName == "tc" { text += "\t" }
        }
    }
}
