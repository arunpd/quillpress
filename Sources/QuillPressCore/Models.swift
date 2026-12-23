import Foundation

public enum SidebarSection: String, CaseIterable, Identifiable, Sendable {
    case drafts = "Drafts"
    case wire = "News Wire"
    case scheduled = "Scheduled"
    case published = "Published"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .drafts: return "doc.richtext"
        case .wire: return "antenna.radiowaves.left.and.right"
        case .scheduled: return "clock.badge.checkmark"
        case .published: return "checkmark.seal"
        }
    }
}

public enum DraftStatus: String, Codable, CaseIterable, Sendable {
    case aiDraft = "AI Draft"
    case localDraft = "Draft"
    case pendingReview = "In Review"
    case wpDraft = "WP Draft"
    case scheduled = "Scheduled"
    case published = "Published"
    case privatePost = "Private"

    public var shortLabel: String { rawValue }
}

public enum AIAuthMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case apiKey = "API Key"
    case oauth = "OAuth Sign-In"
    public var id: String { rawValue }
}

public struct OAuthProviderSettings: Codable, Equatable, Sendable {
    public var clientId: String
    public var clientSecret: String = ""
    enum CodingKeys: String, CodingKey {
        case clientId, authorizeURL, tokenURL, scopes, customAPIBaseURL
    }
    public var authorizeURL: String
    public var tokenURL: String
    public var scopes: String
    public var customAPIBaseURL: String

    public init(clientId: String, clientSecret: String, authorizeURL: String, tokenURL: String, scopes: String, customAPIBaseURL: String) {
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.authorizeURL = authorizeURL
        self.tokenURL = tokenURL
        self.scopes = scopes
        self.customAPIBaseURL = customAPIBaseURL
    }

    public static func defaults(for provider: AIProvider) -> OAuthProviderSettings {
        switch provider {
        case .gemini:
            return OAuthProviderSettings(
                clientId: "",
                clientSecret: "",
                authorizeURL: "https://accounts.google.com/o/oauth2/v2/auth",
                tokenURL: "https://oauth2.googleapis.com/token",
                scopes: "https://www.googleapis.com/auth/generative-language.retriever openid email",
                customAPIBaseURL: ""
            )
        case .claude:
            return OAuthProviderSettings(
                clientId: "",
                clientSecret: "",
                authorizeURL: "https://console.anthropic.com/oauth/authorize",
                tokenURL: "https://console.anthropic.com/v1/oauth/token",
                scopes: "org:create_api_key user:profile user:inference",
                customAPIBaseURL: "https://api.anthropic.com"
            )
        case .openai:
            return OAuthProviderSettings(
                clientId: "",
                clientSecret: "",
                authorizeURL: "https://auth.openai.com/oauth/authorize",
                tokenURL: "https://auth.openai.com/oauth/token",
                scopes: "openid profile email offline_access model.request",
                customAPIBaseURL: "https://api.openai.com"
            )
        case .openrouter:
            return OAuthProviderSettings(
                clientId: "quillpress-macos",
                clientSecret: "",
                authorizeURL: "https://openrouter.ai/auth",
                tokenURL: "https://openrouter.ai/api/v1/auth/keys",
                scopes: "",
                customAPIBaseURL: "https://openrouter.ai/api"
            )
        case .ollama:
            return OAuthProviderSettings(clientId: "", clientSecret: "", authorizeURL: "", tokenURL: "", scopes: "", customAPIBaseURL: "http://localhost:11434")
        }
    }
}

public enum AIProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case gemini = "Google Gemini"
    case claude = "Anthropic Claude"
    case openai = "OpenAI"
    case openrouter = "OpenRouter (1-Click OAuth)"
    case ollama = "Ollama (Local)"

    public var id: String { rawValue }
    public var defaultModel: String { suggestedModels.first ?? "" }

    public var suggestedModels: [String] {
        switch self {
        case .gemini:
            return ["gemini-4-neon", "gemini-4-carbon", "gemini-4-hydrogen", "gemini-3.8-flash", "gemini-3.5-flash-lite"]
        case .claude:
            return ["claude-sonnet-5-5", "claude-opus-5-5", "claude-fable-5-2", "claude-haiku-5-5", "claude-sonnet-4-5"]
        case .openai:
            return ["gpt-6.2-sol", "gpt-6.2-astra", "gpt-6.1-sol", "gpt-6.1-terra", "gpt-6-luna"]
        case .openrouter:
            return ["anthropic/claude-sonnet-5-5", "google/gemini-4-neon", "openai/gpt-6.2-sol", "anthropic/claude-opus-5-5"]
        case .ollama:
            return ["llama3.3", "qwen3:14b", "mistral-small3.1"]
        }
    }

    public var apiKeyKeychainAccount: String { "quillpress.ai.apikey.\(rawValue)" }
    public var oauthAccessTokenAccount: String { "quillpress.ai.oauth.access.\(rawValue)" }
    public var oauthRefreshTokenAccount: String { "quillpress.ai.oauth.refresh.\(rawValue)" }
    public var supportsOAuth: Bool { self != .ollama }

    public var oauthHelperText: String {
        switch self {
        case .openrouter:
            return "Zero-config 1-click OAuth PKCE — sign in via browser to access Claude, Gemini, and OpenAI models with no manual Client ID."
        case .gemini:
            return "Sign in with Google OAuth 2.0 PKCE (Google Cloud Desktop Client ID) or paste a Google AI Studio API key."
        case .claude:
            return "Connect via Anthropic API key, an OAuth-enabled proxy, or use OpenRouter for instant 1-click browser login."
        case .openai:
            return "Connect via OpenAI API key, OAuth PKCE (custom/org client), or OpenRouter 1-click browser login."
        case .ollama:
            return "Runs 100% locally on your Mac — no API key or cloud sign-in required."
        }
    }
}

