import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct InlineAIRewritePanelState: Equatable {
    let requestId: String
    let draftId: UUID
    var isLoading: Bool
    var suggestedText: String?
    var errorMessage: String?
}

/// Calm Editorial Paper & Craft Writing Studio
struct EditorStudioView: View {
    @Bindable var state: AppState
    let draftId: UUID

    @State private var editorHeight: CGFloat = 520
    @State private var showURLInlineBar = false
    @State private var urlInput = ""
    @State private var angleInput = ""
    @State private var pastedNotesInput = ""
    @State private var showPasteNotes = false
    @State private var coverHover = false
    @State private var showAIPolishPopover = false
    @State private var hoveredTopControl: String? = nil
    @State private var hoveredStarterChip: String? = nil
    @State private var aiRewritePanel: InlineAIRewritePanelState? = nil
    @State private var pendingAIAction: InlineAIRewriteAction? = nil

    private var palette: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.draft(for: draftId) ?? ArticleDraft.empty(siteId: state.activeSite?.id) }
    private var binding: Binding<ArticleDraft> { state.draftBinding(for: draftId) }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                studioTopBar
                Rectangle().fill(palette.hairline).frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        // Calm starter bar ONLY on empty stories (or when explicitly opened to redraft from URL)
                        if draft.isBlankStarter || showURLInlineBar {
                            starterBar
                        } else if !draft.sourceURL.isEmpty {
                            sourceAttributionRibbon
                        }

                        // Cover Image Banner
                        coverImageView

                        // Beat Category & Reading Metadata
                        HStack(spacing: 10) {
                            categoryMenu
                            Text("·").foregroundStyle(palette.inkMuted)
                            Text("\(draft.wordCount) words · \(draft.readingMinutes) min read")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkMuted)
                            if let model = draft.aiProviderUsed {
                                Text("·").foregroundStyle(palette.inkMuted)
                                Label(model, systemImage: "sparkles")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.inkMuted)
                            }
                            Spacer()
                            if draft.longDashCount > 0 {
                                Button {
                                    state.stripAllLongDashes(in: draftId)
                                } label: {
                                    Label("Remove \(draft.longDashCount) long dash\(draft.longDashCount == 1 ? "" : "es")", systemImage: "wand.and.stars")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(palette.amber)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(palette.amber.opacity(0.12))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Magazine Serif Headline
                        TextField("Article Title", text: binding.title, axis: .vertical)
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                            .textFieldStyle(.plain)
                            .lineSpacing(4)
                            .onChange(of: draft.title) { oldVal, newVal in
                                state.mutateDraft(id: draftId) { d in
                                    let oldSlug = EditorialHTMLConverter.slugify(oldVal)
                                    if d.remoteWPId == nil && (d.slug.isEmpty || d.slug == oldSlug) {
                                        d.slug = EditorialHTMLConverter.slugify(newVal)
                                    }
                                    d.updatedAt = Date()
                                }
                            }

                        // Subtitle / Editorial Dek
                        TextField("Add a crisp subtitle or lead summary…", text: binding.excerpt, axis: .vertical)
                            .font(.system(size: 17.5, weight: .regular))
                            .foregroundStyle(palette.inkSecondary)
                            .textFieldStyle(.plain)
                            .lineSpacing(4)
                            .onChange(of: draft.excerpt) { _, _ in
                                state.mutateDraft(id: draftId) { d in
                                    d.updatedAt = Date()
                                }
                            }

                        Rectangle()
                            .fill(palette.hairline.opacity(0.75))
                            .frame(height: 1)
                            .padding(.vertical, 2)

                        // True Visual WYSIWYG Editorial Canvas
                        RichEditorWebView(
                            draftId: draftId,
                            revision: state.triggerEditorRevision,
                            html: binding.htmlBody,
                            theme: state.studioTheme,
                            enableInlineAICopilot: StudioExtensionRegistry.shared.has(.inlineAICopilot),
                            measuredHeight: $editorHeight,
                            pendingAIAction: pendingAIAction,
                            onContentChanged: { targetDraftId, newHTML in
                                state.mutateDraft(id: targetDraftId) { d in
                                    d.htmlBody = newHTML
                                    d.updatedAt = Date()
                                }
                            },
                            onAIRewriteRequested: { reqId, reqDraftId, selectedText, instruction in
                                startInlineAIRewrite(reqId: reqId, targetDraftId: reqDraftId, selectedText: selectedText, instruction: instruction)
                            }
                        )
                        .frame(height: editorHeight)
                    }
                    .frame(maxWidth: 710, alignment: .leading)
                    .padding(.horizontal, 48)
                    .padding(.top, 34)
                    .padding(.bottom, 96)
                    .frame(maxWidth: .infinity)
                }
                .background(palette.canvasBg)
            }

            // Viewport-pinned Native Inline AI Rewrite Diff Overlay (always visible even on 3000px+ articles)
            if let panel = aiRewritePanel, panel.draftId == draftId {
                inlineAIDiffOverlay(panel)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.horizontal, 28)
                    .padding(.bottom, 18)
            }
        }
        .background(palette.canvasBg)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: aiRewritePanel)
        .onChange(of: draftId) { _, _ in
            showURLInlineBar = false
            urlInput = draft.sourceURL
            angleInput = ""
            pastedNotesInput = ""
            showPasteNotes = false
            aiRewritePanel = nil
        }
    }

    // MARK: - Inline AI Rewrite Flow & Floating Diff Overlay

    private func startInlineAIRewrite(reqId: String, targetDraftId: UUID, selectedText: String, instruction: String) {
        aiRewritePanel = InlineAIRewritePanelState(
            requestId: reqId,
            draftId: targetDraftId,
            isLoading: true,
            suggestedText: nil,
            errorMessage: nil
        )
        Task {
            do {
                let rewritten = try await state.rewriteSelectedPassage(selectedText, instruction: instruction, draftId: targetDraftId)
                guard aiRewritePanel?.requestId == reqId && aiRewritePanel?.draftId == draftId else { return }
                aiRewritePanel = InlineAIRewritePanelState(
                    requestId: reqId,
                    draftId: targetDraftId,
                    isLoading: false,
                    suggestedText: rewritten,
                    errorMessage: nil
                )
            } catch {
                guard aiRewritePanel?.requestId == reqId && aiRewritePanel?.draftId == draftId else { return }
                aiRewritePanel = InlineAIRewritePanelState(
                    requestId: reqId,
                    draftId: targetDraftId,
                    isLoading: false,
                    suggestedText: nil,
                    errorMessage: error.localizedDescription
                )
            }
        }
    }

    private func inlineAIDiffOverlay(_ panel: InlineAIRewritePanelState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if panel.isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: panel.errorMessage != nil ? "exclamationmark.triangle.fill" : "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(panel.errorMessage != nil ? palette.amber : Color(hex: 0xFFAD96))
                }
                Text(panel.isLoading ? "AI POLISHING SELECTION…" : (panel.errorMessage != nil ? "AI REWRITE ERROR" : "AI SUGGESTED REWRITE"))
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(panel.errorMessage != nil ? palette.amber : Color(hex: 0xFFAD96))
                Spacer()
                Button {
                    pendingAIAction = InlineAIRewriteAction(token: UUID(), requestId: panel.requestId, text: "", accept: false)
                    aiRewritePanel = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: 0xABA79F))
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                Text(panel.isLoading
                     ? "Rewriting your selected passage in natural human voice…"
                     : (panel.errorMessage ?? EditorialHTMLConverter.stripHTML(panel.suggestedText ?? "")))
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color(hex: 0xFAF8F4))
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 130)

            HStack(spacing: 8) {
                Spacer()
                Button("Discard") {
                    pendingAIAction = InlineAIRewriteAction(token: UUID(), requestId: panel.requestId, text: "", accept: false)
                    aiRewritePanel = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color(hex: 0xF4F1EA))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                if let suggestion = panel.suggestedText, !panel.isLoading {
                    Button("Replace Selection") {
                        pendingAIAction = InlineAIRewriteAction(token: UUID(), requestId: panel.requestId, text: suggestion, accept: true)
                        aiRewritePanel = nil
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(Color(hex: 0xC43B2B))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: 680)
        .background(Color(hex: 0x1E1D1F))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.32), radius: 22, y: 10)
    }

    // MARK: - Studio Top Bar

    private var studioTopBar: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                    state.isFocusMode.toggle()
                }
            } label: {
                Image(systemName: state.isFocusMode ? "sidebar.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 28, height: 28)
                    .background(hoveredTopControl == "focus" ? palette.elevatedBg : palette.elevatedBg.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hoveredTopControl = $0 ? "focus" : nil }
            .help(state.isFocusMode ? "Exit Focus Mode (⌘\\)" : "Focus Mode (⌘\\)")

            // Status Dot & Site Pill
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(draft.status.shortLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                if let urlStr = draft.publishedURL, let url = URL(string: urlStr) {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.accent)
                    }
                    .help("Open live post in browser")
                }
            }

            Spacer()

            // Quick Theme Swatches (Paper / Studio / Midnight)
            HStack(spacing: 4) {
                ForEach(StudioTheme.allCases) { t in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            state.setTheme(t)
                        }
                    } label: {
                        Circle()
                            .fill(t.palette.canvasBg)
                            .frame(width: 15, height: 15)
                            .overlay(
                                Circle()
                                    .stroke(state.studioTheme == t ? palette.accent : palette.hairline, lineWidth: state.studioTheme == t ? 2 : 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(t.rawValue) theme — \(t.tagline)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(palette.elevatedBg.opacity(0.65))
            .clipShape(Capsule())

            // Command Palette trigger
            Button {
                state.showCommandPalette = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accent)
                    Text("⌘K")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(hoveredTopControl == "cmdk" ? palette.elevatedBg : palette.elevatedBg.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hoveredTopControl = $0 ? "cmdk" : nil }
            .help("Open AI & Action Command Palette (⌘K)")

            // AI Polish Popover Button (clean 28x28 rounded box, never flattened by macOS borderlessButton menu)
            Button {
                showAIPolishPopover.toggle()
            } label: {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .frame(width: 28, height: 28)
                    .background(hoveredTopControl == "polish" || showAIPolishPopover ? palette.elevatedBg : palette.elevatedBg.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hoveredTopControl = $0 ? "polish" : nil }
            .help("AI Polish & Cleanup Tools")
            .popover(isPresented: $showAIPolishPopover, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    if StudioExtensionRegistry.shared.has(.urlArticleExtractor) {
                        aiPolishPopoverRow("Draft / Redraft from Source URL…", icon: "link.badge.plus") {
                            urlInput = draft.sourceURL
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                showURLInlineBar = true
                            }
                        }
                        Rectangle().fill(palette.hairline).frame(height: 1).padding(.vertical, 4)
                    } else if state.showProFeaturePreviews {
                        aiPolishPopoverRow("Draft from Source URL (Pro)…", icon: "link.badge.plus") {
                            state.activeProUpgradeTopic = .urlExtractor
                        }
                        aiPolishPopoverRow("Inline Passage AI Copilot (Pro)…", icon: "text.bubble") {
                            state.activeProUpgradeTopic = .inlineCopilot
                        }
                        Rectangle().fill(palette.hairline).frame(height: 1).padding(.vertical, 4)
                    }
                    aiPolishPopoverRow("Humanize & Remove AI Clichés", icon: "sparkles") {
                        Task { await state.runWholeDraftAIAssist(instruction: "Rewrite to sound 100% natural, crisp, and human-written. Remove any AI filler words, stiff transitions, or em-dashes while preserving every fact.") }
                    }
                    aiPolishPopoverRow("Sharpen Headline & Subtitle", icon: "textformat.size") {
                        Task { await state.runWholeDraftAIAssist(instruction: "Craft a stronger, sharper broadsheet headline (55-80 chars) and crisp 1-2 sentence subtitle while keeping the body intact.") }
                    }
                    aiPolishPopoverRow("Generate SEO Metadata & Highlights", icon: "magnifyingglass") {
                        Task { await state.runWholeDraftAIAssist(instruction: "Generate an optimized 140-155 char meta description, 3 sharp factual key takeaways, and a 1-sentence spotlight stat without changing the article body.") }
                    }
                    Rectangle().fill(palette.hairline).frame(height: 1).padding(.vertical, 4)
                    aiPolishPopoverRow("Strip All Em-Dashes Instantly", icon: "scissors") {
                        state.stripAllLongDashes(in: draftId)
                    }
                }
                .padding(8)
                .frame(width: 268)
                .background(palette.cardBg)
                .preferredColorScheme(state.studioTheme.colorScheme)
            }

            // Primary Publish Pre-Flight CTA
            Button {
                state.showPublishSheet = true
            } label: {
                HStack(spacing: 6) {
                    Text(draft.remoteWPId == nil ? "Publish…" : "Update…")
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 10.5))
                }
            }
            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
            .keyboardShortcut("p", modifiers: [.command, .shift])
        }
        .padding(.leading, state.isFocusMode ? 84 : 18)
        .padding(.trailing, 18)
        .frame(height: 52)
        .background(palette.canvasBg)
    }

    private func aiPolishPopoverRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            showAIPolishPopover = false
            action()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accent)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Calm New Story Starter & Inline URL Drafter

    private var starterBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !showURLInlineBar {
                HStack(spacing: 10) {
                    Text("Start with:")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkMuted)

                    if StudioExtensionRegistry.shared.has(.urlArticleExtractor) {
                        starterChip("Draft from Source URL", icon: "link.badge.plus", highlight: true) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                showURLInlineBar = true
                            }
                        }
                    }

                    starterChip("Write from Brief", icon: "sparkles", highlight: !StudioExtensionRegistry.shared.has(.urlArticleExtractor)) {
                        state.showBriefGeneratorSheet = true
                    }

                    if StudioExtensionRegistry.shared.has(.newsWireDiscovery) {
                        starterChip("Browse News Wire", icon: "antenna.radiowaves.left.and.right") {
                            state.selectedSection = .wire
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Draft Original Story from a Source URL", systemImage: "sparkles")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) { showURLInlineBar = false }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.inkMuted)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "globe")
                            .foregroundStyle(palette.inkMuted)
                        TextField("Paste news or blog URL (e.g. https://techcrunch.com/…)", text: $urlInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5))
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(palette.canvasBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                    HStack(spacing: 10) {
                        Image(systemName: "text.alignleft")
                            .foregroundStyle(palette.inkMuted)
                        TextField("Optional editorial angle (e.g. Focus on consumer pricing & market impact)", text: $angleInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.canvasBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.hairline, lineWidth: 1))

                    if showPasteNotes {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Pasted Source Text / Paywall Fallback")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.inkMuted)
                            TextEditor(text: $pastedNotesInput)
                                .font(.system(size: 12.5))
                                .frame(height: 88)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(palette.canvasBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        }
                    }

                    HStack(spacing: 10) {
                        Button(showPasteNotes ? "Hide Notes Box" : "+ Paste Source Text") {
                            withAnimation(.easeInOut(duration: 0.16)) { showPasteNotes.toggle() }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)

                        Spacer()

                        if StudioExtensionRegistry.shared.has(.urgentAutoPublish) {
                            Button {
                                let u = urlInput; let a = angleInput; let p = pastedNotesInput
                                showURLInlineBar = false
                                Task { await state.draftFromURLIntoCurrentStory(sourceURL: u, angle: a, pastedNotes: p, publishNow: true) }
                            } label: {
                                Label("Urgent Publish", systemImage: "bolt.fill")
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                            .disabled(state.isBusy || (urlInput.trimmingCharacters(in: .whitespaces).isEmpty && pastedNotesInput.trimmingCharacters(in: .whitespaces).isEmpty))
                        }

                        Button {
                            let u = urlInput; let a = angleInput; let p = pastedNotesInput
                            showURLInlineBar = false
                            Task { await state.draftFromURLIntoCurrentStory(sourceURL: u, angle: a, pastedNotes: p, publishNow: false) }
                        } label: {
                            Label("Draft Story", systemImage: "sparkles")
                        }
                        .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                        .disabled(state.isBusy || (urlInput.trimmingCharacters(in: .whitespaces).isEmpty && pastedNotesInput.trimmingCharacters(in: .whitespaces).isEmpty))
                    }
                }
                .padding(16)
                .background(palette.sidebarBg)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(palette.hairline, lineWidth: 1))
            }
        }
    }

    private func starterChip(_ title: String, icon: String, highlight: Bool = false, action: @escaping () -> Void) -> some View {
        let hovered = hoveredStarterChip == title
        return Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(highlight ? palette.accent : palette.inkSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    highlight
                        ? palette.accent.opacity(hovered ? 0.18 : 0.11)
                        : palette.elevatedBg.opacity(hovered ? 1.0 : 0.72)
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hoveredStarterChip = $0 ? title : nil }
    }

    private var normalizedAttributionURL: URL? {
        let trimmed = draft.sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }

    private var sourceAttributionRibbon: some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accent)
            Text("Source:")
                .font(.system(size: 12))
                .foregroundStyle(palette.inkMuted)
            if let u = normalizedAttributionURL {
                Link(u.host ?? draft.sourceURL, destination: u)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
            } else {
                Text(draft.sourceURL)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            Spacer()
            Button("Redraft from URL") {
                urlInput = draft.sourceURL
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showURLInlineBar = true }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(palette.accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(palette.sidebarBg.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Inline Cover Image

    private var coverImageView: some View {
        Group {
            if let local = draft.featuredImageLocalPath, let img = NSImage(contentsOfFile: local) {
                ZStack(alignment: .topTrailing) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 290)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                    if coverHover {
                        coverHoverControls
                    }
                }
                .onHover { coverHover = $0 }
            } else if let remote = draft.remoteFeaturedImageURL, let url = URL(string: remote) {
                ZStack(alignment: .topTrailing) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            Rectangle().fill(palette.elevatedBg)
                                .overlay(ProgressView().scaleEffect(0.8))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 290)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                    if coverHover {
                        coverHoverControls
                    }
                }
                .onHover { coverHover = $0 }
            } else {
                Button { pickCoverImage() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 13))
                        Text("Add Cover Image")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .foregroundStyle(palette.inkMuted)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.elevatedBg.opacity(0.6))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var coverHoverControls: some View {
        HStack(spacing: 6) {
            Button("Replace") { pickCoverImage() }
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            Button {
                state.mutateDraft(id: draftId, saveImmediately: true) { d in
                    d.featuredImageLocalPath = nil
                    d.remoteFeaturedImageURL = nil
                    d.featuredMediaId = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .padding(6)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
    }

    private var categoryMenu: some View {
        Menu {
            if state.categories.isEmpty {
                Text("Connect a WordPress blog to load categories")
            } else {
                ForEach(state.categories) { cat in
                    Button {
                        state.mutateDraft(id: draftId, saveImmediately: true) { d in
                            d.categoryIds = [cat.id]
                        }
                    } label: {
                        HStack {
                            Text(cat.name)
                            if draft.categoryIds.contains(cat.id) {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            let catName = state.categories.first(where: { draft.categoryIds.contains($0.id) })?.name ?? "Uncategorized"
            Text(catName.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(palette.accent)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var statusColor: Color {
        switch draft.status {
        case .published: return palette.sage
        case .scheduled: return .blue
        case .pendingReview: return palette.amber
        case .aiDraft: return palette.accent
        default: return palette.inkMuted
        }
    }

    private func pickCoverImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png, .webP, .heic]
        panel.allowsMultipleSelection = false
        panel.prompt = "Set Cover Image"
        if panel.runModal() == .OK, let url = panel.url {
            state.mutateDraft(id: draftId, saveImmediately: true) { d in
                d.featuredImageLocalPath = url.path
                d.featuredMediaId = nil
            }
        }
    }
}
