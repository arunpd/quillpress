import SwiftUI

struct PaletteCommand: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let shortcut: String
    let run: () -> Void
}

/// Raycast / Linear-style ⌘K Command Palette for instant studio control
struct CommandPaletteView: View {
    @Bindable var state: AppState
    @State private var query = ""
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
                if state.selectedDraftIndex != nil { state.showPublishSheet = true }
            },
            PaletteCommand(title: state.isFocusMode ? "Exit Focus Mode" : "Enter Focus Mode", subtitle: "Hide sidebar & list for distraction-free writing", icon: "eye", shortcut: "⌘\\") {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { state.isFocusMode.toggle() }
            },
            PaletteCommand(title: "AI: Humanize & Remove AI Clichés", subtitle: "Rewrite current story in crisp human journalism voice", icon: "wand.and.stars", shortcut: "") {
                Task { await state.runWholeDraftAIAssist(instruction: "Rewrite to sound 100% natural, crisp, and human-written with zero AI clichés or em-dashes while keeping all facts accurate.") }
            },
            PaletteCommand(title: "Strip All Em-Dashes Instantly", subtitle: "Deterministic human-voice punctuation cleanup", icon: "textformat.abc", shortcut: "") {
                state.stripAllLongDashesInSelected()
            },
            PaletteCommand(title: "Sync WordPress Categories & Posts", subtitle: "Refresh active blog data", icon: "arrow.triangle.2.circlepath", shortcut: "⌘R") {
                Task { await state.syncWordPress() }
            },
            PaletteCommand(title: "Connect Another WordPress Blog", subtitle: "Auto-discover any WordPress site", icon: "plus.circle", shortcut: "") {
                state.showAddBlogSheet = true
            }
        ]

        if StudioExtensionRegistry.shared.has(.newsWireDiscovery) {
            cmds.insert(
                PaletteCommand(title: "Open News Wire & URL Hub", subtitle: "Browse RSS feeds or turn any URL into a story", icon: "antenna.radiowaves.left.and.right", shortcut: "") {
                    state.selectedSection = .wire
                },
                at: 6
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
                            if let first = filtered.first {
                                state.showCommandPalette = false
                                first.run()
                            }
                        }
                    Text("ESC")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.inkMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(palette.elevatedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 15)

                Rectangle().fill(palette.hairline).frame(height: 1)

                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filtered) { cmd in
                            Button {
                                state.showCommandPalette = false
                                cmd.run()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: cmd.icon)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(palette.accent)
                                        .frame(width: 26, height: 26)
                                        .background(palette.accentSoft)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(cmd.title)
                                            .font(.system(size: 13.5, weight: .medium))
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
                                            .foregroundStyle(palette.inkMuted)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(palette.elevatedBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 350)
            }
            .frame(width: 560)
            .background(palette.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.24), radius: 34, y: 14)
            .padding(.bottom, 80)
        }
        .onAppear { focused = true }
        .onExitCommand { state.showCommandPalette = false }
    }
}
