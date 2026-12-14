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
    @State private var pendingBlockInsert: EditorBlockInsertAction? = nil
    @State private var showMediaLibraryForCover = false
    @State private var showMediaLibraryForInline = false
    @State private var isGeneratingSummary = false
    @State private var isGeneratingInshortsSummary = false

    private var palette: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.draft(for: draftId) ?? ArticleDraft.empty(siteId: state.activeSite?.id) }
    private var binding: Binding<ArticleDraft> { state.draftBinding(for: draftId) }

    /// Active live WordPress blog theme when the writer toggles "Blog Look" on (Pro capability).
    private var activeMirroredBlogTheme: BlogThemeProfile? {
        guard StudioExtensionRegistry.shared.has(.liveBlogThemeMirror), state.mirrorBlogThemeInEditor else { return nil }
        return state.activeSite?.blogTheme
    }

    private var isBlogLookActive: Bool {
        StudioExtensionRegistry.shared.has(.liveBlogThemeMirror) && state.mirrorBlogThemeInEditor
    }

    private var canvasBgColor: Color {
        if let hex = activeMirroredBlogTheme?.backgroundHex, let c = Color(hexString: hex) { return c }
        return palette.canvasBg
    }

    private var canvasSurfaceColor: Color {
        if let hex = activeMirroredBlogTheme?.surfaceHex, let c = Color(hexString: hex) { return c }
        return palette.sidebarBg
    }

    private var canvasInkPrimary: Color {
        if let hex = activeMirroredBlogTheme?.inkHex, let c = Color(hexString: hex) { return c }
        return palette.inkPrimary
    }

    private var canvasInkSecondary: Color {
        if let hex = activeMirroredBlogTheme?.secondaryHex, let c = Color(hexString: hex) { return c }
        return palette.inkSecondary
    }

    private var canvasInkMuted: Color {
        if let hex = activeMirroredBlogTheme?.mutedHex, let c = Color(hexString: hex) { return c }
        return palette.inkMuted
    }

    private var canvasAccent: Color {
        if let hex = activeMirroredBlogTheme?.accentHex, let c = Color(hexString: hex) { return c }
        return palette.accent
    }

    private var canvasHairline: Color {
        if let hex = activeMirroredBlogTheme?.borderHex, let c = Color(hexString: hex) { return c }
        return palette.hairline
    }

    private var canvasMaxWidth: CGFloat {
        if let px = activeMirroredBlogTheme?.contentMaxWidthPx {
            return CGFloat(min(max(px, 640), 860))
        }
        return 710
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                studioTopBar
                Rectangle().fill(palette.hairline).frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        // Live WordPress Blog Masthead when "Blog Look" mirroring is enabled
                        if let site = state.activeSite, isBlogLookActive {
                            liveBlogMasthead(site: site, theme: activeMirroredBlogTheme)
                        }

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
                            Text("·").foregroundStyle(canvasInkMuted)
                            Text("\(draft.wordCount) words · \(draft.readingMinutes) min read")
                                .font(.system(size: 12))
                                .foregroundStyle(canvasInkMuted)
                            if let model = draft.aiProviderUsed {
                                Text("·").foregroundStyle(canvasInkMuted)
                                Label(model, systemImage: "sparkles")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(canvasInkMuted)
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

                        // Magazine Serif Headline (adapts font & ink to mirrored blog theme)
                        TextField("Article Title", text: binding.title, axis: .vertical)
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(canvasInkPrimary)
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
                            .foregroundStyle(canvasInkSecondary)
                            .textFieldStyle(.plain)
                            .lineSpacing(4)
                            .onChange(of: draft.excerpt) { _, _ in
                                state.mutateDraft(id: draftId) { d in
                                    d.updatedAt = Date()
                                }
                            }

                        // Authentic Author Byline Strip when Blog Look is active
                        if let site = state.activeSite, isBlogLookActive {
                            liveBlogByline(site: site)
                        }

                        // Calm Blogger's + Insert Block Ribbon (1-click Summaries, Highlight Blobs, Stats, FAQ, Pros & Cons, Media)
                        editorialInsertRibbon

                        Rectangle()
                            .fill(canvasHairline.opacity(0.75))
                            .frame(height: 1)
                            .padding(.vertical, 2)

                        // True Visual WYSIWYG Editorial Canvas (with Live Blog Theme Mirroring + Rich Blocks)
                        RichEditorWebView(
                            draftId: draftId,
                            revision: state.triggerEditorRevision,
                            html: binding.htmlBody,
                            theme: state.studioTheme,
                            blogTheme: activeMirroredBlogTheme,
                            enableInlineAICopilot: StudioExtensionRegistry.shared.has(.inlineAICopilot),
                            measuredHeight: $editorHeight,
                            pendingAIAction: pendingAIAction,
                            pendingBlockInsert: pendingBlockInsert,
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

                        // Live Editable Inshorts 60-Word End-of-Article Summary (Core + Pro, Default ON)
                        endOfArticleSummaryPanel
                    }
                    .frame(maxWidth: canvasMaxWidth, alignment: .leading)
                    .padding(.horizontal, 48)
                    .padding(.top, 30)
                    .padding(.bottom, 96)
                    .frame(maxWidth: .infinity)
                }
                .background(canvasBgColor)
                .animation(.easeInOut(duration: 0.22), value: state.mirrorBlogThemeInEditor)
            }

            // Viewport-pinned Native Inline AI Rewrite Diff Overlay (always visible even on 3000px+ articles)
            if let panel = aiRewritePanel, panel.draftId == draftId {
                inlineAIDiffOverlay(panel)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.horizontal, 28)
                    .padding(.bottom, 18)
            }
        }
        .background(canvasBgColor)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: aiRewritePanel)
        .onChange(of: draftId) { _, _ in
            showURLInlineBar = false
            urlInput = draft.sourceURL
            angleInput = ""
            pastedNotesInput = ""
            showPasteNotes = false
            aiRewritePanel = nil
        }
        .sheet(isPresented: $showMediaLibraryForCover) {
            MediaLibrarySheetView(state: state, mode: .coverImage) { item in
                state.applyBlogMediaItem(item, toDraftId: draftId)
                state.showToast("Set cover image from \(state.activeSite?.name ?? "blog") media library")
            }
        }
        .sheet(isPresented: $showMediaLibraryForInline) {
            MediaLibrarySheetView(state: state, mode: .inlineImage) { item in
                let alt = EditorialHTMLConverter.escapeHTML(item.altText.isEmpty ? item.title : item.altText)
                let src = EditorialHTMLConverter.escapeHTML(item.sourceURL)
                let cap = EditorialHTMLConverter.escapeHTML(item.title)
                let figureHTML = "<figure class=\"qp-figure\"><img src=\"\(src)\" alt=\"\(alt)\"><figcaption contenteditable=\"true\">\(cap)</figcaption></figure>"
                pendingBlockInsert = EditorBlockInsertAction(blockType: "raw", customHTML: figureHTML, insertAtTop: false)
            }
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

            // Quick Theme Swatches (Paper / Studio / Midnight) + Live Blog Theme Mirror Toggle
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(StudioTheme.allCases) { t in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if state.mirrorBlogThemeInEditor {
                                    state.mirrorBlogThemeInEditor = false
                                }
                                state.setTheme(t)
                            }
                        } label: {
                            Circle()
                                .fill(t.palette.canvasBg)
                                .frame(width: 15, height: 15)
                                .overlay(
                                    Circle()
                                        .stroke(!state.mirrorBlogThemeInEditor && state.studioTheme == t ? palette.accent : palette.hairline, lineWidth: !state.mirrorBlogThemeInEditor && state.studioTheme == t ? 2 : 1)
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

                if let site = state.activeSite,
                   (StudioExtensionRegistry.shared.has(.liveBlogThemeMirror) || state.showProFeaturePreviews) {
                    let hasBlogLook = StudioExtensionRegistry.shared.has(.liveBlogThemeMirror)
                    HStack(spacing: 4) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                state.toggleMirrorBlogTheme()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if state.isSyncingBlogTheme {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: isBlogLookActive ? "paintbrush.pointed.fill" : "paintbrush.pointed")
                                        .font(.system(size: 11))
                                }
                                Text("Blog Look")
                                    .font(.system(size: 11.5, weight: .semibold))
                                if !hasBlogLook {
                                    Text("PRO")
                                        .font(.system(size: 8.5, weight: .heavy))
                                        .foregroundStyle(palette.accent)
                                        .padding(.horizontal, 4.5)
                                        .padding(.vertical, 1)
                                        .background(palette.accentSoft)
                                        .clipShape(Capsule())
                                }
                            }
                            .foregroundStyle(isBlogLookActive ? Color.white : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(isBlogLookActive ? palette.accentFill : (hoveredTopControl == "bloglook" ? palette.elevatedBg : palette.elevatedBg.opacity(0.65)))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .onHover { hoveredTopControl = $0 ? "bloglook" : nil }
                        .help(!hasBlogLook
                              ? "QuillPress Pro: Mirror \(site.name)'s live WordPress fonts, colors & masthead while editing"
                              : (isBlogLookActive
                                 ? "Mirroring \(site.name)'s live WordPress fonts & colors while editing. Click to return to Studio theme."
                                 : "Mirror \(site.name)'s live WordPress blog theme right inside the editor"))

                        if isBlogLookActive {
                            Button {
                                Task { await state.syncActiveBlogTheme(silent: false) }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(width: 24, height: 24)
                                    .background(palette.elevatedBg.opacity(0.75))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(state.isSyncingBlogTheme)
                            .help("Re-fetch live fonts and colors from \(site.name)")
                        }
                    }
                }
            }

            // End-of-Article 60-Word Inshorts Summary Toggle Pill (Core + Pro, Default ON)
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    state.toggleEndSummary(for: draftId)
                }
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(draft.includeEndSummary ? (draft.hasEndSummaryContent ? palette.sage : palette.amber) : palette.inkMuted.opacity(0.45))
                        .frame(width: 6.5, height: 6.5)
                    Text("60w Summary")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(draft.includeEndSummary ? palette.inkPrimary : palette.inkMuted)
                    Text(draft.includeEndSummary ? "ON" : "OFF")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(draft.includeEndSummary ? palette.sage : palette.inkMuted)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(draft.includeEndSummary ? palette.sage.opacity(0.14) : palette.hairline.opacity(0.6))
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(hoveredTopControl == "endsummary" ? palette.elevatedBg : palette.elevatedBg.opacity(0.65))
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(
                        draft.includeEndSummary ? palette.sage.opacity(0.32) : palette.hairline,
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(.plain)
            .onHover { hoveredTopControl = $0 ? "endsummary" : nil }
            .help(draft.includeEndSummary
                  ? "Inshorts 60-word end-of-article summary is ON (appended on publish). Click to omit."
                  : "Inshorts 60-word end-of-article summary is OFF (omitted on publish). Click to include.")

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
                    aiPolishPopoverRow("Generate 60-Word Inshorts Summary", icon: "text.badge.checkmark") {
                        Task { await state.generateInshortsSummary(for: draftId) }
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

                        // Smart 3-Tier Featured Image Waterfall Strategy Picker
                        Menu {
                            ForEach(FeaturedImageStrategy.allCases) { strat in
                                Button {
                                    state.featuredImageStrategy = strat
                                    state.saveState()
                                } label: {
                                    HStack {
                                        Text(strat.rawValue)
                                        if state.featuredImageStrategy == strat {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "photo.stack")
                                    .font(.system(size: 11))
                                Text("Cover: \(state.featuredImageStrategy.shortLabel)")
                                    .font(.system(size: 11.5, weight: .medium))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(palette.canvasBg)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(palette.hairline, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Choose how QuillPress selects a featured cover image (Source → Blog Library → AI)")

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

    // MARK: - Inshorts 60-Word End-of-Article Summary Live Editor & Preview (Core + Pro)

    private var endSummaryWordBadgeColor: Color {
        let wc = draft.endSummaryWordCount
        if wc == 0 { return canvasInkMuted }
        if (50...64).contains(wc) { return palette.sage }
        return palette.amber
    }

    private var endSummaryWordBadgeText: String {
        let wc = draft.endSummaryWordCount
        if wc == 0 { return "Target: 55–60 words" }
        if (55...60).contains(wc) { return "\(wc) words · Inshorts ideal" }
        if (50...64).contains(wc) { return "\(wc) words · Inshorts ready" }
        return "\(wc) words · Aim for 55–60"
    }

    private var endOfArticleSummaryPanel: some View {
        let includeBinding = Binding<Bool>(
            get: { draft.includeEndSummary },
            set: { newVal in
                withAnimation(.easeInOut(duration: 0.18)) {
                    state.mutateDraft(id: draftId, saveImmediately: true) { d in
                        d.includeEndSummary = newVal
                        d.updatedAt = Date()
                    }
                }
            }
        )

        let summaryTextBinding = Binding<String>(
            get: { draft.endSummary },
            set: { newVal in
                state.mutateDraft(id: draftId, saveImmediately: false) { d in
                    d.endSummary = newVal
                    d.updatedAt = Date()
                }
            }
        )

        return VStack(alignment: .leading, spacing: 12) {
            Rectangle()
                .fill(canvasHairline.opacity(0.8))
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    Image(systemName: draft.includeEndSummary ? "text.badge.checkmark" : "text.badge.minus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(draft.includeEndSummary ? canvasAccent : canvasInkMuted)

                    Text("INSHORTS 60-WORD SUMMARY")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.75)
                        .foregroundStyle(draft.includeEndSummary ? canvasInkSecondary : canvasInkMuted)

                    if draft.includeEndSummary {
                        Text(endSummaryWordBadgeText)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(endSummaryWordBadgeColor)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 2.5)
                            .background(endSummaryWordBadgeColor.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if draft.includeEndSummary {
                        Button {
                            guard !isGeneratingInshortsSummary else { return }
                            isGeneratingInshortsSummary = true
                            Task {
                                await state.generateInshortsSummary(for: draftId)
                                isGeneratingInshortsSummary = false
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if isGeneratingInshortsSummary {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: draft.hasEndSummaryContent ? "arrow.clockwise" : "sparkles")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                Text(draft.hasEndSummaryContent ? "Regenerate" : "Generate 60w")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(canvasAccent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(canvasAccent.opacity(0.11))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(isGeneratingInshortsSummary || state.isBusy)
                        .help("Generate a 55–60 word Inshorts summary from this article using AI")
                    }

                    Toggle("Include on publish", isOn: includeBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                        .help(draft.includeEndSummary
                              ? "Included at the end of the WordPress post. Turn off to omit."
                              : "Omitted from WordPress post. Turn on to include.")
                }

                if draft.includeEndSummary {
                    VStack(alignment: .leading, spacing: 8) {
                        // Live preview of exact WordPress output heading: <p><strong>Summary</strong></p>
                        Text("Summary")
                            .font(.system(size: CGFloat(activeMirroredBlogTheme?.bodyFontSizePx ?? 17), weight: .bold))
                            .foregroundStyle(canvasInkPrimary)

                        // Editable live paragraph matching <p>...</p>
                        TextField(
                            "Write a concise 55–60 word summary of the article's core news, key numbers, and takeaway (or click Generate 60w)…",
                            text: summaryTextBinding,
                            axis: .vertical
                        )
                        .font(.system(size: CGFloat(activeMirroredBlogTheme?.bodyFontSizePx ?? 17) - 0.5))
                        .foregroundStyle(canvasInkPrimary)
                        .textFieldStyle(.plain)
                        .lineSpacing(5)
                        .frame(minHeight: 54, alignment: .topLeading)

                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(draft.hasEndSummaryContent ? palette.sage : canvasInkMuted)
                            Text(draft.hasEndSummaryContent
                                 ? "Appended at end of WordPress post as <p><strong>Summary</strong></p><p>…</p>"
                                 : "Empty summaries are skipped on publish until text is added or generated.")
                                .font(.system(size: 11))
                                .foregroundStyle(canvasInkMuted)
                            Spacer()
                        }
                    }
                    .padding(.top, 2)
                } else {
                    HStack(spacing: 6) {
                        Text("Omitted on WordPress publish. Toggle ON anytime to restore\(draft.hasEndSummaryContent ? " your saved \(draft.endSummaryWordCount)-word summary" : " the end-of-article summary").")
                            .font(.system(size: 12))
                            .foregroundStyle(canvasInkMuted)
                        Spacer()
                    }
                }
            }
            .padding(16)
            .background(canvasSurfaceColor.opacity(draft.includeEndSummary ? 0.72 : 0.45))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(draft.includeEndSummary ? canvasHairline : canvasHairline.opacity(0.6), lineWidth: 1)
            )
        }
        .padding(.top, 6)
    }

    // MARK: - Live Blog Masthead, Byline & Blogger's + Insert Block Ribbon

    private func liveBlogMasthead(site: WPSiteConfig, theme: BlogThemeProfile?) -> some View {
        HStack(spacing: 10) {
            if let iconStr = site.iconURL, let iconURL = URL(string: iconStr) {
                AsyncImage(url: iconURL) { phase in
                    if case .success(let img) = phase {
                        img.resizable().scaledToFill()
                    } else {
                        Circle().fill(canvasAccent.opacity(0.16))
                            .overlay(Text(String(site.name.prefix(1)).uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(canvasAccent))
                    }
                }
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(canvasAccent.opacity(0.16))
                    .frame(width: 24, height: 24)
                    .overlay(
                        Text(String(site.name.prefix(1)).uppercased())
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(canvasAccent)
                    )
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(site.name)
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(canvasInkPrimary)
                Text(URL(string: site.baseURL)?.host ?? site.baseURL)
                    .font(.system(size: 10.5))
                    .foregroundStyle(canvasInkMuted)
            }

            Spacer()

            HStack(spacing: 5) {
                Circle().fill(canvasAccent).frame(width: 6, height: 6)
                Text(theme != nil ? "LIVE BLOG THEME · EDITING" : "SYNCING BLOG THEME…")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(canvasInkSecondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(canvasSurfaceColor)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(canvasHairline, lineWidth: 1))
        }
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(canvasHairline).frame(height: 1)
        }
    }

    private func liveBlogByline(site: WPSiteConfig) -> some View {
        let authorName = site.authorDisplayName.isEmpty ? site.username : site.authorDisplayName
        let formattedDate = DateFormatter.localizedString(from: draft.scheduledDate ?? draft.updatedAt, dateStyle: .medium, timeStyle: .none)
        return HStack(spacing: 10) {
            Circle()
                .fill(canvasAccent.opacity(0.16))
                .frame(width: 28, height: 28)
                .overlay(
                    Text(String(authorName.prefix(1)).uppercased())
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(canvasAccent)
                )
            VStack(alignment: .leading, spacing: 1) {
                Text("By \(authorName)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(canvasInkPrimary)
                Text("\(formattedDate) · \(draft.readingMinutes) min read")
                    .font(.system(size: 11))
                    .foregroundStyle(canvasInkMuted)
            }
            Spacer()
        }
        .padding(.top, 2)
    }

    private var editorialInsertRibbon: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("INSERT")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(canvasInkMuted)
                    .padding(.trailing, 2)

                // 1-Click AI Short Summary (TL;DR) — Pro capability with tasteful Core nudge
                if StudioExtensionRegistry.shared.has(.aiEditorialAutomations) || state.showProFeaturePreviews {
                    let hasAIAuto = StudioExtensionRegistry.shared.has(.aiEditorialAutomations)
                    Button {
                        if !hasAIAuto {
                            state.activeProUpgradeTopic = .aiAutomations
                            return
                        }
                        guard !isGeneratingSummary else { return }
                        isGeneratingSummary = true
                        Task {
                            if let html = await state.generateAIShortSummaryHTML(for: draftId) {
                                pendingBlockInsert = EditorBlockInsertAction(blockType: "raw", customHTML: html, insertAtTop: true)
                            }
                            isGeneratingSummary = false
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if isGeneratingSummary {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text("AI Summary")
                                .font(.system(size: 11.5, weight: .semibold))
                            if !hasAIAuto {
                                Text("PRO")
                                    .font(.system(size: 8.5, weight: .heavy))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(canvasAccent.opacity(0.16))
                                    .clipShape(Capsule())
                            }
                        }
                        .foregroundStyle(canvasAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(canvasAccent.opacity(0.11))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isGeneratingSummary || state.isBusy)
                    .help(hasAIAuto
                          ? "Generate a crisp TL;DR Short Summary box at the top of your article with AI"
                          : "QuillPress Pro: Generate a 1-click AI Short Summary (TL;DR) box at the top of any story")
                }

                insertRibbonButton("Summary", icon: "text.alignleft", block: "summary")
                insertRibbonButton("Highlight", icon: "bolt.square", block: "callout")
                insertRibbonButton("Takeaways", icon: "checklist", block: "takeaways")
                insertRibbonButton("Stat", icon: "number.square", block: "stat")
                insertRibbonButton("Pros & Cons", icon: "arrow.left.arrow.right.square", block: "proscons")
                insertRibbonButton("FAQ", icon: "questionmark.bubble", block: "faq")
                insertRibbonButton("Quote", icon: "text.quote", block: "quote")
                insertRibbonButton("Table", icon: "tablecells", block: "table")
                insertRibbonButton("Image", icon: "photo", block: "image")

                if state.activeSite != nil {
                    Button {
                        showMediaLibraryForInline = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 10.5))
                            Text("Blog Photo")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(canvasInkSecondary)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 5)
                        .background(canvasSurfaceColor)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(canvasHairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("Insert an existing photo from your WordPress Media Library")
                }

                Menu {
                    Button("Pro Tip Box") {
                        pendingBlockInsert = EditorBlockInsertAction(blockType: "tip")
                    }
                    Button("Warning / Watch Out Box") {
                        pendingBlockInsert = EditorBlockInsertAction(blockType: "warning")
                    }
                    Button("Call-to-Action Button") {
                        pendingBlockInsert = EditorBlockInsertAction(blockType: "cta")
                    }
                    Divider()
                    Button("Section Divider") {
                        pendingBlockInsert = EditorBlockInsertAction(blockType: "hr")
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("More")
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(canvasInkSecondary)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 5)
                    .background(canvasSurfaceColor)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(canvasHairline, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.vertical, 2)
        }
    }

    private func insertRibbonButton(_ title: String, icon: String, block: String) -> some View {
        Button {
            pendingBlockInsert = EditorBlockInsertAction(blockType: block)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(canvasInkSecondary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 5)
            .background(canvasSurfaceColor)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(canvasHairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Inline Cover Image (3-Tier Smart Waterfall + Manual Controls)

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

                    coverOriginBadge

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
                            Rectangle().fill(canvasSurfaceColor)
                                .overlay(ProgressView().scaleEffect(0.8))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 290)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                    coverOriginBadge

                    if coverHover {
                        coverHoverControls
                    }
                }
                .onHover { coverHover = $0 }
            } else {
                HStack(spacing: 7) {
                    coverActionPill("Add Cover", icon: "photo.badge.plus") {
                        pickCoverImage()
                    }
                    if state.activeSite != nil {
                        coverActionPill("Blog Library", icon: "photo.on.rectangle") {
                            showMediaLibraryForCover = true
                        }
                    }
                    if !draft.sourceURL.trimmingCharacters(in: .whitespaces).isEmpty && StudioExtensionRegistry.shared.has(.urlArticleExtractor) {
                        coverActionPill("Source Image", icon: "link") {
                            Task { await state.fetchSourceImageCoverForDraft(id: draftId) }
                        }
                    }
                    if StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) || state.showProFeaturePreviews {
                        coverActionPill(
                            StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) ? "AI Cover" : "AI Cover · PRO",
                            icon: "sparkles",
                            accent: true
                        ) {
                            Task { await state.generateAICoverForDraft(id: draftId) }
                        }
                    }
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private var coverOriginBadge: some View {
        if let origin = draft.featuredImageOrigin, !origin.isEmpty {
            VStack {
                Spacer()
                HStack {
                    Text(origin)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.62))
                        .clipShape(Capsule())
                    Spacer()
                }
            }
            .padding(11)
            .allowsHitTesting(false)
        }
    }

    private func coverActionPill(_ title: String, icon: String, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(accent ? canvasAccent : canvasInkSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(accent ? canvasAccent.opacity(0.11) : canvasSurfaceColor)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(accent ? canvasAccent.opacity(0.22) : canvasHairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    private var coverHoverControls: some View {
        HStack(spacing: 6) {
            Button("Upload") { pickCoverImage() }
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .buttonStyle(.plain)

            if state.activeSite != nil {
                Button("Blog Library") { showMediaLibraryForCover = true }
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
            }

            if !draft.sourceURL.trimmingCharacters(in: .whitespaces).isEmpty && StudioExtensionRegistry.shared.has(.urlArticleExtractor) {
                Button("Source") {
                    Task { await state.fetchSourceImageCoverForDraft(id: draftId) }
                }
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .buttonStyle(.plain)
            }

            if StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) || state.showProFeaturePreviews {
                Button {
                    Task { await state.generateAICoverForDraft(id: draftId) }
                } label: {
                    Label(StudioExtensionRegistry.shared.has(.smartFeaturedImageWaterfall) ? "AI Cover" : "AI Cover · PRO", systemImage: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Button {
                state.mutateDraft(id: draftId, saveImmediately: true) { d in
                    d.featuredImageLocalPath = nil
                    d.remoteFeaturedImageURL = nil
                    d.featuredMediaId = nil
                    d.featuredImageOrigin = nil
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
                .foregroundStyle(canvasAccent)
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
                d.remoteFeaturedImageURL = nil
                d.featuredMediaId = nil
                d.featuredImageOrigin = "Uploaded Cover"
            }
        }
    }
}
