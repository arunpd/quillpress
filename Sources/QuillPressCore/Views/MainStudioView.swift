import SwiftUI

/// Flagship Craft / Ulysses-inspired Editorial Workspace with Focus Mode, Multi-Blog Switcher & Rich Story Cards
public struct MainStudioView: View {
    @Bindable var state: AppState
    @State private var hoveredDraftId: UUID? = nil
    @State private var hoveredSection: SidebarSection? = nil
    @State private var showBlogSwitcher = false
    @State private var narrow = false
    @State private var blogSwitcherHover = false

    public init(state: AppState) {
        self.state = state
    }

    private var palette: EditorialPalette { state.palette }
    private var ext: StudioExtensionRegistry { StudioExtensionRegistry.shared }

    public var body: some View {
        let _ = state.licenseRevision
        ZStack {
            if let message = state.blocked {
                VStack(spacing: 20) {
                    Label("Library unavailable", systemImage: "lock.doc").font(.title)
                    Text(message)
                    if let store = state.store {
                        Button("Recover previous save") { state.recoverLibrary() }
                        Button("Show library in Finder") { NSWorkspace.shared.open(store.dir) }
                    }
                }
            } else if state.sites.isEmpty && state.drafts.isEmpty && state.selectedSection != .wire {
                StudioHome(state:state).ignoresSafeArea(.container,edges:.top)
            } else {
                workspace.ignoresSafeArea(.container,edges:.top)
            }

            // Floating Status / Progress / Error Toasts
            floatingToasts

            // Raycast / Linear-style ⌘K Command Palette
            if state.showCommandPalette {
                CommandPaletteView(state: state)
                    .transition(.opacity)
            }
        }
        .tint(palette.accent)
        .onChange(of:state.selectedDraftId,initial:true) { _, id in
            if let id, !state.tabs.contains(id) { state.tabs.append(id) }
        }
        .sheet(item: $state.deskPanel) { panel in DeskView(state: state, panel: panel) }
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

    private var workspace: some View {
        VStack(spacing:0) {
            StudioToolbar(state:state,narrow:narrow)
                .onGeometryChange(for:Bool.self) { $0.size.width <= 1190 } action: { narrow = $0 }
            palette.hairline.frame(height:1)
            GeometryReader { box in
                let wire = state.selectedSection == .wire
                let assistant = !wire && (state.assistantOpen || state.inspectorOpen) && !state.isFocusMode && state.selectedDraft != nil
                let showList = !wire && !state.isFocusMode && state.listVisible
                let listWidth = min(state.listWidth, max(200, box.size.width - (assistant ? 756 : 680)))
                let showNav = !state.isFocusMode && state.sidebarVisible && (!assistant || !showList || box.size.width > 1190 || state.preferNav)
                let navWidth = min(state.sidebarWidth, max(175,box.size.width - (showList ? listWidth : 0) - (assistant ? 788 : 510)))
                HStack(spacing:0) {
                    if showNav {
                        editorialSidebar.frame(width:navWidth)
                        StudioDivider(width:$state.sidebarWidth,bounds:175...290,color:palette.hairline)
                    }
                    if wire {
                        if let view = ext.provider.makeDiscoveryWireView(state:state) { view }
                        else { ProWirePreviewView(state:state) }
                    } else {
                        if showList && !(assistant && showNav && box.size.width <= 1190) {
                            storyListColumn.frame(width:listWidth)
                            StudioDivider(width:$state.listWidth,bounds:200...365,color:palette.hairline)
                        }
                        VStack(spacing:0) {
                            if !state.isFocusMode && state.tabs.count > 1 { StudioTabs(state:state) }
                            if let draft = state.selectedDraft {
                                if state.preview { StoryPreview(state:state,story:draft) }
                                else if draft.protectedBlocks { BlockEditor(state:state,story:draft) }
                                else { EditorStudioView(state:state,draftId:draft.id) }
                            } else { emptyCanvasState }
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                        if assistant {
                            palette.hairline.frame(width:1)
                            if state.inspectorOpen, let draft = state.selectedDraft {
                                StoryInspector(state:state,draftID:draft.id).id(draft.id).frame(width:292)
                            } else {
                                StudioAssistant(state:state).frame(width:278)
                            }
                        }
                    }
                }
            }
        }.background(palette.canvasBg)
    }

    private var editorialSidebar: some View {
        VStack(alignment:.leading,spacing:0) {
            blogSwitcherHeader.padding(.horizontal,12).padding(.vertical,18)
            ScrollView {
                VStack(alignment:.leading,spacing:3) {
                    groupLabel("Stories")
                    nav("All stories","tray.full",state.allStories,state.activeSiteDrafts.count) {
                        state.resetWorkspace(); state.selectedSection = .drafts; state.allStories = true; state.preferNav = false
                        state.selectedDraftId = state.activeSiteDrafts.sorted { $0.updatedAt > $1.updatedAt }.first?.id
                        state.listVisible = true
                    }
                    ForEach([SidebarSection.drafts,.scheduled,.published]) { section in
                        nav(section.rawValue,section.icon,state.selectedSection == section && !state.allStories,draftsForSection(section).count) {
                            state.resetWorkspace(); state.allStories = false; state.selectedSection = section; state.listVisible = true; state.preferNav = false
                            let items = draftsForSection(section)
                            if !items.contains(where: { $0.id == state.selectedDraftId }) { state.selectedDraftId = items.first?.id }
                        }
                    }
                    nav("Trash","trash",false,state.desk.trash.count) { state.showingTrash = true; state.deskPanel = .library }
                    groupLabel("Workspace").padding(.top,19)
                    nav("Library","books.vertical",false) { state.deskPanel = .library }
                    nav("Editing tools","slider.horizontal.3",false) { state.deskPanel = .tools }
                    if state.paidTools {
                        nav("News Wire","antenna.radiowaves.left.and.right",state.selectedSection == .wire,state.freshWireItems.count) { state.resetWorkspace(); state.selectedSection = .wire }
                        nav("Calendar","calendar",false) { state.deskPanel = .calendar }
                        nav("Insights","chart.bar",false) { state.deskPanel = .insights }
                        nav("Newsroom","person.2",false) { state.deskPanel = .newsroom }
                    } else if state.showProFeaturePreviews && !ext.isPro {
                        nav("Explore Pro","sparkles",false) { state.activeProUpgradeTopic = .upgrade }
                    }
                }.padding(.horizontal,10)
            }
            if let update = state.availableUpdate, update.updateAvailable {
                Button("Update to "+update.latestVersion) { state.showUpdateSheet = true }.padding(14)
            }
            if state.activeSite != nil {
                nav(state.isSyncing ? "Syncing…" : "Sync blog","arrow.triangle.2.circlepath",false) { Task { await state.syncWordPress() } }.padding(.horizontal,10)
            }
            Divider().padding(.horizontal,16).padding(.vertical,8)
            HStack {
                SettingsLink { Label("Settings",systemImage:"gearshape").font(.system(size:13)) }
                Spacer()
                Text(ext.isPro ? "PRO" : "STUDIO").font(.system(size:10,weight:.semibold)).tracking(1.2)
            }.foregroundStyle(palette.inkSecondary).buttonStyle(.plain).padding(.horizontal,20).padding(.bottom,18).padding(.top,5)
        }.background(palette.sidebarBg)
    }
    private func groupLabel(_ title:String) -> some View {
        Text(title.uppercased()).font(.system(size:10.5,weight:.semibold)).tracking(1.3).foregroundStyle(palette.inkMuted).padding(.leading,11).padding(.bottom,6)
    }
    private func nav(_ title:String,_ symbol:String,_ active:Bool,_ count:Int = 0,action:@escaping () -> Void) -> some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:symbol).frame(width:17)
                Text(title).lineLimit(1)
                Spacer(minLength:2)
                if count > 0 { Text(String(count)).font(.system(size:12)).monospacedDigit() }
            }.font(.system(size:13.5,weight:active ? .semibold : .regular))
            .foregroundStyle(active ? palette.accent : palette.inkSecondary)
            .padding(.horizontal,10).frame(height:35).background(active ? palette.accentSoft : Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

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
                    Text(state.activeSite?.name ?? "On My Mac")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(state.activeSite?.hostLabel ?? "Local drafts")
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

    private var storyListColumn: some View {
        let items = state.allStories ? (state.activeDraftsList + state.scheduledDrafts + state.publishedDrafts).sorted { $0.updatedAt > $1.updatedAt } : draftsForSection(state.selectedSection)
        return VStack(alignment:.leading,spacing:0) {
            if !state.sidebarVisible {
                blogSwitcherHeader.padding(.horizontal,14).padding(.top,12)
            }
            HStack {
                Text(state.allStories ? "Stories" : state.selectedSection.rawValue).font(.system(size:23,weight:.bold,design:.serif)).foregroundStyle(palette.inkPrimary)
                Spacer()
                Button { state.createNewStory() } label: { Image(systemName:"square.and.pencil").font(.system(size:16)) }.buttonStyle(.plain).help("New story (⌘N)").accessibilityLabel("New story")
            }.padding(.horizontal,18).padding(.top,19)
            HStack {
                Image(systemName:"magnifyingglass")
                TextField("Search stories",text:$state.searchText).textFieldStyle(.plain).foregroundStyle(palette.inkPrimary)
                if !state.searchText.isEmpty { Button { state.searchText = "" } label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain) }
            }.foregroundStyle(palette.inkMuted).padding(.horizontal,10).frame(height:32).background(palette.elevatedBg,in:RoundedRectangle(cornerRadius:7)).padding(.horizontal,14).padding(.vertical,14)
            if !state.sidebarVisible {
                HStack(spacing:4) {
                    storyFilter("All",nil)
                    storyFilter("Drafts",.drafts)
                    storyFilter("Published",.published)
                }.padding(.horizontal,12).padding(.bottom,10)
            }
            ScrollView {
                LazyVStack(spacing:4) {
                    if items.isEmpty {
                        Text(state.searchText.isEmpty ? "No stories here yet." : "No matching stories.").foregroundStyle(palette.inkMuted).padding(.top,32)
                    }
                    ForEach(items) { item in storyCardRow(item) }
                }.padding(.horizontal,9)
            }
            Text("\(items.count) \(items.count == 1 ? "story" : "stories")").foregroundStyle(palette.inkMuted).font(.caption).padding(16)
        }.background(palette.listBg)
    }