public enum FeaturedImageStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    case autoWaterfall = "Auto (Source → Blog → AI)"
    case sourceOnly = "Source Article Image"
    case blogLibrary = "Match Blog Media Library"
    case aiGenerate = "Generate Unique AI Cover"
    case none = "Manual Only"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .autoWaterfall: return "Auto Cover"
        case .sourceOnly: return "Source Image"
        case .blogLibrary: return "Blog Library"
        case .aiGenerate: return "AI Cover"
        case .none: return "No Auto Cover"
        }
    }
}

public struct WPMediaItem: Identifiable, Codable, Equatable, Sendable {
    public let id: Int
    public let title: String
    public let altText: String
    public let sourceURL: String
    public let thumbnailURL: String
    public let width: Int?
    public let height: Int?
}

/// Extracted live visual design tokens from a connected WordPress blog so the WYSIWYG editor mirrors the published theme.
public struct BlogThemeProfile: Codable, Equatable, Sendable {
    public var siteName: String
    public var backgroundHex: String
    public var surfaceHex: String
    public var inkHex: String
    public var secondaryHex: String
    public var mutedHex: String
    public var accentHex: String
    public var borderHex: String
    public var headingFont: String
    public var bodyFont: String
    public var bodyFontSizePx: Int
    public var lineHeight: Double
    public var contentMaxWidthPx: Int
    public var googleFontLinks: [String]
    public var isDark: Bool
    public var fetchedAt: Date

    public init(
        siteName: String,
        backgroundHex: String = "#FFFFFF",
        surfaceHex: String = "#F6F7F9",
        inkHex: String = "#18181B",
        secondaryHex: String = "#4B5563",
        mutedHex: String = "#6B7280",
        accentHex: String = "#C43B2B",
        borderHex: String = "#E5E7EB",
        headingFont: String = "\"Newsreader\", Georgia, serif",
        bodyFont: String = "\"Inter\", -apple-system, BlinkMacSystemFont, sans-serif",
        bodyFontSizePx: Int = 17,
        lineHeight: Double = 1.75,
        contentMaxWidthPx: Int = 740,
        googleFontLinks: [String] = [],
        isDark: Bool = false,
        fetchedAt: Date = Date()
    ) {
        self.siteName = siteName
        self.backgroundHex = backgroundHex
        self.surfaceHex = surfaceHex
        self.inkHex = inkHex
        self.secondaryHex = secondaryHex
        self.mutedHex = mutedHex
        self.accentHex = accentHex
        self.borderHex = borderHex
        self.headingFont = headingFont
        self.bodyFont = bodyFont
        self.bodyFontSizePx = bodyFontSizePx
        self.lineHeight = lineHeight
        self.contentMaxWidthPx = contentMaxWidthPx
        self.googleFontLinks = googleFontLinks
        self.isDark = isDark
        self.fetchedAt = fetchedAt
    }
}

public struct WPSiteConfig: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var baseURL: String
    public var username: String
    public var authorDisplayName: String = ""
    public var authorRole: String = ""
    public var iconURL: String? = nil
    public var supportsDirectLogin: Bool = false
    public var blogTheme: BlogThemeProfile? = nil

    public init(id: UUID = UUID(), name: String, baseURL: String, username: String, authorDisplayName: String = "", authorRole: String = "", iconURL: String? = nil, supportsDirectLogin: Bool = false, blogTheme: BlogThemeProfile? = nil) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.username = username
        self.authorDisplayName = authorDisplayName
        self.authorRole = authorRole
        self.iconURL = iconURL
        self.supportsDirectLogin = supportsDirectLogin
        self.blogTheme = blogTheme
    }

    public var normalizedBaseURL: String {
        var cleaned = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.lowercased().hasPrefix("http://") && !cleaned.lowercased().hasPrefix("https://") {
            cleaned = "https://\(cleaned)"
        }
        while cleaned.hasSuffix("/") { cleaned.removeLast() }
        return cleaned
    }

    public var hostLabel: String {
        URL(string: normalizedBaseURL)?.host ?? normalizedBaseURL
    }

    public var keychainId: String { "quillpress.wp.pass.\(id.uuidString)" }
}

