import SwiftUI
import WebKit

struct StudioDivider: View {
    @Binding var width: CGFloat
    let bounds: ClosedRange<CGFloat>
    let color: Color
    @State private var origin: CGFloat?
    @State private var hover = false
    var body: some View {
        color.frame(width:1).overlay {
            Rectangle().fill(hover ? Color.accentColor.opacity(0.33) : .clear)
                .frame(width:6).contentShape(Rectangle())
                .onHover { inside in
                    hover = inside
                    if inside { NSCursor.resizeLeftRight.set() } else { NSCursor.arrow.set() }
                }
                .gesture(DragGesture(minimumDistance:1,coordinateSpace:.global).onChanged {
                    if origin == nil { origin = width }
                    width = min(bounds.upperBound,max(bounds.lowerBound,(origin ?? width) + $0.translation.width))
                }.onEnded { _ in origin = nil })
        }.zIndex(2)
    }
}

struct StudioToolbar: View {
    @Bindable var state: AppState
    let narrow: Bool
    @State private var format = false
    private var p: EditorialPalette { state.palette }
    private var story: ArticleDraft? { state.selectedSection == .wire ? nil : state.selectedDraft }
    var body: some View {
        HStack(spacing:narrow ? 6 : 11) {
            if !state.isFocusMode {
                icon("sidebar.left","Toggle sidebar",state.sidebarVisible) { if narrow && story != nil && (state.assistantOpen || state.inspectorOpen) && state.listVisible && (!state.sidebarVisible || !state.preferNav) { state.sidebarVisible = true; state.preferNav = true } else { state.sidebarVisible.toggle() } }
                if state.selectedSection != .wire {
                    icon("rectangle.split.2x1","Toggle stories",state.listVisible) { if narrow && (state.assistantOpen || state.inspectorOpen) && state.sidebarVisible && (!state.listVisible || state.preferNav) { state.listVisible = true; state.preferNav = false } else { state.listVisible.toggle() } }
                }
                Divider().frame(height:18)
                Text("QuillPress").font(.system(size:19,weight:.bold,design:.serif)).tracking(-0.6)

            }
            Spacer(minLength:4)
            if let story {
                Group {
                    HStack(spacing:2) {
                        mode("Write","pencil",false)
                        mode("Preview","eye",true)
                    }.fixedSize().padding(3).background(p.elevatedBg,in:RoundedRectangle(cornerRadius:8))
                    Spacer(minLength:4)
                }
                if state.conflicts[story.id] != nil {
                    Button("Compare") { state.deskPanel = .library }.foregroundStyle(p.amber)
                } else {
                    Button { state.saveStateImmediately() } label: {
                        HStack(spacing:5) {
                            Image(systemName:state.saveFailed ? "exclamationmark.triangle" : state.saveLabel == "Saving…" ? "clock" : "checkmark.circle")
                            if !narrow || state.saveFailed { Text(state.saveFailed ? "Retry save" : state.saveLabel).font(.system(size:12)) }
                        }.foregroundStyle(state.saveFailed ? Color.red : p.inkMuted)
                    }.help(state.saveLabel)
                }
                icon("textformat.size","Writing preferences",format) { format.toggle() }
                    .popover(isPresented:$format) { StyleControls(state:state).frame(width:290).padding(20).preferredColorScheme(state.studioTheme.colorScheme) }
                if !state.isFocusMode {
                    icon("sparkles","Writing assistant",state.assistantOpen) { state.inspectorOpen = false; state.assistantOpen.toggle() }
                    Button { state.toggleInspector() } label: {
                        HStack(spacing:5) {
                            Image(systemName:"sidebar.right").font(.system(size:15,weight:.medium))
                            if !narrow { Text("Inspector") }
                        }.foregroundStyle(state.inspectorOpen ? p.accent : p.inkSecondary)
                    }.keyboardShortcut("i",modifiers:[.option,.command])
                        .help("Story inspector  ⌥⌘I").accessibilityLabel("Story inspector")
                }
            }
            if story != nil || state.isFocusMode {
                Button { state.isFocusMode.toggle() } label: {
                    Label(state.isFocusMode ? "Exit Focus" : "Focus",systemImage:state.isFocusMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .foregroundStyle(state.isFocusMode ? p.accent : p.inkSecondary)
                }.help("Toggle Focus mode  ⌘\\")
            }
            if !state.isFocusMode {
                icon("command","Command palette  ⌘K") { state.showCommandPalette = true }
            }
            if let story {
                    Button { state.showPublishSheet = true } label: {
                        HStack(spacing:7) {
                            Text(story.status == .scheduled ? "Schedule…" : [.published,.privatePost].contains(story.status) ? "Update…" : "Publish…").fontWeight(.semibold)
                            Image(systemName:"arrow.up.right").font(.system(size:11,weight:.bold))
                        }.foregroundStyle(.white).padding(.horizontal,14).frame(height:31).background(p.accentFill,in:RoundedRectangle(cornerRadius:7))
                    }.help("Review publication settings  ⇧⌘P")
            }
        }.buttonStyle(.plain).foregroundStyle(p.inkPrimary).lineLimit(1).padding(.leading,88).padding(.trailing,16).frame(height:54)
        .background(p.canvasBg)
    }
    func mode(_ label:String,_ icon:String,_ preview:Bool) -> some View {
        Button { state.preview = preview } label: {
            Label(label,systemImage:icon).font(.system(size:12.5,weight:.medium))
                .padding(.horizontal,11).frame(height:26)
                .foregroundStyle(state.preview == preview ? p.inkPrimary : p.inkMuted)
                .background(state.preview == preview ? p.cardBg : Color.clear,in:RoundedRectangle(cornerRadius:6))
        }
    }
    func icon(_ name:String,_ title:String,_ active:Bool = false,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:name).font(.system(size:15,weight:.medium)).foregroundStyle(active ? p.accent : p.inkSecondary).frame(width:26,height:28).contentShape(Rectangle())
        }.help(title).accessibilityLabel(title)
    }
}

