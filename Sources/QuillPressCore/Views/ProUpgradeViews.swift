import AppKit
import SwiftUI

/// Contextual Pro feature discovery topics for Community Edition users (zero coupling to QuillPressPro target).
public enum ProFeatureTopic: String, Identifiable, Sendable {
    case newsWire
    case urlExtractor
    case inlineCopilot
    case serpPreviews
    case blogThemeMirror
    case smartCovers
    case aiAutomations
    case upgrade

    public var id: String { rawValue }

    public var refTag: String {
        switch self {
        case .newsWire: return "core-wire"
        case .urlExtractor: return "core-url"
        case .inlineCopilot: return "core-copilot"
        case .serpPreviews: return "core-serp"
        case .blogThemeMirror: return "core-blog-look"
        case .smartCovers: return "core-smart-covers"
        case .aiAutomations: return "core-ai-automations"
        case .upgrade: return "core-upgrade"
        }
    }

    public var eyebrow: String {
        switch self {
        case .newsWire: return "QUILLPRESS PRO · NEWS WIRE & RSS HUB"
        case .urlExtractor: return "QUILLPRESS PRO · 3-TIER URL EXTRACTOR"
        case .inlineCopilot: return "QUILLPRESS PRO · INLINE AI COPILOT"
        case .serpPreviews: return "QUILLPRESS PRO · LIVE SERP & SOCIAL CARDS"
        case .blogThemeMirror: return "QUILLPRESS PRO · LIVE BLOG THEME MIRROR"
        case .smartCovers: return "QUILLPRESS PRO · SMART 3-TIER COVER WATERFALL"
        case .aiAutomations: return "QUILLPRESS PRO · AI EDITORIAL AUTOMATIONS"
        case .upgrade: return "QUILLPRESS PRO STUDIO · ONE-TIME LICENSE"
        }
    }

    public var headline: String {
        switch self {
        case .newsWire: return "Turn RSS feeds & breaking links into drafts in one click"
        case .urlExtractor: return "Paste any article URL and extract clean source text automatically"
        case .inlineCopilot: return "Highlight any paragraph for inline human-voice rewrites"
        case .serpPreviews: return "Preview Google SERP, X & WhatsApp cards before publishing"
        case .blogThemeMirror: return "Write inside your actual WordPress blog's live look & fonts"
        case .smartCovers: return "Auto-fetch source covers, match blog photos, or generate unique AI art"
        case .aiAutomations: return "Generate TL;DR summaries & Auto-Fix SEO/AEO/GEO in one click"
        case .upgrade: return "Upgrade to the full QuillPress Pro Studio"
        }
    }

    public var summary: String {
        switch self {
        case .newsWire:
            return "Follow unlimited RSS newsrooms in a calm magazine grid, filter by beat, and launch AI drafts or 1-click Urgent Publish straight from the wire."
        case .urlExtractor:
            return "QuillPress Pro runs a 3-tier native extractor (JSON-LD, semantic DOM, and Reader fallback) so you never copy-paste messy web pages again."
        case .inlineCopilot:
            return "Select any sentence inside the visual canvas to Humanize, Tighten, or Expand with a live inline diff bar — zero em-dashes, 100% your BYOK AI."
        case .serpPreviews:
            return "Inspect your exact Google Search snippet, X / LinkedIn preview card, and WhatsApp share metadata live inside Pre-Flight before hitting Publish."
        case .blogThemeMirror:
            return "Toggle Blog Look while writing to mirror your live WordPress site's Google Fonts, accent colors, column width, masthead, and byline directly in the WYSIWYG canvas."
        case .smartCovers:
            return "QuillPress Pro automatically pulls the source cover (with source link attribution), falls back to a related photo in your WordPress Media Library, or generates a unique 16:9 AI cover."
        case .aiAutomations:
            return "Insert an AI-distilled TL;DR Short Summary box at the top of any story and auto-fix missing SEO, AEO, and GEO checks in one click before publishing."
        case .upgrade:
            return "Pay once ($49 Solo for 2 Macs, or $149 Newsroom for 10 seats). All your WordPress blogs, drafts, themes, and AI keys carry over automatically."
        }
    }

