import SwiftUI

public struct SettingsView: View {
    private enum SettingsTab: String, Identifiable, Hashable {
        case blogs = "Blogs"
        case ai = "AI & OAuth"
        case studio = "Studio & Voice"
        case feeds = "RSS Feeds"
        case license = "Pro License"

        var id: String { rawValue }

        func title(isPro: Bool) -> String {
            if self == .license && !isPro {
                return "Upgrade to Pro"
            }
            return rawValue
        }

        var icon: String {
            switch self {
            case .blogs: return "globe"
            case .ai: return "sparkles"
            case .studio: return "paintpalette"
            case .feeds: return "antenna.radiowaves.left.and.right"
            case .license: return "star.circle"
            }
        }
    }

    @Bindable var state: AppState
    @State private var selectedTab: SettingsTab = .blogs
    @State private var apiKeyDraft = ""
    @State private var newFeedName = ""
    @State private var newFeedURL = ""
    @State private var newFeedCat = "Technology"
    @State private var showLocalAddBlogSheet = false
    @State private var aiStatusMessage: String? = nil

    public init(state: AppState) {
        self.state = state
    }

    private var palette: EditorialPalette { state.palette }

    private var availableTabs: [SettingsTab] {
        var tabs: [SettingsTab] = [.blogs, .ai, .studio]
        if StudioExtensionRegistry.shared.has(.newsWireDiscovery) {
            tabs.append(.feeds)
        }
        tabs.append(.license)
        return tabs
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Custom Editorial Preferences Tab Bar (100% legible in Paper, Studio, and Midnight)
            HStack(spacing: 6) {
                ForEach(availableTabs) { tab in
                    let active = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 12, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? palette.accent : palette.inkSecondary)
                            Text(tab.title(isPro: StudioExtensionRegistry.shared.isPro))
                                .font(.system(size: 12, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(active ? palette.cardBg : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(active ? palette.hairline : Color.clear, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Active Tab Content
            Group {
                switch selectedTab {
                case .blogs:
                    blogsTab
                case .ai:
                    aiModelsTab
                case .studio:
                    appearanceTab
                case .feeds:
                    feedsTab
                case .license:
                    if let proTab = StudioExtensionRegistry.shared.provider.makeLicenseSettingsTab(state: state) {
                        proTab
                    } else {
                        CoreProUpgradeTabView(state: state)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasBg)
        }
        .frame(width: 660, height: 510)
        .background(palette.canvasBg)
        .preferredColorScheme(state.studioTheme.colorScheme)
        .sheet(isPresented: $showLocalAddBlogSheet) {
            AddBlogSheetView(state: state)
        }
        .onAppear {
            apiKeyDraft = KeychainHelper.read(account: state.selectedProvider.apiKeyKeychainAccount)
        }
    }

    // MARK: - Blogs Tab

    private var blogsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connected WordPress Blogs")
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("Each blog stores its own author session safely in macOS Keychain.")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                Button("+ Add Blog") { showLocalAddBlogSheet = true }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
            }

            if state.sites.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "globe")
                        .font(.system(size: 28))
                        .foregroundStyle(palette.inkMuted)
                    Text("No Blogs Connected")
                        .font(.system(size: 15, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("Click + Add Blog to connect any WordPress site.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(state.sites) { site in
                            HStack(spacing: 12) {
                                SiteFaviconView(iconURL: site.iconURL, fallbackName: site.name, accent: palette.accentFill, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(site.name)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(palette.inkPrimary)
                                        if state.activeSite?.id == site.id {
                                            Text("Active")
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(palette.accentSoft)
                                                .foregroundStyle(palette.accent)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text("\(site.normalizedBaseURL) · Signed in as \(site.authorDisplayName.isEmpty ? site.username : site.authorDisplayName)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if state.activeSite?.id != site.id {
                                    Button("Switch") { state.switchActiveSite(site) }
                                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                                }
                                Button {
                                    state.removeSite(site)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.accent)
                                        .frame(width: 28, height: 28)
                                        .background(palette.elevatedBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help("Remove blog")
                            }
                            .padding(12)
                            .background(palette.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(22)
    }

    // MARK: - AI Models & OAuth Tab

    private var aiModelsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Text("Provider")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .frame(width: 68, alignment: .leading)
                    Picker("", selection: $state.selectedProvider) {
                        ForEach(AIProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: state.selectedProvider) { _, newProvider in
                        apiKeyDraft = KeychainHelper.read(account: newProvider.apiKeyKeychainAccount)
                        let models = state.availableModels(for: newProvider)
                        if !models.contains(state.selectedModel) {
                            state.selectedModel = newProvider.defaultModel
                        }
                        aiStatusMessage = nil
                        state.saveStateImmediately()
                    }
                }

                HStack(spacing: 12) {
                    Text("Model")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .frame(width: 68, alignment: .leading)
                    Picker("", selection: $state.selectedModel) {
                        ForEach(state.availableModels(for: state.selectedProvider), id: \.self) { m in
                            Text(m).tag(m)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: state.selectedModel) { _, _ in state.saveStateImmediately() }

                    Button("Refresh Live Models") {
                        Task {
                            await state.refreshLiveAIModels()
                            aiStatusMessage = state.errorToast ?? "Loaded \(state.availableModels(for: state.selectedProvider).count) models for \(state.selectedProvider.rawValue)."
                        }
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                    .disabled(state.isBusy)
                }

                if state.selectedProvider == .ollama {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("OLLAMA BASE URL")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)
                        TextField("http://localhost:11434", text: $state.ollamaBaseURL)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(9)
                            .background(palette.cardBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                            .onChange(of: state.ollamaBaseURL) { _, _ in state.saveState() }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("AUTHENTICATION")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(palette.inkMuted)

                        EditorialSegmentedControl(
                            options: AIAuthMode.allCases,
                            selection: Binding(
                                get: { state.activeAuthMode },
                                set: { state.activeAuthMode = $0 }
                            ),
                            palette: palette
                        ) { $0.rawValue }

                        if state.activeAuthMode == .apiKey {
                            HStack(spacing: 10) {
                                SecureField("Paste \(state.selectedProvider.rawValue) API Key", text: $apiKeyDraft)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.inkPrimary)
                                    .padding(9)
                                    .background(palette.cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                                Button("Save Key") {
                                    let saved = KeychainHelper.save(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines), account: state.selectedProvider.apiKeyKeychainAccount)
                                    state.markAuthChanged()
                                    aiStatusMessage = saved
                                        ? "Saved \(state.selectedProvider.rawValue) API key to macOS Keychain."
                                        : "Could not save API key to macOS Keychain."
                                    if saved { state.showToast("Saved \(state.selectedProvider.rawValue) API key to Keychain") }
                                }
                                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                            }
                        } else {
                            let oauthBinding = Binding<OAuthProviderSettings>(
                                get: { state.oauthSettings(for: state.selectedProvider) },
                                set: { state.updateOAuthSettings($0, for: state.selectedProvider) }
                            )
                            Text(state.selectedProvider.oauthHelperText)
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkSecondary)

                            if state.selectedProvider != .openrouter {
                                TextField("OAuth Client ID", text: oauthBinding.clientId)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.inkPrimary)
                                    .padding(9)
                                    .background(palette.cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                                SecureField("OAuth Client Secret (optional for PKCE)", text: oauthBinding.clientSecret)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.inkPrimary)
                                    .padding(9)
                                    .background(palette.cardBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                            }

                            HStack {
                                let _ = state.authRevision
                                if state.isOAuthConnected(for: state.selectedProvider) {
                                    Label("Connected via OAuth 2.0", systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(palette.sage)
                                    Spacer()
                                    Button("Disconnect") {
                                        state.disconnectOAuthForSelectedProvider()
                                        aiStatusMessage = "Disconnected \(state.selectedProvider.rawValue) OAuth."
                                    }
                                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                                } else {
                                    Button("Sign In with \(state.selectedProvider.rawValue) →") {
                                        Task {
                                            await state.connectOAuthForSelectedProvider()
                                            if state.isOAuthConnected(for: state.selectedProvider) {
                                                aiStatusMessage = "Connected \(state.selectedProvider.rawValue) via OAuth 2.0."
                                            } else if let err = state.errorToast {
                                                aiStatusMessage = err
                                            }
                                        }
                                    }
                                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                                    .disabled(state.isBusy)
                                }
                            }
                        }
                    }
                }

                if state.selectedProvider == .gemini {
                    Toggle("Enable Google Search Grounding for topic-only briefs (automatically disabled when reading a source URL)", isOn: $state.useWebGrounding)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                        .onChange(of: state.useWebGrounding) { _, _ in state.saveState() }
                }

                if let msg = aiStatusMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.sage)
                        Text(msg)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button { aiStatusMessage = nil } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.inkMuted)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(10)
                    .background(palette.sidebarBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                }
            }
            .padding(22)
        }
    }

    // MARK: - Studio & Voice Tab

    private var appearanceTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Editorial Studio Theme")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.inkPrimary)
                    HStack(spacing: 12) {
                        ForEach(StudioTheme.allCases) { t in
                            Button {
                                state.setTheme(t)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(t.palette.canvasBg)
                                        .frame(height: 44)
                                        .overlay(
                                            HStack(spacing: 4) {
                                                RoundedRectangle(cornerRadius: 3).fill(t.palette.sidebarBg).frame(width: 24)
                                                VStack(alignment: .leading, spacing: 3) {
                                                    RoundedRectangle(cornerRadius: 2).fill(t.palette.inkPrimary).frame(width: 48, height: 4)
                                                    RoundedRectangle(cornerRadius: 2).fill(t.palette.inkMuted).frame(width: 70, height: 3)
                                                }
                                                Spacer()
                                            }.padding(6)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(state.studioTheme == t ? palette.accent : t.palette.hairline, lineWidth: state.studioTheme == t ? 2 : 1)
                                        )
                                    Text(t.rawValue)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(t.tagline)
                                        .font(.system(size: 11))
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("House Editorial Style Prompt")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button("Reset Default") {
                            state.houseStylePrompt = AIService.defaultHouseStyle
                            state.saveStateImmediately()
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                    }
                    TextEditor(text: $state.houseStylePrompt)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(height: 185)
                        .padding(8)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        .onChange(of: state.houseStylePrompt) { _, _ in state.saveState() }
                }

                // Software Updates (OTA)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Software Updates (v\(UpdateService.currentAppVersion))")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(palette.inkPrimary)
                        Text(state.lastUpdateCheckNote ?? "Checks wpoid.com automatically for new \(StudioExtensionRegistry.shared.edition.rawValue) releases.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button(state.isCheckingUpdates ? "Checking…" : "Check for Updates") {
                        Task { await state.checkForUpdates(silent: false) }
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                    .disabled(state.isCheckingUpdates)
                }
                .padding(12)
                .background(palette.sidebarBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                if !StudioExtensionRegistry.shared.isPro {
                    Toggle("Show Pro feature previews in sidebar, editor & publish pre-flight", isOn: $state.showProFeaturePreviews)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                        .onChange(of: state.showProFeaturePreviews) { _, enabled in
                            if !enabled && state.selectedSection == .wire {
                                state.selectedSection = .drafts
                            }
                            state.saveStateImmediately()
                        }
                }
            }
            .padding(22)
        }
    }

    // MARK: - RSS Feeds Tab

    private var feedsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                TextField("Feed Name", text: $newFeedName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(9)
                    .background(palette.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                TextField("https://site.com/feed/", text: $newFeedURL)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(9)
                    .background(palette.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                Button("Add") {
                    let name = newFeedName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let url = newFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty && !url.isEmpty else { return }
                    state.rssFeeds.append(RSSFeedSource(name: name, url: url, categoryHint: newFeedCat))
                    newFeedName = ""; newFeedURL = ""
                    state.saveStateImmediately()
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                .disabled(newFeedName.trimmingCharacters(in: .whitespaces).isEmpty || newFeedURL.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach($state.rssFeeds) { $feed in
                        HStack(spacing: 12) {
                            Toggle("", isOn: $feed.enabled)
                                .labelsHidden()
                                .onChange(of: feed.enabled) { _, _ in state.saveState() }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feed.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                                Text(feed.url)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                state.rssFeeds.removeAll { $0.id == feed.id }
                                state.saveStateImmediately()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 28, height: 28)
                                    .background(palette.elevatedBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help("Remove feed")
                        }
                        .padding(11)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                    }
                }
            }
        }
        .padding(22)
    }
}
