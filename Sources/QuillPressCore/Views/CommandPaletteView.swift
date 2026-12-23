import SwiftUI

struct PaletteCommand: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let shortcut: String
    let run: () -> Void
}

/// Raycast / Linear-style ⌘K Command Palette with full keyboard (↑/↓/↵/ESC) & hover selection
struct CommandPaletteView: View {
    @Bindable var state: AppState
    @State private var query = ""
    @State private var selectedIndex = 0
    @State private var hoveredIndex: Int? = nil
    @FocusState private var focused: Bool

    private var palette: EditorialPalette { state.palette }

    private var allCommands: [PaletteCommand] {
        var cmds: [PaletteCommand] = [
            PaletteCommand(title: "New Story", subtitle: "Open a clean editorial canvas", icon: "square.and.pencil", shortcut: "⌘N") {
                state.createNewStory()
            },
            PaletteCommand(title: "Draft Story from Brief or Notes", subtitle: "Generate a full article with AI", icon: "sparkles", shortcut: "⌘G") {
                state.showBriefGeneratorSheet = true
            },
            PaletteCommand(title: "Open Publish Pre-Flight", subtitle: "Preview Google SEO, social card & publish", icon: "paperplane.fill", shortcut: "⌘⇧P") {
                if state.selectedDraftId != nil { state.showPublishSheet = true }
            },
            PaletteCommand(title: state.inspectorOpen ? "Close Story Inspector" : "Open Story Inspector", subtitle: "Featured image, slug, categories, tags and author", icon: "sidebar.right", shortcut:"⌥⌘I") {
                if state.selectedDraftId != nil { state.isFocusMode = false; state.toggleInspector() }
            },
            PaletteCommand(title: state.isFocusMode ? "Exit Focus Mode" : "Enter Focus Mode", subtitle: "Hide sidebar & list for distraction-free writing", icon: "eye", shortcut: "⌘\\") {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { state.isFocusMode.toggle() }
            },
            PaletteCommand(title: "AI: Humanize & Remove AI Clichés", subtitle: "Rewrite current story in crisp human journalism voice", icon: "wand.and.stars", shortcut: "") {
                Task { await state.runWholeDraftAIAssist(instruction: "Rewrite to sound 100% natural, crisp, and human-written with zero AI clichés or em-dashes while keeping all facts accurate.") }
            },
            PaletteCommand(title: "Strip All Em-Dashes Instantly", subtitle: "Deterministic human-voice punctuation cleanup", icon: "scissors", shortcut: "") {
                state.stripAllLongDashesInSelected()
            },
            PaletteCommand(title: "Generate 60-Word Inshorts Summary", subtitle: "Draft a 55–60 word end-of-article summary with AI", icon: "text.badge.checkmark", shortcut: "") {
                if let id = state.selectedDraftId {
                    Task { await state.generateInshortsSummary(for: id) }
                }
            },
            PaletteCommand(
                title: (state.selectedDraft?.includeEndSummary ?? true) ? "Disable End-of-Article Summary" : "Enable End-of-Article Summary",
                subtitle: "Toggle whether the 60-word Inshorts summary is included on WordPress publish",
                icon: "switch.2",
                shortcut: ""
            ) {
                if let id = state.selectedDraftId {
                    state.toggleEndSummary(for: id)
                }
            },
            PaletteCommand(
                title: state.mirrorBlogThemeInEditor ? "Disable Live Blog Theme Look" : "Preview Live Blog Theme in Editor",
                subtitle: "Mirror your connected WordPress blog's live fonts and colors while editing",
                icon: "paintbrush.pointed",
                shortcut: StudioExtensionRegistry.shared.has(.liveBlogThemeMirror) ? "" : "PRO"
            ) {
                withAnimation(.easeInOut(duration: 0.2)) { state.toggleMirrorBlogTheme() }
            },
            PaletteCommand(
                title: "Generate Unique AI Cover Image",
                subtitle: "Create a 16:9 editorial cover image for the current story",
                icon: "photo.badge.plus",
                shortcut: StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) ? "" : "PRO"
            ) {
                if let id = state.selectedDraftId {
                    Task { await state.generateAICoverForDraft(id: id) }
                }
            },
            PaletteCommand(title: "Match Cover from Blog Media Library", subtitle: "Find a related image already uploaded to your WordPress blog", icon: "photo.on.rectangle", shortcut: "") {
                if let id = state.selectedDraftId {
                    Task { await state.findBlogMediaCoverForDraft(id: id) }
                }
            },
            PaletteCommand(title: "Sync WordPress Categories & Posts", subtitle: "Refresh active blog data", icon: "arrow.triangle.2.circlepath", shortcut: "⌘R") {
                Task { await state.syncWordPress() }
            },
            PaletteCommand(title: "Connect Another WordPress Blog", subtitle: "Auto-discover any WordPress site", icon: "plus.circle", shortcut: "") {
                state.showAddBlogSheet = true
            },
            PaletteCommand(title: "Check for Updates…", subtitle: "Check wpoid.com for new QuillPress releases", icon: "arrow.down.circle", shortcut: "") {
                Task { await state.checkForUpdates(silent: false) }
            }
        ]

