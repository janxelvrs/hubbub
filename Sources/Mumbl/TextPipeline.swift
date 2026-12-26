import Foundation
import NaturalLanguage

/// Nachbearbeitung des erkannten Textes: Füllwörter, Ersetzungen, Absätze.
struct TextPipeline {
    var removeFillers = true
    var paragraphs = true
    var replacer = Replacer([])

    /// „um“ fehlt absichtlich: im Englischen ein Füllwort, im Deutschen ein normales Wort.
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

    static func withoutFillers(_ text: String) -> String {
        var output: [String] = []
        var capitalizeNext = false
        for word in text.split(separator: " ").map(String.init) {
            let core = word.trimmingCharacters(in: .punctuationCharacters).lowercased()
            if fillers.contains(core) {
                let startsSentence = output.last.map(endsSentence) ?? true
                capitalizeNext = capitalizeNext || startsSentence
                // „Das war gut ähm.“ behält seinen Punkt.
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

    /// Beginnt nach rund 50 Wörtern oder 4 Sätzen einen neuen Absatz, immer an einer Satzgrenze.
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

/// Ersetzt ganze Wörter in einem Durchgang. Groß- und Kleinschreibung sowie
/// Bindestrich oder Leerzeichen zwischen Wortteilen spielen beim Suchen keine Rolle.
struct Replacer {
    private let targets: [String: String]
    private let regex: NSRegularExpression?

    init(_ rules: [Replacement]) {
        var targets: [String: String] = [:]
        for rule in rules {
            for variant in rule.variants { targets[Self.key(variant)] = rule.replacement }
        }
        self.targets = targets
        // Längste zuerst, damit „Foo Bars“ vor „Foo Bar“ greift.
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