    private func storyFilter(_ title:String,_ section:SidebarSection?) -> some View {
        let active = section.map { !state.allStories && state.selectedSection == $0 } ?? state.allStories
        return Button {
            state.selectedSection = section ?? .drafts
            state.allStories = section == nil
            let results = section.map(draftsForSection) ?? (state.activeDraftsList + state.scheduledDrafts + state.publishedDrafts)
            if !results.contains(where: { $0.id == state.selectedDraftId }) {
                state.selectedDraftId = results.sorted { $0.updatedAt > $1.updatedAt }.first?.id
                state.preview = false
            }
        } label: {
            Text(title).font(.system(size:11.5,weight:.medium)).padding(.horizontal,6).padding(.vertical,5)
                .foregroundStyle(active ? palette.accent : palette.inkSecondary)
                .background(active ? palette.accentSoft : .clear,in:RoundedRectangle(cornerRadius:6))
        }.buttonStyle(.plain)
    }

    private func storyCardRow(_ item:ArticleDraft) -> some View {
        let selected = state.selectedDraftId == item.id
        return Button {
            state.selectedDraftId = item.id
            state.preview = false
        } label: {
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Circle().fill(dotColor(for:item.status)).frame(width:6,height:6)
                    Text(item.status.shortLabel)
                    Spacer()
                    Text(item.scheduledDate ?? item.updatedAt,format:.dateTime.month(.abbreviated).day())
                }.font(.system(size:11.5,weight:.medium)).foregroundStyle(selected ? palette.accent : palette.inkMuted)
                Text(item.title.isEmpty ? "Untitled story" : item.title)
                    .font(.system(size:16,weight:.semibold,design:.serif)).lineLimit(2).multilineTextAlignment(.leading).foregroundStyle(palette.inkPrimary)
                if !item.excerpt.isEmpty { Text(item.excerpt).lineLimit(2).font(.system(size:12.5)).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.leading) }
                HStack {
                    Text("\(item.wordCount) words")
                    Spacer()
                    if state.conflicts[item.id] != nil { Image(systemName:"exclamationmark.triangle") }
                    if item.queued == true { Image(systemName:"tray.and.arrow.up") }
                    if item.featuredImageLocalPath != nil || item.remoteFeaturedImageURL != nil { Image(systemName:"photo") }
                }.foregroundStyle(palette.inkMuted).font(.system(size:11.5))
            }.padding(13).frame(maxWidth:.infinity,alignment:.leading)
                .background(selected ? palette.accentSoft : hoveredDraftId == item.id ? palette.elevatedBg : Color.clear,in:RoundedRectangle(cornerRadius:9))
                .overlay(alignment:.leading) { if selected { Capsule().fill(palette.accent).frame(width:3,height:30) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hoveredDraftId = $0 ? item.id : nil }
        .contextMenu {
            Button("Duplicate") { state.duplicateDraft(item) }
            Button("Move to local Trash",role:.destructive) { state.deleteDraft(item) }
        }
        .accessibilityAction(named:"Duplicate") { state.duplicateDraft(item) }
        .accessibilityAction(named:"Move to Trash") { state.deleteDraft(item) }
    }

    private var emptyCanvasState: some View {
        VStack(spacing:18) {
            Image(systemName:"doc.text").font(.system(size:32,weight:.light)).foregroundStyle(palette.accent)
            Text("Choose a story or start a new one").font(.system(size:24,weight:.medium,design:.serif))
            Button("New story") { state.createNewStory() }.buttonStyle(EditorialPillButtonStyle(palette:palette,isPrimary:true))
            Button("Open sample story") { state.sampleStory() }.buttonStyle(.link)
        }
    }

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
        case .published, .privatePost: return palette.sage
        case .scheduled: return .blue
        case .pendingReview: return palette.amber
        case .aiDraft: return palette.accent
        default: return palette.inkMuted
        }
    }
}