public struct WPCategory: Identifiable, Codable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let slug: String
    public let count: Int
}

public struct RSSFeedSource: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var name: String
    public var url: String
    public var categoryHint: String
    public var enabled: Bool = true

    public init(id: UUID = UUID(), name: String, url: String, categoryHint: String, enabled: Bool = true) {
        self.id = id
        self.name = name
        self.url = url
        self.categoryHint = categoryHint
        self.enabled = enabled
    }

    public static let universalStarterFeeds: [RSSFeedSource] = [
        RSSFeedSource(name: "TechCrunch", url: "https://techcrunch.com/feed/", categoryHint: "Technology"),
        RSSFeedSource(name: "The Verge", url: "https://www.theverge.com/rss/index.xml", categoryHint: "Technology"),
        RSSFeedSource(name: "Hacker News Best", url: "https://hnrss.org/frontpage?points=120", categoryHint: "Tech & Startups"),
        RSSFeedSource(name: "Ars Technica", url: "https://feeds.arstechnica.com/arstechnica/index", categoryHint: "Technology")
    ]
}

public enum WireItemState: String, Codable, Sendable {
    case fresh, drafted, rejected
}

public struct NewsWireItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String { link }
    public var title: String
    public var link: String
    public var summary: String
    public var feedName: String
    public var defaultCategory: String
    public var publishedAt: Date?
    public var state: WireItemState = .fresh

    public init(title: String, link: String, summary: String, feedName: String, defaultCategory: String, publishedAt: Date?, state: WireItemState = .fresh) {
        self.title = title
        self.link = link
        self.summary = summary
        self.feedName = feedName
        self.defaultCategory = defaultCategory
        self.publishedAt = publishedAt
        self.state = state
    }
}

public struct ArticleDraft: Identifiable, Codable, Equatable, Sendable {
    var tagIDs: [Int]?
    var authorID: Int?
    var remoteRevision: String?
    var originalBody: String?
    var originalEditorBody: String?
    var syncedHash: String?
    var remoteModified: Date?
    var outcomeUnknown: Bool?
    var assignment: String?
    var notes: String?
    var stage: String?
    var queued: Bool?
    var sourceQuality: String?

    public var id: UUID = UUID()
    public var siteId: UUID? = nil
    public var remoteWPId: Int? = nil
    public var title: String
    public var slug: String
    public var excerpt: String
    public var htmlBody: String
    public var keyTakeaways: String
    public var spotlightFact: String
    public var metaDescription: String
    public var categoryIds: [Int]
    public var featuredImageLocalPath: String?
    public var featuredImageAlt: String
    public var featuredMediaId: Int?
    public var remoteFeaturedImageURL: String?
    var imageCredit: String?
    var clearRemoteCover: Bool?
    public var featuredImageOrigin: String? = nil
    public var status: DraftStatus
    public var scheduledDate: Date?
    public var publishedURL: String?
    public var sourceURL: String
    public var sourceName: String
    public var aiProviderUsed: String?
    public var endSummary: String = ""
    public var includeEndSummary: Bool = true
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()

