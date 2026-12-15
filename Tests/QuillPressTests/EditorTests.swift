import Foundation
import JavaScriptCore
import Testing
@testable import QuillPressCore

@Test @MainActor func checkEditorScripts() throws {
    for theme in StudioTheme.allCases {
        for copilot in [true,false] {
            let html = RichEditorWebView.buildEditorShellHTML(theme:theme,blogTheme:nil,enableInlineAICopilot:copilot)
            let start = try #require(html.range(of:"<script nonce=\""))
            let end = try #require(html.range(of:"</script>"))
            let tag = try #require(html[start.upperBound...].firstIndex(of:">"))
            let script = String(html[html.index(after:tag)..<end.lowerBound])
            let ctx = try #require(JSContext())
            let literal = String(decoding:try JSONEncoder().encode(script),as:UTF8.self)
            ctx.evaluateScript("new Function(" + literal + ")")
            #expect(ctx.exception == nil)
            #expect(html.contains("Content-Security-Policy"))
        }
    }
}

@Test func nestedPatternFixtureRemainsLocked() throws {
    var d = ArticleDraft.empty()
    let original = #"<!-- wp:group --><div><!-- wp:block {"ref":5} /--></div><!-- /wp:group -->"#
    d.originalEditorBody = original; d.originalBody = original; d.htmlBody = original
    try d.validateBody()
    #expect(d.publishBody(converted:"") == original)
    d.htmlBody = "<p>changed</p>"
    #expect(throws: StudioError.self) { try d.validateBody() }
}

@Test func optionalSummaryDoesNotReplaceAuthorText() {
    var d = ArticleDraft.empty()
    let prose = "<p><strong>Summary</strong></p><p>Original — text</p>"
    d.htmlBody = prose
    d.includeEndSummary = false
    #expect(d.publishBody(converted:prose) == prose)
}
