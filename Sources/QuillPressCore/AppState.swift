import AppKit
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
public final class AppState {
    // Workspace Navigation & Chrome
    public var selectedSection: SidebarSection = .drafts
    public var selectedDraftId: UUID? = nil
    public var searchText: String = ""
    public var wireSearchText: String = ""
    public var isFocusMode: Bool = false
    var preview = false
    var assistantOpen = false
    var inspectorOpen = false
    var reviewedImages: [UUID:ImageReview] = [:]
    var sidebarVisible = false
    var listVisible = true
    var showingTrash = false
    var allStories = true
    var preferNav = false
    var plannedDate: Date?
    var plannedID: UUID?

    var sidebarWidth: CGFloat = 202
    var listWidth: CGFloat = 285
    var writing = WritingStyle.load() {
        didSet { writing.persist() }
    }
    public var studioTheme: StudioTheme = .paper

    // Modals & Popovers
    public var showAddBlogSheet: Bool = false
    public var showPublishSheet: Bool = false
    public var showCommandPalette: Bool = false
    public var showBriefGeneratorSheet: Bool = false
    public var showUpdateSheet: Bool = false
    public var activeProUpgradeTopic: ProFeatureTopic? = nil
    public var triggerEditorRevision: Int = 0

    // Open-Core Goodwill Preference, Featured Image Waterfall, Live Blog Theme & OTA Updates
    public var showProFeaturePreviews: Bool = false
    public var featuredImageStrategy: FeaturedImageStrategy = .autoWaterfall
    public var mirrorBlogThemeInEditor: Bool = false
    public var isSyncingBlogTheme: Bool = false
    public var availableUpdate: AppUpdateInfo? = nil
    public var isCheckingUpdates: Bool = false
    public var lastUpdateCheckNote: String? = nil

    // Observable Keychain/Settings revision ticks & cached credential state (avoids sync Keychain IPC in SwiftUI body)
    public var authRevision: Int = 0
    public var licenseRevision: Int = 0
    public private(set) var oauthConnectedProviders: Set<AIProvider> = []
    public private(set) var apiKeyConfiguredProviders: Set<AIProvider> = []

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

