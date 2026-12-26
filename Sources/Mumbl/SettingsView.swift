import AVFoundation
import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let dictionary: DictionaryStore
    let history: HistoryStore

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralTab() }
            Tab("Dictionary", systemImage: "character.book.closed") { DictionaryTab(store: dictionary) }
            Tab("History", systemImage: "clock") { HistoryTab(store: history) }
        }
        .frame(width: 540, height: 520)
    }
}

private struct GeneralTab: View {
    @AppStorage(Settings.trigger) private var trigger = TriggerKey.rightCommand
    @AppStorage(Settings.microphoneID) private var microphoneID = ""
    @AppStorage(Settings.sounds) private var sounds = true
    @AppStorage(Settings.livePreview) private var livePreview = true
    @AppStorage(Settings.paragraphs) private var paragraphs = true
    @AppStorage(Settings.removeFillers) private var removeFillers = true
    @AppStorage(Settings.trailingSpace) private var trailingSpace = true
    @AppStorage(Settings.saveHistory) private var saveHistory = true
    @State private var loginItem = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var microphones = Microphone.all()

    var body: some View {
        Form {
            Section("Recording") {
                Picker("Key", selection: $trigger) {
                    ForEach(TriggerKey.allCases) { Text($0.title).tag($0) }
                }
                Picker("Microphone", selection: $microphoneID) {
                    Text("Automatic").tag("")
                    ForEach(microphones, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                    if !microphoneID.isEmpty, !microphones.contains(where: { $0.uniqueID == microphoneID }) {
                        Text("Not connected").tag(microphoneID)
                    }
                }
                Toggle("Play start and stop sounds", isOn: $sounds)
                Toggle("Show live preview while speaking", isOn: $livePreview)
            }
            Section("Text") {
                Toggle("Split long dictations into paragraphs", isOn: $paragraphs)
                Toggle("Remove filler words like “uhm”", isOn: $removeFillers)
                Toggle("Add trailing space", isOn: $trailingSpace)
            }
            Section("App") {
                Toggle("Save history (text only, last \(HistoryStore.limit))", isOn: $saveHistory)
                Toggle("Launch at login", isOn: Binding(get: { loginItem }, set: setLoginItem))
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .onAppear { microphones = Microphone.all() }
    }

    private func setLoginItem(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        loginItem = SMAppService.mainApp.status == .enabled
    }
}

private struct DictionaryTab: View {
    let store: DictionaryStore
    @State private var newWord = ""
    @State private var original = ""
    @State private var replacement = ""

    var body: some View {
        Form {
            if let error = store.error { Text(error).foregroundStyle(.red) }
            Section {
                ForEach(store.replacements) { rule in
                    row("\(rule.original) → \(rule.replacement)") { store.removeReplacement(rule.id) }
                }
                HStack {
                    TextField("Heard", text: $original, prompt: Text("Heard, separate with commas")).labelsHidden()
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    TextField("Replace with", text: $replacement, prompt: Text("Replace with")).labelsHidden()
                    Button("Add", action: addReplacement)
                        .disabled(original.isEmpty || replacement.isEmpty)
                }
                .onSubmit(addReplacement)
            } header: {
                Text("Replacements")
            }
            Section {
                ForEach(store.vocabulary, id: \.self) { word in
                    row(word) { store.removeWord(word) }
                }
                HStack {
                    TextField("New word", text: $newWord, prompt: Text("New word")).labelsHidden()
                    Button("Add", action: addWord).disabled(newWord.isEmpty)
                }
                .onSubmit(addWord)
            } header: {
                Text("Vocabulary")
            } footer: {
                Text("Names and terms the model should favor. Minimum three letters.")
            }
            Button("Show File in Finder") { NSWorkspace.shared.activateFileViewerSelecting([store.file]) }
        }
        .formStyle(.grouped)
        .onAppear { store.reloadIfChanged() }
    }

    private func row(_ title: String, delete: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button("Delete", systemImage: "trash", action: delete).labelStyle(.iconOnly).buttonStyle(.borderless)
        }
    }

    private func addWord() {
        store.addWord(newWord)
        newWord = ""
    }

    private func addReplacement() {
        guard !original.isEmpty, !replacement.isEmpty else { return }
        store.addReplacement(original, replacement)
        original = ""
        replacement = ""
    }
}

private struct HistoryTab: View {
    let store: HistoryStore
    @State private var search = ""
    @State private var confirmDelete = false

    private static let dateStyle = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "en_GB"))

    private var visible: [HistoryStore.Entry] {
        search.isEmpty ? store.entries : store.entries.filter { $0.text.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search", text: $search).textFieldStyle(.roundedBorder)
                Button("Delete All…") { confirmDelete = true }.disabled(store.entries.isEmpty)
            }
            .padding(12)
            if visible.isEmpty {
                ContentUnavailableView(search.isEmpty ? "No dictations yet" : "No results", systemImage: "waveform")
            } else {
                List(visible) { entry in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.text).lineLimit(4).textSelection(.enabled)
                            Text("\(entry.date.formatted(Self.dateStyle)), \(Int(entry.duration.rounded())) s")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Copy", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(entry.text, forType: .string)
                        }
                        Button("Delete", systemImage: "trash") { store.delete(entry.id) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .padding(.vertical, 3)
                }
            }
        }
        .confirmationDialog("Delete all \(store.entries.count) dictations?", isPresented: $confirmDelete) {
            Button("Delete All", role: .destructive) { store.deleteAll() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

@MainActor
final class SettingsWindow {
    private let dictionary: DictionaryStore
    private let history: HistoryStore
    private var window: NSWindow?

    init(dictionary: DictionaryStore, history: HistoryStore) {
        self.dictionary = dictionary
        self.history = history
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(dictionary: dictionary, history: history)))
            window.title = "Mumbl"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
