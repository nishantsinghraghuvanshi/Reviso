import CoreImage
import Foundation
import ImageIO
import UIKit
import Vision

/// One recognised line. `box` is Vision's normalised rect (origin bottom-left).
struct OCRLine: Equatable {
    var text: String
    var box: CGRect
    var confidence: Double
}

struct OCRResult {
    var text: String = ""
    /// Character-weighted mean Vision confidence, 0...1. Vision reports ~1.0 even on noisy scans, so do not rely on it alone.
    var confidence: Double = 0
    /// Share of 3+ letter words found in the English dictionaries. Jargon lowers it, garbled scans lower it a lot.
    var readableWordRatio: Double = 0
    var lineCount: Int = 0
}

/// On-device OCR (Vision) with layout reconstruction.
/// - Reads multi-column pages column by column instead of interleaving lines across the gutter.
/// - Rejoins words broken by line-end hyphens.
/// - Retries once on a contrast-enhanced copy when the first pass is unsure and keeps the better result.
enum OCRTextRecognizer {
    static let retryBelowConfidence = 0.85
    static let retryBelowWordRatio = 0.92

    // MARK: Public entry

    static func recognize(in image: UIImage, customWords: [String] = [], allowRetry: Bool = true) async -> OCRResult {
        guard let cgImage = image.cgImage else { return OCRResult() }
        let orientation = cgOrientation(image.imageOrientation)
        let raw: OCRResult = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let vocabulary = Set(customWords.map { $0.lowercased() })
                var best = performRequest(cgImage, orientation: orientation, customWords: customWords, vocabulary: vocabulary)
                if allowRetry, best.confidence < retryBelowConfidence || best.wordRatio < retryBelowWordRatio {
                    // Handwriting and weak scans: read upscaled and lighting-flattened copies too (small phone photos give Vision
                    // few pixels per pen stroke) and keep the better reading of every line.
                    let upscaled = upscaledIfSmall(cgImage)
                    let variants = [upscaled, flattenedAndSharpened(upscaled), enhance(upscaled)].compactMap { $0 }
                    for variant in variants {
                        let other = performRequest(variant, orientation: orientation, customWords: customWords, vocabulary: vocabulary)
                        best = fuse(best, other, vocabulary: vocabulary)
                    }
                }
                continuation.resume(returning: OCRResult(text: assemble(best.lines), confidence: best.confidence,
                                                         readableWordRatio: best.wordRatio, lineCount: best.lines.count))
            }
        }
        // Clean printed text is returned exactly as read. Weak readings (typically handwriting) get a conservative repair pass.
        guard allowRetry, !raw.text.isEmpty, raw.readableWordRatio < retryBelowWordRatio else { return raw }
        let repaired = await HandwritingTextRepair.repair(raw.text, vocabulary: customWords)
        guard repaired != raw.text else { return raw }
        let (valid, total) = dictionaryWords(in: repaired.components(separatedBy: "\n"))
        var result = raw
        result.text = repaired
        result.readableWordRatio = max(raw.readableWordRatio, total > 0 ? Double(valid) / Double(total) : 0)
        return result
    }

    // MARK: Vision

    private struct Pass { var lines: [OCRLine]; var confidence: Double; var validWords: Int; var wordRatio: Double }

    /// Dictionary lookups for one OCR pass. UITextChecker is not documented as thread-safe, so every pass owns its lexicon.
    private final class Lexicon {
        let checker = UITextChecker()
        let languages = ["en_US", "en_GB"].filter { UITextChecker.availableLanguages.contains($0) }
        var cache: [String: Bool] = [:]
        func isWord(_ word: String) -> Bool {
            if let known = cache[word] { return known }
            guard !languages.isEmpty else { return false }
            let range = NSRange(location: 0, length: word.utf16.count)
            let result = languages.contains { checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: $0).location == NSNotFound }
            cache[word] = result
            return result
        }
        /// (dictionary-or-vocabulary words, all 3+ letter words)
        func counts(_ text: String, vocabulary: Set<String>) -> (valid: Int, total: Int) {
            var valid = 0, total = 0
            var tokens = text.split(whereSeparator: { !$0.isLetter })
            // "glu-" at a line end is half a word that dehyphenation rejoins later; it says nothing about reading quality.
            if text.hasSuffix("-"), !tokens.isEmpty { tokens.removeLast() }
            // Likewise a line that starts in lowercase may begin with the second half of a hyphenated word ("cose and oxygen").
            if text.first?.isLowercase == true, tokens.count > 1 { tokens.removeFirst() }
            for token in tokens where token.count >= 3 {
                let word = String(token).lowercased()
                total += 1
                if vocabulary.contains(word) || isWord(word) { valid += 1 }
            }
            return (valid, total)
        }
        /// Higher is better. Dictionary fit matters most for handwriting, where Vision's own ranking is often wrong.
        func score(_ text: String, confidence: Double, vocabulary: Set<String>) -> Double {
            let (valid, total) = counts(text, vocabulary: vocabulary)
            let fit = total > 0 ? Double(valid) / Double(total) : 0.5
            let junk = Double(text.filter { !$0.isLetter && !$0.isNumber && !$0.isWhitespace && !".,;:()-'\"%+=/".contains($0) }.count) / Double(max(text.count, 1))
            return fit * 0.65 + confidence * 0.35 - junk * 0.5
        }
    }

    private static func performRequest(_ cgImage: CGImage, orientation: CGImagePropertyOrientation, customWords: [String], vocabulary: Set<String>) -> Pass {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.revision = VNRecognizeTextRequestRevision3
        if !customWords.isEmpty { request.customWords = customWords }
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        guard (try? handler.perform([request])) != nil else { return Pass(lines: [], confidence: 0, validWords: 0, wordRatio: 0) }
        let lexicon = Lexicon()
        let all = (request.results ?? []).compactMap { observation -> OCRLine? in
            let candidates = observation.topCandidates(6)
            guard let first = candidates.first else { return nil }
            // Rerank: a lower-ranked reading made of real words beats a top-ranked reading made of fragments.
            var chosen = first
            var chosenScore = lexicon.score(first.string, confidence: Double(first.confidence), vocabulary: vocabulary)
            for candidate in candidates.dropFirst() where candidate.confidence >= first.confidence - 0.35 {
                let value = lexicon.score(candidate.string, confidence: Double(candidate.confidence), vocabulary: vocabulary) - 0.03
                if value > chosenScore { chosen = candidate; chosenScore = value }
            }
            let trimmed = chosen.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return OCRLine(text: trimmed, box: observation.boundingBox, confidence: Double(chosen.confidence))
        }
        // Handwriting often scores low confidence on perfectly usable lines, so only drop low-confidence lines that are also unreadable.
        let confident = all.filter { line in
            line.confidence >= 0.25 || line.text.count >= 12 || lexicon.counts(line.text, vocabulary: vocabulary).valid > 0
        }
        let kept = confident.isEmpty ? all : confident
        let chars = Double(kept.reduce(0) { $0 + $1.text.count })
        let weighted = kept.reduce(0.0) { $0 + $1.confidence * Double($1.text.count) }
        var valid = 0, total = 0
        for line in kept { let c = lexicon.counts(line.text, vocabulary: []); valid += c.valid; total += c.total }
        return Pass(lines: kept, confidence: chars > 0 ? weighted / chars : 0, validWords: valid, wordRatio: total > 0 ? Double(valid) / Double(total) : 0)
    }

    /// Line-by-line merge of two readings of the same page: where both saw a line, the better-scoring text wins.
    private static func fuse(_ first: Pass, _ second: Pass, vocabulary: Set<String>) -> Pass {
        let lexicon = Lexicon()
        var lines = first.lines
        var matchedSecond = Set<Int>()
        for (i, line) in first.lines.enumerated() {
            guard let (j, other) = second.lines.enumerated().filter({ !matchedSecond.contains($0.offset) && sameRow(line.box, $0.element.box) })
                    .max(by: { overlap($0.element.box, line.box) < overlap($1.element.box, line.box) }) else { continue }
            matchedSecond.insert(j)
            let a = lexicon.score(line.text, confidence: line.confidence, vocabulary: vocabulary)
            let b = lexicon.score(other.text, confidence: other.confidence, vocabulary: vocabulary)
            if b > a + 0.02 { lines[i] = OCRLine(text: other.text, box: line.box, confidence: other.confidence) }
        }
        // Lines only the second reading found are kept unless they merely re-read an area already covered.
        for (j, extra) in second.lines.enumerated() where !matchedSecond.contains(j) {
            if !first.lines.contains(where: { overlap($0.box, extra.box) > 0.3 }) { lines.append(extra) }
        }
        let chars = Double(lines.reduce(0) { $0 + $1.text.count })
        let weighted = lines.reduce(0.0) { $0 + $1.confidence * Double($1.text.count) }
        var valid = 0, total = 0
        for line in lines { let c = lexicon.counts(line.text, vocabulary: []); valid += c.valid; total += c.total }
        return Pass(lines: lines, confidence: chars > 0 ? weighted / chars : 0, validWords: valid, wordRatio: total > 0 ? Double(valid) / Double(total) : 0)
    }

    private static func sameRow(_ a: CGRect, _ b: CGRect) -> Bool {
        let vertical = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return vertical > min(a.height, b.height) * 0.5 && overlap(a, b) > 0.3
    }

    /// Horizontal overlap as a share of the narrower box.
    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let horizontal = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        let vertical = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        guard horizontal > 0, vertical > 0 else { return 0 }
        return horizontal / max(min(a.width, b.width), 0.0001)
    }

    /// (dictionary words, all 3+ letter words).
    static func dictionaryWords(in lines: [String]) -> (valid: Int, total: Int) {
        let lexicon = Lexicon()
        var valid = 0, total = 0
        for line in lines { let c = lexicon.counts(line, vocabulary: []); valid += c.valid; total += c.total }
        return (valid, total)
    }

    // MARK: Pre-processing (only used for a retry)

    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Phone photos of notebooks are often small; Lanczos upscaling to a ~2600 px long edge helps thin pen strokes.
    static func upscaledIfSmall(_ cgImage: CGImage) -> CGImage {
        let longEdge = max(cgImage.width, cgImage.height)
        guard longEdge < 2000 else { return cgImage }
        let scale = min(3.0, 2600.0 / Double(longEdge))
        let output = CIImage(cgImage: cgImage).applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1.0])
        return ciContext.createCGImage(output, from: output.extent) ?? cgImage
    }

    /// Greyscale, stretched contrast and mild sharpening: helps faint photocopies and dim phone photos.
    static func enhance(_ cgImage: CGImage) -> CGImage? {
        let input = CIImage(cgImage: cgImage)
        let output = input
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.0, kCIInputContrastKey: 1.7, kCIInputBrightnessKey: 0.04])
            .applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 2.0, kCIInputIntensityKey: 0.8])
        return ciContext.createCGImage(output, from: input.extent)
    }

    /// Divides the page by its own blurred copy: removes shadows, uneven lighting and the paper tint, so ink on dark corners reads like ink on white.
    static func flattenedAndSharpened(_ cgImage: CGImage) -> CGImage? {
        let input = CIImage(cgImage: cgImage)
        let sigma = Double(max(cgImage.width, cgImage.height)) / 30
        let background = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
        let output = background
            .applyingFilter("CIDivideBlendMode", parameters: [kCIInputBackgroundImageKey: input])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.0, kCIInputContrastKey: 1.5, kCIInputBrightnessKey: -0.02])
        return ciContext.createCGImage(output, from: input.extent)
    }

    // MARK: Layout reconstruction (pure; unit-testable without Vision)

    static func assemble(_ input: [OCRLine]) -> String {
        guard !input.isEmpty else { return "" }
        let heights = input.map { $0.box.height }.filter { $0 > 0 }.sorted()
        let medianHeight = heights.isEmpty ? 0.025 : heights[heights.count / 2]
        var output: [String] = []
        for segment in readingSegments(input) {
            if !output.isEmpty { output.append("") }
            output += visualLines(segment, medianHeight: medianHeight)
        }
        return dehyphenate(output).joined(separator: "\n")
    }

    /// Splits a page into reading-order groups: full-width lines stand alone, columns are read top to bottom, left first.
    static func readingSegments(_ lines: [OCRLine]) -> [[OCRLine]] {
        let n = lines.count
        guard n >= 8, let gutter = findGutter(lines) else { return [lines] }
        let left = lines.filter { !crosses($0, gutter) && $0.box.midX < gutter.center }
        let right = lines.filter { !crosses($0, gutter) && $0.box.midX >= gutter.center }
        func medianLength(_ group: [OCRLine]) -> Int { group.map(\.text.count).sorted()[group.count / 2] }
        // Needs real text on both sides. Short cells on both sides usually mean a table, which stays row by row.
        guard left.count >= 4, right.count >= 4,
              Double(min(left.count, right.count)) / Double(left.count + right.count) >= 0.15,
              medianLength(left) >= 20, medianLength(right) >= 20 else { return [lines] }

        var segments: [[OCRLine]] = []
        var block: [OCRLine] = []
        func flush() {
            guard !block.isEmpty else { return }
            let l = block.filter { $0.box.midX < gutter.center }.sorted { $0.box.midY > $1.box.midY }
            let r = block.filter { $0.box.midX >= gutter.center }.sorted { $0.box.midY > $1.box.midY }
            if !l.isEmpty { segments.append(l) }
            if !r.isEmpty { segments.append(r) }
            block = []
        }
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if crosses(line, gutter) { flush(); segments.append([line]) } else { block.append(line) }
        }
        flush()
        return segments
    }

    private struct Gutter { var start: CGFloat; var end: CGFloat; var center: CGFloat }

    private static func crosses(_ line: OCRLine, _ g: Gutter) -> Bool { line.box.minX < g.start && line.box.maxX > g.end }

    private static func findGutter(_ lines: [OCRLine]) -> Gutter? {
        let bins = 100
        let allowed = max(1, Int(Double(lines.count) * 0.12))
        var coverage = [Int](repeating: 0, count: bins)
        for line in lines {
            let first = max(0, min(bins - 1, Int(line.box.minX * CGFloat(bins))))
            let last = max(0, min(bins - 1, Int(line.box.maxX * CGFloat(bins))))
            if first <= last { for b in first...last { coverage[b] += 1 } }
        }
        var best: (start: Int, end: Int)?
        var runStart: Int?
        for b in 30...70 {
            let open = b < 70 && coverage[b] <= allowed
            if open { if runStart == nil { runStart = b } }
            else if let s = runStart {
                if b - s >= 3, b - s > ((best?.end ?? 0) - (best?.start ?? 0)) { best = (s, b) }
                runStart = nil
            }
        }
        guard let run = best else { return nil }
        let start = CGFloat(run.start) / CGFloat(bins), end = CGFloat(run.end) / CGFloat(bins)
        return Gutter(start: start, end: end, center: (start + end) / 2)
    }

    /// Joins fragments that share a visual line, inserting a blank line where the vertical gap is large.
    private static func visualLines(_ segment: [OCRLine], medianHeight: CGFloat) -> [String] {
        let items = segment.sorted {
            if abs($0.box.midY - $1.box.midY) > min($0.box.height, $1.box.height) * 0.45 { return $0.box.midY > $1.box.midY }
            return $0.box.minX < $1.box.minX
        }
        var lines: [String] = []
        var previous: CGRect?
        for item in items {
            if let prev = previous {
                let sameLine = abs(item.box.midY - prev.midY) <= min(item.box.height, prev.height) * 0.45
                if sameLine, let last = lines.popLast() {
                    lines.append(last + " " + item.text)
                } else {
                    if prev.minY - item.box.maxY > max(medianHeight * 1.25, 0.025) { lines.append("") }
                    lines.append(item.text)
                }
            } else {
                lines.append(item.text)
            }
            previous = item.box
        }
        return lines
    }

    // MARK: Hyphenation

    /// "photo-" / "synthesis occurs" -> "photosynthesis" / "occurs". A real compound ("well-" / "known") keeps its hyphen.
    static func dehyphenate(_ lines: [String]) -> [String] {
        let checker = UITextChecker()
        let languages = ["en_US", "en_GB"].filter { UITextChecker.availableLanguages.contains($0) }
        func isWord(_ word: String) -> Bool {
            guard word.count >= 2 else { return false }
            let range = NSRange(location: 0, length: word.utf16.count)
            return languages.contains { checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: $0).location == NSNotFound }
        }
        var result = lines
        var i = 0
        while i < result.count - 1 {
            let line = result[i], next = result[i + 1]
            guard line.hasSuffix("-"), !line.hasSuffix(" -"), !line.hasSuffix("--"), !next.isEmpty,
                  next.first?.isLowercase == true,
                  let tail = line.dropLast().last, tail.isLetter else { i += 1; continue }
            let head = String(line.dropLast().reversed().prefix(while: \.isLetter).reversed())
            let firstToken = next.prefix(while: { !$0.isWhitespace })
            let fragment = String(firstToken.prefix(while: \.isLetter))
            guard !head.isEmpty, !fragment.isEmpty else { i += 1; continue }
            let joined = head + fragment
            let keepHyphen = !isWord(joined) && isWord(head) && isWord(fragment)
            let remainder = String(next.dropFirst(firstToken.count)).trimmingCharacters(in: .whitespaces)
            result[i] = String(line.dropLast()) + (keepHyphen ? "-" : "") + String(firstToken)
            if remainder.isEmpty { result.remove(at: i + 1) } else { result[i + 1] = remainder }
            i += 1
        }
        return result
    }

    // MARK: Helpers

    static func cgOrientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
