import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Calm Editorial Paper & Craft Writing Studio
struct EditorStudioView: View {
    @Bindable var state: AppState
    let draftIndex: Int

    @State private var editorHeight: CGFloat = 520
    @State private var showURLInlineBar = false
    @State private var urlInput = ""
    @State private var angleInput = ""
    @State private var pastedNotesInput = ""
    @State private var showPasteNotes = false
    @State private var coverHover = false

    private var palette: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.drafts[draftIndex] }
    private var binding: Binding<ArticleDraft> { $state.drafts[draftIndex] }

    var body: some View {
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
                                state.stripAllLongDashesInSelected()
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
                        .onChange(of: draft.title) { _, newVal in
                            if state.drafts[draftIndex].remoteWPId == nil && state.drafts[draftIndex].slug.isEmpty {
                                state.drafts[draftIndex].slug = EditorialHTMLConverter.slugify(newVal)
                            }
                            state.drafts[draftIndex].updatedAt = Date()
                            state.saveState()
                        }

                    // Subtitle / Editorial Dek
                    TextField("Add a crisp subtitle or lead summary…", text: binding.excerpt, axis: .vertical)
                        .font(.system(size: 17.5, weight: .regular))
                        .foregroundStyle(palette.inkSecondary)
                        .textFieldStyle(.plain)
                        .lineSpacing(4)
                        .onChange(of: draft.excerpt) { _, _ in
                            state.drafts[draftIndex].updatedAt = Date()
                            state.saveState()
                        }

                    Rectangle()
                        .fill(palette.hairline.opacity(0.75))
                        .frame(height: 1)
                        .padding(.vertical, 2)

                    // True Visual WYSIWYG Editorial Canvas
                    RichEditorWebView(
                        draftId: draft.id,
                        revision: state.triggerEditorRevision,
                        html: binding.htmlBody,
                        theme: state.studioTheme,
                        enableInlineAICopilot: StudioExtensionRegistry.shared.has(.inlineAICopilot),
                        measuredHeight: $editorHeight,
                        onContentChanged: { _ in
                            state.drafts[draftIndex].updatedAt = Date()
                            state.saveState()
                        },
                        onRequestAIRewrite: { selectedText, instruction in
                            try await state.rewriteSelectedPassage(selectedText, instruction: instruction)
                        }
                    )
                    .frame(height: editorHeight)
                }
                .frame(maxWidth: 710, alignment: .leading)
                .padding(.horizontal, 48)
                .padding(.top, 34)
                .padding(.bottom, 64)
                .frame(maxWidth: .infinity)
            }
            .background(palette.canvasBg)
        }
        .background(palette.canvasBg)
        .onChange(of: draft.id) { _, _ in
            showURLInlineBar = false
            urlInput = draft.sourceURL
            angleInput = ""
            pastedNotesInput = ""
            showPasteNotes = false
        }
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
                    .background(palette.elevatedBg.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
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
                .background(palette.elevatedBg.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Open AI & Action Command Palette (⌘K)")

            // AI Polish Menu
            Menu {
                if StudioExtensionRegistry.shared.has(.urlArticleExtractor) {
                    Button("Draft / Redraft from Source URL…") {
                        urlInput = draft.sourceURL
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            showURLInlineBar = true
                        }
                    }
                    Divider()
                }
                Button("Humanize & Remove AI Clichés") {
                    Task { await state.runWholeDraftAIAssist(instruction: "Rewrite to sound 100% natural, crisp, and human-written. Remove any AI filler words, stiff transitions, or em-dashes while preserving every fact.") }
                }
                Button("Sharpen Headline & Subtitle") {
                    Task { await state.runWholeDraftAIAssist(instruction: "Craft a stronger, sharper broadsheet headline (55-80 chars) and crisp 1-2 sentence subtitle while keeping the body intact.") }
                }
                Button("Generate SEO Metadata & Key Highlights") {
                    Task { await state.runWholeDraftAIAssist(instruction: "Generate an optimized 140-155 char meta description, 3 sharp factual key takeaways, and a 1-sentence spotlight stat without changing the article body.") }
                }
                Divider()
                Button("Strip All Em-Dashes Instantly") {
                    state.stripAllLongDashesInSelected()
                }
            } label: {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.inkPrimary)
                    .frame(width: 28, height: 28)
                    .background(palette.elevatedBg.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 30)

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
        .padding(.leading, state.isFocusMode ? 80 : 18)
        .padding(.trailing, 18)
        .padding(.vertical, 10)
        .background(palette.canvasBg)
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
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(highlight ? palette.accent : palette.inkSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(highlight ? palette.accentSoft : palette.elevatedBg.opacity(0.75))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var sourceAttributionRibbon: some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accent)
            Text("Source:")
                .font(.system(size: 12))
                .foregroundStyle(palette.inkMuted)
            if let u = URL(string: draft.sourceURL) {
                Link(u.host ?? draft.sourceURL, destination: u)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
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
                state.drafts[draftIndex].featuredImageLocalPath = nil
                state.drafts[draftIndex].remoteFeaturedImageURL = nil
                state.drafts[draftIndex].featuredMediaId = nil
                state.saveState()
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
                        state.drafts[draftIndex].categoryIds = [cat.id]
                        state.saveState()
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
            state.drafts[draftIndex].featuredImageLocalPath = url.path
            state.drafts[draftIndex].featuredMediaId = nil
            state.saveState()
        }
    }
}
