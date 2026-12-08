import SwiftUI

public struct SettingsView: View {
    @Bindable var state: AppState
    @State private var apiKeyDraft = ""
    @State private var newFeedName = ""
    @State private var newFeedURL = ""
    @State private var newFeedCat = "Technology"

    public init(state: AppState) {
        self.state = state
    }

    private var palette: EditorialPalette { state.palette }

    public var body: some View {
        TabView {
            blogsTab
                .tabItem { Label("Blogs", systemImage: "globe") }
            aiModelsTab
                .tabItem { Label("AI & OAuth", systemImage: "sparkles") }
            appearanceTab
                .tabItem { Label("Studio & Voice", systemImage: "paintpalette") }
            if StudioExtensionRegistry.shared.has(.newsWireDiscovery) {
                feedsTab
                    .tabItem { Label("RSS Feeds", systemImage: "antenna.radiowaves.left.and.right") }
            }
            if let proTab = StudioExtensionRegistry.shared.provider.makeLicenseSettingsTab(state: state) {
                proTab
                    .tabItem { Label("Pro License", systemImage: "star.circle") }
            }
        }
        .frame(width: 640, height: 480)
        .preferredColorScheme(state.studioTheme.colorScheme)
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
                    Text("Each blog stores its own author session safely in macOS Keychain.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("+ Add Blog") { state.showAddBlogSheet = true }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
            }

            if state.sites.isEmpty {
                ContentUnavailableView("No Blogs Connected", systemImage: "globe", description: Text("Click + Add Blog to connect any WordPress site."))
            } else {
                List {
                    ForEach(state.sites) { site in
                        HStack(spacing: 12) {
                            SiteFaviconView(iconURL: site.iconURL, fallbackName: site.name, accent: palette.accent, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(site.name).font(.headline)
                                    if state.activeSite?.id == site.id {
                                        Text("Active")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(palette.accentSoft)
                                            .foregroundStyle(palette.accent)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text("\(site.normalizedBaseURL) · Signed in as \(site.authorDisplayName.isEmpty ? site.username : site.authorDisplayName)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if state.activeSite?.id != site.id {
                                Button("Switch") { state.switchActiveSite(site) }
                            }
                            Button(role: .destructive) {
                                state.removeSite(site)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
        .padding(20)
    }

    // MARK: - AI Models & OAuth Tab

    private var aiModelsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Picker("Provider", selection: $state.selectedProvider) {
                        ForEach(AIProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .onChange(of: state.selectedProvider) { _, newProvider in
                        apiKeyDraft = KeychainHelper.read(account: newProvider.apiKeyKeychainAccount)
                        let models = state.availableModels(for: newProvider)
                        if !models.contains(state.selectedModel) {
                            state.selectedModel = newProvider.defaultModel
                        }
                        state.saveState()
                    }
                }

                HStack {
                    Picker("Model", selection: $state.selectedModel) {
                        ForEach(state.availableModels(for: state.selectedProvider), id: \.self) { m in
                            Text(m).tag(m)
                        }
                    }
                    .onChange(of: state.selectedModel) { _, _ in state.saveState() }

                    Button("Refresh Live Models") {
                        Task { await state.refreshLiveAIModels() }
                    }
                }

                if state.selectedProvider == .ollama {
                    TextField("Ollama Base URL", text: $state.ollamaBaseURL)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: state.ollamaBaseURL) { _, _ in state.saveState() }
                } else {
                    Picker("Authentication", selection: Binding(
                        get: { state.activeAuthMode },
                        set: { state.activeAuthMode = $0 }
                    )) {
                        ForEach(AIAuthMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if state.activeAuthMode == .apiKey {
                        HStack {
                            SecureField("Paste \(state.selectedProvider.rawValue) API Key", text: $apiKeyDraft)
                                .textFieldStyle(.roundedBorder)
                            Button("Save Key") {
                                KeychainHelper.save(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines), account: state.selectedProvider.apiKeyKeychainAccount)
                                state.showToast("Saved \(state.selectedProvider.rawValue) API key to Keychain")
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                        }
                    } else {
                        let oauthBinding = Binding<OAuthProviderSettings>(
                            get: { state.oauthSettings(for: state.selectedProvider) },
                            set: { state.updateOAuthSettings($0, for: state.selectedProvider) }
                        )
                        Text(state.selectedProvider.oauthHelperText)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if state.selectedProvider != .openrouter {
                            TextField("OAuth Client ID", text: oauthBinding.clientId)
                                .textFieldStyle(.roundedBorder)
                            SecureField("OAuth Client Secret (optional for PKCE)", text: oauthBinding.clientSecret)
                                .textFieldStyle(.roundedBorder)
                        }

                        HStack {
                            if state.isOAuthConnected(for: state.selectedProvider) {
                                Label("Connected via OAuth 2.0", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(palette.sage)
                                Spacer()
                                Button("Disconnect") { state.disconnectOAuthForSelectedProvider() }
                            } else {
                                Button("Sign In with \(state.selectedProvider.rawValue) →") {
                                    Task { await state.connectOAuthForSelectedProvider() }
                                }
                                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                            }
                        }
                    }
                }

                if state.selectedProvider == .gemini {
                    Toggle("Enable Google Search Grounding for topic-only briefs (automatically disabled when reading a source URL)", isOn: $state.useWebGrounding)
                        .font(.caption)
                        .onChange(of: state.useWebGrounding) { _, _ in state.saveState() }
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
                    HStack(spacing: 12) {
                        ForEach(StudioTheme.allCases) { t in
                            Button {
                                state.setTheme(t)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    RoundedRectangle(cornerRadius: 8)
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
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(state.studioTheme == t ? palette.accent : t.palette.hairline, lineWidth: state.studioTheme == t ? 2 : 1))
                                    Text(t.rawValue).font(.caption.bold())
                                    Text(t.tagline).font(.caption2).foregroundStyle(.secondary)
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
                        Spacer()
                        Button("Reset Default") {
                            state.houseStylePrompt = AIService.defaultHouseStyle
                            state.saveState()
                        }
                        .font(.caption)
                    }
                    TextEditor(text: $state.houseStylePrompt)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(height: 175)
                        .padding(6)
                        .background(palette.cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.hairline))
                        .onChange(of: state.houseStylePrompt) { _, _ in state.saveState() }
                }
            }
            .padding(22)
        }
    }

    // MARK: - RSS Feeds Tab

    private var feedsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Feed Name", text: $newFeedName).textFieldStyle(.roundedBorder)
                TextField("https://site.com/feed/", text: $newFeedURL).textFieldStyle(.roundedBorder)
                Button("Add") {
                    guard !newFeedName.isEmpty && !newFeedURL.isEmpty else { return }
                    state.rssFeeds.append(RSSFeedSource(name: newFeedName, url: newFeedURL, categoryHint: newFeedCat))
                    newFeedName = ""; newFeedURL = ""
                    state.saveState()
                }
            }
            List {
                ForEach($state.rssFeeds) { $feed in
                    HStack {
                        Toggle("", isOn: $feed.enabled)
                            .labelsHidden()
                            .onChange(of: feed.enabled) { _, _ in state.saveState() }
                        VStack(alignment: .leading) {
                            Text(feed.name).font(.headline)
                            Text(feed.url).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            state.rssFeeds.removeAll { $0.id == feed.id }
                            state.saveState()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .listStyle(.inset)
        }
        .padding(20)
    }
}