    public var pricingURL: URL {
        URL(string: "https://wpoid.com/quillpress-pro/#pricing?ref=\(refTag)")
            ?? URL(string: "https://wpoid.com/quillpress-pro/")!
    }
}

/// Interactive Editorial Preview shown in Community Core when clicking `News Wire PRO` in the sidebar.
struct ProWirePreviewView: View {
    @Bindable var state: AppState
    private var palette: EditorialPalette { state.palette }

    private let sampleStories: [(source: String, time: String, title: String, dek: String)] = [
        ("TECHCRUNCH", "14m ago", "Apple Silicon Macs Drive a New Wave of Native Indie Writing Studios", "Publishers are moving off sluggish browser tabs toward fast, offline-first SwiftUI editors."),
        ("THE VERGE", "42m ago", "Why Independent Blogs Are Switching Back to Owned WordPress Sites", "With direct REST API publishing and clean Gutenberg output, creators keep full audience ownership."),
        ("NIEMAN LAB", "1h ago", "How Small Editorial Desks Ship Breaking Stories in Under Four Minutes", "Combining RSS discovery, clean URL extraction, and inline human-voice edits eliminates CMS friction.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Header
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("News Wire & URL-to-Story Hub")
                                .font(.system(size: 24, weight: .bold, design: .serif))
                                .foregroundStyle(palette.inkPrimary)
                            proBadge
                        }
                        Text("Monitor your beat across RSS feeds and turn any breaking URL into a structured draft in one click.")
                            .font(.system(size: 13.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button("Unlock Pro — $49 →") {
                        NSWorkspace.shared.open(ProFeatureTopic.newsWire.pricingURL)
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                }
                .padding(.top, 26)

                // Mock URL-to-Story Extractor Bar
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("3-TIER URL-TO-STORY EXTRACTOR", systemImage: "link.badge.plus")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.accent)
                        Spacer()
                        Text("JSON-LD · Semantic DOM · Reader Fallback")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "globe")
                                .foregroundStyle(palette.inkMuted)
                            Text("https://techcrunch.com/2026/12/native-wordpress-publishing-studio/")
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(palette.canvasBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                        Button("Extract & Draft") {
                            state.activeProUpgradeTopic = .urlExtractor
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))

                        Button("⚡ Urgent Publish") {
                            state.activeProUpgradeTopic = .urlExtractor
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                    }
                }
                .padding(16)
                .background(palette.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                // Magazine Wire Preview Cards
                VStack(alignment: .leading, spacing: 10) {
                    Text("SAMPLE MAGAZINE NEWS WIRE")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(palette.inkMuted)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
                        ForEach(sampleStories, id: \.title) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(item.source)
                                        .font(.system(size: 10, weight: .bold))
                                        .tracking(0.6)
                                        .foregroundStyle(palette.accent)
                                    Spacer()
                                    Text(item.time)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(palette.inkMuted)
                                }
                                Text(item.title)
                                    .font(.system(size: 15.5, weight: .bold, design: .serif))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(3)
                                Text(item.dek)
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(3)
                                Spacer(minLength: 4)
                                HStack(spacing: 8) {
                                    Button("✦ AI Draft") {
                                        state.activeProUpgradeTopic = .newsWire
                                    }
                                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                                    Button("Dismiss") {
                                        state.activeProUpgradeTopic = .newsWire
                                    }
                                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                                }
                            }
                            .padding(15)
                            .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
                            .background(palette.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        }
                    }
                }

                // Bottom Upgrade + 1-Click License Strip
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pay once ($49 Solo · 2 Macs). Zero subscriptions, zero AI markups.")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Your connected WordPress blogs, drafts, themes, and AI keys carry over automatically when you switch.")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button("Have a License Key?") {
                        state.activeProUpgradeTopic = .upgrade
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                    Button("Get QuillPress Pro →") {
                        NSWorkspace.shared.open(ProFeatureTopic.newsWire.pricingURL)
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                }
                .padding(16)
                .background(palette.sidebarBg)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(palette.hairline, lineWidth: 1))
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 32)
        }
        .background(palette.canvasBg)
    }

    private var proBadge: some View {
        Text("PRO")
            .font(.system(size: 10, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(palette.accentSoft)
            .clipShape(Capsule())
    }
}

/// Editorial Upgrade & 1-Click License Key Handoff Sheet (shown in Community Core when clicking a Pro feature).
struct ProUpgradeSheetView: View {
    @Bindable var state: AppState
    let topic: ProFeatureTopic
    @Environment(\.dismiss) private var dismiss

    @State private var licenseKeyInput: String = KeychainHelper.read(account: "quillpress.pro.license.key")
    @State private var isDownloading = false
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError = false

    private var palette: EditorialPalette { state.palette }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(topic.eyebrow)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.accent)
                    Text(topic.headline)
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 28, height: 28)
                        .background(palette.elevatedBg)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(topic.summary)
                        .font(.system(size: 13.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(3)

                    // Visual mini-preview when triggered from Inline AI Copilot
                    if topic == .inlineCopilot {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("INLINE PASSAGE DIFF PREVIEW")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.7)
                                .foregroundStyle(palette.inkMuted)
                            Text("“In today’s fast-paced digital landscape, adopting a native macOS publisher marks a pivotal game-changer.”")
                                .font(.system(size: 12))
                                .strikethrough()
                                .foregroundStyle(palette.inkMuted)
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.sage)
                                    .padding(.top, 2)
                                Text("“Switching to a native Mac studio cuts publishing time in half, letting reporters focus on reporting.”")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)
                            }
                        }
                        .padding(12)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                    }

                    // Pricing & Buy CTA Card
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Pro Solo — $49 one-time (2 Macs)")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(palette.inkPrimary)
                            Text("Newsroom Team — $149 one-time (10 Seats) · All v1.x updates · 14-day refund")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer()
                        Button("Buy QuillPress Pro →") {
                            NSWorkspace.shared.open(topic.pricingURL)
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                    }
                    .padding(14)
                    .background(palette.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.accent.opacity(0.35), lineWidth: 1))

                    // 1-Click License Key Handoff Box
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ALREADY BOUGHT PRO? SWITCH IN 1 CLICK")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)

                        HStack(spacing: 8) {
                            TextField("Paste your Dodo Payments license key", text: $licenseKeyInput)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .padding(9)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                                .disabled(isDownloading)

                            Button {
                                if let clip = NSPasteboard.general.string(forType: .string) {
                                    licenseKeyInput = UpdateService.sanitizeLicenseKey(clip)
                                    feedbackMessage = nil
                                }
                            } label: {
                                Label("Paste", systemImage: "doc.on.clipboard")
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                            .disabled(isDownloading)
                            .help("Paste license key directly from clipboard")

                            Button {
                                Task { await verifyAndDownloadPro() }
                            } label: {
                                if isDownloading {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Downloading…")
                                    }
                                } else {
                                    Text("Download Pro DMG")
                                }
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                            .disabled(isDownloading || licenseKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if let msg = feedbackMessage {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(feedbackIsError ? palette.accent : palette.sage)
                                    .padding(.top, 1)
                                Text(msg)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)
                            }
                        }

                        Text("Validates your key, saves it to your Mac Keychain, and opens QuillPress-Pro.dmg. All your connected blogs, drafts, themes, and AI keys carry over automatically.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(14)
                    .background(palette.sidebarBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                }
                .padding(20)
            }
            .background(palette.canvasBg)
        }
        .frame(width: 600, height: 470)
        .preferredColorScheme(state.studioTheme.colorScheme)
    }

    private func verifyAndDownloadPro() async {
        isDownloading = true
        feedbackMessage = nil
        feedbackIsError = false
        defer { isDownloading = false }

        do {
            let cleanKey = UpdateService.sanitizeLicenseKey(licenseKeyInput)
            licenseKeyInput = cleanKey
            let dmgURL = try await UpdateService.validateLicenseAndDownloadProDMG(licenseKey: cleanKey)
            feedbackIsError = false
            feedbackMessage = "Verified! Opened \(dmgURL.lastPathComponent) — drag QuillPress Pro.app into Applications. Your blogs & drafts are already waiting."
            state.showToast("Opened QuillPress Pro installer")
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
        }
    }
}

