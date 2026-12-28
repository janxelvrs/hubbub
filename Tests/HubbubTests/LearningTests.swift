import Foundation
import Testing
@testable import Hubbub

struct CorrectionFinderTests {
    private func find(_ a: String, _ b: String) -> [Correction] { CorrectionFinder.corrections(from: a, to: b) }

    @Test func findsReplacedWords() {
        #expect(find("Ich treffe Marleen, morgen.", "Ich treffe Marlene, morgen.") == [Correction(heard: "Marleen", corrected: "Marlene")])
        #expect(find("Die Foo Bar ist da", "Die FooBAR ist da") == [Correction(heard: "Foo Bar", corrected: "FooBAR")])
        #expect(find("mit Meria Kowalzki heute", "mit Merja Kowalski heute") == [
            Correction(heard: "Meria", corrected: "Merja"), Correction(heard: "Kowalzki", corrected: "Kowalski"),
        ])
    }

    @Test func comparesDigitsAsSpoken() {
        #expect(find("auf Forbest heute", "auf 4Based heute") == [Correction(heard: "Forbest", corrected: "4Based")])
        #expect(find("das Vierbest", "das 4Based") == [Correction(heard: "Vierbest", corrected: "4Based")])
        #expect(find("auf Tisch heute", "auf 4Based heute").isEmpty)
    }

    @Test func ignoresEverythingElse() {
        #expect(find("Das ist gut.", "Das ist gut. Und noch ein Satz mehr.").isEmpty)
        #expect(find("Das ist wirklich gut", "Das ist gut").isEmpty)
        #expect(find("das Auto ist rot", "das Fahrrad ist rot").isEmpty)
        #expect(find("wir gehen heute", "Wir gehen heute!").isEmpty)
        #expect(find("eins zwei drei vier fünf", "sechs sieben acht neun zehn").isEmpty)
        #expect(find("", "Hallo").isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func staysFastWithLongTexts() {
        let long = (0..<20_000).map { "w\($0)" }
        var edited = long
        edited[10_000] = "Marlene"
        var original = long
        original[10_000] = "Marleen"
        #expect(find(original.joined(separator: " "), edited.joined(separator: " ")).count == 1)
        #expect(find(long.joined(separator: " "), long.reversed().joined(separator: " ")).isEmpty)
    }

    @Test func locatesEditedRegion() {
        #expect(CorrectionFinder.editedRegion(in: "Hallo NEU Ende", before: "Hallo ", after: " Ende") == "NEU")
        #expect(CorrectionFinder.editedRegion(in: "", before: "Hallo ", after: "") == nil)
        #expect(CorrectionFinder.editedRegion(in: "ab", before: "ab", after: "b") == nil)
    }
}