struct StudioTabs: View {
    @Bindable var state:AppState
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:0) {
                    ForEach(state.tabs,id:\.self) { id in
                        if let story = state.draft(for:id) {
                            HStack {
                                Button(story.title.isEmpty ? "Untitled" : story.title) { state.openStory(story) }.lineLimit(1).frame(maxWidth:150)
                                Button {
                                    state.tabs.removeAll { $0 == id }
                                    if state.selectedDraftId == id, let last = state.tabs.last, let next = state.draft(for:last) { state.openStory(next) }
                                } label: { Image(systemName:"xmark").font(.system(size:10)).frame(width:16,height:20) }.accessibilityLabel("Close tab")
                            }.padding(.horizontal,14).frame(height:35)
                                .foregroundStyle(state.selectedDraftId == id ? state.palette.accent : state.palette.inkSecondary)
                                .overlay(alignment:.bottom) { if state.selectedDraftId == id { state.palette.accent.frame(height:2) } }.id(id)
                            Divider()
                        }
                    }
                }.font(.system(size:12.5)).buttonStyle(.plain)
            }.onChange(of:state.tabs,initial:true) { _,_ in if let id = state.selectedDraftId { proxy.scrollTo(id) } }
                .onChange(of:state.selectedDraftId) { _,id in if let id { proxy.scrollTo(id) } }
        }.frame(height:35).background(state.palette.listBg).overlay(alignment:.bottom) { Divider() }
    }
}

struct StudioAssistant: View {
    @Bindable var state:AppState
    @State private var instruction = ""
    private var p: EditorialPalette { state.palette }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:15) {
                HStack {
                    Image(systemName:"sparkles").foregroundStyle(p.accent)
                    Text("Assistant").font(.system(size:21,weight:.bold,design:.serif))
                    Spacer()
                    Button { state.assistantOpen = false } label: {Image(systemName:"xmark")}.accessibilityLabel("Close assistant")
                }
                SettingsLink { HStack {
                    Text(state.hasAICredentialsConfigured() ? state.selectedModel : "Set up AI in Settings").lineLimit(1)
                    Image(systemName:"chevron.down").font(.caption)
                }.foregroundStyle(p.accent) }
                Divider()
                if let story = state.selectedDraft, !story.protectedBlocks {
                    Text("Edit this story").font(.headline)
                    suggestion("Refine the writing","pencil.line","Tighten the prose and remove filler. Keep my voice and all facts.")
                    suggestion("Improve the headline","textformat","Suggest a clearer headline and subtitle. Leave the article body unchanged.")
                    suggestion("Prepare search metadata","magnifyingglass","Improve the meta description and takeaways without changing the article.")
                    Button { Task { await state.generateInshortsSummary(for:story.id) } } label: { Label("Write a short summary",systemImage:"text.alignleft") }
                    if state.paidTools {
                        Button { Task { await state.generateAICoverForDraft(id:story.id) } } label:{ Label("Generate a cover",systemImage:"photo") }
                        Button { state.deskPanel = .insights } label: { Label("Sources and internal links",systemImage:"link") }
                    }
                    Divider()
                    TextField("Describe an edit…",text:$instruction,axis:.vertical).lineLimit(3...8).textFieldStyle(.plain).padding(12)
                        .background(p.cardBg,in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).stroke(p.hairline))
                    Button("Review suggested edit") { run(instruction) }
                        .buttonStyle(EditorialPillButtonStyle(palette:p,isPrimary:true))
                        .disabled(instruction.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || state.isBusy)
                    Text("Text edits open a comparison. Check facts and quotes before applying changes.").font(.callout).foregroundStyle(p.inkMuted)
                } else { Text("Protected blocks stay intact. Work on a copy for AI edits.").foregroundStyle(p.inkSecondary) }
                Divider()
                Button { state.showBriefGeneratorSheet = true } label: { Label("Start from a brief",systemImage:"doc.badge.plus") }
                Button { state.deskPanel = .tools } label: { Label("Usage and limits",systemImage:"gauge") }
            }.buttonStyle(.plain).foregroundStyle(p.inkPrimary).padding(19).frame(maxWidth:.infinity,alignment:.leading)
        }.background(p.listBg)
    }
    func suggestion(_ title:String,_ icon:String,_ prompt:String) -> some View {
        Button { run(prompt) } label: { Label(title,systemImage:icon) }.disabled(state.isBusy)
    }
    func run(_ prompt:String) {
        Task { await state.runWholeDraftAIAssist(instruction:prompt + " Preserve direct quotations, URLs and code exactly. Never add unverified claims.") }
    }
}

