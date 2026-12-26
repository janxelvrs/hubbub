import AppKit

/// Zählt Korrekturen und übernimmt sie als Ersetzung, sobald sie sich wiederholen.
@MainActor
final class Learner {
    /// So oft muss dieselbe Korrektur vorkommen. War das Gehörte selbst ein echtes Wort,
    /// ist eine Ersetzung riskanter und braucht mehr Belege.
    static let requiredCount = 2
    static let requiredCountForRealWords = 3
    private static let maxPending = 300

    private struct Contents: Codable {
        struct Pending: Codable {
            var correction: Correction
            var count: Int
        }
        /// Neueste zuletzt. Enthält nur Wortpaare, nie ganze Texte.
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

    /// Verarbeitet einen bearbeiteten Text und liefert die dabei neu gelernten Ersetzungen.
    func observe(original: String, edited: String) -> [Correction] {
        var learned: [Correction] = []
        // Pro Text zählt jede Korrektur nur einmal.
        let found = Set(CorrectionFinder.corrections(from: original, to: edited))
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
        // Nur Namen und Fachbegriffe: „gehen“ zu „gehe“ ist Grammatik und darf nie zur Regel werden.
        guard !consistsOfRealWords(correction.corrected) else { return false }
        // Das Komma trennt in Ersetzungen die Varianten.
        guard !correction.heard.contains(","), !correction.corrected.contains(",") else { return false }
        // Eine Regel, die eigene Begriffe wieder verändert, würde sich mit den vorhandenen beißen.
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

    /// Gehörtes ohne, Korrigiertes mit Rücksicht auf Groß- und Kleinschreibung.
    private static func same(_ a: Correction, _ b: Correction) -> Bool {
        a.heard.lowercased() == b.heard.lowercased() && a.corrected == b.corrected
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(contents).write(to: file, options: .atomic)
    }

    /// Deutsch oder Englisch, laut Rechtschreibprüfung von macOS.
    static func spellCheck(_ word: String) -> Bool {
        let checker = NSSpellChecker.shared
        return ["de", "en"].filter(checker.availableLanguages.contains).contains { language in
            checker.checkSpelling(
                of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
            ).location == NSNotFound
        }
    }
}
