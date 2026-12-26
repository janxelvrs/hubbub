import AppKit
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case general = "General"
    case dictionary = "Dictionary"
    case history = "History"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .dictionary: "character.book.closed"
        case .history: "clock.arrow.circlepath"
        }
    }
}

struct SettingsView: View {
    let dictionary: DictionaryStore
    let history: HistoryStore
    let status: AppStatus
    let updater: Updater
    @State var page = SettingsPage.general

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            Group {
                switch page {
                case .general: GeneralPage(status: status, updater: updater)
                case .dictionary: DictionaryPage(store: dictionary)
                case .history: HistoryPage(store: history)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(minWidth: 760, minHeight: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .ignoresSafeArea()
        .tint(.brand)
        .onAppear { status.refreshMicrophone() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status.refreshMicrophone()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Logo().fill(.white).frame(width: 18, height: 15)
                    .frame(width: 34, height: 34)
                    .background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 9))
                Text("Hubbub").font(.system(size: 17, weight: .bold))
            }
            .padding(.leading, 6)
            .padding(.bottom, 18)

            ForEach(SettingsPage.allCases) { item in
                SidebarItem(page: item, isSelected: page == item) { page = item }
            }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Circle().fill(status.isReady ? .green : .orange).frame(width: 7, height: 7)
                Text(status.text).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3)
            }
            .padding(.leading, 8)
        }
        .padding(.horizontal, 12)
        .padding(.top, 52)  // Room for the window buttons
        .padding(.bottom, 16)
        .frame(width: 190)
        .frame(maxHeight: .infinity)
        .background(.primary.opacity(0.03))
    }
}

private struct SidebarItem: View {
    let page: SettingsPage
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.icon).frame(width: 18)
                Text(page.rawValue)
                Spacer()
            }
            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? Color.brand : .primary)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                isSelected ? Color.brand.opacity(0.14) : .primary.opacity(hovering ? 0.05 : 0),
                in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

@MainActor
final class SettingsWindow {
    private let makeView: () -> SettingsView
    private var window: NSWindow?

    init(dictionary: DictionaryStore, history: HistoryStore, status: AppStatus, updater: Updater) {
        makeView = { SettingsView(dictionary: dictionary, history: history, status: status, updater: updater) }
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 820, height: 620),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "Hubbub"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: makeView())
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
