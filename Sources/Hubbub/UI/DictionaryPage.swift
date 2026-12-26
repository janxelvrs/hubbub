import AppKit
import SwiftUI

struct DictionaryPage: View {
    let store: DictionaryStore
    @State private var newWord = ""
    @State private var original = ""
    @State private var replacement = ""
    @FocusState private var focus: Field?

    private enum Field { case word, original, replacement }

    var body: some View {
        Page(title: "Dictionary", subtitle: "Teach Hubbub your names and terms.") {
            IconButton(title: "Show file in Finder", icon: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([store.file])
            }
        } content: {
            if let error = store.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.orange).padding(14).card()
            }
            vocabulary
            replacements
        }
        .onAppear { store.reloadIfChanged() }
    }

    private var vocabulary: some View {
        CardSection(title: "Vocabulary") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    TextField("Add a name or term, at least three letters", text: $newWord, prompt: Text("Add a name or term, at least three letters").foregroundStyle(.tertiary))
                        .field().focused($focus, equals: .word).onSubmit(addWord)
                    Button("Add", action: addWord).buttonStyle(BrandButtonStyle()).disabled(isBlank(newWord))
                }
                if !store.vocabulary.isEmpty {
                    FlowLayout {
                        ForEach(store.vocabulary, id: \.self) { word in
                            WordChip(word: word) { store.removeWord(word) }
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    private var replacements: some View {
        CardSection(title: "Replacements") {
            HStack(spacing: 8) {
                TextField("Heard, separate with commas", text: $original, prompt: Text("Heard, separate with commas").foregroundStyle(.tertiary))
                    .field().focused($focus, equals: .original).onSubmit { focus = .replacement }
                Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.tertiary)
                TextField("Write instead", text: $replacement, prompt: Text("Write instead").foregroundStyle(.tertiary))
                    .field().focused($focus, equals: .replacement).onSubmit(addReplacement)
                Button("Add", action: addReplacement).buttonStyle(BrandButtonStyle())
                    .disabled(isBlank(original) || isBlank(replacement))
            }
            .padding(14)
            ForEach(store.replacements) { rule in
                Divider().padding(.horizontal, 14)
                HStack(spacing: 10) {
                    Text(rule.variants.joined(separator: ", ")).foregroundStyle(.secondary)
                    Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)
                    Text(rule.replacement).fontWeight(.semibold)
                    if rule.learned == true {
                        Label("Learned", systemImage: "sparkles")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.brand)
                            .padding(.horizontal, 7).frame(height: 18)
                            .background(Color.brand.opacity(0.13), in: Capsule())
                            .help("Learned from your corrections")
                    }
                    Spacer()
                    IconButton(title: "Delete", icon: "trash", tint: .red) { store.removeReplacement(rule.id) }
                }
                .font(.system(size: 13))
                .padding(.leading, 18)
                .padding(.trailing, 12)
                .padding(.vertical, 7)
            }
        }
    }

    private func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    private func addWord() {
        guard !isBlank(newWord) else { return }
        store.addWord(newWord)
        newWord = ""
        focus = .word
    }

    private func addReplacement() {
        guard !isBlank(original), !isBlank(replacement) else { return }
        store.addReplacement(original, replacement)
        original = ""
        replacement = ""
        focus = .original
    }
}

private struct WordChip: View {
    let word: String
    let delete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Text(word).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Button(action: delete) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(hovering ? Color.brand : .secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete")
            .accessibilityLabel("Delete \(word)")
        }
        .padding(.leading, 11)
        .padding(.trailing, 6)
        .frame(height: 28)
        .background(hovering ? Color.brand.opacity(0.14) : .primary.opacity(0.06), in: Capsule())
        .onHover { hovering = $0 }
    }
}
