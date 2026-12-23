import SwiftUI

extension AppState {
    func toggleInspector() {
        assistantOpen = false
        inspectorOpen.toggle()
    }
}

struct StoryInspector: View {
    @Bindable var state: AppState
    let draftID: UUID
    @State private var authors: [WordPressService.Term] = []
    var body: some View {
        VStack(spacing:0) {
            HStack {
                Text("Story details").font(.headline)
                Spacer()
                Button { state.inspectorOpen = false } label: { Image(systemName:"xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Close inspector")
            }.padding(18)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    Text("Featured image").font(.system(size:13,weight:.semibold))
                    FeaturedImageView(state:state,draftID:draftID,compact:true)
                    Divider()
                    StoryFields(state:state,draftId:draftID,authors:$authors)
                    Divider()
                    Button("Review publishing options…") { state.showPublishSheet = true }.buttonStyle(.link)
                }.padding(18)
            }
        }.background(state.palette.listBg).foregroundStyle(state.palette.inkPrimary)
    }
}

struct StoryFields: View {
    @Bindable var state: AppState
    let draftId: UUID
    private var palette: EditorialPalette { state.palette }
    private var draft: ArticleDraft { state.draft(for:draftId) ?? ArticleDraft.empty() }
    private var binding: Binding<ArticleDraft> { state.draftBinding(for:draftId) }
    @State private var tags: [WordPressService.Term] = []
    @Binding var authors: [WordPressService.Term]
    @State private var tagQuery = ""
    @State private var formNotice = ""
    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .bold))
            .tracking(0.7)
            .foregroundStyle(palette.inkMuted)
    }

    @ViewBuilder var body: some View {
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
                if draft.authorID == nil || draft.remoteWPId == nil { Text("Signed-in author").tag(0) }
                if let id = draft.authorID, !authors.contains(where:{$0.id == id}) { Text("Author #\(id)").tag(id) }
                ForEach(authors) { Text($0.name).tag($0.id) }
            }.task(id:site.id) {
                do {
                    let result = try await WordPressService.choices(site:site,password:state.currentWPPassword(for:site),authors:true)
                    try Task.checkCancellation()
                    authors = result
                }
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
            if !formNotice.isEmpty { Text(formNotice).foregroundStyle(palette.inkMuted) }
        }
    }

}
