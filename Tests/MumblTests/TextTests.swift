import FluidAudio
import Foundation
import Testing
@testable import Mumbl

struct TextPipelineTests {
    @Test(arguments: [
        ("Ähm, ich komme um acht Uhr.", "Ich komme um acht Uhr."),
        ("Das ist, äh, gut.", "Das ist, gut."),
        ("Ja. Hm, vielleicht morgen.", "Ja. Vielleicht morgen."),
        ("Das war gut, ähm.", "Das war gut."),
        ("Ähm.", ""),
        ("Das Uhrwerk läuft.", "Das Uhrwerk läuft."),
    ])
    func fillers(input: String, expected: String) {
        #expect(TextPipeline.withoutFillers(input) == expected)
    }

    @Test func replacements() {
        let replacer = Replacer([
            Replacement(original: "Foo Bar, Foo-Bar", replacement: "FooBar"),
            Replacement(original: "Foo Bars", replacement: "FooBars"),
            Replacement(original: "acht", replacement: "$1 \\ 8"),
        ])
        #expect(replacer.apply(to: "foo bar, Foo-Bar und Foo Bars.") == "FooBar, FooBar und FooBars.")
        #expect(replacer.apply(to: "Achtung, um acht!") == "Achtung, um $1 \\ 8!")
        #expect(Replacer([]).apply(to: "bleibt") == "bleibt")
    }

    @Test func paragraphsBreakOnlyBetweenSentences() {
        let text = (1...6).map { "Das hier ist der Satz mit der Nummer \($0)." }.joined(separator: " ")
        let parts = TextPipeline.inParagraphs(text).components(separatedBy: "\n\n")
        #expect(parts.count == 2)
        #expect(parts.joined(separator: " ") == text)
        #expect(TextPipeline.inParagraphs("Nur ein Satz.") == "Nur ein Satz.")
    }
}

@MainActor
struct StoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "mumbl-\(UUID())")

    @Test func dictionarySurvivesReloadAndNeverOverwritesBrokenFile() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "w.json")
        let store = DictionaryStore(file: file)
        store.addWord(" Beispiel ")
        store.addReplacement("a, b", "c")
        let second = DictionaryStore(file: file)
        #expect(second.vocabulary == ["Beispiel"])
        #expect(second.replacements.first?.variants == ["a", "b"])

        try Data("{kaputt".utf8).write(to: file)
        let broken = DictionaryStore(file: file)
        #expect(broken.error != nil)
        broken.addWord("Neu")
        #expect(try String(contentsOf: file, encoding: .utf8) == "{kaputt")
    }

    @Test func compoundWordsAreJoinedAfterRecognition() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DictionaryStore(file: folder.appending(path: "w.json"))
        for word in ["FooBAR", "FooBARs", "Merle", "CSV", "Folie"] { store.addWord(word) }
        store.addReplacement("Fuß Bar", "FooBAR")
        #expect(store.boostedWords == ["Merle", "CSV"])
        let replacer = Replacer(store.rules)
        #expect(replacer.apply(to: "Foo-BARS, foo bar, foobar, Fuß-Bar, Barfoo") == "FooBARs, FooBAR, FooBAR, FooBAR, Barfoo")
    }

    @Test func historyKeepsNewestAndDeletes() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "h.sqlite")
        let store = HistoryStore(file: file)
        for i in 0..<(HistoryStore.limit + 2) { store.add("Text \(i) äöü 🎙", duration: 1.5) }
        #expect(store.entries.count == HistoryStore.limit)
        #expect(store.entries.first?.text == "Text \(HistoryStore.limit + 1) äöü 🎙")
        store.delete(store.entries[0].id)
        #expect(HistoryStore(file: file).entries.first?.text == "Text \(HistoryStore.limit) äöü 🎙")
        store.deleteAll()
        #expect(HistoryStore(file: file).entries.isEmpty)
    }
}

/// Braucht das geladene Modell: MUMBL_TEST_WAV=/pfad/datei.wav swift test
struct LivePreviewTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MUMBL_TEST_WAV"] != nil))
    func previewsDoNotChangeFinalText() async throws {
        let path = ProcessInfo.processInfo.environment["MUMBL_TEST_WAV"]!
        let samples = try AudioConverter().resampleAudioFile(URL(fileURLWithPath: path))
        let transcriber = Transcriber()
        let direct = try await transcriber.transcribe(samples)
        let reuse = BatchWindowReuseContext()
        let clock = ContinuousClock()
        for end in stride(from: 16_000, to: samples.count, by: 16_000) {
            let began = clock.now
            let text = try await transcriber.transcribe(Array(samples[..<end]), reuse: reuse)
            print("\(end / 16_000)s \(clock.now - began): …\(text.suffix(60))")
        }
        let began = clock.now
        let final = try await transcriber.transcribe(samples, reuse: reuse)
        print("Endergebnis \(clock.now - began)")
        #expect(final == direct)
    }
}
