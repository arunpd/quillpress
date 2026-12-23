import Foundation

extension ArticleDraft {
    var hasFeaturedImage: Bool {
        featuredImageLocalPath != nil || featuredMediaId != nil || remoteFeaturedImageURL != nil
    }

    var requiresImageReview: Bool {
        remoteFeaturedImageURL != nil && featuredMediaId == nil && featuredImageLocalPath == nil
    }

    mutating func removeFeaturedImage() {
        featuredMediaId = nil
        featuredImageLocalPath = nil
        remoteFeaturedImageURL = nil
        featuredImageOrigin = nil
        featuredImageAlt = ""
        imageCredit = nil
        clearRemoteCover = remoteWPId == nil ? nil : true
    }

    // Only an explicit removal should detach a WordPress attachment.
    func mediaForPost(_ uploaded: Int?) -> Int? {
        if let uploaded { return uploaded }
        return !hasFeaturedImage && clearRemoteCover == true && remoteWPId != nil ? 0 : nil
    }

    // Own exactly one trailing credit paragraph. Never rewrite imported blocks.
    private static let creditStart = "\n\n<!-- wp:paragraph {\"className\":\"quillpress-image-credit\"} -->\n<p class=\"quillpress-image-credit\">Image credit: "
    private static let creditEnd = "</p>\n<!-- /wp:paragraph -->"

    func addingCredit(to body: String) -> String {
        guard let value = imageCredit?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return body }
        return body + Self.creditStart + EditorialHTMLConverter.escapeHTML(value) + Self.creditEnd
    }

    static func splitCredit(_ body: String) -> (body: String, credit: String?) {
        guard body.hasSuffix(creditEnd),
              let start = body.range(of: creditStart, options: .backwards) else { return (body,nil) }
        let end = body.index(body.endIndex, offsetBy: -creditEnd.count)
        let value = String(body[start.upperBound..<end])
        guard !value.contains("<") else { return (body,nil) }
        let decoded = value.replacingOccurrences(of:"&#39;",with:"'")
            .replacingOccurrences(of:"&quot;",with:"\"")
            .replacingOccurrences(of:"&lt;",with:"<").replacingOccurrences(of:"&gt;",with:">")
            .replacingOccurrences(of:"&amp;",with:"&")
        guard EditorialHTMLConverter.escapeHTML(decoded) == value else { return (body,nil) }
        return (String(body[..<start.lowerBound]),decoded)
    }
}

struct ImageReview: Equatable {
    let url: String?
    let credit: String?
    let site: UUID?
    init(_ draft: ArticleDraft, site: UUID?) {
        url = draft.remoteFeaturedImageURL
        credit = draft.imageCredit
        self.site = site
    }
}

extension AppState {
    func reviewedImage(_ draft: ArticleDraft) -> Bool {
        !draft.requiresImageReview || reviewedImages[draft.id] == ImageReview(draft,site:activeSite?.id)
    }
    func reviewImage(_ draft: ArticleDraft, approved: Bool) {
        reviewedImages[draft.id] = approved ? ImageReview(draft,site:activeSite?.id) : nil
    }
    func resetReviewIfChanged(_ old: ArticleDraft, _ new: ArticleDraft) {
        if old.featuredImageLocalPath != new.featuredImageLocalPath || old.featuredMediaId != new.featuredMediaId ||
            old.remoteFeaturedImageURL != new.remoteFeaturedImageURL || old.imageCredit != new.imageCredit {
            reviewedImages[old.id] = nil
        }
    }
}
