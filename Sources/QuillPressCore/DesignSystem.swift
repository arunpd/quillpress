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
                inkSecondary: Color(hex: 0x5C564D),
                inkMuted: Color(hex: 0x8F887D),
                accent: Color(hex: 0xC43B2B),
                accentSoft: Color(hex: 0xC43B2B).opacity(0.10),
                sage: Color(hex: 0x2F7D57),
                amber: Color(hex: 0xB87314),
                canvasHex: "#FAF8F4",
                inkHex: "#1D1B18",
                secondaryHex: "#5C564D",
                mutedHex: "#8F887D",
                accentHex: "#C43B2B",
                borderHex: "#E5DEC9",
                surfaceHex: "#F3EFE8"
            )
        case .studio:
            return EditorialPalette(
                canvasBg: Color(hex: 0xFFFFFF),
                sidebarBg: Color(hex: 0xF6F7F9),
                listBg: Color(hex: 0xFAFAFB),
                cardBg: Color(hex: 0xFFFFFF),
                elevatedBg: Color(hex: 0xF0F2F5),
                hairline: Color(hex: 0xE6E8EC),
                inkPrimary: Color(hex: 0x141518),
                inkSecondary: Color(hex: 0x545964),
                inkMuted: Color(hex: 0x8D93A0),
                accent: Color(hex: 0xC83E2B),
                accentSoft: Color(hex: 0xC83E2B).opacity(0.09),
                sage: Color(hex: 0x237B54),
                amber: Color(hex: 0xB86E10),
                canvasHex: "#FFFFFF",
                inkHex: "#141518",
                secondaryHex: "#545964",
                mutedHex: "#8D93A0",
                accentHex: "#C83E2B",
                borderHex: "#E6E8EC",
                surfaceHex: "#F6F7F9"
            )
        case .midnight:
            return EditorialPalette(
                canvasBg: Color(hex: 0x151517),
                sidebarBg: Color(hex: 0x111113),
                listBg: Color(hex: 0x19191C),
                cardBg: Color(hex: 0x202024),
                elevatedBg: Color(hex: 0x28282D),
                hairline: Color(hex: 0x2E2E35),
                inkPrimary: Color(hex: 0xF3F1EC),
                inkSecondary: Color(hex: 0xABA79F),
                inkMuted: Color(hex: 0x73706A),
                accent: Color(hex: 0xE85A47),
                accentSoft: Color(hex: 0xE85A47).opacity(0.16),
                sage: Color(hex: 0x45B37E),
                amber: Color(hex: 0xE5A33E),
                canvasHex: "#151517",
                inkHex: "#F3F1EC",
                secondaryHex: "#ABA79F",
                mutedHex: "#73706A",
                accentHex: "#E85A47",
                borderHex: "#2E2E35",
                surfaceHex: "#202024"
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
    public let accent: Color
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
}

public struct EditorialPillButtonStyle: ButtonStyle {
    public let palette: EditorialPalette
    public var isPrimary: Bool

    public init(palette: EditorialPalette, isPrimary: Bool = false) {
        self.palette = palette
        self.isPrimary = isPrimary
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .padding(.horizontal, 13)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isPrimary ? palette.accent : palette.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isPrimary ? Color.clear : palette.hairline, lineWidth: 1)
            )
            .foregroundStyle(isPrimary ? Color.white : palette.inkPrimary)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
