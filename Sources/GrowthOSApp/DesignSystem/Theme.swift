import SwiftUI
import AppKit

enum Theme {
    // Quiet Editorial — light / dark
    static let canvas = Color.dynamic(light: NSColor(hex: 0xF6F5F1), dark: NSColor(hex: 0x171A19))
    static let surface = Color.dynamic(light: NSColor(hex: 0xFFFFFF), dark: NSColor(hex: 0x202523))
    static let surfaceAlt = Color.dynamic(light: NSColor(hex: 0xECEBE6), dark: NSColor(hex: 0x292F2C))
    static let primaryText = Color.dynamic(light: NSColor(hex: 0x222522), dark: NSColor(hex: 0xECEEE9))
    static let secondaryText = Color.dynamic(light: NSColor(hex: 0x777C77), dark: NSColor(hex: 0xA1AAA3))
    static let tertiaryText = Color.dynamic(light: NSColor(hex: 0x9EA39D), dark: NSColor(hex: 0x7C847E))
    static let accent = Color.dynamic(light: NSColor(hex: 0x617B91), dark: NSColor(hex: 0x91A9BC))
    static let accentStrong = Color.dynamic(light: NSColor(hex: 0x506A7F), dark: NSColor(hex: 0xA9C0D2))
    static let success = Color.dynamic(light: NSColor(hex: 0x77917E), dark: NSColor(hex: 0x91AC96))
    static let warning = Color.dynamic(light: NSColor(hex: 0xB68B5F), dark: NSColor(hex: 0xC5A078))
    static let error = Color.dynamic(light: NSColor(hex: 0xA65E57), dark: NSColor(hex: 0xD89A92))
    static let separator = Color.dynamic(light: NSColor(hex: 0xE3E1D9), dark: NSColor(hex: 0x343A36))
    static let selection = Color.dynamic(light: NSColor(hex: 0xECEBE6), dark: NSColor(hex: 0x292F2C))

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
        static let xxxl: CGFloat = 64
    }

    enum Radius {
        static let small: CGFloat = 6
        static let input: CGFloat = 8
        static let medium: CGFloat = 8
        static let content: CGFloat = 10
        static let large: CGFloat = 12
        static let overlay: CGFloat = 16
        static let pill: CGFloat = 999
    }

    // Type system
    static let display = Font.system(size: 40, weight: .regular)
    static let h1 = Font.system(size: 30, weight: .semibold)
    static let h2 = Font.system(size: 22, weight: .semibold)
    static let h3 = Font.system(size: 17, weight: .semibold)
    static let bodyLarge = Font.system(size: 16.5)
    static let body = Font.system(size: 14.5)
    static let label = Font.system(size: 12.5, weight: .medium)
    static let caption = Font.system(size: 11.5)
    static let data = Font.system(size: 14, weight: .medium, design: .monospaced)

    static let serifDisplay = Font.system(size: 40, weight: .regular, design: .serif)
    static let serifTitle = Font.system(size: 32, weight: .regular, design: .serif)
    static let serifSection = Font.system(size: 23, weight: .regular, design: .serif)
    static let serif = Font.system(size: 22, weight: .regular, design: .serif)
    static let editorialBody = Font.system(size: 17.5, weight: .regular, design: .serif)

    static let small = Font.system(size: 13)
    static let tiny = Font.system(size: 11.5)
    static let kicker = Font.system(size: 10.5, weight: .medium)
    static let title = Font.system(size: 30, weight: .semibold)
    static let section = Font.system(size: 17, weight: .semibold)
    static let cardTitle = Font.system(size: 16, weight: .medium)
    static let mono = Font.system(size: 12, design: .monospaced)
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? dark : light
        })
    }

    static func forString(_ string: String) -> Color {
        let palette: [UInt32] = [0x8BA3B8, 0xA8B89B, 0xC2A98B, 0x9AA0C2, 0xB89B9B, 0x8BB8AC]
        let hash = string.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFFFFFF }
        return Color(nsColor: NSColor(hex: palette[hash % palette.count]))
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = Theme.Spacing.md
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .stroke(Theme.separator, lineWidth: 0.8)
            )
    }
}

struct Kicker: View {
    let text: String
    var dot: Bool = true

    var body: some View {
        HStack(spacing: 6) {
            if dot {
                Circle().fill(Theme.warning).frame(width: 4, height: 4)
            }
            Text(text)
                .font(Theme.kicker)
                .tracking(1.1)
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

struct Hairline: View {
    var color: Color = Theme.separator
    var body: some View { Rectangle().fill(color).frame(height: 1) }
}

struct SectionTitle: View {
    let text: String
    var trailing: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(Theme.serifSection)
                .foregroundStyle(Theme.primaryText)
            Spacer()
            if let trailing {
                Button(action: { action?() }) {
                    Text(trailing).font(Theme.small).foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct Badge: View {
    let text: String
    var color: Color = Theme.secondaryText

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 3, height: 3)
            Text(text)
                .font(.system(size: 9.5, weight: .medium))
                .tracking(0.3)
                .foregroundStyle(color)
        }
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(Theme.serifSection)
                .foregroundStyle(Theme.primaryText)
            Text(message)
                .font(Theme.small)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 380)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.plain)
                    .font(Theme.small)
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 6)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.accent.opacity(0.4)).frame(height: 1).offset(y: 2)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Theme.Spacing.lg)
    }
}

struct ErrorStateView: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Theme.error)
            Text(message).font(Theme.small).foregroundStyle(Theme.secondaryText)
            if let retry {
                Button("重试", action: retry).buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity)
        .background(Theme.error.opacity(0.06), in: RoundedRectangle(cornerRadius: Theme.Radius.small))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.small.weight(.medium))
            .foregroundStyle(Theme.canvas)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.primaryText.opacity(configuration.isPressed ? 0.82 : 1),
                        in: RoundedRectangle(cornerRadius: Theme.Radius.input))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.small)
            .foregroundStyle(Theme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(configuration.isPressed ? Theme.selection.opacity(0.6) : Color.clear,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.input))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.separator, lineWidth: 1))
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.small)
            .foregroundStyle(Theme.error)
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
    }
}

struct IconButton: View {
    let systemName: String
    var help: String = ""
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.tiny)
            .foregroundStyle(Theme.secondaryText)
            .textCase(.uppercase)
            .tracking(0.4)
    }
}

struct PropertyRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            Text(label)
                .font(Theme.small)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 76, alignment: .leading)
            Text(value)
                .font(Theme.small)
                .foregroundStyle(Theme.primaryText)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
}

struct DividerLine: View {
    var body: some View {
        Rectangle().fill(Theme.separator).frame(height: 1)
    }
}

struct MarkdownText: View {
    let markdown: String

    var body: some View {
        if let attributed = try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            Text(attributed)
                .font(Theme.body)
                .foregroundStyle(Theme.primaryText)
                .textSelection(.enabled)
        } else {
            Text(markdown).font(Theme.body).foregroundStyle(Theme.primaryText)
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct InfoTip: View {
    let text: String

    var body: some View {
        Image(systemName: "info.circle")
            .font(.system(size: 10))
            .foregroundStyle(Theme.tertiaryText)
            .help(text)
    }
}
