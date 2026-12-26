import AppKit

/// Counts corrections and turns them into replacements once they repeat.
@MainActor
final class Learner {
    /// How often the same correction must occur. If the heard word is a real word itself,
    /// a replacement is riskier and needs more evidence.
    static let requiredCount = 2
    static let requiredCountForRealWords = 3
    private static let maxPending = 300
    private static let allowed = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " -'’."))

    private struct Contents: Codable {
        struct Pending: Codable {
            var correction: Correction
            var count: Int
        }
        /// Newest last. Contains only word pairs, never whole texts.
        var pending: [Pending] = []
    }

    private let dictionary: DictionaryStore
    private let file: URL
    private let isRealWord: @MainActor (String) -> Bool
    private var contents: Contents

    init(
        dictionary: DictionaryStore, file: URL = Settings.dataFolder.appending(path: "learning.json"),
        isRealWord: @escaping @MainActor (String) -> Bool = Learner.spellCheck
    ) {
        self.dictionary = dictionary
        self.file = file
        self.isRealWord = isRealWord
        contents = (try? JSONDecoder().decode(Contents.self, from: Data(contentsOf: file))) ?? Contents()
    }

    /// Processes an edited text and returns the replacements learned from it.
    func observe(original: String, edited: String) -> [Correction] {
        var learned: [Correction] = []
        // Each correction counts only once per text.
        var found: [Correction] = []
        for correction in CorrectionFinder.corrections(from: original, to: edited)
        where !found.contains(where: { Self.same($0, correction) }) {
            found.append(correction)
        }
        for correction in found where isCandidate(correction) {
            let count = increase(correction)
            let needed = consistsOfRealWords(correction.heard) ? Self.requiredCountForRealWords : Self.requiredCount
            guard count >= needed else { continue }
            contents.pending.removeAll { Self.same($0.correction, correction) }
            if dictionary.learn(correction) { learned.append(correction) }
        }
        if !found.isEmpty { save() }
        return learned
    }

    private func isCandidate(_ correction: Correction) -> Bool {
        // Only names and terms: "gehen" to "gehe" is grammar and must never become a rule.
        guard !consistsOfRealWords(correction.corrected) else { return false }
        // The comma separates spellings in replacements.
        guard !correction.heard.contains(","), !correction.corrected.contains(",") else { return false }
        // The edit may come from the app or web page instead of the user, so no symbols or invisible characters.
        guard correction.corrected.unicodeScalars.allSatisfy(Self.allowed.contains) else { return false }
        // A rule that changes the user's own terms again would conflict with the existing ones.
        return !dictionary.isOwnTerm(correction.heard)
    }

    private func consistsOfRealWords(_ text: String) -> Bool {
        text.split { $0 == " " || $0 == "-" }.allSatisfy { isRealWord(String($0)) }
    }

    private func increase(_ correction: Correction) -> Int {
        var entry = Contents.Pending(correction: correction, count: 0)
        if let index = contents.pending.firstIndex(where: { Self.same($0.correction, correction) }) {
            entry = contents.pending.remove(at: index)
        }
        entry.count += 1
        contents.pending.append(entry)
        contents.pending.removeFirst(max(0, contents.pending.count - Self.maxPending))
        return entry.count
    }

    /// Ignores case in what was heard, respects it in the correction.
    private static func same(_ a: Correction, _ b: Correction) -> Bool {
        a.heard.lowercased() == b.heard.lowercased() && a.corrected == b.corrected
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(contents).write(to: file, options: .atomic)
    }

    /// German or English, according to the macOS spell checker.
    static func spellCheck(_ word: String) -> Bool {
        let checker = NSSpellChecker.shared
        return ["de", "en"].filter(checker.availableLanguages.contains).contains { language in
            checker.checkSpelling(
                of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
            ).location == NSNotFound
        }
    }
}
