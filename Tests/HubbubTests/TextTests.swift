import FluidAudio
import Foundation
import Testing
@testable import Hubbub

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
    private let folder = FileManager.default.temporaryDirectory.appending(path: "hubbub-\(UUID())")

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

    @Test func manualEditsSurviveChangesInTheApp() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "w.json")
        let store = DictionaryStore(file: file)
        store.addReplacement("a", "b")
        func editByHand(_ text: String, _ age: TimeInterval) throws {
            try Data(text.utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(age)], ofItemAtPath: file.path)
        }
        try editByHand(#"{"vocabulary":["Hand"],"replacements":[{"original":"a","replacement":"b"}]}"#, 5)
        store.addWord("App")
        #expect(DictionaryStore(file: file).vocabulary == ["Hand", "App"])
        let shown = try #require(store.replacements.first)
        try editByHand(#"{"vocabulary":["New"],"replacements":[{"original":"a","replacement":"b"},{"original":"c","replacement":"d"}]}"#, 10)
        store.removeReplacement(shown.id)
        #expect(DictionaryStore(file: file).replacements.map(\.original) == ["c"])
        #expect(DictionaryStore(file: file).vocabulary == ["New"])
        try editByHand("{broken", 15)
        store.addWord("Lost")
        #expect(try String(contentsOf: file, encoding: .utf8) == "{broken")
    }

    @Test func savingRecoversAfterAWriteError() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file where the folder should be makes writing fail.
        try Data().write(to: folder)
        let store = DictionaryStore(file: folder.appending(path: "w.json"))
        store.addWord("One")
        #expect(store.error != nil)
        try FileManager.default.removeItem(at: folder)
        store.addWord("Two")
        #expect(store.error == nil)
        #expect(DictionaryStore(file: store.file).vocabulary == ["One", "Two"])
    }

    @Test func punctuationOnlyRuleIsIgnored() {
        #expect(Replacer([Replacement(original: "-", replacement: "dash")]).apply(to: "a  b - c") == "a  b - c")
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

/// Needs the downloaded model: HUBBUB_TEST_WAV=/path/file.wav swift test
@Suite(.serialized)
struct LivePreviewTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HUBBUB_TEST_WAV"] != nil))
    func previewsDoNotChangeFinalText() async throws {
        let path = ProcessInfo.processInfo.environment["HUBBUB_TEST_WAV"]!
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

    /// macOS deletes the compiled model from the cache when disk space runs low. The loaded model must keep
    /// working without it, otherwise the next dictation waits up to a minute for a new compilation.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HUBBUB_TEST_WAV"] != nil))
    func staysFastWhenTheModelCacheIsPurged() async throws {
        let path = ProcessInfo.processInfo.environment["HUBBUB_TEST_WAV"]!
        let samples = try AudioConverter().resampleAudioFile(URL(fileURLWithPath: path))
        let transcriber = Transcriber()
        try await transcriber.load()
        let cache = URL.cachesDirectory.appending(path: "\(ProcessInfo.processInfo.processName)/com.apple.e5rt.e5bundlecache")
        try FileManager.default.removeItem(at: cache)
        let began = ContinuousClock.now
        async let long = transcriber.transcribe(samples)
        async let short = transcriber.transcribe(Array(samples[..<48_000]))
        _ = try await (long, short)
        let time = ContinuousClock.now - began
        print("After purge: \(time)")
        #expect(time < .seconds(5))
    }
}
