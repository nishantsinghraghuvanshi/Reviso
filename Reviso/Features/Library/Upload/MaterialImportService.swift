import Foundation
import ImageIO
import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Vision
import VisionKit

struct ImportedMaterialPayload: Sendable {
    let title: String
    let sourceType: String
    let pageCount: Int
    let byteCount: Int64
    let pageSummary: String
    let extractedText: String
    let localFileName: String?
    let previewImageData: Data?

    var formattedByteSize: String {
        ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }

    var wordCount: Int {
        extractedText.split { $0.isWhitespace || $0.isNewline }.count
    }
}

enum MaterialImportError: LocalizedError {
    case fileAccessDenied
    case unsupportedFormat
    case unreadableContent

    var errorDescription: String? {
        switch self {
        case .fileAccessDenied:
            return "Could not access the selected file. Please try selecting it again from Files."
        case .unsupportedFormat:
            return "This file format isn't supported. Please choose a PDF, Word (.docx), image (PNG/JPG/HEIC), TXT, Markdown, or RTF file. For older .doc files, save a copy as .docx or PDF first."
        case .unreadableContent:
            return "We imported the file, but no readable text could be detected. Try a clearer scan or paste key notes."
        }
    }
}

enum MaterialImportService {
    static var storageDirectoryURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("ImportedMaterials", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func localFileURL(for fileName: String?) -> URL? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let url = storageDirectoryURL.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: - Import File from Document Picker (PDF / Image / TXT / MD / RTF)

    static func importFile(from pickedURL: URL) async throws -> ImportedMaterialPayload {
        let didStartScope = pickedURL.startAccessingSecurityScopedResource()
        defer {
            if didStartScope {
                pickedURL.stopAccessingSecurityScopedResource()
            }
        }

        let originalName = pickedURL.lastPathComponent
        let storedFileName = "\(UUID().uuidString.prefix(8))_\(originalName)"
        let destinationURL = storageDirectoryURL.appendingPathComponent(storedFileName)

        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: pickedURL, to: destinationURL)
        } catch {
            guard let data = try? Data(contentsOf: pickedURL) else {
                throw MaterialImportError.fileAccessDenied
            }
            try data.write(to: destinationURL, options: .atomic)
        }