    public init(
        id: UUID = UUID(),
        siteId: UUID? = nil,
        remoteWPId: Int? = nil,
        title: String,
        slug: String,
        excerpt: String,
        htmlBody: String,
        keyTakeaways: String,
        spotlightFact: String,
        metaDescription: String,
        categoryIds: [Int],
        featuredImageLocalPath: String?,
        featuredImageAlt: String,
        featuredMediaId: Int?,
        remoteFeaturedImageURL: String?,
        featuredImageOrigin: String? = nil,
        status: DraftStatus,
        scheduledDate: Date?,
        publishedURL: String?,
        sourceURL: String,
        sourceName: String,
        aiProviderUsed: String?,
        endSummary: String = "",
        includeEndSummary: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.siteId = siteId
        self.remoteWPId = remoteWPId
        self.title = title
        self.slug = slug
        self.excerpt = excerpt
        self.htmlBody = htmlBody
        self.keyTakeaways = keyTakeaways
        self.spotlightFact = spotlightFact
        self.metaDescription = metaDescription
        self.categoryIds = categoryIds
        self.featuredImageLocalPath = featuredImageLocalPath
        self.featuredImageAlt = featuredImageAlt
        self.featuredMediaId = featuredMediaId
        self.remoteFeaturedImageURL = remoteFeaturedImageURL
        self.featuredImageOrigin = featuredImageOrigin
        self.status = status
        self.scheduledDate = scheduledDate
        self.publishedURL = publishedURL
        self.sourceURL = sourceURL
        self.sourceName = sourceName
        self.aiProviderUsed = aiProviderUsed
        self.endSummary = endSummary
        self.includeEndSummary = includeEndSummary
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        tagIDs = try c.decodeIfPresent([Int].self, forKey:.tagIDs)
        authorID = try c.decodeIfPresent(Int.self, forKey:.authorID)
        remoteRevision = try c.decodeIfPresent(String.self, forKey: .remoteRevision)
        originalBody = try c.decodeIfPresent(String.self, forKey: .originalBody)
        originalEditorBody = try c.decodeIfPresent(String.self, forKey: .originalEditorBody)
        syncedHash = try c.decodeIfPresent(String.self, forKey: .syncedHash)
        remoteModified = try c.decodeIfPresent(Date.self, forKey: .remoteModified)
        outcomeUnknown = try c.decodeIfPresent(Bool.self, forKey: .outcomeUnknown)
        assignment = try c.decodeIfPresent(String.self, forKey: .assignment)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        stage = try c.decodeIfPresent(String.self, forKey: .stage)
        queued = try c.decodeIfPresent(Bool.self, forKey: .queued)
        sourceQuality = try c.decodeIfPresent(String.self, forKey: .sourceQuality)
        siteId = try c.decodeIfPresent(UUID.self, forKey: .siteId)
        remoteWPId = try c.decodeIfPresent(Int.self, forKey: .remoteWPId)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        slug = (try? c.decodeIfPresent(String.self, forKey: .slug)) ?? ""
        excerpt = (try? c.decodeIfPresent(String.self, forKey: .excerpt)) ?? ""
        htmlBody = try c.decode(String.self, forKey: .htmlBody)
        keyTakeaways = (try? c.decodeIfPresent(String.self, forKey: .keyTakeaways)) ?? ""
        spotlightFact = (try? c.decodeIfPresent(String.self, forKey: .spotlightFact)) ?? ""
        metaDescription = (try? c.decodeIfPresent(String.self, forKey: .metaDescription)) ?? ""
        categoryIds = (try? c.decodeIfPresent([Int].self, forKey: .categoryIds)) ?? []
        featuredImageLocalPath = try? c.decodeIfPresent(String.self, forKey: .featuredImageLocalPath)
        featuredImageAlt = (try? c.decodeIfPresent(String.self, forKey: .featuredImageAlt)) ?? ""
        featuredMediaId = try? c.decodeIfPresent(Int.self, forKey: .featuredMediaId)
        remoteFeaturedImageURL = try? c.decodeIfPresent(String.self, forKey: .remoteFeaturedImageURL)
        imageCredit = try c.decodeIfPresent(String.self, forKey: .imageCredit)
        clearRemoteCover = try c.decodeIfPresent(Bool.self, forKey: .clearRemoteCover)
        featuredImageOrigin = try? c.decodeIfPresent(String.self, forKey: .featuredImageOrigin)
        status = (try? c.decodeIfPresent(DraftStatus.self, forKey: .status)) ?? .localDraft
        scheduledDate = try? c.decodeIfPresent(Date.self, forKey: .scheduledDate)
        publishedURL = try? c.decodeIfPresent(String.self, forKey: .publishedURL)
        sourceURL = (try? c.decodeIfPresent(String.self, forKey: .sourceURL)) ?? ""
        sourceName = (try? c.decodeIfPresent(String.self, forKey: .sourceName)) ?? ""
        aiProviderUsed = try? c.decodeIfPresent(String.self, forKey: .aiProviderUsed)
        endSummary = (try? c.decodeIfPresent(String.self, forKey: .endSummary)) ?? ""
        includeEndSummary = (try? c.decodeIfPresent(Bool.self, forKey: .includeEndSummary)) ?? true
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? Date()
    }

