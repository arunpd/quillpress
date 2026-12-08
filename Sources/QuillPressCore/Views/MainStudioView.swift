import SwiftUI

/// Flagship Craft / Ulysses-inspired Editorial Workspace with Focus Mode, Multi-Blog Switcher & Rich Story Cards
public struct MainStudioView: View {
    @Bindable var state: AppState
    @State private var hoveredDraftId: UUID? = nil
    @State private var hoveredSection: SidebarSection? = nil
    @State private var showBlogSwitcher = false
    @State private var blogSwitcherHover = false

    public init(state: AppState) {
        self.state = state
    }

    private var palette: EditorialPalette { state.palette }
    private var ext: StudioExtensionRegistry { StudioExtensionRegistry.shared }

    public var body: some View {
        ZStack {
            if state.sites.isEmpty && state.drafts.isEmpty && state.selectedSection != .wire {
                welcomeStudioView
                    .ignoresSafeArea(.container, edges: .top)
            } else {
                HStack(spacing: 0) {
                    if !state.isFocusMode {
                        editorialSidebar
                            .frame(width: 228)
                            .transition(.move(edge: .leading))
                        Rectangle().fill(palette.hairline).frame(width: 1)
                    }

                    if state.selectedSection == .wire {
                        if let wireView = ext.provider.makeDiscoveryWireView(state: state) {
                            wireView
                        } else {
                            ProWirePreviewView(state: state)
                        }
                    } else {
                        if !state.isFocusMode {
                            storyListColumn
                                .frame(width: 288)
                                .transition(.move(edge: .leading))
                            Rectangle().fill(palette.hairline).frame(width: 1)
                        }

                        if let draftId = state.selectedDraftId, state.draftIndex(for: draftId) != nil {
                            EditorStudioView(state: state, draftId: draftId)
                        } else {
                            emptyCanvasState
                        }
                    }
                }
                .ignoresSafeArea(.container, edges: .top)
            }

            // Floating Status / Progress / Error Toasts
            floatingToasts

            // Raycast / Linear-style ⌘K Command Palette
            if state.showCommandPalette {
                CommandPaletteView(state: state)
                    .transition(.opacity)
            }
        }
        .background(palette.canvasBg)
        .preferredColorScheme(state.studioTheme.colorScheme)
        .sheet(isPresented: $state.showAddBlogSheet) {
            AddBlogSheetView(state: state)
        }
        .sheet(isPresented: Binding(
            get: { state.showPublishSheet && state.selectedDraftId != nil && state.selectedDraft != nil },
            set: { state.showPublishSheet = $0 }
        )) {
            if let draftId = state.selectedDraftId {
                PublishSheetView(state: state, draftId: draftId)
            }
        }
        .sheet(isPresented: $state.showBriefGeneratorSheet) {
            BriefGeneratorSheetView(state: state)
        }
        .sheet(item: $state.activeProUpgradeTopic) { topic in
            ProUpgradeSheetView(state: state, topic: topic)
        }
        .sheet(isPresented: $state.showUpdateSheet) {
            UpdateSheetView(state: state)
        }
    }

    // MARK: - Editorial Sidebar

    private var editorialSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Multi-Blog Switcher Header (clears macOS traffic lights cleanly)
            blogSwitcherHeader
                .padding(.horizontal, 14)
                .padding(.top, 40)
                .padding(.bottom, 12)

