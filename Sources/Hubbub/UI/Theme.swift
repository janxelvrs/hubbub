import AppKit
import SwiftUI

extension Color {
    /// Color of the app icon, slightly lighter in dark mode.
    static let brand = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 1.0, green: 0.45, blue: 0.29, alpha: 1)
            : NSColor(srgbRed: 0.91, green: 0.29, blue: 0.18, alpha: 1)
    })
    static let brandGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.48, blue: 0.27), Color(red: 0.90, green: 0.19, blue: 0.18)],
        startPoint: .top, endPoint: .bottom)
}

/// The "H" made of sound bars, same shape as in the app icon.
struct Logo: Shape {
    private static let bars: [(CGFloat, CGFloat)] = [(0, 1), (0.35, 0.65), (0.26, 0.74), (0.35, 0.65), (0, 1)]

    func path(in rect: CGRect) -> Path {
        let width = rect.width / 7.2
        let gap = (rect.width - 5 * width) / 4
        var path = Path()
        for (index, bar) in Self.bars.enumerated() {
            path.addRoundedRect(
                in: CGRect(
                    x: rect.minX + CGFloat(index) * (width + gap), y: rect.minY + bar.0 * rect.height,
                    width: width, height: (bar.1 - bar.0) * rect.height),
                cornerSize: CGSize(width: width / 2, height: width / 2))
        }
        return path
    }
}

extension Logo {
    /// Single-color template for the menu bar. macOS tints it to match.
    static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(Logo().path(in: rect.insetBy(dx: 1.5, dy: 3)).cgPath)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Hubbub"
        return image
    }()
}

/// Page with a large title and scrolling content.
struct Page<Accessory: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 26, weight: .bold))
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Spacer()
                accessory
            }
            .padding(.horizontal, 32)
            .padding(.top, 36)
            .padding(.bottom, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) { content }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

extension Page where Accessory == EmptyView {
    init(title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, accessory: { EmptyView() }, content: content)
    }
}

/// Heading with a card below.
struct CardSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 4)
            VStack(spacing: 0) { content }.card()
        }
    }
}

extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08)))
    }

    /// Text field without the system border.
    func field() -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }
}

/// Row in a card: icon, title, explanation, control.
struct Row<Control: View>: View {
    let icon: String
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 30, height: 30)
                .background(Color.brand.opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

struct ToggleRow: View {
    let icon: String
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Row(icon: icon, title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(.brand)
        }
    }
}

struct RowDivider: View {
    var body: some View { Divider().padding(.leading, 56) }
}

/// Icon button that takes on color only under the pointer.
struct IconButton: View {
    let title: String
    let icon: String
    var tint = Color.primary
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hovering ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
                .frame(width: 26, height: 26)
                .background(.primary.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

struct BrandButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 9))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

/// Places elements side by side and wraps them into new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? result.width, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, point) in zip(subviews, arrange(subviews, width: bounds.width).points) {
            subview.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                proposal: ProposedViewSize(width: min(bounds.width, subview.sizeThatFits(.unspecified).width), height: nil))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return (points, widest, y + lineHeight)
    }
}
