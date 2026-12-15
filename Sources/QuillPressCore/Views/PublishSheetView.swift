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

    @State private var coverApproved = false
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

    enum Panel: String, CaseIterable {
        case details = "Details", appearance = "Appearance", optimization = "Optimization", send = "Publish"
        var icon: String {
            switch self {
            case .details: return "doc.text"
            case .appearance: return "photo"
            case .optimization: return "checklist"
            case .send: return "paperplane"
            }
        }
    }
    @State private var panel: Panel = .send
    @State private var privateOnly = false
    @State private var confirmedSite: UUID?
    @State private var confirm = false
    @State private var tags: [WordPressService.Term] = []
    @State private var authors: [WordPressService.Term] = []
    @State private var tagQuery = ""
    @State private var formNotice = ""
    @State private var selectedDestination: UUID?
    var author: String {
        if let id = draft.authorID { return authors.first { $0.id == id }?.name ?? "Author #\(id)" }
        guard let site = state.activeSite else { return "No site connected" }
        return site.authorDisplayName.isEmpty ? site.username : site.authorDisplayName
    }
    var target: String {
        switch mode {
        case .publishNow: return privateOnly ? "private" : "publish"
        case .pending: return "pending"
        case .schedule: return "future"
        case .wpDraft: return "draft"
        }
    }
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:6) {
                Text("Review story").font(.system(size:24,weight:.bold,design:.serif)).padding(.bottom,16)
                ForEach(Panel.allCases,id:\.self) { tab in
                    Button { panel = tab } label: {
                        Label(tab.rawValue,systemImage:tab.icon).font(.system(size:14,weight:.medium))
                            .frame(maxWidth:.infinity,alignment:.leading).padding(11).contentShape(Rectangle())
                            .foregroundStyle(panel == tab ? palette.accent : palette.inkSecondary)
                            .background(panel == tab ? palette.accentSoft : Color.clear,in:RoundedRectangle(cornerRadius:8))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Text("DESTINATION").font(.system(size:10.5,weight:.semibold)).tracking(1.4).foregroundStyle(palette.inkMuted)
                Text(state.activeSite?.hostLabel ?? "Local draft").font(.headline).textSelection(.enabled)
                Text(author).foregroundStyle(palette.inkSecondary)
                if let id = draft.remoteWPId { Text("Update post #\(id)").foregroundStyle(palette.inkMuted) }
            }.padding(22).frame(width:215).background(palette.sidebarBg)
            Divider()
            VStack(spacing:0) {
                ScrollView {
                    VStack(alignment:.leading,spacing:20) {
                        Text(panel.rawValue).font(.system(size:26,weight:.semibold,design:.serif))
                        switch panel {
                        case .details: details
                        case .appearance: appearance
                        case .optimization: optimization
                        case .send: destination
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(28)
                }.id(panel)
                if let message = state.errorToast { Text(message).foregroundStyle(.red).padding(.horizontal) }
                Divider()
                HStack {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Spacer()
                    if panel != .send {
                        Button("Review publishing options") { panel = .send }.buttonStyle(EditorialPillButtonStyle(palette:palette,isPrimary:true))
                    } else if state.activeSite == nil {
                        Button("Connect WordPress…") {
                            dismiss()
                            Task { @MainActor in try? await Task.sleep(for:.milliseconds(350)); state.showAddBlogSheet = true }
                        }.buttonStyle(EditorialPillButtonStyle(palette:palette,isPrimary:true))
                    } else {
                        Button(state.isBusy ? "Sending…" : primaryCTALabel) { confirmedSite = state.activeSite?.id; confirm = true }
                            .buttonStyle(EditorialPillButtonStyle(palette:palette,isPrimary:true))
                            .disabled(state.isBusy || state.isSyncing || selectedDestination != state.activeSite?.id || (draft.remoteFeaturedImageURL != nil && draft.featuredMediaId == nil && !coverApproved) || draft.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }.padding(20)
            }.background(palette.canvasBg)
        }.frame(width:880,height:620).foregroundStyle(palette.inkPrimary).tint(palette.accent)
        .interactiveDismissDisabled(state.isBusy)
        .alert(primaryCTALabel + "?",isPresented:$confirm) {
            Button("Cancel",role:.cancel) {}
            Button(primaryCTALabel) {
                let destination = confirmedSite
                let status = target
                let date = mode == .schedule ? scheduledDate : nil
                Task {
                    guard let destination, state.activeSite?.id == destination, destination == selectedDestination else { state.errorToast = "Destination changed. Reopen review."; return }
                    await state.publishDraft(id:draftId,targetWPStatus:status,scheduledDate:date)
                }
            }
        } message: {
            Text("\(draft.title)\n\(siteHost) · \(author)\n\(draft.remoteWPId.map { "Update #\($0)" } ?? "Create a new post")\n\(mode == .schedule ? scheduledDate.formatted() + " " + TimeZone.current.identifier : primaryCTALabel)")
        }
        .preferredColorScheme(state.studioTheme.colorScheme)
        .onAppear {
            selectedDestination = state.activeSite?.id
            switch draft.status {
            case .scheduled: mode = .schedule; scheduledDate = draft.scheduledDate ?? scheduledDate
            case .published: mode = .publishNow
            case .privatePost: mode = .publishNow; privateOnly = true
            case .pendingReview: mode = .pending
            default: mode = .wpDraft
            }
            if state.plannedID == draftId, let date = state.plannedDate { scheduledDate = date; mode = .schedule }
            state.plannedDate = nil; state.plannedID = nil
        }
        .onChange(of:state.selectedDraftId) { _, id in if id != draftId { dismiss() } }
    }

    @ViewBuilder private var destination:some View {
        Text(draft.title.isEmpty ? "Add a title before sending" : draft.title).font(.system(size:21,weight:.medium,design:.serif))
        if let site = state.activeSite {
            Label(site.normalizedBaseURL,systemImage:"globe").foregroundStyle(palette.accent)
            Text("Author · " + author).foregroundStyle(palette.inkSecondary)
        } else {
            Text("Connect your WordPress site to publish. Your draft is saved on this Mac.").foregroundStyle(palette.inkSecondary)
        }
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

        if mode == .publishNow {
            Picker("Visibility",selection:$privateOnly) {
                Text("Public").tag(false)
                Text("Private").tag(true)
            }.pickerStyle(.segmented)
        }
        if mode == .schedule { Label(TimeZone.current.identifier + " · Public",systemImage:"clock") }
        if [.published,.privatePost].contains(draft.status) && mode != .publishNow {
            Text("Changing this post’s status can remove it from the live site.").foregroundStyle(palette.amber)
        }
        if let quality = draft.sourceQuality { Text("Source · " + quality) }
        if draft.remoteFeaturedImageURL != nil && draft.featuredMediaId == nil {
            Toggle("I have rights to publish this cover", isOn:$coverApproved)
        }
        if draft.siteId != nil && draft.siteId != state.activeSite?.id { Text("Select the story’s original site or copy to another blog.").foregroundStyle(.red) }
        Divider()
        Button { panel = .optimization } label: { Label("Review editorial suggestions · \(draft.readinessScore)/100",systemImage:"checklist") }.buttonStyle(.link)
    }

    @ViewBuilder private var details: some View {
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
                        // Categories (True intrinsic-width FlowLayout — zero bloated 2-line capsules)
                        if !state.categories.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                sectionLabel("Categories")
                                EditorialFlowLayout(spacing: 6, rowSpacing: 7) {
                                    ForEach(state.categories) { cat in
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

        if let site = state.activeSite {
            Picker("Author",selection: Binding(get:{draft.authorID ?? 0},set:{ id in binding.authorID.wrappedValue = id == 0 ? nil : id })) {
                if draft.remoteWPId == nil { Text("Signed-in author").tag(0) }
                if let id = draft.authorID, !authors.contains(where:{$0.id == id}) { Text("Author #\(id)").tag(id) }
                ForEach(authors) { Text($0.name).tag($0.id) }
            }.task(id:site.id) {
                do { authors = try await WordPressService.choices(site:site,password:state.currentWPPassword(for:site),authors:true) }
                catch { if !Task.isCancelled { formNotice = "Could not load authors. Existing author retained." } }
            }
            sectionLabel("WordPress tags")
            TextField("Find existing tags",text:$tagQuery)
                .task(id:tagQuery) {
                    do {
                        try await Task.sleep(for:.milliseconds(300))
                        let result = try await WordPressService.choices(site:site,password:state.currentWPPassword(for:site),authors:false,query:tagQuery)
                        try Task.checkCancellation()
                        tags = result
                    } catch { if !Task.isCancelled { formNotice = "Tags unavailable. Existing tags retained." } }
                }
            EditorialFlowLayout(spacing:7,rowSpacing:7) {
                ForEach(tags) { tag in
                    let selected = draft.tagIDs?.contains(tag.id) == true
                    Button {
                        var ids = draft.tagIDs ?? []
                        if selected { ids.removeAll { $0 == tag.id } } else { ids.append(tag.id) }
                        binding.tagIDs.wrappedValue = ids
                    } label: { Text((selected ? "✓ " : "") + tag.name).padding(6).background(selected ? palette.accentSoft : palette.elevatedBg,in:RoundedRectangle(cornerRadius:6)) }.buttonStyle(.plain)
                }
            }
            Text(formNotice).foregroundStyle(palette.inkMuted)
        }
    }

    @ViewBuilder private var appearance: some View {
        sectionLabel("Subtitle / excerpt")
        TextField("Short description",text:binding.excerpt,axis:.vertical).lineLimit(2...6)
        if draft.featuredImageLocalPath != nil || draft.remoteFeaturedImageURL != nil {
            TextField("Cover alt text",text:binding.featuredImageAlt)
            if draft.featuredMediaId != nil { Text("Existing media uses the alt text saved in WordPress.").font(.callout) }
        }
        corePublishSummaryCard
        if let cards = StudioExtensionRegistry.shared.provider.makePublishPreviewCards(state:state,draftId:draftId,siteHost:siteHost,permalink:fullPermalink) { cards }
                        // Inshorts 60-Word End-of-Article Summary (Core + Pro, Synced with Editor Toggle)
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 8) {
                                sectionLabel("End summary")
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

    }

    @ViewBuilder private var optimization: some View {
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

        readinessCard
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

    private var primaryCTALabel: String {
        switch mode {
        case .publishNow: return privateOnly ? "Publish privately" : draft.remoteWPId == nil ? "Publish Live Now" : "Update Live Post"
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
                        Text("Editorial checklist")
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
