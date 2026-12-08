import SwiftUI

/// Ghost / Substack-inspired Pre-Flight Publish Sheet with Live Google SERP & Social Card Previews
struct PublishSheetView: View {
    @Bindable var state: AppState
    let draftIndex: Int
    @Environment(\.dismiss) private var dismiss

    enum PublishMode: String, CaseIterable, Identifiable {
        case publishNow = "Publish Now"
        case wpDraft = "WP Draft"
        case pending = "Submit Review"
        case schedule = "Schedule"
        var id: String { rawValue }
    }

    @State private var mode: PublishMode = .publishNow
    @State private var scheduledDate = Date().addingTimeInterval(3600)
    @State private var showEditorialExtras = false

    private var palette: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.drafts[draftIndex] }
    private var binding: Binding<ArticleDraft> { $state.drafts[draftIndex] }

    private var siteHost: String {
        state.activeSite?.hostLabel ?? "yourblog.com"
    }

    private var fullPermalink: String {
        let base = state.activeSite?.normalizedBaseURL ?? "https://yourblog.com"
        let slug = draft.slug.isEmpty ? EditorialHTMLConverter.slugify(draft.title) : draft.slug
        return "\(base)/\(slug)/"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ready to Publish")
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    if let site = state.activeSite {
                        Text("Publishing to \(site.name) as \(site.authorDisplayName.isEmpty ? site.username : site.authorDisplayName)")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                    } else {
                        Text("No WordPress blog connected yet")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.amber)
                    }
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 28, height: 28)
                        .background(palette.elevatedBg)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Two-Column Editorial Pre-Flight Layout
            HStack(alignment: .top, spacing: 0) {
                // LEFT: Readiness & Pro Live Previews (Google SERP + Social Cards)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        readinessCard
                        if let proPreviews = StudioExtensionRegistry.shared.provider.makePublishPreviewCards(
                            state: state,
                            draftIndex: draftIndex,
                            siteHost: siteHost,
                            permalink: fullPermalink
                        ) {
                            proPreviews
                        } else {
                            corePublishSummaryCard
                        }
                    }
                    .padding(22)
                }
                .frame(maxWidth: .infinity)
                .background(palette.canvasBg)

                Rectangle().fill(palette.hairline).frame(width: 1)

                // RIGHT: Publishing Controls, Slug, Categories & Meta
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Destination Status Picker
                        VStack(alignment: .leading, spacing: 8) {
                            sectionLabel("Publishing Action")
                            Picker("", selection: $mode) {
                                ForEach(PublishMode.allCases) { m in
                                    Text(m.rawValue).tag(m)
                                }
                            }
                            .pickerStyle(.segmented)

                            if mode == .schedule {
                                DatePicker("Publish Date & Time", selection: $scheduledDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                                    .font(.system(size: 12.5))
                                    .padding(.top, 4)
                            }
                        }

                        // Permalink Slug
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                sectionLabel("URL Slug")
                                Spacer()
                                Button("Auto from Title") {
                                    state.drafts[draftIndex].slug = EditorialHTMLConverter.slugify(draft.title)
                                    state.saveState()
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.accent)
                            }
                            TextField("article-url-slug", text: binding.slug)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13, design: .monospaced))
                                .padding(9)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        }

                        // Meta Description
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                sectionLabel("SEO Meta Description")
                                Spacer()
                                Text("\(draft.metaDescription.count)/155")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(draft.metaDescription.count > 160 ? palette.accent : palette.inkMuted)
                            }
                            TextEditor(text: binding.metaDescription)
                                .font(.system(size: 12.5))
                                .frame(height: 68)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        }

                        // Categories
                        if !state.categories.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                sectionLabel("Categories")
                                FlowWrap(items: Array(state.categories.prefix(16))) { cat in
                                    let selected = draft.categoryIds.contains(cat.id)
                                    Button {
                                        if selected {
                                            state.drafts[draftIndex].categoryIds.removeAll { $0 == cat.id }
                                        } else {
                                            state.drafts[draftIndex].categoryIds.append(cat.id)
                                        }
                                        state.saveState()
                                    } label: {
                                        Text(cat.name)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(selected ? Color.white : palette.inkPrimary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(selected ? palette.accent : palette.cardBg)
                                            .clipShape(Capsule())
                                            .overlay(Capsule().stroke(selected ? Color.clear : palette.hairline, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Optional Editorial Callouts (Pro Custom Theme Meta)
                        if StudioExtensionRegistry.shared.has(.customEditorialMeta) {
                            DisclosureGroup(isExpanded: $showEditorialExtras) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Key Takeaways (1 bullet per line)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.inkMuted)
                                    TextEditor(text: binding.keyTakeaways)
                                        .font(.system(size: 12))
                                        .frame(height: 66)
                                        .scrollContentBackground(.hidden)
                                        .padding(6)
                                        .background(palette.cardBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(palette.hairline))

                                    Text("Spotlight Fact / Callout Stat")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.inkMuted)
                                    TextField("One standout statistic or insight…", text: binding.spotlightFact)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 12.5))
                                        .padding(8)
                                        .background(palette.cardBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(palette.hairline))
                                }
                                .padding(.top, 8)
                            } label: {
                                sectionLabel("Editorial Callouts & Theme Meta")
                            }
                        }
                    }
                    .padding(22)
                }
                .frame(width: 380)
                .background(palette.listBg)
            }

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Footer Action Bar
            HStack {
                if state.activeSite == nil {
                    Button("+ Connect WordPress Blog") {
                        dismiss()
                        state.showAddBlogSheet = true
                    }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                } else {
                    Label("Exports clean WordPress Gutenberg blocks", systemImage: "square.grid.2x2")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))

                Button {
                    let wpStatus: String
                    switch mode {
                    case .publishNow: wpStatus = "publish"
                    case .wpDraft: wpStatus = "draft"
                    case .pending: wpStatus = "pending"
                    case .schedule: wpStatus = "future"
                    }
                    let sched = mode == .schedule ? scheduledDate : nil
                    Task { await state.publishSelectedDraft(targetWPStatus: wpStatus, scheduledDate: sched) }
                } label: {
                    HStack(spacing: 6) {
                        if state.isBusy {
                            ProgressView().controlSize(.small)
                        }
                        Text(primaryCTALabel)
                    }
                }
                .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: true))
                .disabled(state.isBusy || state.activeSite == nil || draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(palette.sidebarBg)
        }
        .frame(width: 860, height: 610)
        .preferredColorScheme(state.studioTheme.colorScheme)
    }

    private var primaryCTALabel: String {
        switch mode {
        case .publishNow: return draft.remoteWPId == nil ? "Publish Live Now" : "Update Live Post"
        case .wpDraft: return "Save as WP Draft"
        case .pending: return "Submit for Review"
        case .schedule: return "Schedule Post"
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .bold))
            .tracking(0.7)
            .foregroundStyle(palette.inkMuted)
    }

    private var readinessCard: some View {
        HStack(spacing: 16) {
            ReadinessRing(score: draft.readinessScore, palette: palette, size: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text("Editorial & Human-Voice Readiness")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                HStack(spacing: 12) {
                    checkPill("Human voice", ok: draft.longDashCount == 0)
                    checkPill("\(draft.wordCount) words", ok: draft.wordCount >= 300)
                    checkPill("\(draft.headingCount) headings", ok: draft.headingCount >= 2)
                    checkPill("Cover image", ok: draft.featuredImageLocalPath != nil || draft.remoteFeaturedImageURL != nil || draft.featuredMediaId != nil)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(palette.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))
    }

    private func checkPill(_ text: String, ok: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .font(.system(size: 11))
                .foregroundStyle(ok ? palette.sage : palette.inkMuted)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
        }
    }

    private var corePublishSummaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Article Overview")
            VStack(alignment: .leading, spacing: 6) {
                Text(draft.title.isEmpty ? "Untitled Story" : draft.title)
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Text(fullPermalink)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(palette.inkMuted)
                if !draft.excerpt.isEmpty {
                    Text(draft.excerpt)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.top, 2)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))
        }
    }
}

/// Clean wrapping layout for category pills
struct FlowWrap<Data: RandomAccessCollection, Content: View>: View where Data.Element: Identifiable {
    let items: Data
    @ViewBuilder let content: (Data.Element) -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(items) { item in
                content(item)
            }
        }
    }
}
