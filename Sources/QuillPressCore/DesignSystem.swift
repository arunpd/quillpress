import AppKit
import SwiftUI

/// Curated Editorial Studio Themes inspired by Craft, iA Writer, and Ghost
public enum StudioTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case paper = "Paper"
    case studio = "Studio"
    case midnight = "Midnight"

    public var id: String { rawValue }

    public var tagline: String {
        switch self {
        case .paper: return "Warm ivory newsprint"
        case .studio: return "Crisp bright daylight"
        case .midnight: return "Deep charcoal night ink"
        }
    }

    public var isDark: Bool { self == .midnight }
    public var colorScheme: ColorScheme { isDark ? .dark : .light }

    public var palette: EditorialPalette {
        switch self {
        case .paper:
            return EditorialPalette(
                canvasBg: Color(hex: 0xFAF8F4),
                sidebarBg: Color(hex: 0xF3EFE8),
                listBg: Color(hex: 0xF7F4EE),
                cardBg: Color(hex: 0xFFFFFF),
                elevatedBg: Color(hex: 0xEFEAE0),
                hairline: Color(hex: 0xE5DEC9),
                inkPrimary: Color(hex: 0x1D1B18),
                inkSecondary: Color(hex: 0x554F47),
                inkMuted: Color(hex: 0x6E675E),
                accent: Color(hex: 0xB83424),
                accentFill: Color(hex: 0xC43B2B),
                accentSoft: Color(hex: 0xC43B2B).opacity(0.11),
                sage: Color(hex: 0x26734E),
                amber: Color(hex: 0xA8660C),
                canvasHex: "#FAF8F4",
                inkHex: "#1D1B18",
                secondaryHex: "#554F47",
                mutedHex: "#6E675E",
                accentHex: "#B83424",
                borderHex: "#E5DEC9",
                surfaceHex: "#F3EFE8"
            )
        case .studio:
            return EditorialPalette(
                canvasBg: Color(hex: 0xFFFFFF),
                sidebarBg: Color(hex: 0xF6F7F9),
                listBg: Color(hex: 0xFAFAFB),
                cardBg: Color(hex: 0xFFFFFF),
                elevatedBg: Color(hex: 0xEEF0F4),
                hairline: Color(hex: 0xE3E6EC),
                inkPrimary: Color(hex: 0x141518),
                inkSecondary: Color(hex: 0x4E535E),
                inkMuted: Color(hex: 0x656B77),
                accent: Color(hex: 0xBC3726),
                accentFill: Color(hex: 0xC83E2B),
                accentSoft: Color(hex: 0xC83E2B).opacity(0.10),
                sage: Color(hex: 0x20724D),
                amber: Color(hex: 0xA8620B),
                canvasHex: "#FFFFFF",
                inkHex: "#141518",
                secondaryHex: "#4E535E",
                mutedHex: "#656B77",
                accentHex: "#BC3726",
                borderHex: "#E3E6EC",
                surfaceHex: "#F6F7F9"
            )
        case .midnight:
            return EditorialPalette(
                canvasBg: Color(hex: 0x151517),
                sidebarBg: Color(hex: 0x111113),
                listBg: Color(hex: 0x19191C),
                cardBg: Color(hex: 0x202025),
                elevatedBg: Color(hex: 0x292930),
                hairline: Color(hex: 0x303038),
                inkPrimary: Color(hex: 0xF3F1EC),
                inkSecondary: Color(hex: 0xBAB6AE),
                inkMuted: Color(hex: 0xA39E95),
                accent: Color(hex: 0xF06A56),
                accentFill: Color(hex: 0xC83E2B),
                accentSoft: Color(hex: 0xF06A56).opacity(0.18),
                sage: Color(hex: 0x5AC990),
                amber: Color(hex: 0xF0B24C),
                canvasHex: "#151517",
                inkHex: "#F3F1EC",
                secondaryHex: "#BAB6AE",
                mutedHex: "#A39E95",
                accentHex: "#F06A56",
                borderHex: "#303038",
                surfaceHex: "#232328"
            )
        }
    }
}

public struct EditorialPalette: Sendable {
    public let canvasBg: Color
    public let sidebarBg: Color
    public let listBg: Color
    public let cardBg: Color
    public let elevatedBg: Color
    public let hairline: Color
    public let inkPrimary: Color
    public let inkSecondary: Color
    public let inkMuted: Color
    /// High-contrast accent for text, borders, and icons on canvas/surface backgrounds
    public let accent: Color
    /// Deep WCAG AA (>= 5.1:1 with white) vermilion fill for solid primary buttons and active pills
    public let accentFill: Color
    public let accentSoft: Color
    public let sage: Color
    public let amber: Color