struct StoryPreview: View {
    @Bindable var state:AppState
    let story:ArticleDraft
    @State private var narrow = false
    var body: some View {
        VStack(spacing:0) {
            HStack {
                Text("Local preview").font(.callout)
                Spacer()
                Picker("Width",selection:$narrow) {
                    Image(systemName:"desktopcomputer").tag(false)
                    Image(systemName:"iphone").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:86)
                if let url = story.publishedURL.flatMap(URL.init(string:)),url.scheme == "https" { Link("Open in WordPress",destination:url) }
            }.padding(.horizontal,20).frame(height:45)
            PreviewPage(story:story,p:state.palette,style:state.writing,site:state.activeSite)
                .frame(maxWidth:narrow ? 390 : .infinity).shadow(color:.black.opacity(narrow ? 0.12 : 0),radius:12)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(state.palette.elevatedBg)
    }
}

private struct PreviewPage:NSViewRepresentable {
    let story:ArticleDraft
    let p:EditorialPalette
    let style:WritingStyle
    let site:WPSiteConfig?
    final class Coordinator:NSObject, WKNavigationDelegate {
        var last:String?
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void) {
            decisionHandler(action.navigationType == .other && action.request.url?.absoluteString == "about:blank" ? .allow : .cancel)
        }
    }
    func makeCoordinator()->Coordinator { Coordinator() }
    func makeNSView(context:Context)->WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame:.zero,configuration:config)
        view.navigationDelegate = context.coordinator
        return view
    }
    func updateNSView(_ view:WKWebView,context:Context) {
        let escape = EditorialHTMLConverter.escapeHTML
        var image = ""
        if let file = story.featuredImageLocalPath, let bytes = try? Data(contentsOf:URL(fileURLWithPath:file)), let jpg = WordPressService.compressToJPEG(data:bytes,maxWidth:1400) {
            image = "<img src='data:image/jpeg;base64,\(jpg.base64EncodedString())'>"
        } else if let url = story.remoteFeaturedImageURL { image = "<img src=\"\(escape(url))\">" }
        let body = story.publishBody(converted:EditorialHTMLConverter.toWordPressGutenbergHTML(story.htmlBody))
        let html = """
        <!doctype html><meta charset=utf-8><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src https: data:; base-uri 'none'; form-action 'none'">
        <style>body{background:\(p.canvasHex);color:\(p.inkHex);font:\(style.size)px/\(style.leading) \(style.cssFont);max-width:\(style.width)px;margin:0 auto;padding:40px 7% 100px}h1,h2{font-family:ui-serif;line-height:1.1}h1{font-size:clamp(32px,5vw,48px)}header{font:600 13px -apple-system;color:\(p.accentHex);border-bottom:1px solid \(p.borderHex);padding-bottom:16px}img,table{max-width:100%;height:auto}figure{margin:1em 0}a{color:\(p.accentHex)}article{overflow-wrap:anywhere}blockquote{border-left:3px solid currentColor;padding-left:1em;margin-left:0}aside{color:\(p.secondaryHex);margin-bottom:20px}</style>
        <header>\(escape(site?.name ?? "Local story"))</header><h1>\(escape(story.title))</h1><aside>\(escape(story.excerpt))</aside>\(image)<article>\(body)</article>
        """
        if context.coordinator.last != html { context.coordinator.last = html; view.loadHTMLString(html,baseURL:nil) }
    }
}
