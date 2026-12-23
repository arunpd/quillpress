import Foundation
import Testing
@testable import QuillPressCore

@Test func upgradeRetainsLegacyLibraryAndMedia() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:dir) }
    let store = try LibraryStore(dir)
    let legacy = Data(#"{"drafts":[],"oauthSettingsByProvider":{"Google Gemini":{"clientId":"client","clientSecret":"synthetic","authorizeURL":"","tokenURL":"","scopes":"","customAPIBaseURL":""}}}"#.utf8)
    try legacy.write(to:store.main)
    try Data("art".utf8).write(to:dir.appendingPathComponent("cover.png"))
    #expect(throws: StudioError.self) { try store.loadForUpgrade { _,_ in throw StudioError("locked") } }
    #expect(try Data(contentsOf:store.main) == legacy)
    var migrated = [String:String]()
    let old = try store.loadForUpgrade { migrated[$1] = $0 }
    #expect(migrated["oauth.secret.Google Gemini"] == "synthetic")
    let library = try #require(old)
    #expect(store.write(library) == nil)
    #expect(try !String(contentsOf:store.main,encoding:.utf8).contains("synthetic"))
    let snapshots = try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil).filter { $0.lastPathComponent.hasPrefix("before-") }
    #expect(snapshots.count == 1)
    let copy = try #require(snapshots.first)
    #expect(try Data(contentsOf:copy.appendingPathComponent("studio-state.json")) == legacy)
    #expect(try Data(contentsOf:copy.appendingPathComponent("cover.png")) == Data("art".utf8))
    _ = try store.loadForUpgrade { _,_ in Issue.record("Unexpected repeated migration") }
}

@Test func localWordPressRoundTrip() async throws {
    guard let file = ProcessInfo.processInfo.environment["QP_PLAYGROUND_PASSWORD_FILE"] else { return }
    let pass = try String(contentsOfFile:file,encoding:.utf8)
    let site = WPSiteConfig(name:"Disposable",baseURL:"http://127.0.0.1:19354",username:"admin")
    _ = try await WordPressService.testConnection(site:site,appPassword:pass)
    var draft = ArticleDraft.empty(siteId:site.id)
    let pixel = try #require(Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
    let upload = try await WordPressService.uploadImageData(pixel,filename:"test.png",altText:"Fixture",site:site,appPassword:pass)
    draft.featuredMediaId = upload.id
    draft.imageCredit = "A & B"
    draft.title = "Round trip — local"
    draft.htmlBody = "<p>Write — review — publish</p>"
    let result = try await WordPressService.publishOrUpdatePost(draft:draft,targetWPStatus:"draft",scheduledDate:nil,site:site,appPassword:pass)
    #expect(result.status == "draft")
    func read() async throws -> ArticleDraft {
        let stories = try await WordPressService.fetchPosts(site:site,appPassword:pass)
        return try #require(stories.first { $0.remoteWPId == result.postId })
    }
    var saved = try await read()
    #expect(saved.featuredMediaId == upload.id)
    #expect(saved.title == draft.title)
    #expect(saved.imageCredit == draft.imageCredit)
    for status in ["private","future","publish","draft"] {
        saved.title = "Change to " + status
        let update = try await WordPressService.publishOrUpdatePost(draft:saved,targetWPStatus:status,scheduledDate:status == "future" ? Date().addingTimeInterval(86400) : nil,site:site,appPassword:pass)
        #expect(update.status == status)
        #expect(update.serverBody == result.serverBody)
        saved = try await read()
        #expect(saved.status == ArticleDraft.status(for:status))
    }
    saved.removeFeaturedImage()
    _ = try await WordPressService.publishOrUpdatePost(draft:saved,targetWPStatus:"draft",scheduledDate:nil,site:site,appPassword:pass)
    let cleared = try await read()
    #expect(cleared.featuredMediaId == nil)
    #expect(cleared.imageCredit == nil)
    #expect(cleared.htmlBody == saved.htmlBody)
}