    public let canvasHex: String
    public let inkHex: String
    public let secondaryHex: String
    public let mutedHex: String
    public let accentHex: String
    public let borderHex: String
    public let surfaceHex: String
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }

    init?(hexString: String, alpha: Double = 1.0) {
        let cleaned = hexString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let expanded: String
        if cleaned.count == 3 {
            expanded = cleaned.map { "\($0)\($0)" }.joined()
        } else if cleaned.count == 6 {
            expanded = cleaned
        } else {
            return nil
        }
        guard let value = UInt32(expanded, radix: 16) else { return nil }
        self.init(hex: value, alpha: alpha)
    }
}

public struct EditorialPillButtonStyle: ButtonStyle {
    public let palette: EditorialPalette
    public var isPrimary: Bool

    public init(palette: EditorialPalette, isPrimary: Bool = false) {
        self.palette = palette
        self.isPrimary = isPrimary
    }

    public func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(configuration: configuration, palette: palette, isPrimary: isPrimary)
    }

    private struct PillButtonBody: View {
        let configuration: Configuration
        let palette: EditorialPalette
        let isPrimary: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 12.5, weight: .semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(backgroundColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isPrimary ? Color.clear : palette.hairline, lineWidth: 1)
                )
                .foregroundStyle(isPrimary ? Color.white : palette.inkPrimary)
                .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1.0) : 0.42)
                .scaleEffect(isEnabled && configuration.isPressed ? 0.98 : 1.0)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: isHovering)
                .onHover { isHovering = $0 }
        }

        private var backgroundColor: Color {
            if isPrimary {
                return isHovering && isEnabled ? palette.accentFill.opacity(0.92) : palette.accentFill
            }
            return isHovering && isEnabled ? palette.elevatedBg : palette.cardBg
        }
    }
}

/// Bespoke Editorial Segmented Control styled identically across Paper, Studio, and Midnight themes
public struct EditorialSegmentedControl<Option: Identifiable & Hashable>: View {
    public let options: [Option]
    @Binding public var selection: Option
    public let palette: EditorialPalette
    public let title: (Option) -> String

    public init(
        options: [Option],
        selection: Binding<Option>,
        palette: EditorialPalette,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        self._selection = selection
        self.palette = palette
        self.title = title
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = selection == option
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? palette.cardBg : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(isSelected ? palette.hairline : Color.clear, lineWidth: 1)
                        )
                        .shadow(color: isSelected ? .black.opacity(0.06) : .clear, radius: 2, y: 1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(palette.elevatedBg)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(palette.hairline.opacity(0.7), lineWidth: 1)
        )
    }
}

/// True horizontal wrapping FlowLayout (intrinsic pill widths, zero jagged grid gaps or bloated 2-line pills)
public struct EditorialFlowLayout: Layout {
    public var spacing: CGFloat
    public var rowSpacing: CGFloat

    public init(spacing: CGFloat = 6, rowSpacing: CGFloat = 6) {
        self.spacing = spacing
        self.rowSpacing = rowSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

public struct SiteFaviconView: View {
    public let iconURL: String?
    public let fallbackName: String
    public let accent: Color
    public var size: CGFloat

    public init(iconURL: String?, fallbackName: String, accent: Color, size: CGFloat = 24) {
        self.iconURL = iconURL
        self.fallbackName = fallbackName
        self.accent = accent
        self.size = size
    }

    public var body: some View {
        Group {
            if let iconURL, let url = URL(string: iconURL), !iconURL.isEmpty {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        monogram
                    }
                }
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }

    private var monogram: some View {
        ZStack {
            LinearGradient(
                colors: [accent, accent.opacity(0.75)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(String(fallbackName.prefix(1)).uppercased())
                .font(.system(size: size * 0.5, weight: .bold, design: .serif))
                .foregroundStyle(.white)
        }
    }
}

public struct ReadinessRing: View {
    public let score: Int
    public let palette: EditorialPalette
    public var size: CGFloat

    public init(score: Int, palette: EditorialPalette, size: CGFloat = 46) {
        self.score = score
        self.palette = palette
        self.size = size
    }

    private var progress: Double {
        min(max(Double(score) / 100.0, 0), 1)
    }

    private var ringColor: Color {
        if score >= 80 { return palette.sage }
        if score >= 55 { return palette.amber }
        return palette.accent
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(palette.hairline, lineWidth: 4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: progress)
            Text("\(score)")
                .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                .foregroundStyle(palette.inkPrimary)
        }
        .frame(width: size, height: size)
    }
}