    public var endSummaryWordCount: Int {
        endSummary.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    public var hasEndSummaryContent: Bool {
        !endSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var plainText: String { EditorialHTMLConverter.stripHTML(htmlBody) }

    public var wordCount: Int {
        plainText.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    public var readingMinutes: Int {
        max(1, Int(ceil(Double(wordCount) / 220.0)))
    }

    public var headingCount: Int {
        let lower = htmlBody.lowercased()
        return (lower.components(separatedBy: "<h2").count - 1) + (lower.components(separatedBy: "<h3").count - 1)
    }

    public var longDashCount: Int {
        let combined = "\(title) \(excerpt) \(plainText) \(keyTakeaways) \(spotlightFact) \(metaDescription) \(endSummary)"
        var count = 0
        for scalar in combined.unicodeScalars where scalar == "\u{2014}" || scalar == "\u{2013}" { count += 1 }
        return count
    }

    public var isBlankStarter: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && wordCount < 3
    }

    public var readinessScore: Int {
        discoveryAudit.overallScore
    }

    public var discoveryAudit: DiscoveryAuditReport {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleLen = trimmedTitle.count
        let cleanSlug = (slug.isEmpty ? EditorialHTMLConverter.slugify(title) : slug)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let metaLen = metaDescription.trimmingCharacters(in: .whitespacesAndNewlines).count
        let excerptLen = excerpt.trimmingCharacters(in: .whitespacesAndNewlines).count
        let hasCoverImage = featuredImageLocalPath != nil || featuredMediaId != nil || remoteFeaturedImageURL != nil
        let hasCoverAlt = !featuredImageAlt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let takeawayLines = keyTakeaways
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let lowerHTML = htmlBody.lowercased()
        let hasBodyList = lowerHTML.contains("<ul") || lowerHTML.contains("<ol")

        // Paragraph scannability check
        let rawParagraphs = plainText
            .components(separatedBy: CharacterSet.newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let avgWordsPerParagraph: Int = {
            guard !rawParagraphs.isEmpty else { return 0 }
            return wordCount / max(1, rawParagraphs.count)
        }()
        let scannableParagraphs = rawParagraphs.count >= 3 && avgWordsPerParagraph <= 95

        // GEO: Concrete data/stats density (numbers, %, currencies, years, or Spotlight Fact)
        let hasSpotlight = spotlightFact.trimmingCharacters(in: .whitespacesAndNewlines).count >= 18
        let statMatches: Int = {
            guard let regex = try? NSRegularExpression(pattern: #"(?:\b\d{4}\b|\b\d+(?:\.\d+)?%|\$[\d,]+|₹[\d,]+|\b\d+(?:\.\d+)?\s*(?:million|billion|crore|lakh|thousand|users|days|months|years|x)\b)"#, options: [.caseInsensitive]) else {
                return 0
            }
            let range = NSRange(plainText.startIndex..<plainText.endIndex, in: plainText)
            return regex.numberOfMatches(in: plainText, range: range)
        }()
        let hasDataDensity = hasSpotlight || statMatches >= 2

        // GEO: Source attribution / citations
        let hasOutboundLink = lowerHTML.contains("<a ") && lowerHTML.contains("href=")
        let lowerPlain = plainText.lowercased()
        let attributionSignals = ["according to", "announced", "reported", "confirmed", "said ", "stated", "study", "report ", "data from", "statement"]
        let hasAttributionText = attributionSignals.contains(where: { lowerPlain.contains($0) })
        let hasCitation = !sourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasOutboundLink || hasAttributionText

        let seoChecks: [DiscoveryCheckItem] = [
            DiscoveryCheckItem(
                id: "seo.headline",
                pillar: .seo,
                label: "Headline length (\(titleLen) chars)",
                hint: "Aim for 40–80 chars for clean Google SERP display.",
                passed: titleLen >= 30 && titleLen <= 90
            ),
            DiscoveryCheckItem(
                id: "seo.meta",
                pillar: .seo,
                label: "Meta description (\(metaLen)/155 chars)",
                hint: "Write 115–160 chars so Google doesn't truncate or rewrite it.",
                passed: metaLen >= 115 && metaLen <= 165
            ),
            DiscoveryCheckItem(
                id: "seo.headings",
                pillar: .seo,
                label: "Semantic H2/H3 structure (\(headingCount) headings)",
                hint: "Add at least 2 H2/H3 subheadings to break up the story.",
                passed: headingCount >= 2
            ),
            DiscoveryCheckItem(
                id: "seo.slug",
                pillar: .seo,
                label: "Clean URL slug (\(cleanSlug.count) chars)",
                hint: "Keep URL slug concise (under 75 chars).",
                passed: !cleanSlug.isEmpty && cleanSlug.count <= 75
            ),
            DiscoveryCheckItem(
                id: "seo.cover",
                pillar: .seo,
                label: hasCoverImage && !hasCoverAlt ? "Cover image attached (add alt text)" : "Cover image & alt text",
                hint: hasCoverImage ? "Add descriptive alt text in Editorial Callouts or cover box." : "Attach a cover image for Google Discover & social cards.",
                passed: hasCoverImage && (hasCoverAlt || featuredMediaId != nil)
            )
        ]

        let aeoChecks: [DiscoveryCheckItem] = [
            DiscoveryCheckItem(
                id: "aeo.lead",
                pillar: .aeo,
                label: "Direct-answer lead / subtitle (\(excerptLen) chars)",
                hint: "Add a crisp 1–2 sentence subtitle summarizing the core answer up front.",
                passed: excerptLen >= 40 && excerptLen <= 280
            ),
            DiscoveryCheckItem(
                id: "aeo.takeaways",
                pillar: .aeo,
                label: "Key Takeaways / bullet summary",
                hint: "Add 2+ Key Takeaways in Editorial Callouts or a bulleted summary list.",
                passed: takeawayLines.count >= 2 || hasBodyList
            ),
            DiscoveryCheckItem(
                id: "aeo.scannable",
                pillar: .aeo,
                label: "Scannable answer blocks (avg \(avgWordsPerParagraph)w/para)",
                hint: "Use 3+ concise paragraphs (under 95 words each) for Featured Snippets.",
                passed: scannableParagraphs
            ),
            DiscoveryCheckItem(
                id: "aeo.voice",
                pillar: .aeo,
                label: "Human voice (zero AI long dashes)",
                hint: "Remove em-dashes and en-dashes for crisp, natural editorial tone.",
                passed: longDashCount == 0
            )
        ]

        let geoChecks: [DiscoveryCheckItem] = [
            DiscoveryCheckItem(
                id: "geo.data",
                pillar: .geo,
                label: hasSpotlight ? "Facts, stats & Spotlight stat" : "Concrete data & figures (\(statMatches) found)",
                hint: "Include verifiable stats, dates, or a Spotlight Fact that AI engines cite.",
                passed: hasDataDensity
            ),
            DiscoveryCheckItem(
                id: "geo.citations",
                pillar: .geo,
                label: "Source attribution & citations",
                hint: "Cite named sources, add an outbound link, or reference the source URL.",
                passed: hasCitation
            ),
            DiscoveryCheckItem(
                id: "geo.depth",
                pillar: .geo,
                label: "Substantive editorial depth (\(wordCount) words)",
                hint: "Aim for 400+ words of original context for generative search authority.",
                passed: wordCount >= 400
            ),
            DiscoveryCheckItem(
                id: "geo.category",
                pillar: .geo,
                label: "Topic / Beat category assigned",
                hint: "Select at least 1 WordPress category to signal topical authority.",
                passed: !categoryIds.isEmpty
            )
        ]

        return DiscoveryAuditReport(seo: seoChecks, aeo: aeoChecks, geo: geoChecks)
    }

    public static func empty(siteId: UUID? = nil) -> ArticleDraft {
        ArticleDraft(
            siteId: siteId,
            title: "",
            slug: "",
            excerpt: "",
            htmlBody: "<p></p>",
            keyTakeaways: "",
            spotlightFact: "",
            metaDescription: "",
            categoryIds: [],
            featuredImageLocalPath: nil,
            featuredImageAlt: "",
            featuredMediaId: nil,
            remoteFeaturedImageURL: nil,
            status: .localDraft,
            scheduledDate: nil,
            publishedURL: nil,
            sourceURL: "",
            sourceName: "",
            aiProviderUsed: nil
        )
    }
}

public enum DiscoveryPillar: String, CaseIterable, Identifiable, Sendable {
    case seo = "SEO"
    case aeo = "AEO"
    case geo = "GEO"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .seo: return "Search Ranking & SERP"
        case .aeo: return "Answer Engines & AI Overviews"
        case .geo: return "Generative Search Citations"
        }
    }
}

public struct DiscoveryCheckItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let pillar: DiscoveryPillar
    public let label: String
    public let hint: String
    public let passed: Bool
}

