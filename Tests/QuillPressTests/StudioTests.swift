import Testing
import Foundation
@testable import QuillPressCore

@Test func preservesWriterContent() {
    for sample in ["<!-- wp:block {\"ref\":42} /-->", "<!-- wp:paragraph --><p>Hello — world</p><!-- /wp:paragraph -->", "<pre>git log -- README</pre>"] {
        #expect(EditorialHTMLConverter.toWordPressGutenbergHTML(EditorialHTMLConverter.fromWordPressHTML(sample)) == sample)
    }
}
@Test func cannotCrossSites() throws {
    var story = ArticleDraft.empty()
    let a = UUID(), b = UUID()
    story = try story.bound(to: a)
    #expect(story.siteId == a)
    story.remoteWPId = 42
    #expect(throws: StudioError.self) { try story.bound(to: b) }
    story.siteId = nil
    #expect(throws: StudioError.self) { try story.bound(to: a) }
}
@Test func malformedDraftDoesNotBecomeAnEmptyLibrary() throws {
    let good = String(decoding: try JSONEncoder().encode(ArticleDraft.empty()), as: UTF8.self)
    let data = Data("{\"drafts\":[\(good),null]}".utf8)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(PersistedStudioState.self, from: data) }
}
@Test func secretsExcluded() throws {
    var settings = OAuthProviderSettings.defaults(for: .gemini)
    settings.clientSecret = "NEVER-PERSIST"
    let data = try JSONEncoder().encode(settings)
    #expect(!String(decoding: data, as: UTF8.self).contains("NEVER-PERSIST"))
    #expect(try JSONDecoder().decode(OAuthProviderSettings.self, from: data).clientSecret.isEmpty)
}
@Test func libraryRecovery() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = try LibraryStore(dir)
    #expect(throws: StudioError.self) { try LibraryStore(dir) }
    var library = try JSONDecoder().decode(PersistedStudioState.self, from: Data("{\"drafts\":[]}".utf8))
    library.drafts = [.empty()]
    #expect(store.write(library) == nil)
    library.drafts[0].title = "Newer"
    #expect(store.write(library) == nil)
    #expect(try store.load()?.drafts.first?.title == "Newer")
    try Data("broken".utf8).write(to: store.main)
    #expect(throws: DecodingError.self) { try store.load() }
    try store.recover()
    #expect(try store.load()?.drafts.first?.title == "")
}

@Test func blockEditorPreservesAttributesAndEscapesNewText() {
    let source = #"<!-- wp:heading {"level":3} --><h3 class="wp-block-heading">Tea &amp; toast</h3><!-- /wp:heading -->"#
    let edited = BlockText.updating(source, index:0, value:"New < words")
    #expect(edited == source.replacingOccurrences(of:"Tea &amp; toast",with:"New &lt; words"))
    #expect(BlockText.safeEdit(from:source,to:edited))
    #expect(!BlockText.safeEdit(from:source,to:edited + "<!-- wp:block /-->"))
    #expect(BlockText.fields("<!-- wp:group -->" + source + "<!-- /wp:group -->").isEmpty)
}

@Test func proseSkipsCodeAttributesAndQuotes() {
    let raw = #"<p title="alpha">alpha</p><code>alpha</code><blockquote>alpha</blockquote>"#
    #expect(Prose.replace(raw,find:"alpha",with:"x & y") == #"<p title="alpha">x &amp; y</p><code>alpha</code><blockquote>alpha</blockquote>"#)
}

@Test func simpleMetrics() throws {
    #expect(try Prose.views("url,views\nhttps://example.org/one,45")["https://example.org/one"] == 45)
    #expect(throws:StudioError.self) { try Prose.views("x,-4") }
}

@Test func sharedFilesOmitRemoteIdentityAndPaths() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    defer { try? FileManager.default.removeItem(at:dir) }
    var draft = ArticleDraft.empty(siteId:UUID())
    draft.remoteWPId = 12; draft.featuredImageLocalPath = "/private/example"; draft.assignment = "T"
    let folder = Exchange(folder:dir)
    let one = try folder.send(draft)
    let two = try folder.send(draft)
    #expect(one != two)
    let entries = try folder.read(excluding:[one])
    #expect(entries.count == 1)
    let imported = try #require(entries.first?.story.story(site:nil))
    #expect(imported.remoteWPId == nil && imported.featuredImageLocalPath == nil && imported.assignment == "T")
}

