import Testing
import Foundation
@testable import QuillPressCore

@Test @MainActor func classicLayoutAndFocus() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:path) }
    let state = AppState(testLibrary: try LibraryStore(path))
    #expect(state.listVisible && !state.sidebarVisible)
    #expect(!state.isFocusMode && !state.inspectorOpen)
    let id = state.createNewStory()
    state.assistantOpen = true
    state.toggleInspector()
    #expect(state.inspectorOpen && !state.assistantOpen)
    state.isFocusMode = true
    state.draftBinding(for:id).title.wrappedValue = "Still writing"
    state.isFocusMode = false
    #expect(state.inspectorOpen)
    state.toggleInspector()
    #expect(!state.inspectorOpen)
    #expect(state.selectedDraft?.title == "Still writing")
}

@Test @MainActor func sourceImageReviewTracksTheSpecificChoice() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:path) }
    let state = AppState(testLibrary: try LibraryStore(path))
    let id = state.createNewStory()
    state.mutateDraft(id:id) { $0.remoteFeaturedImageURL = "https://example.invalid/a" }
    let story = try #require(state.selectedDraft)
    #expect(!state.reviewedImage(story))
    state.reviewImage(story,approved:true)
    #expect(state.reviewedImage(story))
    state.mutateDraft(id:id) { $0.imageCredit = "New credit" }
    let changed = try #require(state.selectedDraft)
    #expect(!state.reviewedImage(changed))
    state.reviewImage(changed,approved:true)
    state.mutateDraft(id:id) { $0.remoteFeaturedImageURL = "https://example.invalid/b" }
    let replacement = try #require(state.selectedDraft)
    #expect(!state.reviewedImage(replacement))
    #expect(replacement.imageCredit == nil)
    state.mutateDraft(id:id) { $0.featuredMediaId = 17 }
    #expect(try state.reviewedImage(#require(state.selectedDraft)))
}

@Test func creditRoundTripPreservesBlocks() throws {
    var story = ArticleDraft.empty()
    let raw = "<!-- wp:paragraph -->\n<p>Original</p>\n<!-- /wp:paragraph -->"
    story.originalBody = raw
    story.htmlBody = raw
    story.originalEditorBody = raw
    let before = story.fingerprint
    story.imageCredit = "A & B's \"image\" <a> &amp;"
    #expect(story.fingerprint != before)
    let encoded = try JSONEncoder().encode(story)
    let reopened = try JSONDecoder().decode(ArticleDraft.self,from:encoded)
    let published = reopened.publishBody(converted:"")
    #expect(!published.contains("<a>"))
    let parts = ArticleDraft.splitCredit(published)
    #expect(parts.body == raw)
    #expect(parts.credit == story.imageCredit)
    story.imageCredit = nil
    #expect(story.publishBody(converted:"") == raw)
    #expect(story.fingerprint == before)
}

@Test func removingACoverRequiresExplicitIntent() {
    var story = ArticleDraft.empty()
    story.remoteWPId = 7
    #expect(story.mediaForPost(nil) == nil)
    story.featuredMediaId = 99
    story.imageCredit = "Jane"
    story.removeFeaturedImage()
    #expect(story.mediaForPost(nil) == 0)
    #expect(story.imageCredit == nil)
    #expect(story.mediaForPost(22) == 22)
}

@Test func twoStepPublishingKeepsStatusSafeguards() {
    var story = ArticleDraft.empty()
    #expect(story.initialPublishMode == .publishNow)
    #expect(!story.needsStatusConfirmation("publish"))
    story.status = .privatePost
    #expect(story.needsStatusConfirmation("publish"))
    story.status = .scheduled
    #expect(story.initialPublishMode == .schedule)
    #expect(story.needsStatusConfirmation("publish"))
    story.status = .published
    #expect(!story.needsStatusConfirmation("publish"))
    #expect(story.needsStatusConfirmation("draft"))
    story.status = .pendingReview
    #expect(story.initialPublishMode == .pending)
    #expect(story.needsStatusConfirmation("publish"))
    story.status = .localDraft
    story.stage = "Changes requested"
    #expect(story.initialPublishMode == .pending)
}