public struct DiscoveryAuditReport: Sendable, Equatable {
    public let seo: [DiscoveryCheckItem]
    public let aeo: [DiscoveryCheckItem]
    public let geo: [DiscoveryCheckItem]

    public var allChecks: [DiscoveryCheckItem] { seo + aeo + geo }
    public var passedCount: Int { allChecks.filter(\.passed).count }
    public var totalCount: Int { allChecks.count }

    public var seoScore: Int { percent(of: seo) }
    public var aeoScore: Int { percent(of: aeo) }
    public var geoScore: Int { percent(of: geo) }

    public var overallScore: Int {
        percent(of: allChecks)
    }

    public func checks(for pillar: DiscoveryPillar?) -> [DiscoveryCheckItem] {
        guard let pillar else { return allChecks }
        switch pillar {
        case .seo: return seo
        case .aeo: return aeo
        case .geo: return geo
        }
    }

    private func percent(of items: [DiscoveryCheckItem]) -> Int {
        guard !items.isEmpty else { return 0 }
        let passed = items.filter(\.passed).count
        return Int((Double(passed) / Double(items.count) * 100.0).rounded())
    }
}

public struct AIGeneratedArticle: Codable, Sendable {
    public let headline: String
    public let slug: String
    public let excerpt: String
    public let htmlBody: String
    public let keyTakeaways: [String]
    public let spotlightFact: String
    public let metaDescription: String
    public let suggestedCategory: String
    public let imageAltText: String
    public let endSummary: String

