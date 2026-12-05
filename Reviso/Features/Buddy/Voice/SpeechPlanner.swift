import Foundation

/// One piece of speech with its own pacing, so a long reply sounds phrased instead of read in a single flat breath.
struct SpokenChunk: Equatable {
    var text: String
    /// Multiplier on the base pitch.
    var pitch: Float
    /// Multiplier on the base rate.
    var rate: Float
    /// Silence after this chunk, in seconds.
    var pauseAfter: TimeInterval
}

enum SpeechPlanner {
    /// Splits text into sentence-sized chunks with prosody that follows punctuation:
    /// questions lift in pitch and leave time to think, short sentences slow down, long sentences break at commas.
    static func plan(_ text: String) -> [SpokenChunk] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }
        let marked = cleaned.replacingOccurrences(of: #"(?<=[.!?:;])\s+"#, with: "\u{1}", options: .regularExpression)
        var pieces: [String] = []
        for sentence in marked.components(separatedBy: "\u{1}").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !sentence.isEmpty {
            pieces += splitLong(sentence)
        }
        return pieces.enumerated().map { index, piece in
            let isLast = index == pieces.count - 1
            let words = piece.split(whereSeparator: \.isWhitespace).count
            var chunk = SpokenChunk(text: piece, pitch: 1.0, rate: 1.0, pauseAfter: 0.2)
            switch piece.last {
            case "?": chunk.pitch = 1.06; chunk.pauseAfter = 0.35
            case "!": chunk.pitch = 1.03; chunk.pauseAfter = 0.25
            case ",": chunk.pauseAfter = 0.1
            case ":", ";": chunk.pauseAfter = 0.18
            default: break
            }
            if words <= 3 { chunk.rate = 0.94 }
            if words >= 18 { chunk.rate = 1.02 }
            if isLast { chunk.pauseAfter = 0 }
            return chunk
        }
    }

    /// Breaks a sentence over ~140 characters at its commas so it can be phrased naturally.
    private static func splitLong(_ sentence: String) -> [String] {
        guard sentence.count > 140, sentence.contains(",") else { return [sentence] }
        var result: [String] = []
        var current = ""
        for part in sentence.components(separatedBy: ", ") {
            let next = current.isEmpty ? part : current + ", " + part
            if next.count > 90, !current.isEmpty {
                result.append(current + ",")
                current = part
            } else {
                current = next
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}

struct VoiceCandidate: Equatable {
    var identifier: String
    var name: String
    var language: String
    /// AVSpeechSynthesisVoiceQuality raw value: 1 default (compact), 2 enhanced, 3 premium.
    var quality: Int
}

enum VoiceRanking {
    private static let novelty = ["eloquence", "albert", "eddy", "flo", "fred", "grandma", "grandpa", "jester", "junior", "kathy", "ralph",
                                  "reed", "rocko", "sandy", "shelley", "trinoids", "zarvox", "wobble", "bad news", "good news", "bahh",
                                  "bells", "boing", "bubbles", "cellos", "organ", "superstar", "whisper"]
    /// Voices that sound natural more often than others, used only to break ties within a quality tier.
    private static let pleasant = ["ava", "zoe", "samantha", "serena", "daniel", "karen", "rishi", "veena", "tara", "aman", "isha", "allison", "nicky"]

    static func isUsable(_ voice: VoiceCandidate) -> Bool {
        let name = voice.name.lowercased(), id = voice.identifier.lowercased()
        return voice.language.lowercased().hasPrefix("en") && !novelty.contains { name.contains($0) || id.contains($0) }
    }

    /// Quality tier first (premium > enhanced > compact), then the student's region, then a pleasant name.
    static func ranked(_ voices: [VoiceCandidate], region: String?) -> [VoiceCandidate] {
        func score(_ voice: VoiceCandidate) -> Int {
            var value = voice.quality * 100
            if let region, voice.language.uppercased().hasSuffix("-" + region.uppercased()) { value += 30 }
            else if voice.language.hasPrefix("en-GB") || voice.language.hasPrefix("en-US") || voice.language.hasPrefix("en-IN") { value += 10 }
            if let index = pleasant.firstIndex(where: { voice.name.lowercased().contains($0) }) { value += max(1, 9 - index) }
            return value
        }
        return voices.filter(isUsable).sorted { score($0) == score($1) ? $0.identifier < $1.identifier : score($0) > score($1) }
    }

    static func best(_ voices: [VoiceCandidate], region: String?, userChoice: String? = nil) -> VoiceCandidate? {
        let usable = voices.filter(isUsable)
        if let userChoice, let chosen = usable.first(where: { $0.identifier == userChoice }) { return chosen }
        return ranked(voices, region: region).first
    }

    /// True when only compact voices are installed; the student can download a better one in Settings.
    static func suggestsBetterVoice(_ voices: [VoiceCandidate], region: String?) -> Bool {
        (best(voices, region: region)?.quality ?? 1) < 2
    }

    static let downloadHint = "For a more natural voice, download an Enhanced or Premium voice in Settings › Accessibility › Spoken Content › Voices."
}

/// Finds "Hey Buddy" in a running transcript and returns whatever was said after it.
enum WakePhrase {
    /// Words a recognizer commonly produces for "buddy" (it is not a word it expects). Anything starting with b that is within
    /// two edits of "buddy" is accepted after a greeting, so "hey body", "hey bunny" and "hey buddie" all wake Buddy.
    static func soundsLikeBuddy(_ word: String) -> Bool {
        let w = word.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
        guard (3...7).contains(w.count), w.first == "b" else { return false }
        return editDistance(w, "buddy") <= 2
    }

    private static func editDistance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        var previous = Array(0...y.count)
        for (i, left) in x.enumerated() {
            var row = [i + 1]
            for (j, right) in y.enumerated() { row.append(min(previous[j + 1] + 1, row[j] + 1, previous[j] + (left == right ? 0 : 1))) }
            previous = row
        }
        return previous.last ?? 0
    }

    /// nil when the wake phrase was not said, "" when only the wake phrase was said, otherwise the command that followed.
    /// Needs a greeting ("hey", "hi", "ok", "okay") before the name, or the name starting the utterance, so
    /// "my buddy said so" does not wake Buddy.
    static func match(_ transcript: String) -> String? {
        let words = transcript.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return nil }
        let greetings: Set<String> = ["hey", "hi", "ok", "okay", "hay", "hei", "hello"]
        func clean(_ w: String) -> String { w.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted) }
        for (index, word) in words.enumerated() {
            let isName = soundsLikeBuddy(word)
            let afterGreeting = index > 0 && greetings.contains(clean(words[index - 1]))
            let startsUtterance = index == 0 && clean(word) == "buddy"
            // "hey buddy" may also arrive as one token ("heybuddy") or "hey, buddy".
            let fused = clean(word) == "heybuddy"
            guard (isName && afterGreeting) || startsUtterance || fused else { continue }
            return words[(index + 1)...].joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,.:!?-"))
        }
        return nil
    }
}