/// Dedicated `Upgrade to Pro` Preferences tab for Community Core users (with 1-click License Key Handoff).
struct CoreProUpgradeTabView: View {
    @Bindable var state: AppState
    @State private var licenseKeyInput: String = KeychainHelper.read(account: "quillpress.pro.license.key")
    @State private var isDownloading = false
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError = false

    private var palette: EditorialPalette { state.palette }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(palette.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Upgrade to QuillPress Pro")
                            .font(.system(size: 17, weight: .bold, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                        Text("One-time payment ($49 Solo / $149 Newsroom) · Zero subscriptions")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button("Buy Pro ($49) →") {
                        NSWorkspace.shared.open(ProFeatureTopic.upgrade.pricingURL)
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                }
                .padding(14)
                .background(palette.sidebarBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                // 1-Click License Handoff Card
                VStack(alignment: .leading, spacing: 8) {
                    Text("ALREADY HAVE A DODO PAYMENTS LICENSE KEY?")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(palette.inkMuted)
                    HStack(spacing: 8) {
                        TextField("Paste license key to download QuillPress Pro", text: $licenseKeyInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(9)
                            .background(palette.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                            .disabled(isDownloading)

                        Button {
                            if let clip = NSPasteboard.general.string(forType: .string) {
                                licenseKeyInput = UpdateService.sanitizeLicenseKey(clip)
                                feedbackMessage = nil
                            }
                        } label: {
                            Label("Paste", systemImage: "doc.on.clipboard")
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                        .disabled(isDownloading)
                        .help("Paste license key directly from clipboard")

                        Button {
                            Task { await downloadPro() }
                        } label: {
                            if isDownloading {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Downloading…")
                                }
                            } else {
                                Text("Verify & Download")
                            }
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                        .disabled(isDownloading || licenseKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if let msg = feedbackMessage {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(feedbackIsError ? palette.accent : palette.sage)
                                .padding(.top, 1)
                            Text(msg)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                    Text("Zero re-setup: QuillPress Pro automatically shares your connected WordPress sites, drafts, AI keys, and themes.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(14)
                .background(palette.sidebarBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    Text("WHAT QUILLPRESS PRO UNLOCKS")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundStyle(palette.inkMuted)
                    featureRow("3-Tier URL-to-Story Extractor", detail: "JSON-LD, semantic DOM, and Reader fallback for any web article")
                    featureRow("Inline WYSIWYG AI Passage Copilot", detail: "Highlight any paragraph to humanize, tighten, or expand with inline diff")
                    featureRow("Magazine News Wire & RSS Hub", detail: "Multi-feed discovery desk with 1-click AI story drafting")
                    featureRow("Live Google SERP & Social Share Cards", detail: "Real-time Google, X, LinkedIn, and WhatsApp previews before publishing")
                    featureRow("Urgent 1-Click Publish & Theme Meta Sync", detail: "Breaking news workflow with Key Takeaways and Spotlight callouts")
                }
            }
            .padding(22)
        }
    }

    private func downloadPro() async {
        isDownloading = true
        feedbackMessage = nil
        feedbackIsError = false
        defer { isDownloading = false }

        do {
            let cleanKey = UpdateService.sanitizeLicenseKey(licenseKeyInput)
            licenseKeyInput = cleanKey
            let dmgURL = try await UpdateService.validateLicenseAndDownloadProDMG(licenseKey: cleanKey)
            feedbackIsError = false
            feedbackMessage = "License verified! Opened \(dmgURL.lastPathComponent) — drag QuillPress Pro.app into Applications."
            state.showToast("Opened QuillPress Pro installer")
        } catch {
            feedbackIsError = true
            feedbackMessage = error.localizedDescription
        }
    }

    private func featureRow(_ title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12))
                .foregroundStyle(palette.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                Text(detail).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary)
            }
        }
    }
}

/// Native OTA Update Sheet showing version diff, release notes, and 1-click installer download.
struct UpdateSheetView: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var isDownloading = false
    @State private var statusMessage: String? = nil
    @State private var statusIsError = false

    private var palette: EditorialPalette { state.palette }
    private var edition: StudioEdition { StudioExtensionRegistry.shared.edition }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(edition == .pro ? "QUILLPRESS PRO UPDATE" : "QUILLPRESS UPDATE")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.accent)
                    Text(headerTitle)
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 28, height: 28)
                        .background(palette.elevatedBg)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            VStack(alignment: .leading, spacing: 14) {
                if let info = state.availableUpdate {
                    HStack(spacing: 10) {
                        Text("Installed: v\(info.currentVersion)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.inkMuted)
                        Text("Latest: v\(info.latestVersion)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(info.updateAvailable ? palette.sage : palette.inkPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                    if !info.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("WHAT'S NEW")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.7)
                                .foregroundStyle(palette.inkMuted)
                            ScrollView {
                                Text(info.notes)
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .lineSpacing(3)
                            }
                            .frame(maxHeight: 120)
                        }
                    }

                    if let msg = statusMessage {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: statusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(statusIsError ? palette.accent : palette.sage)
                            Text(msg)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        if let notesURL = URL(string: info.releaseNotesUrl) {
                            Button("Release Notes ↗") {
                                NSWorkspace.shared.open(notesURL)
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                        }
                        Spacer()
                        if info.updateAvailable {
                            Button {
                                Task { await installUpdate(info) }
                            } label: {
                                if isDownloading {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Downloading…")
                                    }
                                } else {
                                    Text("Download & Open Installer")
                                }
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                            .disabled(isDownloading)
                        } else {
                            Button("Check Again") {
                                Task { await state.checkForUpdates(silent: false) }
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        if state.isCheckingUpdates {
                            ProgressView().controlSize(.small)
                            Text("Checking wpoid.com for updates…")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkSecondary)
                        } else {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(palette.sage)
                            Text(state.lastUpdateCheckNote ?? "You are running QuillPress v\(UpdateService.currentAppVersion).")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        Button("Check Now") {
                            Task { await state.checkForUpdates(silent: false) }
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                        .disabled(state.isCheckingUpdates)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(palette.canvasBg)
        }
        .frame(width: 480, height: 340)
        .preferredColorScheme(state.studioTheme.colorScheme)
    }

    private var headerTitle: String {
        if let info = state.availableUpdate {
            return info.updateAvailable ? "Version \(info.latestVersion) is available" : "You're up to date"
        }
        return "Software Updates"
    }

    private func installUpdate(_ info: AppUpdateInfo) async {
        isDownloading = true
        statusMessage = nil
        statusIsError = false
        defer { isDownloading = false }

        do {
            let dmgURL = try await UpdateService.downloadAndOpenInstaller(for: info, edition: edition)
            statusIsError = false
            statusMessage = "Downloaded and opened \(dmgURL.lastPathComponent). Drag the updated app into Applications to finish."
            state.showToast("Opened QuillPress v\(info.latestVersion) installer")
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
    }
}