    enum CodingKeys: String, CodingKey {
        case headline, title, slug, excerpt, summary, dek
        case htmlBody = "html_body"
        case markdownBody = "markdown_body"
        case body, content
        case keyTakeaways = "key_takeaways"
        case spotlightFact = "spotlight_fact"
        case metaDescription = "meta_description"
        case suggestedCategory = "suggested_category"
        case imageAltText = "image_alt_text"
        case inshortsSummary = "inshorts_summary"
        case endSummary = "end_summary"
        case articleSummary = "article_summary"
    }

    public init(headline: String, slug: String, excerpt: String, htmlBody: String, keyTakeaways: [String], spotlightFact: String, metaDescription: String, suggestedCategory: String, imageAltText: String, endSummary: String = "") {
        self.headline = headline
        self.slug = slug
        self.excerpt = excerpt
        self.htmlBody = htmlBody
        self.keyTakeaways = keyTakeaways
        self.spotlightFact = spotlightFact
        self.metaDescription = metaDescription
        self.suggestedCategory = suggestedCategory
        self.imageAltText = imageAltText
        self.endSummary = endSummary
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let h = (try? c.decode(String.self, forKey: .headline)) ?? (try? c.decode(String.self, forKey: .title)) ?? "Untitled Story"
        self.headline = h
        self.slug = (try? c.decode(String.self, forKey: .slug)) ?? EditorialHTMLConverter.slugify(h)
        self.excerpt = (try? c.decode(String.self, forKey: .excerpt)) ?? (try? c.decode(String.self, forKey: .dek)) ?? (try? c.decode(String.self, forKey: .summary)) ?? ""

        if let html = try? c.decode(String.self, forKey: .htmlBody), !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.htmlBody = html
        } else {
            let md = (try? c.decode(String.self, forKey: .markdownBody)) ?? (try? c.decode(String.self, forKey: .body)) ?? (try? c.decode(String.self, forKey: .content)) ?? ""
            self.htmlBody = EditorialHTMLConverter.markdownToCleanHTML(md)
        }

        if let arr = try? c.decode([String].self, forKey: .keyTakeaways) {
            self.keyTakeaways = arr
        } else if let str = try? c.decode(String.self, forKey: .keyTakeaways) {
            self.keyTakeaways = str.split(separator: "\n").map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "•-* ")) }.filter { !$0.isEmpty }
        } else {
            self.keyTakeaways = []
        }

        self.spotlightFact = (try? c.decode(String.self, forKey: .spotlightFact)) ?? ""
        self.metaDescription = (try? c.decode(String.self, forKey: .metaDescription)) ?? String(self.excerpt.prefix(155))
        self.suggestedCategory = (try? c.decode(String.self, forKey: .suggestedCategory)) ?? ""
        self.imageAltText = (try? c.decode(String.self, forKey: .imageAltText)) ?? h
        self.endSummary = (try? c.decode(String.self, forKey: .inshortsSummary))
            ?? (try? c.decode(String.self, forKey: .endSummary))
            ?? (try? c.decode(String.self, forKey: .articleSummary))
            ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(headline, forKey: .headline)
        try c.encode(slug, forKey: .slug)
        try c.encode(excerpt, forKey: .excerpt)
        try c.encode(htmlBody, forKey: .htmlBody)
        try c.encode(keyTakeaways, forKey: .keyTakeaways)
        try c.encode(spotlightFact, forKey: .spotlightFact)
        try c.encode(metaDescription, forKey: .metaDescription)
        try c.encode(suggestedCategory, forKey: .suggestedCategory)
        try c.encode(imageAltText, forKey: .imageAltText)
        try c.encode(endSummary, forKey: .inshortsSummary)
    }
}

public struct ExtractedWebArticle: Sendable {
    public let url: String
    public let title: String
    public let text: String
    public let ogImageURL: String?

    public init(url: String, title: String, text: String, ogImageURL: String?) {
        self.url = url
        self.title = title
        self.text = text
        self.ogImageURL = ogImageURL
    }
}

struct PersistedStudioState: Codable {
    var desk = DeskData()
    var sites: [WPSiteConfig] = []
    var activeSiteId: UUID? = nil
    var categoriesBySite: [String: [WPCategory]] = [:]
    var rssFeeds: [RSSFeedSource] = RSSFeedSource.universalStarterFeeds
    var drafts: [ArticleDraft] = []
    var rejectedURLs: [String] = []
    var selectedProvider: AIProvider = .gemini
    var selectedModel: String = AIProvider.gemini.defaultModel
    var authModesByProvider: [String: AIAuthMode] = [:]
    var oauthSettingsByProvider: [String: OAuthProviderSettings] = [:]
    var cachedModelsByProvider: [String: [String]] = [:]
    var ollamaBaseURL: String = "http://localhost:11434"
    var useWebGrounding: Bool = false
    var houseStylePrompt: String = AIService.defaultHouseStyle
    var studioTheme: StudioTheme = .paper
    var showProFeaturePreviews: Bool = false
    var featuredImageStrategy: FeaturedImageStrategy = .autoWaterfall
    var mirrorBlogThemeInEditor: Bool = false