/// Makes a written reply fit for the ear. On screen the full text stays; aloud, long answers are cleaned of symbols and
/// delivered in short parts, because a minute of unbroken speech in a synthetic voice is very hard to follow.
enum SpokenReply {
    /// Removes what a screen reader of text would say badly: bullets, markdown, arrows, bracketed sources, abbreviations.
    static func clean(_ text: String) -> String {
        var s = text
        let replacements: [(String, String)] = [
            (#"(?m)^\s*[•●▪◦*\-–]\s+"#, ""), (#"[*_`#>]+"#, ""), (#"\[\[?[^\]]*\]\]?"#, ""), (#"https?://\S+"#, ""),
            (#"\s*[→⇒]\s*"#, ", which gives "), (#"\s+[—–-]{1,2}\s+"#, ", "), (#"\s*·\s*"#, ", "), (#"\be\.g\."#, "for example"),
            (#"\bi\.e\."#, "that is"), (#"\bvs\.?"#, "versus"), (#"\betc\.?"#, "and so on"), (#"\bFSRS\b"#, "spaced repetition")
        ]
        for (pattern, replacement) in replacements { s = s.replacingOccurrences(of: pattern, with: replacement, options: [.regularExpression, .caseInsensitive]) }
        // Line breaks become sentence ends so list items are not run together.
        s = s.replacingOccurrences(of: #"\s*\n+\s*"#, with: ". ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"([.!?])\s*\.\s*"#, with: "$1 ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Sentence-aligned parts of about `limit` characters (never more than three sentences), so each can be said in one breath.
    static func parts(_ text: String, limit: Int = 280) -> [String] {
        let cleaned = clean(text)
        guard !cleaned.isEmpty else { return [] }
        let sentences = cleaned.replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\u{1}", options: .regularExpression)
            .components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var result: [String] = []
        var current: [String] = []
        for sentence in sentences {
            let joined = (current + [sentence]).joined(separator: " ")
            if !current.isEmpty && (joined.count > limit || current.count >= 3) {
                result.append(current.joined(separator: " "))
                current = [sentence]
            } else {
                current.append(sentence)
            }
        }
        if !current.isEmpty { result.append(current.joined(separator: " ")) }
        return result
    }

    static let continuePhrases: Set<String> = ["continue", "go on", "keep going", "more", "read more", "next part", "and then", "go ahead", "carry on", "yes continue", "continue please"]
}