@Test @MainActor func syncConflictAndRecovery() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:dir) }
    let store = try LibraryStore(dir)
    let state = AppState(testLibrary:store)
    var remote = ArticleDraft.empty(siteId:UUID())
    remote.remoteWPId = 4; remote.remoteRevision = "first"; remote.syncedHash = remote.fingerprint
    state.mergeRemote(remote)
    let identity = remote.id
    remote.id = UUID(); remote.remoteRevision = "next"; remote.status = .published
    state.mergeRemote(remote)
    #expect(state.drafts.count == 1 && state.draft(for:identity)?.status == .published)
    state.mutateDraft(id:identity) { $0.title = "Local" }
    remote.remoteRevision = "third"; remote.title = "Web"
    state.mergeRemote(remote)
    #expect(state.conflicts[identity]?.title == "Web")
    #expect(state.draft(for:identity)?.title == "Local")
    let local = try #require(state.draft(for:identity))
    state.deleteDraft(local)
    state.mergeRemote(remote)
    #expect(state.drafts.isEmpty)
    state.restoreTrash(local)
    #expect(try store.load()?.drafts.first?.title == "Local")
}

@Test func serverStatusAndRevision() {
    #expect(ArticleDraft.status(for:"future") == .scheduled)
    #expect(ArticleDraft.status(for:"pending") == .pendingReview)
    let a = WordPressService.revision(["modified_gmt":"time","content":["raw":"a"]])
    let b = WordPressService.revision(["modified_gmt":"time","content":["raw":"b"]])
    #expect(a != b)
}

@Test func queuedWritesCannotOvertakeImmediateSave() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:dir) }
    let store = try LibraryStore(dir)
    var state = try JSONDecoder().decode(PersistedStudioState.self, from: Data("{\"drafts\":[]}".utf8))
    state.drafts = [.empty()]
    for index in 1...10 {
        state.drafts[0].title = String(index)
        store.enqueue(state) { _ in }
    }
    state.drafts[0].title = "Final"
    #expect(store.write(state) == nil)
    #expect(try store.load()?.drafts.first?.title == "Final")
}

@Test func plannerMaintainsLocalTimeAcrossDST() throws {
    var cal = Calendar(identifier:.gregorian)
    cal.timeZone = try #require(TimeZone(identifier:"America/New_York"))
    let before = try #require(cal.date(from:DateComponents(year:2026,month:3,day:7,hour:14,minute:23)))
    let target = try #require(cal.date(byAdding:.day,value:2,to:before))
    let moved = try #require(PlannerSpan.proposed(target,existing:before,calendar:cal))
    #expect(cal.component(.hour,from:moved) == 14)
    #expect(cal.component(.minute,from:moved) == 23)
    #expect(moved.timeIntervalSince(before) == 47*3600)
    for (span,count) in [(PlannerSpan.month,42),(.week,7),(.day,1)] {
        let dates = span.dates(around:before,calendar:cal)
        #expect(Set(dates).count == count)
        #expect(dates.contains(cal.startOfDay(for:before)))
    }
}

@Test func privatePostMetadataStaysWithSite() throws {
    var story = ArticleDraft.empty()
    story.authorID = 45
    story.tagIDs = [3,9]
    story.status = .privatePost
    var copy = try JSONDecoder().decode(ArticleDraft.self,from:JSONEncoder().encode(story))
    #expect(copy.status == .privatePost && copy.authorID == 45 && copy.tagIDs == [3,9])
    copy.disconnect()
    #expect(copy.status == .localDraft && copy.authorID == nil && copy.tagIDs == nil)
}

@Test func wireBookmarksSurviveRestart() throws {
    let encoder = JSONEncoder()
    var desk = try JSONDecoder().decode(DeskData.self,from:encoder.encode(DeskData()))
    #expect(desk.savedStories == nil)
    desk.savedStories = [NewsWireItem(title:"Coast",link:"https://example.invalid/story",summary:"Notes",feedName:"Travel",defaultCategory:"",publishedAt:nil)]
    let copy = try JSONDecoder().decode(DeskData.self,from:encoder.encode(desk))
    #expect(copy.savedStories == desk.savedStories)
}

@MainActor @Test func headlineBindingRespectsCustomSlugs() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:dir) }
    let state = AppState(testLibrary:try LibraryStore(dir))
    let first = ArticleDraft.empty()
    let second = ArticleDraft.empty()
    state.drafts = [first,second]
    let binding = state.draftBinding(for:first.id)
    binding.wrappedValue.title = "Morning Walk"
    #expect(binding.wrappedValue.slug == "morning-walk")
    binding.wrappedValue.slug = "my-link"
    binding.wrappedValue.title = "Evening Walk"
    #expect(binding.wrappedValue.slug == "my-link")
    #expect(state.drafts[1] == second)
    state.saveStateImmediately()
}