    init(
        sites: [WPSiteConfig],
        activeSiteId: UUID?,
        categoriesBySite: [String: [WPCategory]],
        rssFeeds: [RSSFeedSource],
        drafts: [ArticleDraft],
        rejectedURLs: [String],
        selectedProvider: AIProvider,
        selectedModel: String,
        authModesByProvider: [String: AIAuthMode],
        oauthSettingsByProvider: [String: OAuthProviderSettings],
        cachedModelsByProvider: [String: [String]],
        ollamaBaseURL: String,
        useWebGrounding: Bool,
        houseStylePrompt: String,
        studioTheme: StudioTheme,
        showProFeaturePreviews: Bool = true,
        featuredImageStrategy: FeaturedImageStrategy = .autoWaterfall,
        mirrorBlogThemeInEditor: Bool = false
    ) {
        self.sites = sites
        self.activeSiteId = activeSiteId
        self.categoriesBySite = categoriesBySite
        self.rssFeeds = rssFeeds
        self.drafts = drafts
        self.rejectedURLs = rejectedURLs
        self.selectedProvider = selectedProvider
        self.selectedModel = selectedModel
        self.authModesByProvider = authModesByProvider
        self.oauthSettingsByProvider = oauthSettingsByProvider
        self.cachedModelsByProvider = cachedModelsByProvider
        self.ollamaBaseURL = ollamaBaseURL
        self.useWebGrounding = useWebGrounding
        self.houseStylePrompt = houseStylePrompt
        self.studioTheme = studioTheme
        self.showProFeaturePreviews = showProFeaturePreviews
        self.featuredImageStrategy = featuredImageStrategy
        self.mirrorBlogThemeInEditor = mirrorBlogThemeInEditor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sites = try c.decodeIfPresent([WPSiteConfig].self, forKey: .sites) ?? []
        activeSiteId = try? c.decodeIfPresent(UUID.self, forKey: .activeSiteId)
        categoriesBySite = (try? c.decodeIfPresent([String: [WPCategory]].self, forKey: .categoriesBySite)) ?? [:]
        rssFeeds = (try? c.decodeIfPresent([RSSFeedSource].self, forKey: .rssFeeds)) ?? RSSFeedSource.universalStarterFeeds
        drafts = try c.decode([ArticleDraft].self, forKey: .drafts)
        desk = try c.decodeIfPresent(DeskData.self, forKey: .desk) ?? DeskData()
        guard Set(drafts.map(\.id)).count == drafts.count else { throw StudioError("Duplicate story identifiers") }
        rejectedURLs = (try? c.decodeIfPresent([String].self, forKey: .rejectedURLs)) ?? []
        selectedProvider = (try? c.decodeIfPresent(AIProvider.self, forKey: .selectedProvider)) ?? .gemini
        selectedModel = (try? c.decodeIfPresent(String.self, forKey: .selectedModel)) ?? selectedProvider.defaultModel
        authModesByProvider = (try? c.decodeIfPresent([String: AIAuthMode].self, forKey: .authModesByProvider)) ?? [:]
        oauthSettingsByProvider = (try? c.decodeIfPresent([String: OAuthProviderSettings].self, forKey: .oauthSettingsByProvider)) ?? [:]
        cachedModelsByProvider = (try? c.decodeIfPresent([String: [String]].self, forKey: .cachedModelsByProvider)) ?? [:]
        ollamaBaseURL = (try? c.decodeIfPresent(String.self, forKey: .ollamaBaseURL)) ?? "http://localhost:11434"
        useWebGrounding = (try? c.decodeIfPresent(Bool.self, forKey: .useWebGrounding)) ?? false
        houseStylePrompt = (try? c.decodeIfPresent(String.self, forKey: .houseStylePrompt)) ?? AIService.defaultHouseStyle
        studioTheme = (try? c.decodeIfPresent(StudioTheme.self, forKey: .studioTheme)) ?? .paper
        showProFeaturePreviews = (try? c.decodeIfPresent(Bool.self, forKey: .showProFeaturePreviews)) ?? true
        featuredImageStrategy = (try? c.decodeIfPresent(FeaturedImageStrategy.self, forKey: .featuredImageStrategy)) ?? .autoWaterfall
        mirrorBlogThemeInEditor = (try? c.decodeIfPresent(Bool.self, forKey: .mirrorBlogThemeInEditor)) ?? false
    }
}
