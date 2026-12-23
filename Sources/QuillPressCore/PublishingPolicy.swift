import Foundation

extension ArticleDraft {
    var protectedBlocks: Bool {
        guard let raw = originalBody ?? (htmlBody.contains("<!-- wp:") ? htmlBody : nil) else { return false }
        return raw.contains("<!-- wp:") || raw.contains("<!--wp:") || raw.contains("<!-- /wp:")
    }
    func validateBody() throws {
        if protectedBlocks && ((originalEditorBody != htmlBody && !BlockText.safeEdit(from:originalEditorBody,to:htmlBody)) || (includeEndSummary && hasEndSummaryContent)) {
            throw StudioError("This story has protected WordPress blocks. Edit it in WordPress or make an HTML copy.")
        }
        if !protectedBlocks && htmlBody.range(of: #"(?i)<\s*(script|object|iframe|embed|form|svg|style|meta|link)\b|\son\w+\s*=|(?:href|src)\s*=\s*['"]?\s*javascript:"#,
                                              options: .regularExpression) != nil {
            throw StudioError("Remove active HTML before publishing.")
        }
    }
    func publishBody(converted: String) -> String {
        addingCredit(to: articleBody(converted: converted))
    }
    private func articleBody(converted: String) -> String {
        if protectedBlocks { return htmlBody }
        if originalEditorBody == htmlBody, let originalBody, !hasEndSummaryContent && !originalBody.contains("<strong>Summary</strong>") { return originalBody }
        guard includeEndSummary, hasEndSummaryContent else { return converted }
        return converted + "\n\n" + EditorialHTMLConverter.inshortsSummaryHTML(for: endSummary)
    }
    static func status(for server: String) -> DraftStatus {
        switch server {
        case "publish": return .published
        case "private": return .privatePost
        case "pending": return .pendingReview
        case "future": return .scheduled
        default: return .wpDraft
        }
    }
}

extension AppState {
    func mergeRemote(_ remote: ArticleDraft) {
        guard let rid = remote.remoteWPId, let site = remote.siteId, remote.remoteRevision != nil else { return }
        let matches: (ArticleDraft) -> Bool = { $0.siteId == site && $0.remoteWPId == rid }
        guard !desk.trash.contains(where: matches) else { return }
        guard let index = drafts.firstIndex(where: matches) else { drafts.append(remote); return }
        let local = drafts[index]
        if local.remoteRevision == remote.remoteRevision && local.status == remote.status { return }
        if local.changed || local.outcomeUnknown == true {
            conflicts[local.id] = remote
        } else {
            checkpoint(local, force: true)
            drafts[index] = remote.adoptingLocalIdentity(local)
            conflicts.removeValue(forKey: local.id)
            if selectedDraftId == local.id { triggerEditorRevision += 1 }
        }
    }

    func compareWith(_ candidate: ArticleDraft, base: ArticleDraft) {
        pendingProposal = candidate
        proposalBase = base
        deskPanel = .compare
    }

    func acceptProposal(omitting omitted:Set<String> = []) {
        guard let old = proposalBase, let proposed = pendingProposal, let idx = draftIndex(for: old.id),
              drafts[idx] == old else { errorToast = "Story changed. Compare again."; return }
        checkpoint(old, force: true)
        if let remote = conflicts[old.id], remote == proposed {
            drafts[idx] = remote.adoptingLocalIdentity(old)
            conflicts[old.id] = nil
        } else {
            var updated = old
            updated.assignment = proposed.assignment; updated.notes = proposed.notes; updated.stage = proposed.stage
            updated.title = proposed.title; updated.htmlBody = proposed.htmlBody
            updated.excerpt = proposed.excerpt; updated.metaDescription = proposed.metaDescription
            updated.endSummary = proposed.endSummary; updated.includeEndSummary = proposed.includeEndSummary
            updated.spotlightFact = proposed.spotlightFact; updated.keyTakeaways = proposed.keyTakeaways
            for change in StoryChange.changes(old,proposed) where omitted.contains(change.name) {
                updated[keyPath:change.path] = old[keyPath:change.path]
            }
            if omitted.contains("End summary") { updated.includeEndSummary = old.includeEndSummary }
            updated.updatedAt = Date()
            drafts[idx] = updated
        }
        pendingProposal = nil; proposalBase = nil
        saveStateImmediately()
        openStory(drafts[idx])
    }
}

struct StoryChange {
    let name:String
    let path:WritableKeyPath<ArticleDraft,String>
    static func changes(_ a:ArticleDraft,_ b:ArticleDraft) -> [Self] {
        let fields:[Self] = [.init(name:"Title",path:\.title),.init(name:"Subtitle",path:\.excerpt),
            .init(name:"Body",path:\.htmlBody),.init(name:"Metadata",path:\.metaDescription),.init(name:"End summary",path:\.endSummary),
            .init(name:"Takeaways",path:\.keyTakeaways),.init(name:"Spotlight",path:\.spotlightFact)]
        return fields.filter { a[keyPath:$0.path] != b[keyPath:$0.path] }
    }
}