            // Primary "New Story" Button
            Button {
                state.createNewStory()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 13, weight: .semibold))
                    Text("New Story")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text("⌘N")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(palette.accentFill)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.bottom, 16)

            // Sections
            VStack(spacing: 3) {
                sidebarNavRow(.drafts, count: state.activeDraftsList.count)
                if ext.has(.newsWireDiscovery) {
                    sidebarNavRow(.wire, count: state.freshWireItems.count)
                } else if state.showProFeaturePreviews {
                    sidebarProPreviewRow(.wire)
                }
                sidebarNavRow(.scheduled, count: state.scheduledDrafts.count)
                sidebarNavRow(.published, count: state.publishedDrafts.count)
            }
            .padding(.horizontal, 10)

            Spacer()

            if let update = state.availableUpdate, update.updateAvailable {
                Button {
                    state.showUpdateSheet = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.sage)
                        Text("Update v\(update.latestVersion)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(palette.inkMuted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(palette.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.sage.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Footer: Active AI Model Badge, Edition Pill & Preferences
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(ext.edition.badgeLabel.uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(ext.isPro ? palette.accent : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(ext.isPro ? palette.accentSoft : palette.elevatedBg)
                        .clipShape(Capsule())
                    Spacer()
                    if !ext.isPro && state.showProFeaturePreviews {
                        Button {
                            state.activeProUpgradeTopic = .upgrade
                        } label: {
                            Text("Upgrade ✦")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(palette.accentSoft)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("Explore QuillPress Pro or paste a license key")
                    }
                }
                HStack(spacing: 7) {
                    Circle()
                        .fill(state.hasAICredentialsConfigured() ? palette.sage : palette.amber)
                        .frame(width: 7, height: 7)
                    Text(state.selectedModel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer()
                    SettingsLink {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Preferences (⌘,)")
                }

                if let site = state.activeSite {
                    HStack(spacing: 6) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkMuted)
                        Text(site.authorDisplayName.isEmpty ? site.username : site.authorDisplayName)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            Task { await state.syncWordPress() }
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkMuted)
                                .rotationEffect(.degrees(state.isSyncing ? 360 : 0))
                                .animation(state.isSyncing ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: state.isSyncing)
                        }
                        .buttonStyle(.plain)
                        .help("Sync posts & categories")
                    }
                }
            }
            .padding(14)
        }
        .background(palette.sidebarBg)
    }

    /// Custom SwiftUI Button + Popover switcher (never flattened by AppKit NSPopUpButton)
    private var blogSwitcherHeader: some View {
        Button {
            showBlogSwitcher.toggle()
        } label: {
            HStack(spacing: 9) {
                SiteFaviconView(
                    iconURL: state.activeSite?.iconURL,
                    fallbackName: state.activeSite?.name ?? "Q",
                    accent: palette.accentFill,
                    size: 28
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.activeSite?.name ?? "QuillPress")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(state.activeSite?.hostLabel ?? "Add a WordPress blog")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkMuted)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(blogSwitcherHover ? palette.cardBg : palette.cardBg.opacity(0.75))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(blogSwitcherHover ? palette.accent.opacity(0.35) : palette.hairline, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { blogSwitcherHover = $0 }
        .popover(isPresented: $showBlogSwitcher, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                if !state.sites.isEmpty {
                    Text("CONNECTED BLOGS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(palette.inkMuted)
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .padding(.bottom, 2)

                    ForEach(state.sites) { site in
                        let isCurrent = state.activeSite?.id == site.id
                        Button {
                            showBlogSwitcher = false
                            state.switchActiveSite(site)
                        } label: {
                            HStack(spacing: 9) {
                                SiteFaviconView(iconURL: site.iconURL, fallbackName: site.name, accent: palette.accentFill, size: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(site.name)
                                        .font(.system(size: 12.5, weight: isCurrent ? .semibold : .medium))
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                    Text(site.hostLabel)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(palette.inkMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if isCurrent {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(palette.accent)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(isCurrent ? palette.accentSoft : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 1)
                        .padding(.vertical, 4)
                }

                Button {
                    showBlogSwitcher = false
                    state.showAddBlogSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.accent)
                        Text("Connect WordPress Blog…")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(8)
            .frame(width: 248)
            .background(palette.cardBg)
            .preferredColorScheme(state.studioTheme.colorScheme)
        }
    }

    private func sidebarProPreviewRow(_ section: SidebarSection) -> some View {
        let active = state.selectedSection == section
        let hovered = hoveredSection == section
        return Button {
            state.selectedSection = section
        } label: {
            HStack(spacing: 9) {
                Image(systemName: section.icon)
                    .font(.system(size: 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? palette.accent : palette.inkSecondary)
                    .frame(width: 18)
                Text(section.rawValue)
                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                Spacer()
                Text("PRO")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(palette.accentSoft)
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? palette.cardBg : (hovered ? palette.elevatedBg.opacity(0.65) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(active ? palette.hairline : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveredSection = $0 ? section : (hoveredSection == section ? nil : hoveredSection) }
    }

    private func sidebarNavRow(_ section: SidebarSection, count: Int) -> some View {
        let active = state.selectedSection == section
        let hovered = hoveredSection == section
        return Button {
            state.selectedSection = section
            if section != .wire {
                let list = draftsForSection(section)
                if state.selectedDraftId == nil || !list.contains(where: { $0.id == state.selectedDraftId }) {
                    state.selectedDraftId = list.first?.id
                }
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: section.icon)
                    .font(.system(size: 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? palette.accent : palette.inkSecondary)
                    .frame(width: 18)
                Text(section.rawValue)
                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                Spacer()
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(active ? palette.accent : palette.inkMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(active ? palette.accentSoft : palette.elevatedBg.opacity(0.7))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? palette.cardBg : (hovered ? palette.elevatedBg.opacity(0.65) : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(active ? palette.hairline : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveredSection = $0 ? section : nil }
    }

    // MARK: - Rich Story Card List

    private var storyListColumn: some View {
        let items = draftsForSection(state.selectedSection)
        return VStack(spacing: 0) {
            // Unified 52pt header matching studioTopBar hairline to the exact pixel
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkMuted)
                TextField("Search \(state.selectedSection.rawValue.lowercased())…", text: $state.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.inkPrimary)
                if !state.searchText.isEmpty {
                    Button { state.searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(palette.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
            .padding(.horizontal, 12)
            .frame(height: 52)

            Rectangle().fill(palette.hairline).frame(height: 1)

            if items.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: state.selectedSection.icon)
                        .font(.system(size: 26))
                        .foregroundStyle(palette.inkMuted.opacity(0.7))
                    Text("No \(state.selectedSection.rawValue.lowercased()) yet")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.inkSecondary)
                    if state.selectedSection == .drafts {
                        Button("Start a Story") { state.createNewStory() }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                            .padding(.top, 4)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(items) { item in
                            storyCardRow(item)
                        }
                    }
                    .padding(10)
                }
            }
        }
        .background(palette.listBg)
    }

    private func storyCardRow(_ item: ArticleDraft) -> some View {
        let selected = state.selectedDraftId == item.id
        return Button {
            state.selectedDraftId = item.id
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title.isEmpty ? "Untitled Story" : item.title)
                            .font(.system(size: 14, weight: .semibold, design: .serif))
                            .foregroundStyle(item.title.isEmpty ? palette.inkMuted : palette.inkPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        let snippet = item.excerpt.isEmpty ? item.plainText : item.excerpt
                        if !snippet.isEmpty {
                            Text(snippet)
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 2)

                    if let local = item.featuredImageLocalPath, let nsImg = NSImage(contentsOfFile: local) {
                        Image(nsImage: nsImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    } else if let remote = item.remoteFeaturedImageURL, let u = URL(string: remote) {
                        AsyncImage(url: u) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                palette.elevatedBg
                            }
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor(for: item.status))
                        .frame(width: 6, height: 6)
                    Text(item.status.shortLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkMuted)
                    Text("·").foregroundStyle(palette.inkMuted)
                    Text("\(item.wordCount)w")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkMuted)
                    Spacer()
                    if hoveredDraftId == item.id {
                        HStack(spacing: 6) {
                            Button { state.duplicateDraft(item) } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                            .help("Duplicate")
                            Button { state.deleteDraft(item) } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.accent)
                            }
                            .buttonStyle(.plain)
                            .help("Delete draft")
                        }
                    } else {
                        Text(item.updatedAt, style: .relative)
                            .font(.system(size: 10))
                            .foregroundStyle(palette.inkMuted)
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? palette.cardBg : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(selected ? palette.accent.opacity(0.45) : (hoveredDraftId == item.id ? palette.hairline : Color.clear), lineWidth: selected ? 1.25 : 1)
            )
            .shadow(color: selected ? .black.opacity(0.05) : .clear, radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .onHover { hoveredDraftId = $0 ? item.id : nil }
    }

    // MARK: - Empty States & Welcome Onboarding

    private var emptyCanvasState: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 38))
                .foregroundStyle(palette.accent.opacity(0.75))
            Text("A calm desk for your next story")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(palette.inkPrimary)
            Text("Start a fresh visual draft, turn any news URL into a human-written article, or press ⌘K to jump anywhere.")
                .font(.system(size: 13.5))
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            HStack(spacing: 12) {
                Button { state.createNewStory() } label: {
                    Label("New Story", systemImage: "square.and.pencil")
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))

                Button { state.showBriefGeneratorSheet = true } label: {
                    Label("Draft with AI", systemImage: "sparkles")
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasBg)
    }

    private var welcomeStudioView: some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [palette.accentFill, Color(hex: 0x8F2318)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 78, height: 78)
                    .shadow(color: palette.accentFill.opacity(0.32), radius: 18, y: 8)
                Text("Q")
                    .font(.system(size: 44, weight: .bold, design: .serif))
                    .foregroundStyle(Color(hex: 0xFAF8F4))
            }

            VStack(spacing: 8) {
                Text(ext.isPro ? "Welcome to QuillPress Pro" : "Welcome to QuillPress")
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Text(ext.isPro
                     ? "The native macOS editorial studio for WordPress.\nVisual WYSIWYG writing, inline AI editing, and 1-click Gutenberg publishing."
                     : "The open-source editorial writing studio for WordPress.\nVisual WYSIWYG writing, multi-model AI drafting, and 1-click Gutenberg publishing.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 580)
            }

            HStack(spacing: 12) {
                welcomeFeaturePill("Visual WYSIWYG", icon: "doc.richtext")
                welcomeFeaturePill(ext.has(.inlineAICopilot) ? "Inline AI Copilot" : "Multi-Model AI", icon: "sparkles")
                welcomeFeaturePill("Any WordPress Blog", icon: "globe")
                welcomeFeaturePill(ext.isPro ? "Pro Studio" : "100% Open Source", icon: ext.isPro ? "star.circle" : "lock.open")
            }

            HStack(spacing: 12) {
                Button {
                    state.showAddBlogSheet = true
                } label: {
                    Label("Connect Your WordPress Blog", systemImage: "plus.circle.fill")
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))

                Button {
                    state.createNewStory()
                } label: {
                    Text("Start Writing Offline")
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
            }
            .padding(.top, 6)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasBg)
    }

    private func welcomeFeaturePill(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(palette.sidebarBg)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(palette.hairline, lineWidth: 1))
    }

    // MARK: - Floating Toasts & Live Progress

    private var floatingToasts: some View {
        VStack {
            Spacer()
            if state.isBusy {
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.busyMessage)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        if !state.busyStepLabel.isEmpty {
                            Text(state.busyStepLabel)
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(palette.cardBg)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(palette.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .padding(.bottom, 20)
            } else if let err = state.errorToast {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(palette.accent)
                    Text(err)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                    Button { state.errorToast = nil } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(palette.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.accent.opacity(0.5), lineWidth: 1))
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .padding(.bottom, 20)
            } else if let msg = state.toastMessage {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(palette.sage)
                    Text(msg)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                    if let url = state.toastActionURL {
                        Link("Open Live Post ↗", destination: url)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accent)
                    }
                    Button {
                        state.toastMessage = nil
                        state.toastActionURL = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(palette.cardBg)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(palette.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .padding(.bottom, 20)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.isBusy)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.toastMessage)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.errorToast)
    }

    private func draftsForSection(_ section: SidebarSection) -> [ArticleDraft] {
        switch section {
        case .drafts: return state.activeDraftsList
        case .scheduled: return state.scheduledDrafts
        case .published: return state.publishedDrafts
        case .wire: return []
        }
    }

    private func dotColor(for status: DraftStatus) -> Color {
        switch status {
        case .published: return palette.sage
        case .scheduled: return .blue
        case .pendingReview: return palette.amber
        case .aiDraft: return palette.accent
        default: return palette.inkMuted
        }
    }
}
