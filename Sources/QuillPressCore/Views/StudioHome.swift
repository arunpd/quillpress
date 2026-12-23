import SwiftUI

struct WritingStyle: Codable, Equatable {
    var font = "Charter"
    var size = 19.0
    var leading = 1.68
    var spacing = 16.0
    var width = 680.0
    var typewriter = false
    static func load() -> Self {
        guard let bytes = UserDefaults.standard.data(forKey:"studio.writing") else { return Self() }
        return (try? JSONDecoder().decode(Self.self, from:bytes)) ?? Self()
    }
    func persist() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey:"studio.writing") }
    var cssFont: String {
        switch font {
        case "New York": return "ui-serif, Georgia, serif"
        case "SF Pro": return "-apple-system, sans-serif"
        case "Georgia": return "Georgia, serif"
        default: return "Charter, Georgia, serif"
        }
    }
}

extension AppState {
    func resetWorkspace() {
        preview = false
        allStories = !sidebarVisible
        preferNav = false
        showingTrash = false
        searchText = ""
    }
    func sampleStory() {
        var d = ArticleDraft.empty(siteId:activeSite?.id)
        d.title = "The quiet hour before the lake wakes"
        d.excerpt = "A notebook, a window, and the small ritual of paying attention."
        d.htmlBody = """
        <p>The first boat crosses the lake at six. From my window it looks like a fold in the water, a small black triangle pulling a silver thread behind it.</p>
        <p>I used to sit down with a plan for the morning. These days I bring a cup of tea and a single question. What changed while I was asleep?</p>
        <h2>Start with what moves</h2>
        <p>Yesterday it was the pine at the edge of the window. Today the air is still. A strip of sunlight has reached the far shore, picking out the roofs one by one.</p>
        <blockquote><p>Give a place ten minutes and it will offer you a first sentence.</p></blockquote>
        <p>By the time the tea cools, the boat is gone. I have half a page and somewhere to begin.</p>
        """
        d.slug = "the-quiet-hour"
        addStory(d)
    }
}

struct StudioHome: View {
    @Bindable var state: AppState
    @State private var options = false
    var p: EditorialPalette { state.palette }
    static var artwork: URL {
        Bundle.main.url(forResource:"Lakeside",withExtension:"png") ??
        URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Artwork/Lakeside.png")
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing:0) {
                VStack(alignment:.leading,spacing:0) {
                    HStack(spacing:10) {
                        Image(systemName:"pencil.and.outline").font(.system(size:23,weight:.medium)).foregroundStyle(p.accent)
                        Text("QuillPress").font(.system(size:23,weight:.bold,design:.serif)).tracking(-0.7)
                        Text("STUDIO").font(.system(size:11,weight:.bold)).tracking(2.1).foregroundStyle(p.accent)
                    }
                    Spacer()
                    if options {
                        Text("Your writing space").font(.system(size:36,weight:.bold,design:.serif))
                        Text("Change these preferences at any time.").foregroundStyle(p.inkSecondary).padding(.top,10)
                        StyleControls(state:state).padding(.vertical,18)
                        Button("Done") { options = false }.buttonStyle(.borderedProminent)
                    } else {
                        Text("Where would you").font(.system(size:geo.size.width > 1160 ? 50 : 40,weight:.semibold,design:.serif)).tracking(-1.5)
                        Text("like to begin?").font(.system(size:geo.size.width > 1160 ? 50 : 40,weight:.medium,design:.serif)).italic().tracking(-1.5).foregroundStyle(p.accent)
                        Text("Write locally or connect your WordPress site.").font(.system(size:15)).foregroundStyle(p.inkSecondary).padding(.top,16).padding(.bottom,32)
                        Button { state.createNewStory() } label: {
                            HStack {
                                Image(systemName:"square.and.pencil")
                                Text("New story").fontWeight(.semibold)
                                Spacer()
                                Text("⌘N").opacity(0.85)
                            }.font(.system(size:15)).padding(.horizontal,18).frame(height:48).foregroundStyle(.white)
                                .background(p.accentFill,in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain).padding(.bottom,10)
                        action("Connect WordPress", "globe") { state.showAddBlogSheet = true }
                        action("Import Markdown or HTML", "square.and.arrow.down") { state.importFile() }
                        action("Open a sample story", "book") { state.sampleStory() }
                        if let d = state.desk.trash.first { action("Restore last story", "arrow.uturn.backward") { state.restoreTrash(d) } }
                    }
                    Spacer()
                    HStack {
                        Button { options.toggle() } label: { Label(options ? "Back" : "Appearance",systemImage:options ? "chevron.left" : "textformat.size") }
                        Spacer()
                        SettingsLink { Label("AI & settings",systemImage:"gearshape") }
                    }.buttonStyle(.plain).foregroundStyle(p.inkSecondary)
                }
                .foregroundStyle(p.inkPrimary).tint(p.accent).frame(maxWidth:410)
                .padding(.horizontal,48).padding(.top,geo.size.height*0.09).padding(.bottom,geo.size.height*0.065)
                .frame(width:geo.size.width*0.54,height:geo.size.height)
                if let img = NSImage(contentsOf:Self.artwork) {
                    Image(nsImage:img).resizable().scaledToFill().frame(width:geo.size.width*0.46,height:geo.size.height).clipped().accessibilityHidden(true)
                }
            }
        }.background(p.canvasBg)
    }
    func action(_ title:String,_ icon:String,perform:@escaping () -> Void) -> some View {
        Button(action:perform) {
            HStack(spacing:12) {
                Image(systemName:icon).frame(width:20).foregroundStyle(p.accent)
                Text(title).font(.system(size:14,weight:.medium))
                Spacer()
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(p.inkMuted)
            }.frame(height:49).padding(.horizontal,10).contentShape(Rectangle()).overlay(alignment:.bottom) { p.hairline.frame(height:1) }
        }.buttonStyle(.plain)
    }
}

struct StyleControls: View {
    @Bindable var state: AppState
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            Picker("Theme",selection:Binding(get:{state.studioTheme},set:{state.setTheme($0)})) {
                ForEach(StudioTheme.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            Picker("Typeface",selection:$state.writing.font) {
                ForEach(["Charter","New York","Georgia","SF Pro"],id:\.self) { Text($0) }
            }
            row("Text size",$state.writing.size,15...27,1)
            row("Line height",$state.writing.leading,1.25...2.1,0.05)
            row("Paragraph gap",$state.writing.spacing,4...32,2)
            row("Page width",$state.writing.width,480...860,20)
            Toggle("Typewriter scrolling",isOn:$state.writing.typewriter)
            if state.paidTools && state.activeSite != nil {
                HStack {
                    Toggle("Use blog typography",isOn:Binding(get:{state.mirrorBlogThemeInEditor},set:{ _ in state.toggleMirrorBlogTheme() }))
                    Spacer()
                    Button { Task { await state.syncActiveBlogTheme() } } label: { Image(systemName:"arrow.clockwise") }.help("Refresh blog theme")
                }
            }
            Button("Restore writing defaults") { state.writing = WritingStyle() }.buttonStyle(.link)
        }
    }
    func row(_ label:String,_ value:Binding<Double>,_ limits:ClosedRange<Double>,_ step:Double) -> some View {
        HStack {
            Text(label).frame(width:100,alignment:.leading)
            Slider(value:value,in:limits,step:step).accessibilityLabel(label)
            Text(value.wrappedValue,format:.number.precision(.fractionLength(step < 1 ? 2 : 0))).monospacedDigit().frame(width:38)
        }
    }
}
