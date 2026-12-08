import AppKit
import Foundation
import Observation

@MainActor
@Observable
public final class AppState {
    // Workspace Navigation & Chrome
    public var selectedSection: SidebarSection = .drafts
    public var selectedDraftId: UUID? = nil
    public var searchText: String = ""
    public var isFocusMode: Bool = false
    public var studioTheme: StudioTheme = .paper

    // Modals & Popovers
    public var showAddBlogSheet: Bool = false
    public var showPublishSheet: Bool = false
    public var showCommandPalette: Bool = false
    public var showBriefGeneratorSheet: Bool = false
    public var triggerEditorRevision: Int = 0

    // Connected WordPress Blogs (100% standalone, empty on fresh install)
    public var sites: [WPSiteConfig] = []
    public var activeSiteId: UUID? = nil
    public var categoriesBySite: [String: [WPCategory]] = [:]

    // News Wire & Drafts
    public var rssFeeds: [RSSFeedSource] = RSSFeedSource.universalStarterFeeds
    public var wireItems: [NewsWireItem] = []
    public var rejectedURLs: Set<String> = []
    public var drafts: [ArticleDraft] = []

    // AI Configuration (API Key + OAuth 2.0 PKCE + Latest 2026 Models)
    public var selectedProvider: AIProvider = .gemini
    public var selectedModel: String = AIProvider.gemini.defaultModel
    public var authModesByProvider: [String: AIAuthMode] = [:]
    public var oauthSettingsByProvider: [String: OAuthProviderSettings] = [:]
    public var cachedModelsByProvider: [String: [String]] = [:]
    public var ollamaBaseURL: String = "http://localhost:11434"
    public var useWebGrounding: Bool = false
    public var houseStylePrompt: String = AIService.defaultHouseStyle

    // Live Feedback & Progress
    public var isBusy: Bool = false
    public var busyMessage: String = ""
    public var busyStepLabel: String = ""
    public var toastMessage: String? = nil
    public var toastActionURL: URL? = nil
    public var errorToast: String? = nil
    public var isSyncing: Bool = false

    private let stateFileURL: URL

    public var palette: EditorialPalette { studioTheme.palette }

    public var activeSite: WPSiteConfig? {
        if let id = activeSiteId, let found = sites.first(where: { $0.id == id }) { return found }
        return sites.first
    }

    var categories: [WPCategory] {
        guard let sid = activeSite?.id.uuidString else { return [] }
        return categoriesBySite[sid] ?? []
    }

    var activeAuthMode: AIAuthMode {
        get { authModesByProvider[selectedProvider.rawValue] ?? (selectedProvider == .openrouter ? .oauth : .apiKey) }
        set {
            authModesByProvider[selectedProvider.rawValue] = newValue
            saveState()
        }
    }

    func oauthSettings(for provider: AIProvider) -> OAuthProviderSettings {
        oauthSettingsByProvider[provider.rawValue] ?? OAuthProviderSettings.defaults(for: provider)
    }

    func updateOAuthSettings(_ settings: OAuthProviderSettings, for provider: AIProvider) {
        oauthSettingsByProvider[provider.rawValue] = settings
        saveState()
    }

    func availableModels(for provider: AIProvider) -> [String] {
        if let cached = cachedModelsByProvider[provider.rawValue], !cached.isEmpty { return cached }
        return provider.suggestedModels
    }

    func isOAuthConnected(for provider: AIProvider) -> Bool {
        !KeychainHelper.read(account: provider.oauthAccessTokenAccount).isEmpty
    }

    func hasAICredentialsConfigured() -> Bool {
        if selectedProvider == .ollama { return true }
        return !currentAIConfig().effectiveSecret.isEmpty
    }

    var activeSiteDrafts: [ArticleDraft] {
        guard let activeId = activeSite?.id else { return drafts }
        return drafts.filter { $0.siteId == activeId || $0.siteId == nil }
    }