        let fileValues = try? destinationURL.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
        let byteCount = Int64(fileValues?.fileSize ?? ((try? Data(contentsOf: destinationURL).count) ?? 0))
        let ext = pickedURL.pathExtension.lowercased()
        let sizeText = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)

        if ext == "pdf" || fileValues?.contentType?.conforms(to: .pdf) == true {
            guard let pdf = PDFDocument(url: destinationURL) else {
                throw MaterialImportError.unreadableContent
            }
            let pageCount = max(pdf.pageCount, 1)
            let pdfResult = await extractPDF(pdf)
            let extracted = pdfResult.text

            let previewData = pdf.page(at: 0)?
                .thumbnail(of: CGSize(width: 480, height: 640), for: .mediaBox)
                .jpegData(compressionQuality: 0.78)

            let cleanText = normalizeWhitespace(extracted)
            guard !cleanText.isEmpty else { throw MaterialImportError.unreadableContent }

            return ImportedMaterialPayload(
                title: originalName,
                sourceType: "PDF",
                pageCount: pageCount,
                byteCount: byteCount,
                pageSummary: "PDF · \(pageCount) \(pageCount == 1 ? "page" : "pages") · \(sizeText)" + ocrQualityNote(pages: pdfResult.ocrPages, wordRatio: pdfResult.ocrWordRatio),
                extractedText: cleanText,
                localFileName: storedFileName,
                previewImageData: previewData
            )
        }

        if ext == "docx" {
            let data = try Data(contentsOf: destinationURL)
            let clean = normalizeWhitespace(try WordDocumentReader.extractText(from: data))
            guard !clean.isEmpty else { throw MaterialImportError.unreadableContent }
            let wordCount = clean.split(whereSeparator: \.isWhitespace).count
            return ImportedMaterialPayload(
                title: originalName,
                sourceType: "Word Document",
                pageCount: max(1, (wordCount + 299) / 300),
                byteCount: byteCount,
                pageSummary: "DOCX · \(wordCount) words · \(sizeText)",
                extractedText: clean,
                localFileName: storedFileName,
                previewImageData: nil
            )
        }

        if ["png", "jpg", "jpeg", "heic", "webp", "tiff"].contains(ext)
            || fileValues?.contentType?.conforms(to: .image) == true {
            let data = try Data(contentsOf: destinationURL)
            return try await importImageData(
                data,
                fileName: originalName,
                storedFileName: storedFileName,
                sourceType: "Photos",
                byteCount: byteCount
            )
        }

        if ["txt", "md", "markdown", "csv"].contains(ext)
            || fileValues?.contentType?.conforms(to: .plainText) == true {
            let raw = (try? String(contentsOf: destinationURL, encoding: .utf8))
                ?? (try? String(contentsOf: destinationURL, encoding: .isoLatin1))
                ?? ""
            let clean = normalizeWhitespace(raw)
            guard !clean.isEmpty else { throw MaterialImportError.unreadableContent }
            let wordCount = clean.split { $0.isWhitespace || $0.isNewline }.count
            return ImportedMaterialPayload(
                title: originalName,
                sourceType: "Notes File",
                pageCount: max(1, wordCount / 300),
                byteCount: byteCount,
                pageSummary: "\(ext.uppercased()) · \(wordCount) words · \(sizeText)",
                extractedText: clean,
                localFileName: storedFileName,
                previewImageData: nil
            )
        }

        if ext == "rtf" || fileValues?.contentType?.conforms(to: .rtf) == true {
            let data = try Data(contentsOf: destinationURL)
            let attr = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
            let clean = normalizeWhitespace(attr?.string ?? "")
            guard !clean.isEmpty else { throw MaterialImportError.unreadableContent }
            let wordCount = clean.split { $0.isWhitespace || $0.isNewline }.count
            return ImportedMaterialPayload(
                title: originalName,
                sourceType: "RTF Notes",
                pageCount: max(1, wordCount / 300),
                byteCount: byteCount,
                pageSummary: "RTF · \(wordCount) words · \(sizeText)",
                extractedText: clean,
                localFileName: storedFileName,
                previewImageData: nil
            )
        }

        throw MaterialImportError.unsupportedFormat
    }

    // MARK: - Import Photo Data (Single or Multiple PhotosPicker Selection)

    static func importPhotoData(_ data: Data, suggestedName: String) async throws -> ImportedMaterialPayload {
        let storedFileName = "\(UUID().uuidString.prefix(8))_\(suggestedName)"
        let destinationURL = storageDirectoryURL.appendingPathComponent(storedFileName)
        try data.write(to: destinationURL, options: .atomic)
        return try await importImageData(
            data,
            fileName: suggestedName,
            storedFileName: storedFileName,
            sourceType: "Photos",
            byteCount: Int64(data.count)
        )
    }

    static func importMultiplePhotos(_ imagesData: [Data], chapterTitle: String) async throws -> ImportedMaterialPayload {
        guard !imagesData.isEmpty else { throw MaterialImportError.unreadableContent }
        if imagesData.count == 1, let firstData = imagesData.first {
            return try await importPhotoData(firstData, suggestedName: "\(chapterTitle) — Photo.jpg")
        }

        let images = imagesData.compactMap { UIImage(data: $0) }
        guard !images.isEmpty else { throw MaterialImportError.unreadableContent }

        let cleanSlug = chapterTitle
            .replacingOccurrences(of: " ", with: "_")
            .prefix(24)
        let pdfFileName = "\(UUID().uuidString.prefix(8))_\(cleanSlug)_Photos.pdf"
        let destinationURL = storageDirectoryURL.appendingPathComponent(pdfFileName)

        let pdfDoc = PDFDocument()
        var recognizedPages: [String] = []
        var confidenceSum = 0.0

        for (index, image) in images.enumerated() {
            if let page = PDFPage(image: image) {
                pdfDoc.insert(page, at: index)
            }
            let result = await OCRTextRecognizer.recognize(in: image, customWords: vocabulary(from: chapterTitle))
            if !result.text.isEmpty {
                confidenceSum += result.readableWordRatio
                recognizedPages.append("[[Page \(index + 1)]]\n" + result.text)
            }
        }

        pdfDoc.write(to: destinationURL)
        let byteCount = Int64((try? Data(contentsOf: destinationURL).count) ?? 0)
        let sizeText = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
        let combined = normalizeWhitespace(recognizedPages.joined(separator: "\n\n"))
        let previewData = images.first?.jpegData(compressionQuality: 0.72)

        return ImportedMaterialPayload(
            title: "\(chapterTitle) — \(images.count) Photos.pdf",
            sourceType: "Photos",
            pageCount: images.count,
            byteCount: byteCount,
            pageSummary: "Photos OCR · \(images.count) photos · \(sizeText)" + ocrQualityNote(pages: recognizedPages.count, wordRatio: confidenceSum / Double(max(recognizedPages.count, 1))),
            extractedText: combined.isEmpty
                ? "Imported \(images.count) study photos for \(chapterTitle)."
                : combined,
            localFileName: pdfFileName,
            previewImageData: previewData
        )
    }

    // MARK: - Import Camera Scans (VNDocumentCameraViewController)

    static func importScannedImages(_ images: [UIImage], chapterTitle: String) async throws -> ImportedMaterialPayload {
        guard !images.isEmpty else { throw MaterialImportError.unreadableContent }

        let cleanSlug = chapterTitle
            .replacingOccurrences(of: " ", with: "_")
            .prefix(24)
        let pdfFileName = "\(UUID().uuidString.prefix(8))_\(cleanSlug)_Scan.pdf"
        let destinationURL = storageDirectoryURL.appendingPathComponent(pdfFileName)

        let pdfDoc = PDFDocument()
        var recognizedPages: [String] = []
        var confidenceSum = 0.0

        for (index, image) in images.enumerated() {
            if let page = PDFPage(image: image) {
                pdfDoc.insert(page, at: index)
            }
            let result = await OCRTextRecognizer.recognize(in: image, customWords: vocabulary(from: chapterTitle))
            if !result.text.isEmpty {
                confidenceSum += result.readableWordRatio
                recognizedPages.append("[[Page \(index + 1)]]\n" + result.text)
            }
        }

        pdfDoc.write(to: destinationURL)
        let byteCount = Int64((try? Data(contentsOf: destinationURL).count) ?? 0)
        let sizeText = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
        let combined = normalizeWhitespace(recognizedPages.joined(separator: "\n\n"))
        let previewData = images.first?.jpegData(compressionQuality: 0.72)

        return ImportedMaterialPayload(
            title: "\(chapterTitle) — Scanned Notes.pdf",
            sourceType: "Camera",
            pageCount: images.count,
            byteCount: byteCount,
            pageSummary: "Camera Scan · \(images.count) \(images.count == 1 ? "page" : "pages") · \(sizeText)" + ocrQualityNote(pages: recognizedPages.count, wordRatio: confidenceSum / Double(max(recognizedPages.count, 1))),
            extractedText: combined.isEmpty
                ? "Scanned study material (\(images.count) \(images.count == 1 ? "page" : "pages")) for \(chapterTitle)."
                : combined,
            localFileName: pdfFileName,
            previewImageData: previewData
        )
    }

    // MARK: - Import Pasted Notes Text

    static func importPastedText(_ rawText: String, title: String) throws -> ImportedMaterialPayload {
        let clean = normalizeWhitespace(rawText)
        guard !clean.isEmpty else { throw MaterialImportError.unreadableContent }
        let safeTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Pasted Study Notes" : title
        let fileName = "\(UUID().uuidString.prefix(8))_notes.txt"
        let destinationURL = storageDirectoryURL.appendingPathComponent(fileName)
        try clean.write(to: destinationURL, atomically: true, encoding: .utf8)
        let byteCount = Int64(clean.utf8.count)
        let words = clean.split { $0.isWhitespace || $0.isNewline }.count

        return ImportedMaterialPayload(
            title: safeTitle,
            sourceType: "Text Note",
            pageCount: max(1, words / 250),
            byteCount: byteCount,
            pageSummary: "Notes · \(words) words · \(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file))",
            extractedText: clean,
            localFileName: fileName,
            previewImageData: nil
        )
    }

    // MARK: - Private Vision OCR & PDF Helpers

    private static func importImageData(
        _ data: Data,
        fileName: String,
        storedFileName: String,
        sourceType: String,
        byteCount: Int64
    ) async throws -> ImportedMaterialPayload {
        guard let image = UIImage(data: data) else {
            throw MaterialImportError.unreadableContent
        }
        let ocr = await OCRTextRecognizer.recognize(in: image)
        let ocrText = ocr.text
        let sizeText = ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
        let clean = normalizeWhitespace(ocrText)
        let thumbData = image.jpegData(compressionQuality: 0.7)

        return ImportedMaterialPayload(
            title: fileName,
            sourceType: sourceType,
            pageCount: 1,
            byteCount: byteCount,
            pageSummary: "\(sourceType) OCR · \(clean.split(whereSeparator: { $0.isWhitespace }).count) words · \(sizeText)" + ocrQualityNote(pages: clean.isEmpty ? 0 : 1, wordRatio: ocr.readableWordRatio),
            extractedText: clean.isEmpty
                ? "Imported visual study image (\(fileName))."
                : clean,
            localFileName: storedFileName,
            previewImageData: thumbData
        )
    }

    static func extractTextFromPDF(_ pdf: PDFDocument) async -> String {
        await extractPDF(pdf).text
    }

    static func extractPDF(_ pdf: PDFDocument) async -> (text: String, ocrPages: Int, ocrWordRatio: Double) {
        var ocrPages = 0
        var confidenceSum = 0.0
        var chunks: [String] = []
        var fontCounts: [Int: Int] = [:]
        for index in 0..<pdf.pageCount {
            guard let text = pdf.page(at: index)?.attributedString else { continue }
            text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
                if let font = value as? UIFont { fontCounts[Int(font.pointSize.rounded()), default: 0] += range.length }
            }
        }
        let bodySize = fontCounts.max(by: { $0.value < $1.value })?.key ?? 0
        let headingSizes = fontCounts.keys.filter { bodySize > 0 && Double($0) > Double(bodySize) * 1.15 }.sorted(by: >)
        let headingLevels = Dictionary(uniqueKeysWithValues: headingSizes.enumerated().map { ($0.element, min(6, $0.offset + 1)) })
        for idx in 0..<pdf.pageCount {
            if Task.isCancelled { break }
            guard let page = pdf.page(at: idx) else { continue }
            let embedded = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let embeddedLetters = embedded.filter(\.isLetter).count
            // Check each page: a text cover or sparse header/footer must not prevent OCR on scanned pages.
            let sparseText = embeddedLetters < 40 || (embeddedLetters < 85 && embedded.components(separatedBy: .newlines).count <= 2)
            if sparseText {
                let result = await OCRTextRecognizer.recognize(in: renderForOCR(page))
                let recognized = result.text
                let recognizedLetters = recognized.filter(\.isLetter).count
                if recognizedLetters > max(embeddedLetters, 12) {
                    ocrPages += 1
                    confidenceSum += result.readableWordRatio
                    chunks.append("[[Page \(idx + 1)]]\n" + recognized)
                } else {
                    chunks.append("[[Page \(idx + 1)]]\n" + structuredPDFText(page, fallback: embedded, headingLevels: headingLevels))
                }
            } else {
                chunks.append("[[Page \(idx + 1)]]\n" + structuredPDFText(page, fallback: embedded, headingLevels: headingLevels))
            }
        }
        return (chunks.joined(separator: "\n\n"), ocrPages, ocrPages > 0 ? confidenceSum / Double(ocrPages) : 0)
    }

    private static func structuredPDFText(_ page: PDFPage, fallback: String, headingLevels: [Int: Int]) -> String {
        guard let attributed = page.attributedString, attributed.length > 0 else { return fallback }
        let string = attributed.string as NSString
        var cursor = 0
        var lines: [String] = []
        while cursor < string.length {
            let range = string.lineRange(for: NSRange(location: cursor, length: 0))
            let line = string.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            var fontSize: CGFloat = 0
            attributed.enumerateAttribute(.font, in: range) { value, _, _ in
                if let font = value as? UIFont { fontSize = max(fontSize, font.pointSize) }
            }
            let level = headingLevels[Int(fontSize.rounded())]
            let isHeading = line.count <= 100 && line.contains(where: \.isLetter) && level != nil
                && !line.hasSuffix(".") && !MindMapDocumentUnderstanding.isFormula(line)
            let marker = String(repeating: "#", count: level ?? 1) + " "
            lines.append(isHeading ? marker + line : line)
            cursor = NSMaxRange(range)
        }
        return lines.joined(separator: "\n")
    }

    static func recognizeText(in image: UIImage) async -> String {
        await OCRTextRecognizer.recognize(in: image).text
    }

    /// Words from the chapter title help Vision's language model with subject vocabulary.
    private static func vocabulary(from title: String) -> [String] {
        title.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 4 }
    }

    /// Plain-language scan quality for the import card. Uses the share of recognised dictionary words, since
    /// Vision's own confidence stays near 1.0 even on noisy scans.
    static func ocrQualityNote(pages: Int, wordRatio: Double) -> String {
        guard pages > 0 else { return "" }
        let percent = Int((wordRatio * 100).rounded())
        if wordRatio < 0.75 { return " · Scan may be hard to read (\(percent)% of words recognised): retake in better light" }
        return " · \(percent)% of words recognised"
    }

    /// Renders at a size that keeps small print legible: about 300 dpi for letter/A4, full size for large scans.
    static func renderForOCR(_ page: PDFPage) -> UIImage {
        let box = page.bounds(for: .mediaBox)
        let rotated = page.rotation % 180 != 0
        let width = rotated ? box.height : box.width, height = rotated ? box.width : box.height
        let longEdge = max(width, height)
        let target = longEdge >= 2600 ? min(longEdge, 3600) : 3300
        let scale = target / max(longEdge, 1)
        return page.thumbnail(of: CGSize(width: (width * scale).rounded(), height: (height * scale).rounded()), for: .mediaBox)
    }

    private static func normalizeWhitespace(_ input: String) -> String {
        let lines = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var normalized: [String] = []
        for line in lines {
            // Preserve paragraph boundaries and interior table tabs for concept understanding.
            if !line.isEmpty || normalized.last?.isEmpty == false { normalized.append(line) }
        }
        return normalized.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Native Document Camera Scanner (VisionKit)

struct DocumentScannerView: UIViewControllerRepresentable {
    let onScanComplete: ([UIImage]) -> Void
    let onCancel: () -> Void
    let onFailure: (Error) -> Void

    static var isSupported: Bool {
        VNDocumentCameraViewController.isSupported
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScannerView

        init(_ parent: DocumentScannerView) {
            self.parent = parent
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            parent.onFailure(error)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var pages: [UIImage] = []
            for idx in 0..<scan.pageCount {
                pages.append(scan.imageOfPage(at: idx))
            }
            parent.onScanComplete(pages)
        }
    }
}

// MARK: - Native PDF Viewer

struct DocumentPDFPreviewView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = UIColor.clear
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.documentURL != url {
            uiView.document = PDFDocument(url: url)
        }
    }
}
