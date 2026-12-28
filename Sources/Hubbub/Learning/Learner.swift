import AppKit

enum Lesson: Equatable {
    case learned(Correction)
    /// The user undid a learned replacement, so it is gone again.
    case forgot(Correction)
}

/// Counts corrections and turns them into replacements once they repeat.
@MainActor
final class Learner {
    /// How often the same correction must occur. If the heard word is a real word itself,
    /// a replacement is riskier and needs more evidence.
    static let requiredCount = 2
    static let extraCountForRealWords = 1
    /// The dictionary already contains the corrected word, so it is no typo and no one-time change.
    static let requiredCountForOwnTerms = 1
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
    /// What was already counted in the current text, which can be evaluated several times.
    private var counted: (text: UUID, corrections: [Correction], learned: [Correction])?

    init(
        dictionary: DictionaryStore, file: URL = Settings.dataFolder.appending(path: "learning.json"),
        isRealWord: @escaping @MainActor (String) -> Bool = Learner.spellCheck
    ) {
        self.dictionary = dictionary
        self.file = file
        self.isRealWord = isRealWord
        contents = (try? JSONDecoder().decode(Contents.self, from: Data(contentsOf: file))) ?? Contents()
    }

    /// Processes an edited text and returns what changed in the dictionary.
    /// Pass the same `text` when the user keeps editing, so that nothing counts twice.
    /// `applied` are the replacements that were made in the original text.
    func observe(original: String, edited: String, text: UUID = UUID(), applied: [Correction] = []) -> [Lesson] {
        var lessons: [Lesson] = []
        // Each correction counts only once per text.
        var (seen, learned) = counted?.text == text ? (counted?.corrections ?? [], counted?.learned ?? []) : ([], [])
        var changed = false
        let found = CorrectionFinder.corrections(from: original, to: edited).map { found in
            let ownTerm = dictionary.ownTerm(found.corrected)
            // "maloum" typed in a hurry still means the "Maloum" from the dictionary.
            return (correction: Correction(heard: found.heard, corrected: ownTerm ?? found.corrected), isOwnTerm: ownTerm != nil)
        }

        // The user kept editing and took back what was learned from an earlier state of this text.
        // Text typed after the corrected word hides the correction, so the word itself must be gone too.
        for correction in learned
        where !found.contains(where: { Self.same($0.correction, correction) })
            && Self.count(correction.corrected, in: edited) <= Self.count(correction.corrected, in: original) {
            learned.removeAll { $0 == correction }
            seen.removeAll { Self.same($0, correction) }
            if let forgotten = dictionary.forget(heard: correction.heard, corrected: correction.corrected) {
                lessons.append(.forgot(forgotten))
            }
        }

        for (correction, isOwnTerm) in found where !seen.contains(where: { Self.same($0, correction) }) {
            seen.append(correction)
            // Undoing a replacement that was just made means it was wrong.
            if applied.contains(where: { Self.same($0, Correction(heard: correction.corrected, corrected: correction.heard)) }),
                let forgotten = dictionary.forget(heard: correction.corrected, corrected: correction.heard) {
                lessons.append(.forgot(forgotten))
                continue
            }
            guard isCandidate(correction, isOwnTerm: isOwnTerm) else { continue }
            changed = true
            guard increase(correction) >= neededCount(correction, isOwnTerm: isOwnTerm) else { continue }
            contents.pending.removeAll { Self.same($0.correction, correction) }
            if dictionary.learn(correction) {
                learned.append(correction)
                lessons.append(.learned(correction))
            }
        }
        counted = (text, seen, learned)
        if changed { save() }
        return lessons
    }

    private static func count(_ term: String, in text: String) -> Int {
        text.lowercased().components(separatedBy: term.lowercased()).count - 1
    }

    private func neededCount(_ correction: Correction, isOwnTerm: Bool) -> Int {
        // "Maloums" to "Maloum" is probably grammar, even though the term is known.
        let isSure = isOwnTerm && !Self.isInflection(correction)
        return (isSure ? Self.requiredCountForOwnTerms : Self.requiredCount)
            + (consistsOfRealWords(correction.heard) ? Self.extraCountForRealWords : 0)
    }

    /// Only the ending differs, by one or two letters.
    private static func isInflection(_ correction: Correction) -> Bool {
        let a = correction.heard.lowercased(), b = correction.corrected.lowercased()
        return (a.hasPrefix(b) || b.hasPrefix(a)) && abs(a.count - b.count) <= 2
    }

    private func isCandidate(_ correction: Correction, isOwnTerm: Bool) -> Bool {
        // Only names and terms: "gehen" to "gehe" is grammar and must never become a rule.
        guard isOwnTerm || !consistsOfRealWords(correction.corrected) else { return false }
        // The comma separates spellings in replacements.
        guard !correction.heard.contains(","), !correction.corrected.contains(",") else { return false }
        // The edit may come from the app or web page instead of the user, so no symbols or invisible characters.
        guard correction.corrected.unicodeScalars.allSatisfy(Self.allowed.contains) else { return false }
        // A rule that changes the user's own terms again would conflict with the existing ones.
        return dictionary.ownTerm(correction.heard) == nil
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
        // The spell checker accepts everything with a digit, but "4Based" is a name.
        guard !word.contains(where: \.isNumber) else { return false }
        let checker = NSSpellChecker.shared
        return ["de", "en"].filter(checker.availableLanguages.contains).contains { language in
            checker.checkSpelling(
                of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
            ).location == NSNotFound
        }
    }
}
