import Foundation
import NaturalLanguage

/// Post-processing of the recognized text: filler words, replacements, paragraphs.
struct TextPipeline {
    var removeFillers = true
    var paragraphs = true
    var replacer = Replacer([])

    /// "um" is missing on purpose: a filler word in English, but a regular word in German.
    private static let fillers: Set<String> = [
        "äh", "ähm", "ähh", "öh", "öhm", "hm", "hmm", "mhm", "mmm", "uh", "uhh", "uhm", "umm", "ehm",
    ]
    private static let wordsPerParagraph = 50
    private static let sentencesPerParagraph = 4

    func process(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if removeFillers { text = Self.withoutFillers(text) }
        text = replacer.apply(to: text)
        if paragraphs { text = Self.inParagraphs(text) }
        return text
    }

    /// The replacements that `process` makes in the text.
    func replacements(in raw: String) -> [Correction] {
        replacer.changes(in: removeFillers ? Self.withoutFillers(raw) : raw)
    }

    static func withoutFillers(_ text: String) -> String {
        var output: [String] = []
        var capitalizeNext = false
        for word in text.split(separator: " ").map(String.init) {
            let core = word.trimmingCharacters(in: .punctuationCharacters).lowercased()
            if fillers.contains(core) {
                let startsSentence = output.last.map(endsSentence) ?? true
                capitalizeNext = capitalizeNext || startsSentence
                // "Das war gut ähm." keeps its period.
                if !startsSentence, endsSentence(word), let mark = word.last {
                    let previous = output.removeLast()
                    output.append(previous.trimmingCharacters(in: [","]) + String(mark))
                }
                continue
            }
            output.append(capitalizeNext ? word.prefix(1).uppercased() + word.dropFirst() : word)
            capitalizeNext = false
        }
        return output.joined(separator: " ")
    }

    private static func endsSentence(_ word: String) -> Bool {
        word.last.map { ".!?…".contains($0) } ?? false
    }

    /// Starts a new paragraph after about 50 words or 4 sentences, always at a sentence boundary.
    static func inParagraphs(_ text: String) -> String {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        if let language = NLLanguageRecognizer.dominantLanguage(for: text) { tokenizer.setLanguage(language) }

        var paragraphs: [String] = []
        var current: [String] = []
        var words = 0
        for range in tokenizer.tokens(for: text.startIndex..<text.endIndex) {
            let sentence = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sentence.isEmpty else { continue }
            current.append(sentence)
            words += sentence.split(separator: " ").count
            if words >= wordsPerParagraph || current.count >= sentencesPerParagraph {
                paragraphs.append(current.joined(separator: " "))
                current = []
                words = 0
            }
        }
        if !current.isEmpty { paragraphs.append(current.joined(separator: " ")) }
        return paragraphs.joined(separator: "\n\n")
    }
}

/// Replaces whole words in a single pass. Matching ignores case and treats
/// hyphens and spaces between word parts as equal.
struct Replacer {
    private let targets: [String: String]
    private let regex: NSRegularExpression?

    init(_ rules: [Replacement]) {
        var targets: [String: String] = [:]
        for rule in rules {
            for variant in rule.variants {
                let key = Self.key(variant)
                // "-" alone would leave an empty pattern that matches everywhere.
                if !key.isEmpty { targets[key] = rule.replacement }
            }
        }
        self.targets = targets
        // Longest first, so that "Foo Bars" matches before "Foo Bar".
        let alternatives = targets.keys.sorted { $0.count > $1.count }.map { key in
            key.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
                .joined(separator: "[\\s-]+")
        }
        regex = alternatives.isEmpty ? nil : try? NSRegularExpression(
            pattern: "(?<![\\p{L}\\p{N}])(?:\(alternatives.joined(separator: "|")))(?![\\p{L}\\p{N}])",
            options: .caseInsensitive)
    }

    private static func key(_ text: String) -> String {
        text.lowercased().split { $0.isWhitespace || $0 == "-" }.joined(separator: " ")
    }

    /// The replacements that `apply` makes in the text.
    func changes(in text: String) -> [Correction] {
        guard let regex else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text), let target = targets[Self.key(String(text[range]))],
                text[range] != target
            else { return nil }
            return Correction(heard: String(text[range]), corrected: target)
        }
    }

    func apply(to text: String) -> String {
        guard let regex else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text),
                let resultRange = Range(match.range, in: result),
                let target = targets[Self.key(String(text[range]))]
            else { continue }
            result.replaceSubrange(resultRange, with: target)
        }
        return result
    }
}
