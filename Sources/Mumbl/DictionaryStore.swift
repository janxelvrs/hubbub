import Foundation

struct Replacement: Codable, Equatable, Identifiable {
    var id = UUID()
    /// Eine oder mehrere Schreibweisen, durch Komma getrennt.
    var original: String
    var replacement: String
    /// Aus Korrekturen gelernt statt von Hand eingetragen.
    var learned: Bool?

    private enum CodingKeys: String, CodingKey { case original, replacement, learned }

    var variants: [String] {
        original.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// Wörterbuch als lesbare JSON-Datei. Änderungen von Hand werden vor der nächsten Aufnahme übernommen.
@MainActor
@Observable
final class DictionaryStore {
    private struct Contents: Codable {
        var vocabulary: [String] = []
        var replacements: [Replacement] = []
    }

    private(set) var vocabulary: [String] = []
    private(set) var replacements: [Replacement] = []
    private(set) var error: String?

    /// Wörter, die das Modell schon beim Erkennen bevorzugen soll. Das Modell bevorzugt dabei den Wortanfang:
    /// „Marlene“ würde auch „Mars Bar“ verfälschen, und die Ersetzung dafür liefe ins Leere. Deshalb fehlen
    /// hier Wörter, die wie eine Ersetzung beginnen.
    var boostedWords: [String] {
        let taken = Set(rules.flatMap(\.variants).map { $0.lowercased().prefix(2) })
        return vocabulary.filter { !taken.contains($0.lowercased().prefix(2)) }
    }

    /// Eigene Ersetzungen plus Regeln für zusammengesetzte Vokabeln. Eigene Ersetzungen haben Vorrang.
    var rules: [Replacement] {
        vocabulary.compactMap { word in
            Self.spaced(word).map { Replacement(original: "\($0), \(word)", replacement: word) }
        } + replacements
    }

    /// „FooBAR“ wird zu „Foo BAR“, einfache Wörter ergeben nil. Das Modell kann solche Schreibweisen
    /// nicht sinnvoll bevorzugen (Tests ergaben Buchstabensalat), deshalb setzen wir sie danach zusammen.
    private static func spaced(_ word: String) -> String? {
        let result = word.replacing(#/(\p{Ll})(\p{Lu})/#) { "\($0.1) \($0.2)" }
        return result == word ? nil : result
    }

    let file: URL
    private var loadedDate: Date?

    init(file: URL = Settings.dataFolder.appending(path: "dictionary.json")) {
        self.file = file
        reloadIfChanged()
    }

    func reloadIfChanged() {
        let date = modificationDate()
        guard let date, date != loadedDate else { return }
        loadedDate = date
        do {
            let contents = try JSONDecoder().decode(Contents.self, from: Data(contentsOf: file))
            vocabulary = contents.vocabulary
            replacements = contents.replacements
            error = nil
        } catch {
            self.error = "dictionary.json is not readable. Please fix the file."
        }
    }

    func addWord(_ word: String) {
        let word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty, !vocabulary.contains(word) else { return }
        vocabulary.append(word)
        save()
    }

    func removeWord(_ word: String) {
        vocabulary.removeAll { $0 == word }
        save()
    }

    func addReplacement(_ original: String, _ replacement: String) {
        let rule = Replacement(
            original: original.trimmingCharacters(in: .whitespacesAndNewlines),
            replacement: replacement.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !rule.variants.isEmpty, !rule.replacement.isEmpty else { return }
        replacements.append(rule)
        save()
    }

    /// Liefert false, wenn es für das Gehörte schon eine Ersetzung gibt.
    func learn(_ correction: Correction) -> Bool {
        let taken = replacements.flatMap(\.variants).contains { $0.lowercased() == correction.heard.lowercased() }
        guard !taken, error == nil else { return false }
        replacements.append(Replacement(original: correction.heard, replacement: correction.corrected, learned: true))
        save()
        return error == nil
    }

    func isOwnTerm(_ text: String) -> Bool {
        (vocabulary + replacements.map(\.replacement)).contains { $0.lowercased() == text.lowercased() }
    }

    func removeReplacement(_ id: UUID) {
        replacements.removeAll { $0.id == id }
        save()
    }

    private func save() {
        // Eine von Hand beschädigte Datei nie mit dem alten Stand überschreiben.
        guard error == nil else { return }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(Contents(vocabulary: vocabulary, replacements: replacements))
                .write(to: file, options: .atomic)
            loadedDate = modificationDate()
        } catch {
            self.error = "Could not save dictionary: \(error.localizedDescription)"
        }
    }

    private func modificationDate() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    }
}
