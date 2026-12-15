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
    @State private var showSummary = false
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
        return state.writing.width
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {


                ScrollView {
                    VStack(alignment: .leading, spacing: 17) {
                        // Live WordPress Blog Masthead when "Blog Look" mirroring is enabled
                        if let site = state.activeSite, isBlogLookActive {
                            liveBlogMasthead(site: site, theme: activeMirroredBlogTheme)
                        }

                        // Calm starter bar ONLY on empty stories (or when explicitly opened to redraft from URL)
                        if showURLInlineBar {
                            starterBar
                        } else if !draft.sourceURL.isEmpty {
                            sourceAttributionRibbon
                        }

                        if !state.isFocusMode { storyActions }

                        // Magazine Serif Headline (adapts font & ink to mirrored blog theme)
                        TextField("Story title", text: binding.title, axis: .vertical)
                            .font(.system(size: 39, weight: .bold, design: .serif))
                            .foregroundStyle(canvasInkPrimary)
                            .textFieldStyle(.plain)
                            .lineSpacing(4)

                        // Subtitle / Editorial Dek
                        TextField("Add a subtitle…", text: binding.excerpt, axis: .vertical)
                            .font(.system(size: 17.5, weight: .regular))
                            .foregroundStyle(canvasInkSecondary)
                            .textFieldStyle(.plain)
                            .lineSpacing(4)

                        // Authentic Author Byline Strip when Blog Look is active
                        if let site = state.activeSite, isBlogLookActive {
                            liveBlogByline(site: site)
                        }

                        if draft.featuredImageLocalPath != nil || draft.remoteFeaturedImageURL != nil { coverImageView }
                        if !state.isFocusMode { canvasHairline.frame(height:1).padding(.vertical,5) }

                        // True Visual WYSIWYG Editorial Canvas (with Live Blog Theme Mirroring + Rich Blocks)
                        RichEditorWebView(
                            draftId: draftId,
                            revision: state.triggerEditorRevision,
                            html: binding.htmlBody,
                            theme: state.studioTheme,
                            writing: state.writing,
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
                        if showSummary || draft.hasEndSummaryContent { endOfArticleSummaryPanel }
                    }
                    .frame(maxWidth: canvasMaxWidth, alignment: .leading)
                    .padding(.horizontal, state.isFocusMode ? 58 : 38)
                    .padding(.top, state.isFocusMode ? 74 : 46)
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
            showSummary = false
            pendingBlockInsert = nil
            pendingAIAction = nil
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

    private var storyActions: some View {
        HStack(spacing:12) {
            if state.activeSite != nil { categoryMenu }
            else { Text(draft.status.shortLabel.uppercased()).font(.system(size:11,weight:.bold)).tracking(1.3).foregroundStyle(canvasAccent) }
            Text("\(draft.wordCount) words · \(draft.readingMinutes) min").font(.system(size:12))
            Spacer(minLength:4)
            Menu {
                ForEach(["summary","callout","takeaways","stat","proscons","faq","quote","table","tip","warning","cta","hr","image"],id:\.self) { key in
                    Button(blockNames[key] ?? key) { pendingBlockInsert = EditorBlockInsertAction(blockType:key) }
                }
                if state.activeSite != nil { Button("WordPress image…") { showMediaLibraryForInline = true } }
                if state.paidTools {
                    Button("Generate introduction summary") {
                        let target = draftId
                        Task {
                            if let html = await state.generateAIShortSummaryHTML(for:target), state.selectedDraftId == target {
                                pendingBlockInsert = EditorBlockInsertAction(blockType:"raw",customHTML:html,insertAtTop:true)
                            }
                        }
                    }
                }
            } label: { Label("Insert",systemImage:"plus") }
            Menu {
                Button("Choose image…") { pickCoverImage() }
                if state.activeSite != nil { Button("Media library…") { showMediaLibraryForCover = true } }
                if state.paidTools {
                    if !draft.sourceURL.isEmpty { Button("Get source image") { Task { await state.fetchSourceImageCoverForDraft(id:draftId) } } }
                    Button("Generate cover") { Task { await state.generateAICoverForDraft(id:draftId) } }
                }
                if draft.featuredImageLocalPath != nil || draft.remoteFeaturedImageURL != nil {
                    Button("Remove cover",role:.destructive) {
                        state.mutateDraft(id:draftId) { $0.featuredImageLocalPath = nil; $0.remoteFeaturedImageURL = nil; $0.featuredMediaId = nil; $0.featuredImageOrigin = nil }
                    }
                }
            } label: { Label("Cover",systemImage:"photo") }
            Menu {
                Button("Draft from brief…") { state.showBriefGeneratorSheet = true }
                if state.paidTools { Button("Draft from URL…") { urlInput = draft.sourceURL; showURLInlineBar = true } }
                Divider()
                Button("Edit end summary") { showSummary = true; state.showPublishSheet = true }
                Toggle("Include end summary",isOn:binding.includeEndSummary)
                Button("Preview punctuation changes") { state.stripAllLongDashes(in:draftId) }
                Button("History and export") { state.deskPanel = .library }
                Button("Duplicate") { state.duplicateDraft(draft) }
                Button("Move to local Trash",role:.destructive) { state.deleteDraft(draft) }
            } label: { Image(systemName:"ellipsis.circle") }.accessibilityLabel("Story options")
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize(horizontal:false,vertical:true)
        .foregroundStyle(canvasInkSecondary).font(.system(size:12.5,weight:.medium)).lineLimit(1)
    }

    private var blockNames: [String:String] {
        ["summary":"Summary","callout":"Highlight","takeaways":"Key takeaways","stat":"Statistic","proscons":"Pros and cons","faq":"FAQ","quote":"Pull quote","table":"Table","tip":"Tip","warning":"Warning","cta":"Button","hr":"Divider","image":"Image…"]
    }

    // MARK: - Calm New Story Starter & Inline URL Drafter

    private var starterBar: some View {
        Group {
            if showURLInlineBar {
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
                                Label("Draft & Review", systemImage: "bolt.fill")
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
