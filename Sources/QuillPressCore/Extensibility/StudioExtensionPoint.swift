import Foundation
import SwiftUI

/// Identifies the active Open-Core edition at runtime.
public enum StudioEdition: String, Sendable {
    case community = "Community"
    case pro = "Pro"

    public var badgeLabel: String {
        switch self {
        case .community: return "Open Source"
        case .pro: return "Pro Studio"
        }
    }
}

/// Capabilities that Pro (or third-party plugins) can cleanly register into QuillPressCore.
public enum StudioCapability: String, CaseIterable, Hashable, Sendable {
    /// Magazine-style RSS News Wire & URL-to-Story Discovery Hub
    case newsWireDiscovery
    /// 3-tier URL Article Extractor (JSON-LD + DOM + Reader fallback)
    case urlArticleExtractor
    /// Inline WYSIWYG passage-level AI rewrite toolbar & diff bar
    case inlineAICopilot
    /// Live Google SERP & Social Share Card previews in Publish Pre-Flight
    case socialAndSERPPreviews
    /// 1-click Urgent Draft & Publish Live directly from URL or Wire
    case urgentAutoPublish
    /// Custom editorial callouts & theme meta sync (Key Takeaways, Spotlight Fact)
    case customEditorialMeta
    /// Unlimited multi-blog switcher (Community includes 1 connected blog cleanly)
    case unlimitedMultiBlog
    /// Live WordPress Blog Theme Mirroring inside the WYSIWYG editor (fonts, colors, masthead, byline)
    case liveBlogThemeMirror
    /// Smart 3-Tier Featured Image Waterfall (Source → Blog Library → Unique AI Cover) + AI Cover Generator
    case smartFeaturedImageWaterfall
    /// 1-click AI Editorial Automations (AI Short Summary TL;DR + Auto-Fix SEO/AEO/GEO)
    case aiEditorialAutomations
}

/// Pure protocol boundary implemented by Community (default) or QuillPressPro.
/// QuillPressCore never imports or references any symbol from QuillPressPro.
@MainActor
public protocol StudioExtensionProvider: AnyObject {
    var edition: StudioEdition { get }
    var licenseStatusLabel: String { get }

    func isEnabled(_ capability: StudioCapability) -> Bool

    /// Optional URL article extraction hook (Pro provides 3-tier JSON-LD / DOM / Reader extraction)
    func extractArticle(from url: String) async throws -> ExtractedWebArticle

    /// Optional RSS News Wire fetcher
    func fetchRSSWire(feeds: [RSSFeedSource]) async -> [NewsWireItem]

    /// Optional passage-level AI rewrite hook for the WYSIWYG floating toolbar
    func rewritePassage(selectedText: String, instruction: String, headline: String, config: AIRequestConfig) async throws -> String

    /// Optional News Wire & Discovery Hub view
    func makeDiscoveryWireView(state: AppState) -> AnyView?

    /// Optional Live Google SERP + Social Card preview view inside PublishSheet
    func makePublishPreviewCards(state: AppState, draftId: UUID, siteHost: String, permalink: String) -> AnyView?

    /// Optional Pro License & Team Settings tab inside Preferences
    func makeLicenseSettingsTab(state: AppState) -> AnyView?
}

/// Default MIT Community Edition provider — clean, zero paywall nags, 100% standalone.
@MainActor
public final class CommunityExtensionProvider: StudioExtensionProvider {
    public init() {}

    public var edition: StudioEdition { .community }
    public var licenseStatusLabel: String { "MIT Open Source" }

    public func isEnabled(_ capability: StudioCapability) -> Bool {
        false
    }

    public func extractArticle(from url: String) async throws -> ExtractedWebArticle {
        throw NSError(
            domain: "QuillPress.Core",
            code: 501,
            userInfo: [NSLocalizedDescriptionKey: "Automatic URL article extraction is part of QuillPress Pro. You can paste source text directly into the notes box."]
        )
    }

    public func fetchRSSWire(feeds: [RSSFeedSource]) async -> [NewsWireItem] {
        []
    }

    public func rewritePassage(selectedText: String, instruction: String, headline: String, config: AIRequestConfig) async throws -> String {
        throw NSError(
            domain: "QuillPress.Core",
            code: 501,
            userInfo: [NSLocalizedDescriptionKey: "Inline passage AI rewrite is available in QuillPress Pro."]
        )
    }

    public func makeDiscoveryWireView(state: AppState) -> AnyView? { nil }
    public func makePublishPreviewCards(state: AppState, draftId: UUID, siteHost: String, permalink: String) -> AnyView? { nil }
    public func makeLicenseSettingsTab(state: AppState) -> AnyView? { nil }
}

/// Global registry where QuillPressPro registers itself at startup (before MainStudioView renders).
@MainActor
public final class StudioExtensionRegistry {
    public static let shared = StudioExtensionRegistry()
    public private(set) var provider: StudioExtensionProvider = CommunityExtensionProvider()

    private init() {}

    public func register(_ provider: StudioExtensionProvider) {
        self.provider = provider
    }

    public var edition: StudioEdition { provider.edition }
    public var isPro: Bool { provider.edition == .pro }
    public func has(_ capability: StudioCapability) -> Bool { provider.isEnabled(capability) }
}