    var desk = DeskData()
    var inbox: [Exchange.Entry] = []
    var store: LibraryStore?
    public private(set) var saveLabel = "Saved locally"
    public internal(set) var blocked: String?
    public private(set) var saveFailed = false
    var deskPanel: DeskPanel?
    var tabs: [UUID] = []
    var conflicts: [UUID: ArticleDraft] = [:]
    var pendingProposal: ArticleDraft?
    var proposalBase: ArticleDraft?
    var editingProfile: String { activeSite?.id.uuidString ?? "offline" }
    @ObservationIgnored var lastCheckpoint: [UUID: Date] = [:]
    @ObservationIgnored var saveEpoch = 0
    @ObservationIgnored private var pendingSaveTask: Task<Void, Never>?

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
        if oauthSettings(for: provider).clientSecret != settings.clientSecret {
            do { try KeychainHelper.requireSave(settings.clientSecret, account: "oauth.secret." + provider.rawValue) }
            catch { errorToast = error.localizedDescription; return }
        }
        oauthSettingsByProvider[provider.rawValue] = settings
        saveState()
    }

    func availableModels(for provider: AIProvider) -> [String] {
        if let cached = cachedModelsByProvider[provider.rawValue], !cached.isEmpty { return cached }
        return provider.suggestedModels
    }

    public func isOAuthConnected(for provider: AIProvider) -> Bool {
        _ = authRevision
        return oauthConnectedProviders.contains(provider)
    }

    public func hasAICredentialsConfigured() -> Bool {
        _ = authRevision
        if selectedProvider == .ollama { return true }
        return activeAuthMode == .oauth
            ? oauthConnectedProviders.contains(selectedProvider)
            : apiKeyConfiguredProviders.contains(selectedProvider)
    }

    public func refreshCredentialCache() {
        var oauthSet = Set<AIProvider>()
        var apiSet = Set<AIProvider>()
        for provider in AIProvider.allCases where provider != .ollama {
            if !KeychainHelper.read(account: provider.oauthAccessTokenAccount).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                oauthSet.insert(provider)
            }
            if !KeychainHelper.read(account: provider.apiKeyKeychainAccount).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                apiSet.insert(provider)
            }
        }
        oauthConnectedProviders = oauthSet
        apiKeyConfiguredProviders = apiSet
        authRevision += 1
    }

    public func markAuthChanged() {
        refreshCredentialCache()
    }

    public func markLicenseChanged() {
        licenseRevision += 1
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
        filterBySearch(activeSiteDrafts.filter { $0.status == .published || $0.status == .privatePost })
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    public var savedWire: [NewsWireItem] { desk.savedStories ?? [] }

    public func toggleSavedWire(_ item: NewsWireItem) {
        guard blocked == nil, StudioExtensionRegistry.shared.has(.newsWireDiscovery) else { return }
        if savedWire.contains(where: { $0.id == item.id }) {
            desk.savedStories?.removeAll { $0.id == item.id }
        } else {
            desk.savedStories = [item] + savedWire
        }
        saveState()
    }

    public var freshWireItems: [NewsWireItem] {
        let base = wireItems.filter { $0.state == .fresh }
        let q = wireSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter { $0.title.lowercased().contains(q) || $0.summary.lowercased().contains(q) || $0.feedName.lowercased().contains(q) }
    }

    public func draftIndex(for id: UUID) -> Int? {
        drafts.firstIndex(where: { $0.id == id })
    }

    public func draft(for id: UUID) -> ArticleDraft? {
        guard let idx = draftIndex(for: id) else { return nil }
        return drafts[idx]
    }

    public func mutateDraft(id: UUID, saveImmediately: Bool = false, _ mutate: (inout ArticleDraft) -> Void) {
        guard blocked == nil, let idx = draftIndex(for: id) else { return }
        checkpoint(drafts[idx])
        let previous = drafts[idx]
        mutate(&drafts[idx])
        if drafts[idx].hasFeaturedImage { drafts[idx].clearRemoteCover = nil }
        if previous.featuredImageLocalPath != drafts[idx].featuredImageLocalPath ||
            previous.featuredMediaId != drafts[idx].featuredMediaId || previous.remoteFeaturedImageURL != drafts[idx].remoteFeaturedImageURL {
            drafts[idx].imageCredit = nil
        }
        resetReviewIfChanged(previous, drafts[idx])
        if saveImmediately {
            saveStateImmediately()
        } else {
            saveState()
        }
    }

    /// Safe UUID-backed SwiftUI Binding that never crashes with Index-Out-Of-Range even if drafts shift or delete
    public func draftBinding(for id: UUID) -> Binding<ArticleDraft> {
        Binding(
            get: { self.draft(for: id) ?? ArticleDraft.empty(siteId: self.activeSite?.id) },
            set: { updated in
                if let idx = self.draftIndex(for: id) {
                    guard updated != self.drafts[idx] else { return }
                    let previous = self.drafts[idx]
                    self.checkpoint(previous)
                    self.resetReviewIfChanged(previous, updated)
                    self.drafts[idx] = updated
                    if previous.title != updated.title, updated.remoteWPId == nil,
                       previous.slug == updated.slug,
                       updated.slug.isEmpty || updated.slug == EditorialHTMLConverter.slugify(previous.title) {
                        self.drafts[idx].slug = EditorialHTMLConverter.slugify(updated.title)
                    }
                    self.drafts[idx].updatedAt = Date()
                    self.saveState()
                }
            }
        )
    }

    public var selectedDraftIndex: Int? {
        guard let id = selectedDraftId else { return nil }
        return draftIndex(for: id)
    }

    public var selectedDraft: ArticleDraft? {
        guard let id = selectedDraftId else { return nil }
        return draft(for: id)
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

    init(testLibrary: LibraryStore) {
        store = testLibrary
    }

    public init() {
        do {
            let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("QuillPress")
            let library = try LibraryStore(dir)
            store = library
            if let saved = try library.loadForUpgrade() { loadState(saved) }
            for provider in AIProvider.allCases {
                let secret = KeychainHelper.read(account: "oauth.secret." + provider.rawValue)
                if !secret.isEmpty {
                    var settings = oauthSettings(for: provider)
                    settings.clientSecret = secret
                    oauthSettingsByProvider[provider.rawValue] = settings
                }
            }
            refreshCredentialCache()
        } catch { blocked = error.localizedDescription }
    }

    func loadState(_ saved: PersistedStudioState) {
        desk = saved.desk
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
        showProFeaturePreviews = saved.showProFeaturePreviews
        featuredImageStrategy = saved.featuredImageStrategy
        mirrorBlogThemeInEditor = saved.mirrorBlogThemeInEditor
        selectedDraftId = activeDraftsList.first?.id
    }

    /// Polite background OTA update check (at most once every 12 hours, delayed after startup).
    public func scheduleAutomaticUpdateCheck() {
        guard desk.autoUpdates, UpdateService.shouldRunAutomaticCheck else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard let self else { return }
            UpdateService.recordAutomaticCheckNow()
            await self.checkForUpdates(silent: true)
        }
    }

    public func checkForUpdates(silent: Bool = false) async {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        defer { isCheckingUpdates = false }
        if !silent {
            showUpdateSheet = true
        }
        do {
            let info = try await UpdateService.checkForUpdates(edition: StudioExtensionRegistry.shared.edition)
            availableUpdate = info
            lastUpdateCheckNote = info.updateAvailable
                ? "Version \(info.latestVersion) is available."
                : "You're up to date (v\(info.currentVersion))."
            if !silent && !info.updateAvailable {
                showToast("QuillPress v\(info.currentVersion) is up to date")
            }
        } catch {
            lastUpdateCheckNote = "Could not reach update server: \(error.localizedDescription)"
            if !silent {
                errorToast = "Update check failed: \(error.localizedDescription)"
            }
        }
    }

    /// Debounced persistence for frequent edits (keystrokes / WYSIWYG typing)
    public func saveState() {
        pendingSaveTask?.cancel()
        saveEpoch += 1
        saveLabel = "Saving…"
        pendingSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.writeStateSnapshotToDisk(wait: false)
        }
    }

    /// Immediate persistence for structural mutations (publish, delete, blog connect/disconnect, theme change)
    public func saveStateImmediately() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        writeStateSnapshotToDisk()
    }

    private func writeStateSnapshotToDisk(wait: Bool = true) {
        guard blocked == nil, let store else { return }
        var snapshot = PersistedStudioState(
            sites: sites,
            activeSiteId: activeSiteId,
            categoriesBySite: categoriesBySite,
            rssFeeds: rssFeeds,
            drafts: drafts,
            rejectedURLs: rejectedURLs.sorted(),
            selectedProvider: selectedProvider,
            selectedModel: selectedModel,
            authModesByProvider: authModesByProvider,
            oauthSettingsByProvider: oauthSettingsByProvider,
            cachedModelsByProvider: cachedModelsByProvider,
            ollamaBaseURL: ollamaBaseURL,
            useWebGrounding: useWebGrounding,
            houseStylePrompt: houseStylePrompt,
            studioTheme: studioTheme,
            showProFeaturePreviews: showProFeaturePreviews,
            featuredImageStrategy: featuredImageStrategy,
            mirrorBlogThemeInEditor: mirrorBlogThemeInEditor
        )
        snapshot.desk = desk
        saveEpoch += 1
        let epoch = saveEpoch
        if wait {
            didSave(store.write(snapshot), epoch: epoch)
        } else {
            store.enqueue(snapshot) { [weak self] failure in
                Task { @MainActor in self?.didSave(failure, epoch: epoch) }
            }
        }
    }

    private func didSave(_ failure: String?, epoch: Int) {
        guard epoch == saveEpoch else { return }
        saveFailed = failure != nil
        saveLabel = failure ?? "Saved locally"
        if let failure { errorToast = failure }
    }

    func setTheme(_ theme: StudioTheme) {
        studioTheme = theme
        saveStateImmediately()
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
            houseStylePrompt: paidTools ? (desk.profiles[editingProfile].flatMap { $0.isEmpty ? nil : $0 } ?? houseStylePrompt) : houseStylePrompt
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
            guard URL(string: discovered.resolvedBaseURL)?.scheme == "https" else { throw StudioError("Use HTTPS to sign in.") }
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

            try KeychainHelper.requireSave(appPassword, account: newSite.keychainId)
            sites.append(newSite)
            activeSiteId = newSite.id
            showAddBlogSheet = false
            saveStateImmediately()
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
            guard URL(string: discovered.resolvedBaseURL)?.scheme == "https" else { throw StudioError("Use HTTPS to sign in.") }
            let result = try await WordPressService.signInWithPassword(site: tempSite, username: username, password: password)
            var savedSite = tempSite
            savedSite.username = result.username
            savedSite.authorDisplayName = result.displayName
            savedSite.authorRole = result.roles.first?.capitalized ?? "Author"

            try KeychainHelper.requireSave(result.mintedAppPassword, account: savedSite.keychainId)
            sites.append(savedSite)
            activeSiteId = savedSite.id
            showAddBlogSheet = false
            saveStateImmediately()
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
        saveStateImmediately()
        Task { await syncWordPress() }
    }

    func removeSite(_ site: WPSiteConfig) {
        guard KeychainHelper.save("", account: site.keychainId) else { errorToast = "Could not remove saved password."; return }
        sites.removeAll { $0.id == site.id }
        categoriesBySite.removeValue(forKey: site.id.uuidString)
        if activeSiteId == site.id {
            activeSiteId = sites.first?.id
            selectedDraftId = activeDraftsList.first?.id
        }
        saveStateImmediately()
        showToast("Removed \(site.name)")
    }

    // MARK: - AI OAuth & Model Refresh

    func connectOAuthForSelectedProvider() async {
        let provider = selectedProvider
        setBusy("Connecting \(provider.rawValue)...", step: "Complete sign-in in your browser")
        defer { clearBusy() }
        do {
            let token = try await OAuthService.startPKCEFlow(provider: provider, settings: oauthSettings(for: provider))
            try KeychainHelper.requireSave(token.accessToken, account: provider.oauthAccessTokenAccount)
            if let refresh = token.refreshToken {
                try KeychainHelper.requireSave(refresh, account: provider.oauthRefreshTokenAccount)
            }
            activeAuthMode = .oauth
            markAuthChanged()
            showToast("Connected \(provider.rawValue) via OAuth 2.0")
            await refreshLiveAIModels()
        } catch {
            errorToast = error.localizedDescription
        }
    }

    func disconnectOAuthForSelectedProvider() {
        guard KeychainHelper.save("", account: selectedProvider.oauthAccessTokenAccount), KeychainHelper.save("", account: selectedProvider.oauthRefreshTokenAccount) else { errorToast = "Keychain could not clear all tokens."; return }
        markAuthChanged()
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
            saveStateImmediately()
            showToast("Loaded \(models.count) models for \(provider.rawValue)")
        } catch {
            errorToast = error.localizedDescription
        }
    }

    // MARK: - Story Creation & AI Drafting

    @discardableResult
    public func createNewStory() -> UUID {
        resetWorkspace()
        var draft = ArticleDraft.empty(siteId: activeSite?.id)
        if let firstCat = categories.first {
            draft.categoryIds = [firstCat.id]
        }
        drafts.insert(draft, at: 0)
        selectedSection = .drafts
        selectedDraftId = draft.id
        triggerEditorRevision += 1
        saveStateImmediately()
        return draft.id
    }

    func duplicateDraft(_ draft: ArticleDraft) {
        var copy = draft
        copy.id = UUID()
        copy.disconnect()
        copy.publishedURL = nil
        copy.status = .localDraft
        copy.title = draft.title.isEmpty ? "Untitled Copy" : "\(draft.title) (Copy)"
        copy.slug = EditorialHTMLConverter.slugify(copy.title)
        copy.createdAt = Date()
        copy.updatedAt = Date()
        drafts.insert(copy, at: 0)
        selectedDraftId = copy.id
        saveStateImmediately()
        showToast("Duplicated story")
    }

    func deleteDraft(_ draft: ArticleDraft) {
        guard !isBusy else { return }
        desk.trash.insert(draft, at: 0)
        tabs.removeAll { $0 == draft.id }
        drafts.removeAll { $0.id == draft.id }
        showToast("Moved to local Trash. Restore from Library.")
        if selectedDraftId == draft.id {
            switch selectedSection {
            case .scheduled:
                selectedDraftId = scheduledDrafts.first?.id
            case .published:
                selectedDraftId = publishedDrafts.first?.id
            default:
                selectedDraftId = activeDraftsList.first?.id
            }
        }
        saveStateImmediately()
    }

    private func normalizedSourceURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return trimmed
        }
        return "https://\(trimmed)"
    }

    public func draftFromURLIntoCurrentStory(
        sourceURL: String,
        angle: String,
        pastedNotes: String,
        publishNow: Bool = false,
        createNewDraft: Bool = false
    ) async {
        let targetDraftId: UUID? = createNewDraft || selectedDraft?.remoteWPId != nil || selectedDraft?.htmlBody != "<p></p>" || selectedDraft?.title.isEmpty != true ? nil : selectedDraftId
        let trimmedURL = normalizedSourceURL(sourceURL)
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

            // Resolve or create the target draft ONLY after generation succeeds (no orphan drafts on error, no stale index)
            let resolvedId: UUID
            if let existingId = targetDraftId, draftIndex(for: existingId) != nil {
                resolvedId = existingId
            } else {
                resolvedId = createNewStory()
            }

            let sourceHost = URL(string: trimmedURL)?.host ?? (trimmedNotes.isEmpty ? "AI Brief" : "Pasted Notes")
            applyGenerated(generated, toDraftId: resolvedId, sourceURL: trimmedURL, sourceName: sourceHost, remoteOG: extracted?.ogImageURL)

            // Run 3-tier smart featured image waterfall (Source -> Blog Library -> AI Cover)
            mutateDraft(id: resolvedId) { $0.sourceQuality = extracted == nil ? "Brief or feed only" : "Source extracted" }
            await resolveFeaturedImageWaterfall(
                forDraftId: resolvedId,
                strategy: featuredImageStrategy,
                sourceOGURL: extracted?.ogImageURL
            )

            if publishNow {
                selectedDraftId = resolvedId; showPublishSheet = true
            } else {
                let wc = extracted?.text.split(whereSeparator: \.isWhitespace).count ?? 0
                showToast(wc > 0 ? "Drafted from \(wc)-word source — ready to refine" : "Story drafted with \(selectedModel)")
            }
        } catch {
            errorToast = error.localizedDescription
        }
    }

    public func generateFromWireItem(_ item: NewsWireItem, publishNow: Bool = false) async {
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

            let targetId = createNewStory()
            applyGenerated(generated, toDraftId: targetId, sourceURL: normalizedSourceURL(item.link), sourceName: item.feedName, remoteOG: extracted?.ogImageURL)
            mutateDraft(id: targetId) { $0.sourceQuality = extracted == nil ? "Brief or feed only" : "Source extracted" }
            await resolveFeaturedImageWaterfall(
                forDraftId: targetId,
                strategy: featuredImageStrategy,
                sourceOGURL: extracted?.ogImageURL
            )
            if let wIdx = wireItems.firstIndex(where: { $0.link == item.link }) {
                wireItems[wIdx].state = .drafted
            }
            saveStateImmediately()

            if publishNow {
                selectedDraftId = targetId; showPublishSheet = true
            } else {
                let title = draft(for: targetId)?.title ?? generated.headline
                showToast("Drafted \"\(title)\"")
            }
        } catch {
            errorToast = error.localizedDescription
        }
    }

    public func rewriteSelectedPassage(_ passage: String, instruction: String, draftId: UUID? = nil) async throws -> String {
        let targetDraft = draftId.flatMap { draft(for: $0) } ?? selectedDraft
        let headline = targetDraft?.title ?? "Article"
        return try await StudioExtensionRegistry.shared.provider.rewritePassage(
            selectedText: passage,
            instruction: instruction,
            headline: headline,
            config: currentAIConfig(overrideGrounding: false)
        )
    }

    func runWholeDraftAIAssist(instruction: String) async {
        guard let targetId = selectedDraftId, let snapshot = draft(for: targetId) else { return }
        setBusy("Polishing story...", step: "\(selectedModel) is applying your edit")
        defer { clearBusy() }
        do {
            let updated = try await AIService.assistEditor(
                instruction: instruction,
                currentDraft: snapshot,
                config: currentAIConfig(overrideGrounding: false)
            )
            var proposed = snapshot
            proposed.title = updated.headline
            proposed.htmlBody = updated.htmlBody
            proposed.excerpt = updated.excerpt
            proposed.keyTakeaways = updated.keyTakeaways.joined(separator: "\n")
            proposed.spotlightFact = updated.spotlightFact
            proposed.metaDescription = updated.metaDescription
            if showPublishSheet {
                showPublishSheet = false
                try await Task.sleep(for: .milliseconds(350))
            }
            compareWith(proposed, base: snapshot)
        } catch {
            errorToast = error.localizedDescription
        }
    }

    func stripAllLongDashesInSelected() {
        guard let targetId = selectedDraftId else { return }
        stripAllLongDashes(in: targetId)
    }

    func stripAllLongDashes(in draftId: UUID) {
        guard let before = draft(for: draftId), !before.protectedBlocks else { return }
        var next = before
        next.htmlBody = Prose.replace(next.htmlBody, find: "", with: "", punctuation: true)
        next.title = EditorialHTMLConverter.stripLongDashes(next.title)
        next.excerpt = EditorialHTMLConverter.stripLongDashes(next.excerpt)
        compareWith(next, base: before)
    }

    private func applyGenerated(_ gen: AIGeneratedArticle, toDraftId draftId: UUID, sourceURL: String, sourceName: String, remoteOG: String?) {
        guard let idx = draftIndex(for: draftId) else { return }
        drafts[idx].title = gen.headline
        drafts[idx].slug = EditorialHTMLConverter.slugify(gen.slug.isEmpty ? gen.headline : gen.slug)
        drafts[idx].excerpt = gen.excerpt
        drafts[idx].htmlBody = appendSourceCreditIfNeeded(to: gen.htmlBody, sourceURL: sourceURL, sourceName: sourceName)
        drafts[idx].keyTakeaways = gen.keyTakeaways.joined(separator: "\n")
        drafts[idx].spotlightFact = gen.spotlightFact
        drafts[idx].metaDescription = gen.metaDescription
        let cleanedEndSummary = EditorialHTMLConverter.sanitizeEndSummary(gen.endSummary)
        if !cleanedEndSummary.isEmpty {
            drafts[idx].endSummary = cleanedEndSummary
        }
        drafts[idx].sourceURL = sourceURL
        drafts[idx].sourceName = sourceName
        drafts[idx].aiProviderUsed = selectedModel
        drafts[idx].status = drafts[idx].remoteWPId == nil ? .aiDraft : drafts[idx].status
        if drafts[idx].featuredImageAlt.isEmpty { drafts[idx].featuredImageAlt = gen.imageAltText }
        if (featuredImageStrategy == .autoWaterfall || featuredImageStrategy == .sourceOnly),
           drafts[idx].remoteFeaturedImageURL == nil,
           let remoteOG, !remoteOG.isEmpty {
            drafts[idx].remoteFeaturedImageURL = remoteOG
            drafts[idx].featuredImageOrigin = "Source Article"
        }
        if let cat = categories.first(where: { $0.name.localizedCaseInsensitiveCompare(gen.suggestedCategory) == .orderedSame || $0.slug.localizedCaseInsensitiveCompare(gen.suggestedCategory) == .orderedSame }) {
            drafts[idx].categoryIds = [cat.id]
        }
        drafts[idx].updatedAt = Date()
        triggerEditorRevision += 1
        saveStateImmediately()
    }

    /// Appends a clean, idempotent editorial Source link at the bottom of articles drafted from a source URL.
    private func appendSourceCreditIfNeeded(to htmlBody: String, sourceURL: String, sourceName: String) -> String {
        let trimmed = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), let host = url.host, !host.isEmpty else {
            return htmlBody
        }
        if htmlBody.localizedCaseInsensitiveContains(trimmed) || htmlBody.localizedCaseInsensitiveContains("qp-source-credit") {
            return htmlBody
        }
        let displayLabel = sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? host.replacingOccurrences(of: "www.", with: "")
            : sourceName.replacingOccurrences(of: "www.", with: "")
        let escapedURL = EditorialHTMLConverter.escapeHTML(trimmed)
        let escapedLabel = EditorialHTMLConverter.escapeHTML(displayLabel)
        let creditHTML = "\n<p class=\"qp-source-credit\"><em>Source: <a href=\"\(escapedURL)\" target=\"_blank\" rel=\"noopener\">\(escapedLabel)</a></em></p>"
        return htmlBody + creditHTML
    }

    // MARK: - 3-Tier Smart Featured Image Waterfall (Source → Blog Library → AI Cover)

    public func resolveFeaturedImageWaterfall(
        forDraftId draftId: UUID,
        strategy: FeaturedImageStrategy,
        sourceOGURL: String? = nil
    ) async {
        guard StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) else { return }
        guard strategy != .none, let snapshot = draft(for: draftId) else { return }

        // Tier 1: Source Article Image
        if strategy == .autoWaterfall || strategy == .sourceOnly {
            let candidate = (sourceOGURL ?? snapshot.remoteFeaturedImageURL)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !candidate.isEmpty, candidate.lowercased().hasPrefix("http") {
                mutateDraft(id: draftId, saveImmediately: true) { d in
                    d.remoteFeaturedImageURL = candidate
                    d.featuredImageLocalPath = nil
                    d.featuredMediaId = nil
                    d.featuredImageOrigin = "Source Article"
                }
                return
            }
            if strategy == .sourceOnly { return }
        }

        // Tier 2: Matching Image from Connected WordPress Blog's Media Library
        if strategy == .autoWaterfall || strategy == .blogLibrary, let site = activeSite {
            setBusy("Finding cover image...", step: "Searching \(site.name) media library")
            let catName = categories.first(where: { snapshot.categoryIds.contains($0.id) })?.name
            let pass = currentWPPassword(for: site)
            if let match = await WordPressService.findBestRelatedMedia(
                title: snapshot.title,
                category: catName,
                site: site,
                appPassword: pass.isEmpty ? nil : pass
            ) {
                mutateDraft(id: draftId, saveImmediately: true) { d in
                    d.featuredMediaId = match.id
                    d.remoteFeaturedImageURL = match.sourceURL
                    d.featuredImageLocalPath = nil
                    if d.featuredImageAlt.isEmpty && !match.altText.isEmpty {
                        d.featuredImageAlt = match.altText
                    }
                    d.featuredImageOrigin = "Blog Media Library"
                }
                return
            }
            if strategy == .blogLibrary { return }
        }

        // Tier 3: Generate Unique Editorial Cover Image with AI
        if strategy == .autoWaterfall || strategy == .aiGenerate {
            setBusy("Generating unique cover image...", step: "Creating 16:9 editorial artwork")
            if let result = try? await AIService.generateEditorialCoverImage(
                headline: snapshot.title,
                excerpt: snapshot.excerpt,
                altHint: snapshot.featuredImageAlt,
                preferredProvider: selectedProvider
            ), let savedPath = saveGeneratedCoverImage(result.data, draftId: draftId) {
                mutateDraft(id: draftId, saveImmediately: true) { d in
                    d.featuredImageLocalPath = savedPath
                    d.remoteFeaturedImageURL = nil
                    d.featuredMediaId = nil
                    d.featuredImageOrigin = "AI Generated (\(result.providerLabel))"
                }
            }
        }
    }

    public func generateAICoverForDraft(id draftId: UUID) async {
        guard StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) else {
            activeProUpgradeTopic = .smartCovers
            return
        }
        guard let snapshot = draft(for: draftId) else { return }
        setBusy("Generating unique cover image...", step: "Creating 16:9 editorial artwork with AI")
        defer { clearBusy() }
        do {
            let result = try await AIService.generateEditorialCoverImage(
                headline: snapshot.title.isEmpty ? "Modern editorial story" : snapshot.title,
                excerpt: snapshot.excerpt,
                altHint: snapshot.featuredImageAlt,
                preferredProvider: selectedProvider
            )
            guard let savedPath = saveGeneratedCoverImage(result.data, draftId: draftId) else {
                throw NSError(domain: "QuillPress.Media", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not save generated cover image to disk."])
            }
            mutateDraft(id: draftId, saveImmediately: true) { d in
                d.featuredImageLocalPath = savedPath
                d.remoteFeaturedImageURL = nil
                d.featuredMediaId = nil
                d.featuredImageOrigin = "AI Generated (\(result.providerLabel))"
            }
            showToast("Generated unique cover image via \(result.providerLabel)")
        } catch {
            errorToast = error.localizedDescription
        }
    }

    public func findBlogMediaCoverForDraft(id draftId: UUID) async {
        guard let snapshot = draft(for: draftId) else { return }
        guard let site = activeSite else {
            errorToast = "Connect a WordPress blog first to search its media library."
            return
        }
        setBusy("Searching blog media...", step: "Looking for related photos on \(site.name)")
        defer { clearBusy() }
        let catName = categories.first(where: { snapshot.categoryIds.contains($0.id) })?.name
        let pass = currentWPPassword(for: site)
        if let match = await WordPressService.findBestRelatedMedia(
            title: snapshot.title,
            category: catName,
            site: site,
            appPassword: pass.isEmpty ? nil : pass
        ) {
            applyBlogMediaItem(match, toDraftId: draftId)
            showToast("Matched cover image from \(site.name) media library")
        } else {
            errorToast = "No matching image found in \(site.name) media library. Try browsing all media or generating an AI cover."
        }
    }

    public func fetchSourceImageCoverForDraft(id draftId: UUID) async {
        guard let snapshot = draft(for: draftId), !snapshot.sourceURL.trimmingCharacters(in: .whitespaces).isEmpty else {
            errorToast = "This draft doesn't have a source URL attached."
            return
        }
        setBusy("Fetching source image...", step: "Checking \(snapshot.sourceName)")
        defer { clearBusy() }
        do {
            let extracted = try await StudioExtensionRegistry.shared.provider.extractArticle(from: snapshot.sourceURL)
            if let og = extracted.ogImageURL, !og.isEmpty {
                mutateDraft(id: draftId, saveImmediately: true) { d in
                    d.remoteFeaturedImageURL = og
                    d.featuredImageLocalPath = nil
                    d.featuredMediaId = nil
                    d.featuredImageOrigin = "Source Article"
                }
                showToast("Loaded featured image from source article")
            } else {
                errorToast = "No cover image found on the source page. Try Blog Media Library or AI Cover."
            }
        } catch {
            errorToast = error.localizedDescription
        }
    }

    public func applyBlogMediaItem(_ item: WPMediaItem, toDraftId draftId: UUID) {
        mutateDraft(id: draftId, saveImmediately: true) { d in
            d.featuredMediaId = item.id
            d.remoteFeaturedImageURL = item.sourceURL
            d.featuredImageLocalPath = nil
            if d.featuredImageAlt.isEmpty && !item.altText.isEmpty {
                d.featuredImageAlt = item.altText
            }
            d.featuredImageOrigin = "Blog Media Library"
        }
    }

    public func searchActiveBlogMedia(query: String) async -> [WPMediaItem] {
        guard let site = activeSite else { return [] }
        let pass = currentWPPassword(for: site)
        return await WordPressService.searchMedia(
            query: query,
            site: site,
            appPassword: pass.isEmpty ? nil : pass,
            perPage: 20
        )
    }

    private func saveGeneratedCoverImage(_ rawData: Data, draftId: UUID) -> String? {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport
            .appendingPathComponent("QuillPress", isDirectory: true)
            .appendingPathComponent("GeneratedCovers", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let jpegData = WordPressService.compressToJPEG(data: rawData, maxWidth: 1600) ?? rawData
        let fileURL = dir.appendingPathComponent("\(draftId.uuidString)-\(Int(Date().timeIntervalSince1970)).jpg")
        do {
            try jpegData.write(to: fileURL, options: .atomic)
            return fileURL.path
        } catch {
            return nil
        }
    }

    // MARK: - Live Blog Theme Mirroring

    public func syncActiveBlogTheme(silent: Bool = false) async {
        guard let site = activeSite else { return }
        guard paidTools, !isSyncingBlogTheme else { return }
        isSyncingBlogTheme = true
        defer { isSyncingBlogTheme = false }
        let profile = await WordPressService.fetchBlogThemeProfile(site: site)
        if let idx = sites.firstIndex(where: { $0.id == site.id }) {
            sites[idx].blogTheme = profile
            saveStateImmediately()
            if !silent {
                showToast("Synced live theme styles from \(site.name)")
            }
        }
    }

    public func toggleMirrorBlogTheme() {
        guard StudioExtensionRegistry.shared.has(.liveBlogThemeMirror) else {
            activeProUpgradeTopic = .blogThemeMirror
            return
        }
        mirrorBlogThemeInEditor.toggle()
        saveStateImmediately()
        if mirrorBlogThemeInEditor, let site = activeSite, site.blogTheme == nil {
            Task { await syncActiveBlogTheme(silent: false) }
        }
    }

    // MARK: - Inshorts 60-Word End-of-Article Summary (Available in Both Core & Pro)

    public func toggleEndSummary(for draftId: UUID) {
        mutateDraft(id: draftId, saveImmediately: true) { d in
            d.includeEndSummary.toggle()
            d.updatedAt = Date()
        }
    }

    public func generateInshortsSummary(for draftId: UUID) async {
        guard let snapshot = draft(for: draftId) else { return }
        guard snapshot.wordCount >= 25 else {
            errorToast = "Write at least a short paragraph first so AI can generate a 60-word summary."
            return
        }
        setBusy("Writing 60-word summary...", step: "\(selectedModel) is distilling an Inshorts summary")
        defer { clearBusy() }
        do {
            let summary = try await AIService.generateInshortsSummary(
                title: snapshot.title,
                htmlBody: snapshot.htmlBody,
                config: currentAIConfig(overrideGrounding: false)
            )
            mutateDraft(id: draftId, saveImmediately: true) { d in
                d.endSummary = summary
                d.includeEndSummary = true
                d.updatedAt = Date()
            }
            let wc = summary.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
            showToast("Generated \(wc)-word Inshorts summary")
        } catch {
            errorToast = error.localizedDescription
        }
    }

    // MARK: - AI Short Summary Block Inserter

    public func generateAIShortSummaryHTML(for draftId: UUID) async -> String? {
        guard StudioExtensionRegistry.shared.has(.aiEditorialAutomations) else {
            activeProUpgradeTopic = .aiAutomations
            return nil
        }
        guard let snapshot = draft(for: draftId) else { return nil }
        guard snapshot.wordCount >= 30 else {
            errorToast = "Write a few sentences first so AI can summarize your article."
            return nil
        }
        setBusy("Writing short summary...", step: "\(selectedModel) is distilling your story into a TL;DR box")
        defer { clearBusy() }
        do {
            let res = try await AIService.generateShortSummary(
                title: snapshot.title,
                htmlBody: snapshot.htmlBody,
                config: currentAIConfig(overrideGrounding: false)
            )
            // Also populate Key Takeaways metadata if empty (boosts AEO score immediately!)
            if snapshot.keyTakeaways.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !res.bullets.isEmpty {
                mutateDraft(id: draftId, saveImmediately: false) { d in
                    d.keyTakeaways = res.bullets.joined(separator: "\n")
                }
            }
            let bulletsHTML = res.bullets.isEmpty
                ? ""
                : "<ul>" + res.bullets.map { "<li>\(EditorialHTMLConverter.escapeHTML($0))</li>" }.joined() + "</ul>"
            let html = """
            <div class="qp-summary-box" data-qp-block="summary"><div class="qp-block-label">TL;DR &middot; SHORT SUMMARY</div><p>\(EditorialHTMLConverter.escapeHTML(res.summary))</p>\(bulletsHTML)</div>
            """
            showToast("Inserted AI Short Summary box")
            return html
        } catch {
            errorToast = error.localizedDescription
            return nil
        }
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
        guard !isSyncing, !isBusy, blocked == nil else { return }
        guard let site = activeSite else { return }
        let pass = currentWPPassword(for: site)
        guard !pass.isEmpty else { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            async let catsTask = WordPressService.fetchCategories(site: site)
            async let postsTask = WordPressService.fetchPosts(site: site, appPassword: pass)
            let (cats, remotePosts) = try await (catsTask, postsTask)
            categoriesBySite[site.id.uuidString] = cats
            if paidTools && mirrorBlogThemeInEditor { await syncActiveBlogTheme(silent: true) }

            for post in remotePosts { mergeRemote(post) }
            if activeSiteId == site.id && selectedDraftId == nil { selectedDraftId = activeDraftsList.first?.id }
            saveStateImmediately()
        } catch {
            errorToast = error.localizedDescription
        }
    }

    func publishSelectedDraft(targetWPStatus: String, scheduledDate: Date?) async {
        guard let targetId = selectedDraftId else { return }
        await publishDraft(id: targetId, targetWPStatus: targetWPStatus, scheduledDate: scheduledDate)
    }

    func publishDraft(id draftId: UUID, targetWPStatus: String, scheduledDate: Date?) async {
        guard !isBusy, !isSyncing, blocked == nil, let idx = draftIndex(for: draftId),
              let site = activeSite else { errorToast = "Connect a blog and wait for sync to finish."; return }
        let pass = currentWPPassword(for: site)
        guard !pass.isEmpty else { errorToast = "Sign in first."; return }
        let snapshot: ArticleDraft
        do {
            snapshot = try drafts[idx].bound(to: site.id)
            guard conflicts[draftId] == nil, snapshot.outcomeUnknown != true else {
                throw StudioError("Compare the WordPress copy or resolve an uncertain upload in Library first.")
            }
            if ["publish","future","private"].contains(targetWPStatus), ["For review","Changes requested"].contains(snapshot.stage ?? "") {
                throw StudioError("This story is awaiting editorial approval. Save as a draft or submit it for review.")
            }
            guard reviewedImage(snapshot) else { throw StudioError("Review the source image or leave it out before sending.") }
            try snapshot.validateBody()
            guard targetWPStatus != "future" || (scheduledDate ?? .distantPast) > Date() else { throw StudioError("Choose a future time.") }
            checkpoint(snapshot, force: true)
            drafts[idx] = snapshot
            saveStateImmediately()
            guard !saveFailed else { return }
        } catch { errorToast = error.localizedDescription; return }

        let verb: String
        switch targetWPStatus {
        case "private": verb = "Publishing privately on \(site.name)…"
        case "publish": verb = "Publishing live to \(site.name)..."
        case "future": verb = "Scheduling on \(site.name)..."
        case "pending": verb = "Submitting for review on \(site.name)..."
        default: verb = "Saving draft to \(site.name)..."
        }
        setBusy(verb, step: "Uploading images & Gutenberg blocks")
        defer { clearBusy() }

        do {
            let result = try await WordPressService.publishOrUpdatePost(
                draft: snapshot,
                targetWPStatus: targetWPStatus,
                scheduledDate: scheduledDate,
                site: site,
                appPassword: pass,
                includeCustomEditorialMeta: StudioExtensionRegistry.shared.has(.customEditorialMeta)
            )
            if let idx = draftIndex(for: draftId) {
                let untouched = drafts[idx].fingerprint == snapshot.fingerprint
                var sent = snapshot
                sent.htmlBody = result.resolvedHTML
                let serverBody = result.serverBody.map { ArticleDraft.splitCredit($0).body }
                if let raw = serverBody, raw.contains("<!-- wp:") {
                    sent.htmlBody = raw
                    sent.includeEndSummary = false
                }
                sent.slug = result.slug
                sent.featuredMediaId = result.featuredMediaId
                sent.clearRemoteCover = nil
                reviewedImages[draftId] = nil
                if untouched { drafts[idx] = sent; triggerEditorRevision += 1 }
                drafts[idx].remoteWPId = result.postId
                drafts[idx].publishedURL = result.link
                drafts[idx].status = ArticleDraft.status(for: result.status)
                drafts[idx].scheduledDate = result.status == "future" ? result.date : nil
                drafts[idx].remoteRevision = result.remoteRevision
                if !untouched, sent.htmlBody != result.resolvedHTML {
                    // Retain edits made during the network request and require comparison on sync.
                    drafts[idx].remoteRevision = nil
                }
                drafts[idx].originalBody = serverBody
                drafts[idx].originalEditorBody = sent.htmlBody
                drafts[idx].syncedHash = sent.fingerprint
                drafts[idx].queued = nil
                drafts[idx].outcomeUnknown = nil
                drafts[idx].updatedAt = Date()
            }
            showPublishSheet = false
            saveStateImmediately()
            if saveFailed { errorToast = "WordPress accepted this post but the local save failed. Save before quitting."; return }
            showToast("WordPress · \(site.name) · \(result.status)", actionURL: URL(string: result.link))
            if !result.metaSaved { errorToast = "WordPress did not confirm all SEO or custom metadata." }
        } catch let error as UncertainPost {
            mutateDraft(id: draftId, saveImmediately: true) { $0.outcomeUnknown = true }
            errorToast = error.localizedDescription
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
