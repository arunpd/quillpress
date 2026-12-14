import SwiftUI

/// Ghost / Substack-inspired Pre-Flight Publish Sheet with Live Google SERP & Social Card Previews
struct PublishSheetView: View {
    @Bindable var state: AppState
    let draftId: UUID
    @Environment(\.dismiss) private var dismiss

    enum PublishMode: String, CaseIterable, Identifiable, Hashable {
        case publishNow = "Publish Now"
        case wpDraft = "WP Draft"
        case pending = "Review"
        case schedule = "Schedule"
        var id: String { rawValue }
    }

    private enum FocusTarget: Hashable {
        case slug, meta, endSummary, takeaways, spotlight
    }

    @State private var mode: PublishMode = .publishNow
    @State private var scheduledDate = Date().addingTimeInterval(3600)
    @State private var showEditorialExtras = false
    @State private var selectedAuditFilter: DiscoveryPillar? = nil
    @State private var showFullChecklist = true
    @FocusState private var focusedField: FocusTarget?

    private var palette: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.draft(for: draftId) ?? ArticleDraft.empty(siteId: state.activeSite?.id) }
    private var binding: Binding<ArticleDraft> { state.draftBinding(for: draftId) }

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
            .padding(.vertical, 16)
            .background(palette.sidebarBg)

            Rectangle().fill(palette.hairline).frame(height: 1)

            // Two-Column Editorial Pre-Flight Layout
            HStack(alignment: .top, spacing: 0) {
                // LEFT: Readiness & Pro Live Previews (Google SERP + Social Cards)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        readinessCard
                        if let proPreviews = StudioExtensionRegistry.shared.provider.makePublishPreviewCards(
                            state: state,
                            draftId: draftId,
                            siteHost: siteHost,
                            permalink: fullPermalink
                        ) {
                            proPreviews
                        } else {
                            corePublishSummaryCard
                        }
                    }
                    .padding(20)
                }
                .frame(maxWidth: .infinity)
                .background(palette.canvasBg)

                Rectangle().fill(palette.hairline).frame(width: 1)

                // RIGHT: Publishing Controls, Slug, Categories & Meta
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Bespoke Editorial Segmented Control
                        VStack(alignment: .leading, spacing: 8) {
                            sectionLabel("Publishing Action")
                            EditorialSegmentedControl(
                                options: PublishMode.allCases,
                                selection: $mode,
                                palette: palette
                            ) { $0.rawValue }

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
                                    state.mutateDraft(id: draftId, saveImmediately: true) { d in
                                        d.slug = EditorialHTMLConverter.slugify(d.title)
                                    }
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.accent)
                            }
                            TextField("article-url-slug", text: binding.slug)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .focused($focusedField, equals: .slug)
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
                                .foregroundStyle(palette.inkPrimary)
                                .focused($focusedField, equals: .meta)
                                .frame(height: 68)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                        }

                        // Inshorts 60-Word End-of-Article Summary (Core + Pro, Synced with Editor Toggle)
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 8) {
                                sectionLabel("Inshorts 60w Summary")
                                if draft.includeEndSummary {
                                    let wc = draft.endSummaryWordCount
                                    Text(wc == 0 ? "Empty" : "\(wc)w")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle((50...64).contains(wc) ? palette.sage : palette.amber)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(((50...64).contains(wc) ? palette.sage : palette.amber).opacity(0.12))
                                        .clipShape(Capsule())
                                }
                                Spacer()
                                if draft.includeEndSummary {
                                    Button(draft.hasEndSummaryContent ? "Regenerate" : "Generate 60w") {
                                        Task { await state.generateInshortsSummary(for: draftId) }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                    .disabled(state.isBusy)
                                }
                                Toggle("Include end-of-article summary", isOn: Binding(
                                    get: { draft.includeEndSummary },
                                    set: { newVal in
                                        state.mutateDraft(id: draftId, saveImmediately: true) { d in
                                            d.includeEndSummary = newVal
                                            d.updatedAt = Date()
                                        }
                                    }
                                ))
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .labelsHidden()
                            }

                            if draft.includeEndSummary {
                                TextEditor(text: Binding(
                                    get: { draft.endSummary },
                                    set: { newVal in
                                        state.mutateDraft(id: draftId, saveImmediately: false) { d in
                                            d.endSummary = newVal
                                            d.updatedAt = Date()
                                        }
                                    }
                                ))
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkPrimary)
                                .focused($focusedField, equals: .endSummary)
                                .frame(height: 76)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(palette.cardBg)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                            } else {
                                Text("Omitted when publishing to WordPress.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.inkMuted)
                                    .padding(.vertical, 2)
                            }
                        }

                        // Categories (True intrinsic-width FlowLayout — zero bloated 2-line capsules)
                        if !state.categories.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                sectionLabel("Categories")
                                EditorialFlowLayout(spacing: 6, rowSpacing: 7) {
                                    ForEach(Array(state.categories.prefix(16))) { cat in
                                        let selected = draft.categoryIds.contains(cat.id)
                                        Button {
                                            state.mutateDraft(id: draftId, saveImmediately: true) { d in
                                                if selected {
                                                    d.categoryIds.removeAll { $0 == cat.id }
                                                } else {
                                                    d.categoryIds.append(cat.id)
                                                }
                                            }
                                        } label: {
                                            Text(cat.name)
                                                .font(.system(size: 11.5, weight: .medium))
                                                .lineLimit(1)
                                                .fixedSize()
                                                .foregroundStyle(selected ? Color.white : palette.inkPrimary)
                                                .padding(.horizontal, 11)
                                                .padding(.vertical, 5)
                                                .background(selected ? palette.accentFill : palette.cardBg)
                                                .clipShape(Capsule())
                                                .overlay(Capsule().stroke(selected ? Color.clear : palette.hairline, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }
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
                                        .foregroundStyle(palette.inkPrimary)
                                        .focused($focusedField, equals: .takeaways)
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
                                        .foregroundStyle(palette.inkPrimary)
                                        .focused($focusedField, equals: .spotlight)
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
                    .padding(20)
                }
                .frame(width: 390)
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
                    Task { await state.publishDraft(id: draftId, targetWPStatus: wpStatus, scheduledDate: sched) }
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
        .frame(width: 880, height: 660)
        .preferredColorScheme(state.studioTheme.colorScheme)
        .onAppear {
            // Clear automatic macOS first-responder text selection on URL Slug
            DispatchQueue.main.async {
                focusedField = nil
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
        }
        .onChange(of: state.draftIndex(for: draftId)) { _, newIdx in
            if newIdx == nil { dismiss() }
        }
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
        let audit = draft.discoveryAudit
        let visibleChecks = audit.checks(for: selectedAuditFilter)
        let missingCount = audit.totalCount - audit.passedCount

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ReadinessRing(score: audit.overallScore, palette: palette, size: 50)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("SEO · AEO · GEO Readiness")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                showFullChecklist.toggle()
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text("\(audit.passedCount)/\(audit.totalCount)")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                Image(systemName: showFullChecklist ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(palette.elevatedBg)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    // Pillar Score Filter Pills (All · SEO · AEO · GEO)
                    HStack(spacing: 6) {
                        pillarFilterChip(title: "All", score: nil, isSelected: selectedAuditFilter == nil) {
                            selectedAuditFilter = nil
                            showFullChecklist = true
                        }
                        pillarFilterChip(title: "SEO", score: audit.seoScore, isSelected: selectedAuditFilter == .seo) {
                            selectedAuditFilter = (selectedAuditFilter == .seo) ? nil : .seo
                            showFullChecklist = true
                        }
                        pillarFilterChip(title: "AEO", score: audit.aeoScore, isSelected: selectedAuditFilter == .aeo) {
                            selectedAuditFilter = (selectedAuditFilter == .aeo) ? nil : .aeo
                            showFullChecklist = true
                        }
                        pillarFilterChip(title: "GEO", score: audit.geoScore, isSelected: selectedAuditFilter == .geo) {
                            selectedAuditFilter = (selectedAuditFilter == .geo) ? nil : .geo
                            showFullChecklist = true
                        }
                    }
                }
            }

            if showFullChecklist {
                Rectangle().fill(palette.hairline.opacity(0.8)).frame(height: 1)

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(visibleChecks) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: item.passed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(item.passed ? palette.sage : palette.amber)
                                .padding(.top, 1.5)

                            VStack(alignment: .leading, spacing: 1.5) {
                                HStack(spacing: 6) {
                                    Text(item.pillar.rawValue)
                                        .font(.system(size: 9, weight: .bold))
                                        .tracking(0.5)
                                        .foregroundStyle(item.passed ? palette.inkMuted : palette.accent)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(item.passed ? palette.elevatedBg : palette.accentSoft)
                                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    Text(item.label)
                                        .font(.system(size: 12, weight: item.passed ? .medium : .semibold))
                                        .foregroundStyle(item.passed ? palette.inkSecondary : palette.inkPrimary)
                                }
                                if !item.passed {
                                    Text(item.hint)
                                        .font(.system(size: 11))
                                        .foregroundStyle(palette.inkMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }

                if missingCount > 0 {
                    HStack(spacing: 8) {
                        Text("\(missingCount) item\(missingCount == 1 ? "" : "s") can be improved before publishing")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                        Spacer()
                        if StudioExtensionRegistry.shared.has(.aiEditorialAutomations) {
                            Button {
                                Task {
                                    await state.runWholeDraftAIAssist(
                                        instruction: "Optimize for SEO, AEO, and GEO without altering the core reporting: craft a crisp 135-155 char meta description, 3 sharp factual key takeaways, a 1-sentence spotlight stat with concrete data, clean URL slug, descriptive image alt text, and ensure zero em-dashes."
                                    )
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 10.5, weight: .semibold))
                                    Text("Auto-Fix SEO/AEO/GEO")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(palette.accentSoft)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(state.isBusy)
                        } else if state.showProFeaturePreviews {
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    state.activeProUpgradeTopic = .aiAutomations
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 10.5, weight: .semibold))
                                    Text("Auto-Fix SEO/AEO/GEO")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("PRO")
                                        .font(.system(size: 8.5, weight: .heavy))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(palette.accent.opacity(0.16))
                                        .clipShape(Capsule())
                                }
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(palette.accentSoft)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .help("Upgrade to QuillPress Pro for 1-click AI Auto-Fix of SEO, AEO, and GEO checks")
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(14)
        .background(palette.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))
    }

    private func pillarScoreColor(_ score: Int) -> Color {
        if score >= 80 { return palette.sage }
        if score >= 50 { return palette.amber }
        return palette.accent
    }

    private func pillarFilterChip(title: String, score: Int?, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 10.5, weight: .bold))
                if let score {
                    Text("\(score)%")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(isSelected ? .white.opacity(0.95) : pillarScoreColor(score))
                }
            }
            .foregroundStyle(isSelected ? .white : palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(isSelected ? palette.accentFill : palette.elevatedBg)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var corePublishSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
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
                    Divider().padding(.vertical, 4)
                    HStack(spacing: 6) {
                        Text("END SUMMARY (INSHORTS)")
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(palette.inkMuted)
                        Spacer()
                        Text(draft.includeEndSummary
                             ? (draft.hasEndSummaryContent ? "Included · \(draft.endSummaryWordCount) words" : "ON · Empty")
                             : "Omitted")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(draft.includeEndSummary && draft.hasEndSummaryContent ? palette.sage : palette.inkMuted)
                    }
                    if draft.includeEndSummary && draft.hasEndSummaryContent {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Summary")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(palette.inkPrimary)
                            Text(EditorialHTMLConverter.sanitizeEndSummary(draft.endSummary))
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkSecondary)
                                .lineSpacing(2)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))
            }

            if state.showProFeaturePreviews {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        sectionLabel("Google SERP & Social Card Previews")
                        Spacer()
                        Text("PRO")
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(palette.accentSoft)
                            .clipShape(Capsule())
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(siteHost)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                        Text(draft.title.isEmpty ? "Your Headline in Google Search Results" : draft.title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.blue.opacity(0.85))
                            .lineLimit(1)
                        Text(draft.metaDescription.isEmpty
                             ? "Preview exact Google truncation, X/LinkedIn social cards, and WhatsApp link metadata before hitting publish."
                             : draft.metaDescription)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)

                        Divider().padding(.vertical, 4)

                        HStack(spacing: 10) {
                            Text("Included in QuillPress Pro ($49 one-time)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                            Spacer()
                            Button("Unlock Previews →") {
                                dismiss()
                                state.activeProUpgradeTopic = .serpPreviews
                            }
                            .buttonStyle(EditorialPillButtonStyle(palette: palette, isPrimary: false))
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.sidebarBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                }
            }
        }
    }
}
