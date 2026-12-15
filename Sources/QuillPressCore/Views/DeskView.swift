import SwiftUI

public struct LibraryCommands: Commands {
    @Bindable var state: AppState
    public init(state: AppState) { self.state = state }
    public var body: some Commands {
        CommandMenu("Library") {
            Group {
            Button("Save Now") { state.saveStateImmediately() }.keyboardShortcut("s")
            Button("Library & History") { state.deskPanel = .library }.keyboardShortcut("l", modifiers: [.command,.shift])
            Button("Editing Tools") { state.deskPanel = .tools }.keyboardShortcut(KeyEquivalent(state.desk.shortcuts["tools"]?.first ?? "e"), modifiers: [.command,.option])
            Divider()
            Button("Import Markdown or HTML…") { state.importFile() }.keyboardShortcut("o")
            Button("Export Markdown…") { state.exportFile("md") }.disabled(state.selectedDraft == nil)
            Button("Export HTML…") { state.exportFile("html") }.disabled(state.selectedDraft == nil)
            if let story = state.desk.trash.first {
                Button("Undo Move to Trash") { state.restoreTrash(story) }
            }
            }.disabled(state.blocked != nil || state.isBusy)
        }
    }
}


struct DeskView: View {
    @Bindable var state: AppState
    @State var panel: DeskPanel
    @State private var find = ""
    @State private var replacement = ""
    @State private var omitted: Set<String> = []
    @State private var confirmReplace = false
    @State private var confirmRetry = false
    @AppStorage("qp.studio.rate") private var rate = 0.0
    @AppStorage("qp.studio.limit") private var limit = 0
    @AppStorage("qp.studio.used") private var used = 0
    var body: some View {
        VStack(alignment:.leading, spacing: 16) {
            HStack {
                Text(panel == .calendar ? "Editorial calendar" : panel == .compare ? "Compare versions" : "Writing desk").font(.system(size:24,weight:.bold,design:.serif))
                Spacer()
                Button("Done") { state.deskPanel = nil }.keyboardShortcut(.cancelAction)
            }
            Picker("View", selection: $panel) {
                ForEach(DeskPanel.allCases.filter { available($0) }) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            if let message = state.errorToast { Text(message).foregroundStyle(.red).textSelection(.enabled) }
            ScrollView {
                VStack(alignment:.leading, spacing: 16) {
                    if available(panel) {
                        switch panel {
                        case .library: if state.showingTrash { trash } else { library }
                        case .compare: comparison
                        case .tools: tools
                        case .calendar: planner
                        case .insights: insights
                        case .newsroom: newsroom
                        }
                    } else { Text("Activate Pro to use this tool.") }
                }.frame(maxWidth:.infinity, alignment:.leading).padding(4)
            }
        }.padding(24).frame(width: 800,height: 620).background(state.palette.canvasBg).tint(state.palette.accent).preferredColorScheme(state.studioTheme.colorScheme)
        .onDisappear { state.showingTrash = false }
        .onChange(of: state.deskPanel) { _, value in if let value { panel = value } }
    }
    func available(_ tab: DeskPanel) -> Bool {
        switch tab {
        case .library, .tools: return true
        case .compare: return state.pendingProposal != nil
        default: return state.paidTools
        }
    }
    func heading(_ title: String) -> some View { Text(title).font(.headline).padding(.top, 6) }
    @ViewBuilder var trash:some View {
        HStack { heading("Local Trash"); Spacer(); Button("Show library") { state.showingTrash = false } }
        Text("Restoring a story here leaves WordPress unchanged.").foregroundStyle(.secondary)
        if state.desk.trash.isEmpty { Text("No discarded stories.") }
        ForEach(state.desk.trash) { d in
            HStack { Text(d.title.isEmpty ? "Untitled" : d.title); Spacer(); Button("Restore") { state.restoreTrash(d) } }
        }
    }
    @ViewBuilder var library: some View {
        HStack {
            Button("Import…") { state.importFile() }
            if let d = state.selectedDraft {
                Button("Export HTML") { state.exportFile("html") }
                Button("Export Markdown") { state.exportFile("md") }
                Menu("Copy to blog") {
                    ForEach(state.sites) { site in Button(site.name) { state.htmlCopy(d, site: site.id) } }
                }.disabled(state.sites.isEmpty)
                Button(d.queued == true ? "Unqueue" : "Queue offline") {
                    state.mutateDraft(id:d.id,saveImmediately:true) { $0.queued = $0.queued != true }
                }
            }
        }
        if let d = state.selectedDraft {
            Text(d.title.isEmpty ? "Untitled" : d.title).font(.title3.bold())
            Text(d.remoteWPId == nil ? "Local story" : d.changed ? "Local changes since sync" : "Last synced with WordPress").foregroundStyle(.secondary)
            if let remote = state.conflicts[d.id] {
                Button("Compare WordPress changes") { state.compareWith(remote, base:d) }
                Button("Keep local edits as a separate draft") { state.htmlCopy(d) }
            }
            if d.outcomeUnknown == true {
                Toggle("I checked WordPress and confirmed the request did not complete", isOn:$confirmRetry)
                Button("Allow another attempt") { state.mutateDraft(id:d.id,saveImmediately:true) { $0.outcomeUnknown = nil } }.disabled(!confirmRetry)
            }
            HStack {
                heading("Revision history")
                Button("Snapshot") { state.checkpoint(d,force:true); state.saveStateImmediately() }
            }
            ForEach(Array((state.desk.history[d.id.uuidString] ?? []).enumerated()),id:\.offset) { _, item in
                HStack {
                    Text(item.updatedAt.formatted()); Text(item.title).lineLimit(1); Spacer()
                    Button("Compare") { state.compareWith(item,base:d) }
                    Button("Restore as copy") { state.htmlCopy(item) }
                }
            }
        }
        Divider()
        heading("Offline queue · review before sending")
        ForEach(state.drafts.filter { $0.queued == true }) { d in
            HStack {
                Button(d.title.isEmpty ? "Untitled" : d.title) { state.openStory(d) }
                Spacer()
                Button("Review for upload") {
                    state.openStory(d)
                    Task { @MainActor in
                        try? await Task.sleep(for:.milliseconds(350))
                        if state.selectedDraftId == d.id { state.showPublishSheet = true }
                    }
                }
            }
        }
        heading("Local Trash")
        ForEach(state.desk.trash) { d in
            HStack { Text(d.title.isEmpty ? "Untitled" : d.title); Spacer(); Button("Restore") { state.restoreTrash(d) } }
        }
        heading("All blogs")
        ForEach(state.drafts) { d in
            Button(d.title.isEmpty ? "Untitled" : d.title) { state.openStory(d) }.lineLimit(1)
        }
    }
    @ViewBuilder var comparison: some View {
        if let before = state.proposalBase, let after = state.pendingProposal {
            HStack {
                Button("Discard") { state.pendingProposal = nil; state.deskPanel = nil }
                Button("Apply to local story") { state.acceptProposal(omitting:omitted) }.buttonStyle(.borderedProminent)
                    .disabled(before.protectedBlocks && state.conflicts[before.id] != after && !BlockText.safeEdit(from:before.originalEditorBody,to:after.htmlBody))
                Text("A snapshot is saved before applying.").font(.caption)
            }
            if state.conflicts[before.id] != after {
                Text("Choose changes to keep").font(.headline)
                EditorialFlowLayout(spacing:12,rowSpacing:8) {
                    ForEach(StoryChange.changes(before,after),id:\.name) { change in
                        Toggle(change.name,isOn:Binding(get:{!omitted.contains(change.name)},set:{ value in
                            if value { omitted.remove(change.name) } else { omitted.insert(change.name) }
                        }))
                    }
                }
            }
            HStack(alignment:.top) {
                column("Current",before,after,.red)
                Divider()
                column("Proposed",after,before,.green)
            }
        }
    }
    func column(_ label:String,_ d:ArticleDraft,_ other:ArticleDraft,_ color:Color) -> some View {
        let previous = Set(other.htmlBody.components(separatedBy:"\n"))
        return VStack(alignment:.leading, spacing:8) {
            heading(label)
            Text(d.title).font(.title3.bold())
            Text(d.excerpt)
            Text([d.assignment,d.stage,d.notes].compactMap { $0 }.joined(separator:" · ")).foregroundStyle(.secondary)
            ForEach(Array(d.htmlBody.components(separatedBy:"\n").enumerated()),id:\.offset) { _, line in
                Text(line).font(.callout.monospaced()).background(previous.contains(line) ? Color.clear : color.opacity(0.13))
            }
            Text([d.metaDescription,d.keyTakeaways,d.spotlightFact,d.endSummary].joined(separator:"\n"))
        }.textSelection(.enabled).frame(width:350,alignment:.leading)
    }
    func revised(_ d: ArticleDraft) -> ArticleDraft {
        var next = d
        next.htmlBody = Prose.replace(d.htmlBody,find:find,with:replacement)
        return next
    }
    @ViewBuilder var tools: some View {
        heading("Find and replace in prose")
        HStack { TextField("Find",text:$find); TextField("Replace with",text:$replacement) }
        if let d = state.selectedDraft, !d.protectedBlocks {
            HStack {
                Button("Preview in story") { state.compareWith(revised(d),base:d) }.disabled(find.isEmpty)
                Button("Replace across local drafts…") { confirmReplace = true }.disabled(find.isEmpty)
                    .confirmationDialog("Replace in all unposted drafts for this blog and save revisions?",isPresented:$confirmReplace) {
                        Button("Replace") {
                            for item in state.activeSiteDrafts where item.remoteWPId == nil && !item.protectedBlocks {
                                let next = revised(item)
                                if next != item {
                                    state.checkpoint(item,force:true)
                                    state.mutateDraft(id:item.id) { $0.htmlBody = next.htmlBody; $0.updatedAt = Date() }
                                }
                            }
                            state.triggerEditorRevision += 1
                            state.saveStateImmediately()
                        }
                    }
                Button("Preview dash cleanup") { state.stripAllLongDashes(in:d.id) }
            }
            heading("Crop a new cover · centered JPEG up to 1920 px")
            HStack {
                Button("Landscape 16∶9…") { state.cropCover(d,ratio:16.0/9) }
                Button("Square…") { state.cropCover(d,ratio:1) }
                Button("Portrait 4∶5…") { state.cropCover(d,ratio:0.8) }
            }
        }
        heading("AI usage · text requests on this Mac")
        HStack {
            Text("USD per million estimated tokens")
            TextField("Rate", value:$rate, format:.number).frame(width:80)
            Text("Token limit")
            TextField("Limit", value:$limit, format:.number).frame(width:90)
        }
        Text("\(used) estimated tokens · \(Double(used) * rate / 1e6, format:.currency(code:"USD")) · Zero disables the limit.")
        Button("Reset usage") { used = 0 }
        heading("Preferences")
        Toggle("Check for updates automatically",isOn:$state.desk.autoUpdates).onChange(of:state.desk.autoUpdates) { state.saveState() }
        Picker("Editing tools shortcut · ⌘⌥", selection: Binding(get:{state.desk.shortcuts["tools"] ?? "e"},set:{ state.desk.shortcuts["tools"] = $0; state.saveState() })) {
            ForEach(["e","t","u","y"],id:\.self) { Text($0.uppercased()).tag($0) }
        }.frame(width:300)
    }
    private var planner: some View { EditorialCalendar(state:state) }
    @ViewBuilder var insights: some View {
        if let d = state.selectedDraft {
            heading("Related posts · shared headline keywords")
            ForEach(state.related(to:d)) { item in
                Button("Append link · " + item.title) {
                    var next = d
                    next.htmlBody += "<p><a href=\"" + EditorialHTMLConverter.escapeHTML(item.publishedURL ?? "") + "\">" + EditorialHTMLConverter.escapeHTML(item.title) + "</a></p>"
                    state.compareWith(next,base:d)
                }.disabled(d.protectedBlocks)
            }
            heading("Source review")
            if let url = URL(string:d.sourceURL), url.scheme == "https" { Link("Read original · " + d.sourceName,destination:url) }
            Text(d.sourceQuality ?? "Check sources before publication.")
            Text(d.plainText.components(separatedBy:". ").filter { $0.contains(where:\.isNumber) || $0.contains("“") || $0.contains("\"") }.joined(separator:"\n\n")).textSelection(.enabled)
        }
        heading("Page views · import a CSV with url,views")
        Button("Import page views…") { state.importFile(metrics:true) }
        ForEach(state.publishedDrafts) { item in
            HStack {
                Button(item.title) { state.openStory(item) }
                Spacer()
                if (item.remoteModified ?? item.updatedAt).timeIntervalSinceNow < -86400*180 { Text("Review for updates").foregroundStyle(.orange) }
                Text(state.desk.metrics[item.publishedURL ?? ""].map(String.init) ?? "—")
            }
        }
    }
    @ViewBuilder var newsroom: some View {
        heading("House style · " + (state.activeSite?.name ?? "Offline"))
        TextEditor(text:Binding(get:{state.desk.profiles[state.editingProfile] ?? ""},set:{state.desk.profiles[state.editingProfile] = $0; state.saveState()})).frame(height:72)
        if let d = state.selectedDraft {
            heading(d.title)
            TextField("Assigned writer",text:field(d,\.assignment))
            Picker("Stage",selection:field(d,\.stage)) {
                ForEach(["Writing","For review","Changes requested","Approved"],id:\.self) { Text($0).tag($0) }
            }
            Text("Editorial comments")
            TextEditor(text:field(d,\.notes)).frame(height:90)
            Button("Share review file…") { state.exportFile("json") }
        }
        Button("Open review file from another Mac…") { state.importFile(shared:true) }
        heading("Shared folder · manual sync")
        Text("Choose the same private iCloud Drive or shared folder on each Mac. Only sent stories and editorial notes are shared. Review incoming changes before applying.")
        HStack {
            Button("Choose folder…") { state.chooseExchange() }
            if state.desk.exchangeFolder != nil {
                Button("Check for changes") { state.refreshExchange() }
                if let d = state.selectedDraft { Button("Send snapshot") { state.share(d) } }
                Button("Disconnect") { state.desk.exchangeFolder = nil; state.inbox = []; state.saveStateImmediately() }
            }
        }
        ForEach(state.inbox) { entry in
            HStack {
                Text(entry.story.title); Text(entry.saved.formatted()); Spacer()
                Button("Review") { state.review(entry.story) }
                Button("Mark read") { state.acknowledge(entry.id) }
            }
        }
        heading("Awaiting approval")
        ForEach(state.activeSiteDrafts.filter { $0.stage == "For review" }) { item in
            Button(item.title + " · " + (item.assignment ?? "")) { state.openStory(item) }
        }
    }
    func field(_ d:ArticleDraft,_ key:WritableKeyPath<ArticleDraft,String?>) -> Binding<String> {
        Binding(get:{state.draft(for:d.id)?[keyPath:key] ?? (key == \.stage ? "Writing" : "")},set:{ value in state.mutateDraft(id:d.id) { $0[keyPath:key] = value } })
    }
}
