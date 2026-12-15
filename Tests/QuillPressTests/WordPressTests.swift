import Foundation
import Testing
@testable import QuillPressCore

private final class Fixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, url.host == "example.invalid" else {
            client?.urlProtocol(self,didFailWithError:URLError(.badURL)); return
        }
        if url.path.contains("timeout") {
            client?.urlProtocol(self,didFailWithError:URLError(.timedOut)); return
        }
        if url.path.contains("restricted"), url.query?.contains("private") == true {
            let denial = HTTPURLResponse(url:url,statusCode:403,httpVersion:nil,headerFields:nil)!
            client?.urlProtocol(self,didReceive:denial,cacheStoragePolicy:.notAllowed)
            client?.urlProtocol(self,didLoad:Data(#"{"code":"rest_forbidden_status"}"#.utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let page = url.query?.contains("page=2&") == true ? 2 : 1
        let post: [String:Any] = [
            "id":page, "status":"pending","slug":"story",
            "title":["raw":"A — B"],"content":["raw":"<pre>git log -- README</pre>"],
            "modified_gmt":"2026-11-01T01:00:00", "date_gmt":"2027-01-01T00:00:00"
        ]
        let list = request.httpMethod == "GET" && url.lastPathComponent == "posts"
        let response = HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:["X-WP-TotalPages":"2"])!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        let object: Any = list ? [post] as Any : post as Any
        client?.urlProtocol(self,didLoad:try! JSONSerialization.data(withJSONObject:object))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
private func mockSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [Fixture.self]
    return URLSession(configuration:config)
}
@Test func twoPagesAndServerStatus() async throws {
    let site = WPSiteConfig(name:"Test",baseURL:"https://example.invalid",username:"editor")
    let session = mockSession()
    defer { session.invalidateAndCancel() }
    let posts = try await WordPressService.fetchPosts(site:site,appPassword:"test",session:session)
    #expect(posts.compactMap(\.remoteWPId) == [1,2])
    let story = try #require(posts.first)
    #expect(story.title == "A — B")
    #expect(story.htmlBody == "<pre>git log -- README</pre>")
    let response = try await WordPressService.publishOrUpdatePost(draft:story,targetWPStatus:"publish",scheduledDate:nil,site:site,appPassword:"test",session:session)
    #expect(response.status == "pending")
    #expect(response.serverBody == story.htmlBody)
    var stale = story
    stale.remoteRevision = "old"
    await #expect(throws:StudioError.self) {
        try await WordPressService.publishOrUpdatePost(draft:stale,targetWPStatus:"publish",scheduledDate:nil,site:site,appPassword:"test",session:session)
    }
}
@Test func postTimeoutRequiresReconciliation() async {
    let site = WPSiteConfig(name:"Test",baseURL:"https://example.invalid/timeout",username:"editor")
    let session = mockSession()
    defer { session.invalidateAndCancel() }
    await #expect(throws: UncertainPost.self) {
        try await WordPressService.publishOrUpdatePost(draft:.empty(siteId:site.id),targetWPStatus:"draft",scheduledDate:nil,site:site,appPassword:"test",session:session)
    }
}

@Test func limitedRoleStillSyncsOrdinaryPosts() async throws {
    let site = WPSiteConfig(name:"Limited",baseURL:"https://example.invalid/restricted",username:"author")
    let session = mockSession()
    defer { session.invalidateAndCancel() }
    let posts = try await WordPressService.fetchPosts(site:site,appPassword:"test",session:session)
    #expect(posts.count == 2)
}
