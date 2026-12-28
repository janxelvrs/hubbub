import Foundation

struct Replacement: Codable, Equatable, Identifiable {
    var id = UUID()
    /// One or more spellings, separated by commas.
    var original: String
    var replacement: String
    /// Learned from corrections instead of entered by hand.
    var learned: Bool?

    private enum CodingKeys: String, CodingKey { case original, replacement, learned }

    var variants: [String] {
        original.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// The dictionary as a readable JSON file. Manual edits are picked up before the next recording.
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

    /// Words the model should favor during recognition. The model favors the beginning of a word:
    /// "Marlene" would also distort "Mars Bar", and the replacement for that would never match.
    /// So words that start like a replacement are left out here.
    var boostedWords: [String] {
        let taken = Set(rules.flatMap(\.variants).map { $0.lowercased().prefix(2) })
        return vocabulary.filter { !taken.contains($0.lowercased().prefix(2)) }
    }

    /// The user's replacements plus rules for compound vocabulary. The user's replacements take precedence.
    var rules: [Replacement] {
        vocabulary.compactMap { word in
            Self.spaced(word).map { Replacement(original: "\($0), \(word)", replacement: word) }
        } + replacements
    }

    /// "FooBAR" becomes "Foo BAR", simple words return nil. The model cannot favor such spellings
    /// in a useful way (tests produced garbled text), so we join them afterwards.
    private static func spaced(_ word: String) -> String? {
        let result = word.replacing(#/(\p{Ll})(\p{Lu})/#) { "\($0.1) \($0.2)" }
        return result == word ? nil : result
    }

    let file: URL
    /// The file has contents we cannot read and must not overwrite.
    private var isUnreadable = false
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
            isUnreadable = false
            error = nil
        } catch {
            isUnreadable = true
            self.error = "dictionary.json is not readable. Please fix the file."
        }
    }

    /// Every change starts from the file, so that manual edits are never lost.
    private func prepareChange() -> Bool {
        reloadIfChanged()
        return !isUnreadable
    }

    func addWord(_ word: String) {
        let word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty, prepareChange(), !vocabulary.contains(word) else { return }
        vocabulary.append(word)
        save()
    }

    func removeWord(_ word: String) {
        guard prepareChange() else { return }
        vocabulary.removeAll { $0 == word }
        save()
    }

    func addReplacement(_ original: String, _ replacement: String) {
        let rule = Replacement(
            original: original.trimmingCharacters(in: .whitespacesAndNewlines),
            replacement: replacement.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !rule.variants.isEmpty, !rule.replacement.isEmpty, prepareChange() else { return }
        replacements.append(rule)
        save()
    }

    /// Returns false if there already is a replacement for what was heard.
    func learn(_ correction: Correction) -> Bool {
        guard prepareChange() else { return false }
        let taken = replacements.flatMap(\.variants).contains { $0.lowercased() == correction.heard.lowercased() }
        guard !taken else { return false }
        replacements.append(Replacement(original: correction.heard, replacement: correction.corrected, learned: true))
        save()
        return error == nil
    }

    /// Removes the learned replacement that the user just undid by hand, and returns it.
    /// Replacements entered by the user always stay.
    func forget(undoneBy correction: Correction) -> Correction? {
        guard prepareChange(), let index = replacements.firstIndex(where: {
            $0.learned == true && $0.replacement.lowercased() == correction.heard.lowercased()
                && $0.original.lowercased() == correction.corrected.lowercased()
        }) else { return nil }
        let rule = replacements.remove(at: index)
        save()
        return error == nil ? Correction(heard: rule.original, corrected: rule.replacement) : nil
    }

    /// The term as it is spelled in the dictionary, or nil if it is not in there.
    func ownTerm(_ text: String) -> String? {
        let terms = vocabulary + replacements.map(\.replacement)
        return terms.contains(text) ? text : terms.first { $0.lowercased() == text.lowercased() }
    }

    func removeReplacement(_ id: UUID) {
        // Reloading assigns new ids, so remember the rule itself.
        guard let rule = replacements.first(where: { $0.id == id }), prepareChange() else { return }
        guard let index = replacements.firstIndex(where: {
            $0.id == id || ($0.original == rule.original && $0.replacement == rule.replacement)
        }) else { return }
        replacements.remove(at: index)
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(Contents(vocabulary: vocabulary, replacements: replacements))
                .write(to: file, options: .atomic)
            loadedDate = modificationDate()
            error = nil
        } catch {
            self.error = "Could not save dictionary: \(error.localizedDescription)"
        }
    }

    private func modificationDate() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    }
}