    var activeDraftsList: [ArticleDraft] {
        filterBySearch(activeSiteDrafts.filter { $0.status == .aiDraft || $0.status == .localDraft || $0.status == .wpDraft || $0.status == .pendingReview })
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var scheduledDrafts: [ArticleDraft] {
        filterBySearch(activeSiteDrafts.filter { $0.status == .scheduled })
            .sorted { ($0.scheduledDate ?? $0.updatedAt) < ($1.scheduledDate ?? $1.updatedAt) }
    }

    var publishedDrafts: [ArticleDraft] {
        filterBySearch(activeSiteDrafts.filter { $0.status == .published })
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    public var freshWireItems: [NewsWireItem] {
        let base = wireItems.filter { $0.state == .fresh }
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return base }
        let q = searchText.lowercased()
        return base.filter { $0.title.lowercased().contains(q) || $0.summary.lowercased().contains(q) || $0.feedName.lowercased().contains(q) }
    }

    public var selectedDraftIndex: Int? {
        guard let id = selectedDraftId else { return nil }
        return drafts.firstIndex(where: { $0.id == id })
    }

    var selectedDraft: ArticleDraft? {
        guard let idx = selectedDraftIndex else { return nil }
        return drafts[idx]
    }

    private func filterBySearch(_ items: [ArticleDraft]) -> [ArticleDraft] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.lowercased().contains(q)
                || $0.excerpt.lowercased().contains(q)
                || $0.plainText.lowercased().contains(q)
        }
    }

    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("QuillPress", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.stateFileURL = dir.appendingPathComponent("studio-state.json")
        loadState()
    }

    func loadState() {
        guard let data = try? Data(contentsOf: stateFileURL),
              let saved = try? JSONDecoder().decode(PersistedStudioState.self, from: data) else {
            return
        }
        sites = saved.sites
        activeSiteId = saved.activeSiteId ?? saved.sites.first?.id
        categoriesBySite = saved.categoriesBySite
        rssFeeds = saved.rssFeeds.isEmpty ? RSSFeedSource.universalStarterFeeds : saved.rssFeeds
        drafts = saved.drafts
        rejectedURLs = Set(saved.rejectedURLs)
        selectedProvider = saved.selectedProvider
        selectedModel = saved.selectedModel.isEmpty ? saved.selectedProvider.defaultModel : saved.selectedModel
        authModesByProvider = saved.authModesByProvider
        oauthSettingsByProvider = saved.oauthSettingsByProvider
        cachedModelsByProvider = saved.cachedModelsByProvider
        ollamaBaseURL = saved.ollamaBaseURL
        useWebGrounding = saved.useWebGrounding
        houseStylePrompt = saved.houseStylePrompt.isEmpty ? AIService.defaultHouseStyle : saved.houseStylePrompt
        studioTheme = saved.studioTheme
        selectedDraftId = activeDraftsList.first?.id
    }

    func saveState() {
        let snapshot = PersistedStudioState(
            sites: sites,
            activeSiteId: activeSiteId,
            categoriesBySite: categoriesBySite,
            rssFeeds: rssFeeds,
            drafts: drafts,
            rejectedURLs: Array(rejectedURLs),
            selectedProvider: selectedProvider,
            selectedModel: selectedModel,
            authModesByProvider: authModesByProvider,
            oauthSettingsByProvider: oauthSettingsByProvider,
            cachedModelsByProvider: cachedModelsByProvider,
            ollamaBaseURL: ollamaBaseURL,
            useWebGrounding: useWebGrounding,
            houseStylePrompt: houseStylePrompt,
            studioTheme: studioTheme
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: stateFileURL, options: .atomic)
        }
    }

    func setTheme(_ theme: StudioTheme) {
        studioTheme = theme
        saveState()
    }

    func currentAIConfig(overrideGrounding: Bool? = nil) -> AIRequestConfig {
        AIRequestConfig(
            provider: selectedProvider,
            authMode: activeAuthMode,
            model: selectedModel,
            apiKey: KeychainHelper.read(account: selectedProvider.apiKeyKeychainAccount),
            oauthAccessToken: KeychainHelper.read(account: selectedProvider.oauthAccessTokenAccount),
            oauthRefreshToken: KeychainHelper.read(account: selectedProvider.oauthRefreshTokenAccount),
            oauthSettings: oauthSettings(for: selectedProvider),
            ollamaBaseURL: ollamaBaseURL,
            useWebGrounding: overrideGrounding ?? useWebGrounding,
            houseStylePrompt: houseStylePrompt
        )
    }

    func currentWPPassword(for site: WPSiteConfig? = nil) -> String {
        guard let target = site ?? activeSite else { return "" }
        return KeychainHelper.read(account: target.keychainId)
    }

    // MARK: - Multi-Blog Connection with Auto-Discovery

    func addBlogViaBrowserAuth(blogName: String, discovered: WPDiscoveredSite) async -> Bool {
        let name = blogName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? discovered.siteName : blogName.trimmingCharacters(in: .whitespacesAndNewlines)
        setBusy("Waiting for WordPress sign-in in your browser...", step: "Approve QuillPress in your browser window")
        defer { clearBusy() }
        do {
            let (username, appPassword) = try await OAuthService.authorizeWordPressInBrowser(baseURL: discovered.resolvedBaseURL)
            var newSite = WPSiteConfig(
                name: name,
                baseURL: discovered.resolvedBaseURL,
                username: username,
                iconURL: discovered.iconURL,
                supportsDirectLogin: discovered.supportsDirectLogin
            )
            let conn = try await WordPressService.testConnection(site: newSite, appPassword: appPassword)
            newSite.authorDisplayName = conn.displayName
            newSite.authorRole = conn.roles.first?.capitalized ?? "Author"

            KeychainHelper.save(appPassword, account: newSite.keychainId)
            sites.append(newSite)
            activeSiteId = newSite.id
            showAddBlogSheet = false
            saveState()
            await syncWordPress()
            showToast("Connected \(newSite.name) as \(conn.displayName)")
            return true
        } catch {
            errorToast = error.localizedDescription
            return false
        }
    }

    func addBlogViaPassword(blogName: String, discovered: WPDiscoveredSite, username: String, password: String) async -> Bool {
        let name = blogName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? discovered.siteName : blogName.trimmingCharacters(in: .whitespacesAndNewlines)
        let tempSite = WPSiteConfig(
            name: name,
            baseURL: discovered.resolvedBaseURL,
            username: username,
            iconURL: discovered.iconURL,
            supportsDirectLogin: discovered.supportsDirectLogin
        )
        setBusy("Signing in to \(name)...", step: "Authenticating \(username) over HTTPS")
        defer { clearBusy() }
        do {
            let result = try await WordPressService.signInWithPassword(site: tempSite, username: username, password: password)
            var savedSite = tempSite
            savedSite.username = result.username
            savedSite.authorDisplayName = result.displayName
            savedSite.authorRole = result.roles.first?.capitalized ?? "Author"

            KeychainHelper.save(result.mintedAppPassword, account: savedSite.keychainId)
            sites.append(savedSite)
            activeSiteId = savedSite.id
            showAddBlogSheet = false
            saveState()
            await syncWordPress()
            showToast("Signed in to \(savedSite.name) as \(result.displayName)")
            return true
        } catch {
            errorToast = error.localizedDescription
            return false
        }
    }

    func switchActiveSite(_ site: WPSiteConfig) {
        activeSiteId = site.id
        selectedDraftId = activeDraftsList.first?.id
        saveState()
        Task { await syncWordPress() }
    }

    func removeSite(_ site: WPSiteConfig) {
        KeychainHelper.save("", account: site.keychainId)
        sites.removeAll { $0.id == site.id }
        categoriesBySite.removeValue(forKey: site.id.uuidString)
        if activeSiteId == site.id {
            activeSiteId = sites.first?.id
            selectedDraftId = activeDraftsList.first?.id
        }
        saveState()
        showToast("Removed \(site.name)")
    }

    // MARK: - AI OAuth & Model Refresh

    func connectOAuthForSelectedProvider() async {
        let provider = selectedProvider
        setBusy("Connecting \(provider.rawValue)...", step: "Complete sign-in in your browser")
        defer { clearBusy() }
        do {
            let token = try await OAuthService.startPKCEFlow(provider: provider, settings: oauthSettings(for: provider))
            KeychainHelper.save(token.accessToken, account: provider.oauthAccessTokenAccount)
            if let refresh = token.refreshToken {
                KeychainHelper.save(refresh, account: provider.oauthRefreshTokenAccount)
            }
            activeAuthMode = .oauth
            showToast("Connected \(provider.rawValue) via OAuth 2.0")
            await refreshLiveAIModels()
        } catch {
            errorToast = error.localizedDescription
        }
    }

    func disconnectOAuthForSelectedProvider() {
        KeychainHelper.save("", account: selectedProvider.oauthAccessTokenAccount)
        KeychainHelper.save("", account: selectedProvider.oauthRefreshTokenAccount)
        showToast("Disconnected \(selectedProvider.rawValue) OAuth")
    }

    func refreshLiveAIModels() async {
        let provider = selectedProvider
        setBusy("Refreshing \(provider.rawValue) models...")
        defer { clearBusy() }
        do {
            let models = try await AIService.fetchAvailableModels(config: currentAIConfig())
            cachedModelsByProvider[provider.rawValue] = models
            if let first = models.first, !models.contains(selectedModel) {
                selectedModel = first
            }
            saveState()
            showToast("Loaded \(models.count) models for \(provider.rawValue)")
        } catch {
            errorToast = error.localizedDescription
        }
    }

    // MARK: - Story Creation & AI Drafting

    public func createNewStory() {
        var draft = ArticleDraft.empty(siteId: activeSite?.id)
        if let firstCat = categories.first {
            draft.categoryIds = [firstCat.id]
        }
        drafts.insert(draft, at: 0)
        selectedSection = .drafts
        selectedDraftId = draft.id
        triggerEditorRevision += 1
        saveState()
    }

    func duplicateDraft(_ draft: ArticleDraft) {
        var copy = draft
        copy.id = UUID()
        copy.remoteWPId = nil
        copy.publishedURL = nil
        copy.status = .localDraft
        copy.title = draft.title.isEmpty ? "Untitled Copy" : "\(draft.title) (Copy)"
        copy.slug = EditorialHTMLConverter.slugify(copy.title)
        copy.createdAt = Date()
        copy.updatedAt = Date()
        drafts.insert(copy, at: 0)
        selectedDraftId = copy.id
        saveState()
        showToast("Duplicated story")
    }

    func deleteDraft(_ draft: ArticleDraft) {
        drafts.removeAll { $0.id == draft.id }
        if selectedDraftId == draft.id {
            selectedDraftId = activeDraftsList.first?.id
        }
        saveState()
    }

    public func draftFromURLIntoCurrentStory(sourceURL: String, angle: String, pastedNotes: String, publishNow: Bool = false) async {
        if selectedDraftIndex == nil {
            createNewStory()
        }
        guard let idx = selectedDraftIndex else { return }

        let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = pastedNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAngle = angle.trimmingCharacters(in: .whitespacesAndNewlines)

        setBusy("Reading source article...", step: trimmedURL.isEmpty ? "Analyzing your notes" : "Extracting clean text from \(URL(string: trimmedURL)?.host ?? trimmedURL)")
        defer { clearBusy() }

        do {
            var extracted: ExtractedWebArticle? = nil
            if !trimmedURL.isEmpty {
                extracted = try await StudioExtensionRegistry.shared.provider.extractArticle(from: trimmedURL)
                let wc = extracted?.text.split(whereSeparator: \.isWhitespace).count ?? 0
                setBusy("Drafting original story...", step: "Read \(wc) words · Writing with \(selectedModel)")
            } else {
                setBusy("Drafting original story...", step: "Writing with \(selectedModel)")
            }

            var brief = trimmedAngle.isEmpty
                ? "Write a thorough, original, human-sounding editorial report based on the source material. Keep all facts, numbers, names, and dates accurate, and attribute clearly to the source."
                : trimmedAngle
            if !trimmedNotes.isEmpty {
                brief += "\n\nAdditional Notes / Press Release:\n\(trimmedNotes)"
            }

            let shouldGround = (extracted == nil && trimmedNotes.isEmpty) && useWebGrounding
            let generated = try await AIService.generateStructuredArticle(
                topicOrBrief: brief,
                sourceContext: extracted,
                availableCategories: categories.map(\.name),
                config: currentAIConfig(overrideGrounding: shouldGround)
            )

            applyGenerated(generated, toIndex: idx, sourceURL: trimmedURL, sourceName: URL(string: trimmedURL)?.host ?? (trimmedNotes.isEmpty ? "AI Brief" : "Pasted Notes"), remoteOG: extracted?.ogImageURL)

            if publishNow {
                await publishSelectedDraft(targetWPStatus: "publish", scheduledDate: nil)
            } else {
                let wc = extracted?.text.split(whereSeparator: \.isWhitespace).count ?? 0
                showToast(wc > 0 ? "Drafted from \(wc)-word source — ready to refine" : "Story drafted with \(selectedModel)")
            }
        } catch {
            errorToast = error.localizedDescription
        }
    }

    public func generateFromWireItem(_ item: NewsWireItem, publishNow: Bool = false) async {
        createNewStory()
        guard let idx = selectedDraftIndex else { return }

        setBusy("Reading wire story...", step: "Fetching \(item.feedName)")
        defer { clearBusy() }
        do {
            let extracted = try? await StudioExtensionRegistry.shared.provider.extractArticle(from: item.link)
            let wc = extracted?.text.split(whereSeparator: \.isWhitespace).count ?? 0
            setBusy("Drafting story...", step: wc > 0 ? "Read \(wc) words · Writing with \(selectedModel)" : "Writing with \(selectedModel)")

            let brief = """
            Headline: \(item.title)
            Summary: \(item.summary)
            Suggested Category: \(item.defaultCategory)
            """
            let generated = try await AIService.generateStructuredArticle(
                topicOrBrief: brief,
                sourceContext: extracted,
                availableCategories: categories.map(\.name),
                config: currentAIConfig(overrideGrounding: (extracted == nil) && useWebGrounding)
            )

            applyGenerated(generated, toIndex: idx, sourceURL: item.link, sourceName: item.feedName, remoteOG: extracted?.ogImageURL)
            if let wIdx = wireItems.firstIndex(where: { $0.link == item.link }) {
                wireItems[wIdx].state = .drafted
            }
            saveState()

            if publishNow {
                await publishSelectedDraft(targetWPStatus: "publish", scheduledDate: nil)
            } else {
                showToast("Drafted \"\(drafts[idx].title)\"")
            }
        } catch {
            errorToast = error.localizedDescription
        }
    }

    public func rewriteSelectedPassage(_ passage: String, instruction: String) async throws -> String {
        let headline = selectedDraft?.title ?? "Article"
        return try await StudioExtensionRegistry.shared.provider.rewritePassage(
            selectedText: passage,
            instruction: instruction,
            headline: headline,
            config: currentAIConfig(overrideGrounding: false)
        )
    }

    func runWholeDraftAIAssist(instruction: String) async {
        guard let idx = selectedDraftIndex else { return }
        setBusy("Polishing story...", step: "\(selectedModel) is applying your edit")
        defer { clearBusy() }
        do {
            let updated = try await AIService.assistEditor(
                instruction: instruction,
                currentDraft: drafts[idx],
                config: currentAIConfig(overrideGrounding: false)
            )
            applyGenerated(updated, toIndex: idx, sourceURL: drafts[idx].sourceURL, sourceName: drafts[idx].sourceName, remoteOG: drafts[idx].remoteFeaturedImageURL)
            showToast("Updated story with \(selectedModel)")
        } catch {
            errorToast = error.localizedDescription
        }
    }

    func stripAllLongDashesInSelected() {
        guard let idx = selectedDraftIndex else { return }
        drafts[idx].title = EditorialHTMLConverter.stripLongDashes(drafts[idx].title)
        drafts[idx].excerpt = EditorialHTMLConverter.stripLongDashes(drafts[idx].excerpt)
        drafts[idx].htmlBody = EditorialHTMLConverter.stripLongDashes(drafts[idx].htmlBody)
        drafts[idx].keyTakeaways = EditorialHTMLConverter.stripLongDashes(drafts[idx].keyTakeaways)
        drafts[idx].spotlightFact = EditorialHTMLConverter.stripLongDashes(drafts[idx].spotlightFact)
        drafts[idx].metaDescription = EditorialHTMLConverter.stripLongDashes(drafts[idx].metaDescription)
        drafts[idx].updatedAt = Date()
        triggerEditorRevision += 1
        saveState()
        showToast("Removed all em-dashes and en-dashes")
    }

    private func applyGenerated(_ gen: AIGeneratedArticle, toIndex idx: Int, sourceURL: String, sourceName: String, remoteOG: String?) {
        drafts[idx].title = gen.headline
        drafts[idx].slug = EditorialHTMLConverter.slugify(gen.slug.isEmpty ? gen.headline : gen.slug)
        drafts[idx].excerpt = gen.excerpt
        drafts[idx].htmlBody = gen.htmlBody
        drafts[idx].keyTakeaways = gen.keyTakeaways.joined(separator: "\n")
        drafts[idx].spotlightFact = gen.spotlightFact
        drafts[idx].metaDescription = gen.metaDescription
        drafts[idx].sourceURL = sourceURL
        drafts[idx].sourceName = sourceName
        drafts[idx].aiProviderUsed = selectedModel
        drafts[idx].status = drafts[idx].remoteWPId == nil ? .aiDraft : drafts[idx].status
        if drafts[idx].featuredImageAlt.isEmpty { drafts[idx].featuredImageAlt = gen.imageAltText }
        if drafts[idx].remoteFeaturedImageURL == nil, let remoteOG { drafts[idx].remoteFeaturedImageURL = remoteOG }
        if let cat = categories.first(where: { $0.name.localizedCaseInsensitiveCompare(gen.suggestedCategory) == .orderedSame || $0.slug.localizedCaseInsensitiveCompare(gen.suggestedCategory) == .orderedSame }) {
            drafts[idx].categoryIds = [cat.id]
        }
        drafts[idx].updatedAt = Date()
        triggerEditorRevision += 1
        saveState()
    }

    // MARK: - News Wire

    public func refreshRSSWire() async {
        setBusy("Refreshing News Wire...", step: "Checking \(rssFeeds.filter(\.enabled).count) feeds")
        defer { clearBusy() }
        let fetched = await StudioExtensionRegistry.shared.provider.fetchRSSWire(feeds: rssFeeds)
        let draftedLinks = Set(drafts.compactMap { $0.sourceURL.isEmpty ? nil : $0.sourceURL })
        wireItems = fetched.map { item in
            var copy = item
            if rejectedURLs.contains(item.link) { copy.state = .rejected }
            else if draftedLinks.contains(item.link) { copy.state = .drafted }
            return copy
        }
        saveState()
        showToast("Loaded \(freshWireItems.count) fresh wire stories")
    }

    public func rejectWireItem(_ item: NewsWireItem) {
        rejectedURLs.insert(item.link)
        if let idx = wireItems.firstIndex(where: { $0.link == item.link }) {
            wireItems[idx].state = .rejected
        }
        saveState()
    }

    // MARK: - WordPress Sync & Publish

    public func syncWordPress() async {
        guard let site = activeSite else { return }
        let pass = currentWPPassword(for: site)
        guard !pass.isEmpty else { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            async let catsTask = WordPressService.fetchCategories(site: site)
            async let postsTask = WordPressService.fetchPosts(site: site, appPassword: pass, perPage: 25)
            let (cats, remotePosts) = try await (catsTask, postsTask)
            categoriesBySite[site.id.uuidString] = cats

            let existingRemoteIds = Set(drafts.filter { $0.siteId == site.id }.compactMap(\.remoteWPId))
            for post in remotePosts {
                if let rid = post.remoteWPId, !existingRemoteIds.contains(rid) {
                    drafts.append(post)
                }
            }
            saveState()
        } catch {
            errorToast = error.localizedDescription
        }
    }

    func publishSelectedDraft(targetWPStatus: String, scheduledDate: Date?) async {
        guard let idx = selectedDraftIndex else { return }
        guard let site = activeSite else {
            errorToast = "Connect a WordPress blog first to publish."
            showAddBlogSheet = true
            return
        }
        let pass = currentWPPassword(for: site)
        guard !pass.isEmpty else {
            errorToast = "Sign in to \(site.name) first."
            return
        }

        let verb: String
        switch targetWPStatus {
        case "publish": verb = "Publishing live to \(site.name)..."
        case "future": verb = "Scheduling on \(site.name)..."
        case "pending": verb = "Submitting for review on \(site.name)..."
        default: verb = "Saving draft to \(site.name)..."
        }
        setBusy(verb, step: "Uploading images & Gutenberg blocks")
        defer { clearBusy() }

        do {
            let result = try await WordPressService.publishOrUpdatePost(
                draft: drafts[idx],
                targetWPStatus: targetWPStatus,
                scheduledDate: scheduledDate,
                site: site,
                appPassword: pass
            )
            drafts[idx].remoteWPId = result.postId
            drafts[idx].publishedURL = result.link
            drafts[idx].slug = result.slug
            drafts[idx].scheduledDate = scheduledDate
            switch targetWPStatus {
            case "publish": drafts[idx].status = .published
            case "future": drafts[idx].status = .scheduled
            case "pending": drafts[idx].status = .pendingReview
            default: drafts[idx].status = .wpDraft
            }
            drafts[idx].updatedAt = Date()
            showPublishSheet = false
            saveState()

            let linkURL = URL(string: result.link)
            showToast(targetWPStatus == "publish" ? "Published live on \(site.name)!" : "Saved to \(site.name) (\(targetWPStatus))", actionURL: linkURL)
        } catch {
            errorToast = error.localizedDescription
        }
    }

    // MARK: - Helpers

    func setBusy(_ message: String, step: String = "") {
        isBusy = true
        busyMessage = message
        busyStepLabel = step
        errorToast = nil
    }

    func clearBusy() {
        isBusy = false
        busyMessage = ""
        busyStepLabel = ""
    }

    public func showToast(_ message: String, actionURL: URL? = nil) {
        toastMessage = message
        toastActionURL = actionURL
        errorToast = nil
    }
}