@MainActor
struct LearnerTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "hubbub-\(UUID())")
    private let real: Set<String> = ["ich", "gehen", "gehe", "mars", "bar", "mit", "treffe"]

    private func make() -> (Learner, DictionaryStore) {
        let store = DictionaryStore(file: folder.appending(path: "d.json"))
        let real = real
        return (Learner(dictionary: store, file: folder.appending(path: "l.json")) { real.contains($0.lowercased()) }, store)
    }

    @Test func neverLearnsSymbolsOrInvisibleCharacters() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, store) = make()
        for bad in ["Mar$lene", "Marl/ene", "Mar\u{200B}lene", "Mar\u{202E}lene"] {
            for _ in 0..<4 { #expect(learner.observe(original: "treffe Marleen", edited: "treffe \(bad)").isEmpty) }
        }
        #expect(store.replacements.isEmpty)
    }

    @Test func learnsOnSecondCorrectionEvenAfterRestart() {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(make().0.observe(original: "ich treffe Marleen", edited: "ich treffe Marlene").isEmpty)
        let (learner, store) = make()
        #expect(learner.observe(original: "mit marleen", edited: "mit Marlene").count == 1)
        #expect(Replacer(store.rules).apply(to: "Marleen kommt") == "Marlene kommt")
        #expect(DictionaryStore(file: store.file).replacements.first?.learned == true)
    }

    @Test func realWordsNeedMoreEvidenceAndGrammarIsNeverLearned() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, store) = make()
        for _ in 0..<2 { #expect(learner.observe(original: "mit Mars Bar", edited: "mit MarsBAR").isEmpty) }
        #expect(learner.observe(original: "mit Mars Bar", edited: "mit MarsBAR").count == 1)
        for _ in 0..<5 { #expect(learner.observe(original: "ich gehen", edited: "ich gehe").isEmpty) }
        #expect(store.replacements.count == 1)
    }

    @Test func oneTextCountsOnlyOnce() {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(make().0.observe(original: "Marleen mit marleen", edited: "Marlene mit Marlene").isEmpty)
    }

    @Test func evaluatingTheSameTextAgainCountsOnlyOnce() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, _) = make()
        let text = UUID()
        for _ in 0..<3 { #expect(learner.observe(original: "treffe Marleen", edited: "treffe Marlene", text: text).isEmpty) }
        #expect(learner.observe(original: "treffe Marleen", edited: "treffe Marlene").count == 1)
    }

    @Test func learnsOwnTermsAtOnceInTheirOwnSpelling() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, store) = make()
        store.addWord("Maloum")
        #expect(learner.observe(original: "mit Malu", edited: "mit maloum") == [.learned(Correction(heard: "Malu", corrected: "Maloum"))])
        // A real word needs a second time, and so does a different ending.
        store.addWord("Marz")
        #expect(learner.observe(original: "mit Mars", edited: "mit Marz").isEmpty)
        #expect(learner.observe(original: "mit Mars", edited: "mit Marz").count == 1)
        #expect(learner.observe(original: "mit Maloums", edited: "mit Maloum").isEmpty)
    }

    @Test func forgetsWhatTheUserUndoes() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, store) = make()
        for _ in 0..<2 { _ = learner.observe(original: "mit Marleen", edited: "mit Marlene") }
        #expect(store.replacements.count == 1)
        let rule = Correction(heard: "Marleen", corrected: "Marlene")
        let applied = Replacer(store.rules).changes(in: "mit marleen und Marlene")
        #expect(applied == [Correction(heard: "marleen", corrected: "Marlene")])
        #expect(TextPipeline(replacer: Replacer([Replacement(original: "Mars DM", replacement: "MassDM")]))
            .replacements(in: "die Mars ähm DM") == [Correction(heard: "Mars DM", corrected: "MassDM")])
        // Only if this replacement was made in this text.
        let other = [Correction(heard: "Marlen", corrected: "Marlene")]
        #expect(learner.observe(original: "mit Marlene", edited: "mit Marleen", applied: other).isEmpty)
        #expect(learner.observe(original: "mit Marlene", edited: "mit Marleen").isEmpty)
        #expect(learner.observe(original: "mit Marlene", edited: "mit Marleen", applied: applied) == [.forgot(rule)])
        #expect(store.replacements.isEmpty)
        // Replacements entered by hand stay.
        store.addReplacement("Marleen", "Marlene")
        #expect(learner.observe(original: "mit Marlene", edited: "mit Marleen", applied: applied).isEmpty)
        #expect(store.replacements.count == 1)
    }

    @Test func forgetsWhatWasLearnedFromAnIntermediateState() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, store) = make()
        store.addWord("Maloum")
        let text = UUID(), lesson = Correction(heard: "Malu", corrected: "Maloum")
        #expect(learner.observe(original: "mit Malu", edited: "mit Maloum", text: text) == [.learned(lesson)])
        #expect(learner.observe(original: "mit Malu", edited: "mit Maloum heute", text: text).isEmpty)
        #expect(learner.observe(original: "mit Malu", edited: "mit Malu", text: text) == [.forgot(lesson)])
        #expect(store.replacements.isEmpty)
        // Another "Maloum" in the text does not hide that it was taken back.
        let second = UUID()
        #expect(learner.observe(original: "Maloum mit Malu", edited: "Maloum mit Maloum", text: second) == [.learned(lesson)])
        #expect(learner.observe(original: "Maloum mit Malu", edited: "Maloum mit Malu", text: second) == [.forgot(lesson)])
        // Doing it again counts again, and another text does not take it back.
        #expect(learner.observe(original: "mit Malu", edited: "mit Maloum", text: text) == [.learned(lesson)])
        #expect(learner.observe(original: "mit Malu", edited: "mit Malu").isEmpty)
        #expect(store.replacements.count == 1)
    }

    @Test func reportsEditsAfterAPauseAndAtTheEnd() {
        let start = ContinuousClock.now
        var progress = EditProgress(original: "a", at: start)
        #expect(progress.update("a", at: start + .seconds(10)) == nil)
        #expect(progress.update("ab", at: start + .seconds(11)) == nil)
        #expect(progress.update("abc", at: start + .seconds(14)) == nil)
        #expect(progress.update("abc", at: start + .seconds(18)) == "abc")
        #expect(progress.update("abc", at: start + .seconds(30)) == nil)
        #expect(progress.finish() == nil)
        #expect(progress.update("abcd", at: start + .seconds(31)) == nil)
        #expect(progress.finish() == "abcd")
    }

    @Test func neverRewritesOwnTerms() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (learner, store) = make()
        store.addWord("Marlene")
        for _ in 0..<5 { #expect(learner.observe(original: "mit Marlene", edited: "mit Marleen").isEmpty) }
    }

    @Test func spellCheckerKnowsGermanAndEnglish() {
        #expect(Learner.spellCheck("gehen"))
        #expect(Learner.spellCheck("window"))
        #expect(!Learner.spellCheck("Xqztlu"))
        #expect(!Learner.spellCheck("4Based"))
    }

    @Test func learnsNamesWithDigitsFromRegularWords() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DictionaryStore(file: folder.appending(path: "d.json"))
        let learner = Learner(dictionary: store, file: folder.appending(path: "l.json"))
        // "Five based" consists of regular words, so it takes one more time.
        for _ in 0..<2 { #expect(learner.observe(original: "Five based.", edited: "5Based.").isEmpty) }
        #expect(learner.observe(original: "Five based.", edited: "5Based.").count == 1)
        store.addWord("4Based")
        #expect(learner.observe(original: "Auf Four based.", edited: "Auf 4based.").isEmpty)
        #expect(learner.observe(original: "Four based.", edited: "4Based.") == [.learned(Correction(heard: "Four based", corrected: "4Based"))])
        // Not a regular word and the name is known, so once is enough.
        #expect(learner.observe(original: "Auf Forbest.", edited: "Auf 4Based.") == [.learned(Correction(heard: "Forbest", corrected: "4Based"))])
        #expect(Replacer(store.rules).apply(to: "bei forbest und four based") == "bei 4Based und 4Based")
    }
}