        if StudioExtensionRegistry.shared.has(.newsWireDiscovery) {
            cmds.insert(
                PaletteCommand(title: "Open News Wire & URL Hub", subtitle: "Browse RSS feeds or turn any URL into a story", icon: "antenna.radiowaves.left.and.right", shortcut: "") {
                    state.selectedSection = .wire
                },
                at: 6
            )
        } else if state.showProFeaturePreviews {
            cmds.insert(
                PaletteCommand(title: "News Wire & URL-to-Story Hub", subtitle: "Preview RSS discovery & 3-tier URL extraction", icon: "antenna.radiowaves.left.and.right", shortcut: "PRO") {
                    state.selectedSection = .wire
                },
                at: 6
            )
            cmds.insert(
                PaletteCommand(title: "Inline AI Passage Copilot", subtitle: "Select text to humanize or rewrite with inline diff", icon: "text.bubble", shortcut: "PRO") {
                    state.activeProUpgradeTopic = .inlineCopilot
                },
                at: 7
            )
            cmds.append(
                PaletteCommand(title: "Upgrade to QuillPress Pro or Enter License Key", subtitle: "$49 one-time · Instant Core → Pro migration", icon: "star.circle.fill", shortcut: "PRO") {
                    state.activeProUpgradeTopic = .upgrade
                }
            )
        }

        for theme in StudioTheme.allCases {
            cmds.append(PaletteCommand(title: "Switch Theme: \(theme.rawValue)", subtitle: theme.tagline, icon: "paintpalette", shortcut: "") {
                withAnimation(.easeInOut(duration: 0.2)) { state.setTheme(theme) }
            })
        }

        for site in state.sites {
            cmds.append(PaletteCommand(title: "Switch Blog: \(site.name)", subtitle: site.hostLabel, icon: "globe", shortcut: "") {
                state.switchActiveSite(site)
            })
        }

        for draft in state.activeDraftsList.prefix(8) {
            let title = draft.title.isEmpty ? "Untitled Draft" : draft.title
            cmds.append(PaletteCommand(title: "Open: \(title)", subtitle: "\(draft.wordCount) words · \(draft.status.shortLabel)", icon: "doc.text", shortcut: "") {
                state.selectedSection = .drafts
                state.selectedDraftId = draft.id
            })
        }

        return cmds
    }

    private var filtered: [PaletteCommand] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(allCommands.prefix(10)) }
        return allCommands.filter { $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q) }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { state.showCommandPalette = false }

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.accent)
                    TextField("Type a command, theme, AI edit, or story title…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15.5))
                        .foregroundStyle(palette.inkPrimary)
                        .focused($focused)
                        .onSubmit {
                            runSelected()
                        }
                        .onChange(of: query) { _, _ in
                            selectedIndex = 0
                        }
                    Button {
                        state.showCommandPalette = false
                    } label: {
                        Text("ESC")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(palette.elevatedBg)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Close Command Palette (Esc)")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 15)

                Rectangle().fill(palette.hairline).frame(height: 1)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            let items = filtered
                            if items.isEmpty {
                                Text("No matching commands")
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.inkMuted)
                                    .padding(.vertical, 28)
                                    .frame(maxWidth: .infinity)
                            } else {
                                ForEach(Array(items.enumerated()), id: \.element.id) { idx, cmd in
                                    let isSelected = idx == selectedIndex
                                    let isHovered = hoveredIndex == idx
                                    Button {
                                        state.showCommandPalette = false
                                        cmd.run()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: cmd.icon)
                                                .font(.system(size: 13.5, weight: .medium))
                                                .foregroundStyle(palette.accent)
                                                .frame(width: 28, height: 28)
                                                .background(isSelected ? palette.accent.opacity(0.18) : palette.accentSoft)
                                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                                            VStack(alignment: .leading, spacing: 1.5) {
                                                Text(cmd.title)
                                                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                                                    .foregroundStyle(palette.inkPrimary)
                                                    .lineLimit(1)
                                                Text(cmd.subtitle)
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(palette.inkMuted)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            if !cmd.shortcut.isEmpty {
                                                Text(cmd.shortcut)
                                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                                    .foregroundStyle(palette.inkSecondary)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 3)
                                                    .background(palette.elevatedBg)
                                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                            }
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(isSelected ? palette.accentSoft : (isHovered ? palette.elevatedBg.opacity(0.7) : Color.clear))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .stroke(isSelected ? palette.accent.opacity(0.32) : Color.clear, lineWidth: 1)
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .id(idx)
                                    .onHover { isOver in
                                        hoveredIndex = isOver ? idx : nil
                                        if isOver { selectedIndex = idx }
                                    }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 360)
                    .onChange(of: selectedIndex) { _, newIdx in
                        withAnimation(.easeOut(duration: 0.1)) {
                            proxy.scrollTo(newIdx, anchor: .center)
                        }
                    }
                }
            }
            .frame(width: 560)
            .background(palette.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.24), radius: 34, y: 14)
            .padding(.bottom, 80)
        }
        .onAppear {
            selectedIndex = 0
            focused = true
        }
        .onKeyPress(.downArrow) {
            let count = filtered.count
            if count > 0 { selectedIndex = (selectedIndex + 1) % count }
            return .handled
        }
        .onKeyPress(.upArrow) {
            let count = filtered.count
            if count > 0 { selectedIndex = (selectedIndex - 1 + count) % count }
            return .handled
        }
        .onKeyPress(.escape) {
            state.showCommandPalette = false
            return .handled
        }
        .onExitCommand { state.showCommandPalette = false }
    }

    private func runSelected() {
        let items = filtered
        guard !items.isEmpty else { return }
        let idx = min(max(selectedIndex, 0), items.count - 1)
        state.showCommandPalette = false
        items[idx].run()
    }
}
