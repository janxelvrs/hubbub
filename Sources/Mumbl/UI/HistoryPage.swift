import AppKit
import SwiftUI

struct HistoryPage: View {
    let store: HistoryStore
    @State private var search = ""
    @State private var confirmDelete = false

    private struct Day: Identifiable {
        let id: Date
        var entries: [HistoryStore.Entry]
    }

    private static let dayFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateStyle = .long
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    /// Einträge sind schon nach Zeit sortiert, neueste zuerst.
    private var days: [Day] {
        var days: [Day] = []
        for entry in store.entries where search.isEmpty || entry.text.localizedCaseInsensitiveContains(search) {
            let day = Calendar.current.startOfDay(for: entry.date)
            if days.last?.id == day { days[days.count - 1].entries.append(entry) } else { days.append(Day(id: day, entries: [entry])) }
        }
        return days
    }

    var body: some View {
        let days = days
        Page(title: "History", subtitle: "Your last \(HistoryStore.limit) dictations, stored only on this Mac.") {
            if !store.entries.isEmpty {
                IconButton(title: "Delete all", icon: "trash", tint: .red) { confirmDelete = true }
            }
        } content: {
            if !store.entries.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $search, prompt: Text("Search").foregroundStyle(.tertiary)).textFieldStyle(.plain)
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            }
            if days.isEmpty {
                empty
            } else {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(days) { day in
                        CardSection(title: Self.dayFormatter.string(from: day.id)) {
                            ForEach(day.entries) { entry in
                                if entry.id != day.entries.first?.id { Divider().padding(.horizontal, 14) }
                                HistoryRow(entry: entry) { store.delete(entry.id) }
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog("Delete all \(store.entries.count) dictations?", isPresented: $confirmDelete) {
            Button("Delete All", role: .destructive) { store.deleteAll() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Logo().fill(Color.brand.opacity(0.7)).frame(width: 52, height: 42)
            Text(store.entries.isEmpty ? "No dictations yet" : "No results").font(.system(size: 15, weight: .semibold))
            if store.entries.isEmpty {
                Text("Tap \(Settings.triggerKey.title) and start talking.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 90)
    }
}

private struct HistoryRow: View {
    let entry: HistoryStore.Entry
    let delete: () -> Void
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.date, format: Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "en_GB")))
                    .font(.system(size: 12, weight: .semibold))
                Text("\(max(1, Int(entry.duration.rounded()))) s").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(width: 42, alignment: .leading)
            Text(entry.text)
                .font(.system(size: 13)).lineSpacing(2).lineLimit(6).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 2) {
                IconButton(title: "Copy", icon: copied ? "checkmark" : "doc.on.doc", tint: .brand, action: copy)
                IconButton(title: "Delete", icon: "trash", tint: .red, action: delete)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 11)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
