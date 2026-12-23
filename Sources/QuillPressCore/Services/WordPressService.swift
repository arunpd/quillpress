import AppKit
import CryptoKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct WPDiscoveredSite: Sendable {
    let resolvedBaseURL: String
    let siteName: String
    let siteDescription: String
    let iconURL: String?
    let supportsDirectLogin: Bool
    let loginEndpointPath: String?
}

struct WPConnectionInfo: Sendable {
    let displayName: String
    let userId: Int
    let roles: [String]
}

struct WPAuthorLoginResult: Sendable {
    let userId: Int
    let username: String
    let displayName: String
    let roles: [String]
    let mintedAppPassword: String
}

struct WPPublishResult: Sendable {
    let postId: Int
    let link: String
    let slug: String
    let status: String
    let resolvedHTML: String
    let remoteRevision: String?
    let serverBody: String?
    let date: Date?
    let metaSaved: Bool
    let featuredMediaId: Int?
}

struct UncertainPost: LocalizedError {
    var errorDescription: String? { "Upload outcome unknown. Check WordPress before retrying from Library." }
}

enum WordPressService {
    private static func authHeader(username: String, appPassword: String) -> String {
        let b64 = Data("\(username):\(appPassword)".utf8).base64EncodedString()
        return "Basic \(b64)"
    }

    /// Auto-discovers the real WordPress root (including subdirectory installs like /stories), site name, favicon, and auth capabilities!
    static func discoverSite(rawInputURL: String) async -> WPDiscoveredSite {
        var cleaned = rawInputURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.lowercased().hasPrefix("http://") && !cleaned.lowercased().hasPrefix("https://") {
            cleaned = "https://\(cleaned)"
        }
        while cleaned.hasSuffix("/") { cleaned.removeLast() }

        var resolvedBase = cleaned
        var wpJsonURL: String? = nil

        // Step 1: Fetch the entered URL (following redirects e.g. staging.trak.in -> staging.trak.in/stories/)
        if let startURL = URL(string: cleaned) {
            var req = URLRequest(url: startURL, timeoutInterval: 14)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) QuillPress/1.0", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse {
                if let finalURL = http.url {
                    var baseStr = finalURL.absoluteString
                    if let qIdx = baseStr.firstIndex(of: "?") { baseStr = String(baseStr[..<qIdx]) }
                    while baseStr.hasSuffix("/") { baseStr.removeLast() }
                    if !baseStr.isEmpty { resolvedBase = baseStr }
                }
                // Check HTTP Link header for rel="https://api.w.org/"
                if let linkHeader = http.value(forHTTPHeaderField: "Link"),
                   let apiURL = extractWPRestLink(from: linkHeader) {
                    wpJsonURL = apiURL
                }
                // Or HTML <link rel="https://api.w.org/" href="...">
                if wpJsonURL == nil, let html = String(data: data, encoding: .utf8),
                   let apiURL = extractWPRestLinkFromHTML(html) {
                    wpJsonURL = apiURL
                }
            }
        }

        if let apiRoot = wpJsonURL {
            var trimmed = apiRoot
            while trimmed.hasSuffix("/") { trimmed.removeLast() }
            if trimmed.hasSuffix("/wp-json") {
                resolvedBase = String(trimmed.dropLast("/wp-json".count))
            }
        }

        // Step 2: Query /wp-json/ to fetch real site title, description, site_icon_url, and namespaces
        let restIndexURL = URL(string: "\(resolvedBase)/wp-json/")
        var siteName = URL(string: resolvedBase)?.host ?? "WordPress Blog"
        var siteDesc = ""
        var iconURL: String? = nil
        var loginPath: String? = nil

        if let restIndexURL {
            var req = URLRequest(url: restIndexURL, timeoutInterval: 14)
            req.setValue("QuillPress/1.0", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode < 400,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let name = json["name"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty {
                    siteName = EditorialHTMLConverter.decodeEntities(name)
                }
                if let desc = json["description"] as? String {
                    siteDesc = EditorialHTMLConverter.decodeEntities(desc)
                }
                if let icon = json["site_icon_url"] as? String, !icon.isEmpty {
                    iconURL = icon
                }
                if let urlStr = json["url"] as? String, !urlStr.isEmpty {
                    var normalized = urlStr
                    while normalized.hasSuffix("/") { normalized.removeLast() }
                    resolvedBase = normalized
                }
                if let namespaces = json["namespaces"] as? [String] {
                    if namespaces.contains("quillpress/v1") {
                        loginPath = "/wp-json/quillpress/v1/login"
                    } else if namespaces.contains("trakdesk/v1") {
                        loginPath = "/wp-json/trakdesk/v1/login"
                    }
                }
            }
        }

        return WPDiscoveredSite(
            resolvedBaseURL: resolvedBase,
            siteName: siteName,
            siteDescription: siteDesc,
            iconURL: iconURL,
            supportsDirectLogin: loginPath != nil,
            loginEndpointPath: loginPath
        )
    }

    private static func extractWPRestLink(from header: String) -> String? {
        guard let range = header.range(of: #"<([^>]+wp-json/?)>\s*;\s*rel="https://api\.w\.org/""#, options: .regularExpression) else {
            return nil
        }
        let match = String(header[range])
        guard let start = match.firstIndex(of: "<"), let end = match.firstIndex(of: ">") else { return nil }
        return String(match[match.index(after: start)..<end])
    }

    private static func extractWPRestLinkFromHTML(_ html: String) -> String? {
        let patterns = [
            #"<link[^>]+rel=['"]https://api\.w\.org/['"][^>]+href=['"]([^'"]+)['"]"#,
            #"<link[^>]+href=['"]([^'"]+wp-json/?)['"][^>]+rel=['"]https://api\.w\.org/['"]"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let r = Range(match.range(at: 1), in: html) {
                return String(html[r])
            }
        }
        return nil
    }

    /// Authenticates via direct WP login endpoint (/quillpress/v1/login or /trakdesk/v1/login) OR WP Application Password fallback
    static func signInWithPassword(site: WPSiteConfig, username: String, password: String) async throws -> WPAuthorLoginResult {
        let discovered = await discoverSite(rawInputURL: site.normalizedBaseURL)
        let resolvedBase = discovered.resolvedBaseURL
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)

        if let loginPath = discovered.loginEndpointPath,
           let url = URL(string: "\(resolvedBase)\(loginPath)") {
            let hostName = Host.current().localizedName ?? "Mac"
            var req = URLRequest(url: url, timeoutInterval: 20)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "username": cleanUser,
                "password": password,
                "device_name": "QuillPress (\(hostName))"
            ])

            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode != 404 {
                try validateHTTP(resp, data: data)
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let uid = json["user_id"] as? Int,
                      let resolvedUser = json["username"] as? String,
                      let displayName = json["display_name"] as? String,
                      let appPass = json["app_password"] as? String else {
                    throw NSError(domain: "QuillPress.WP", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected WordPress sign-in response."])
                }
                return WPAuthorLoginResult(
                    userId: uid,
                    username: resolvedUser,
                    displayName: displayName,
                    roles: (json["roles"] as? [String]) ?? [],
                    mintedAppPassword: appPass
                )
            }
        }

        // Standard WordPress fallback: try treating password as a WordPress Application Password
        let testSite = WPSiteConfig(id: site.id, name: discovered.siteName, baseURL: resolvedBase, username: cleanUser)
        do {
            let conn = try await testConnection(site: testSite, appPassword: password)
            return WPAuthorLoginResult(
                userId: conn.userId,
                username: cleanUser,
                displayName: conn.displayName,
                roles: conn.roles,
                mintedAppPassword: password
            )
        } catch {
            throw NSError(
                domain: "QuillPress.WP",
                code: 401,
                userInfo: [NSLocalizedDescriptionKey: "Could not authenticate directly. Standard WordPress sites require either 'Sign in via Browser' (recommended — 1 click) or a WordPress Application Password."]
            )
        }
    }

    static func testConnection(site: WPSiteConfig, appPassword: String) async throws -> WPConnectionInfo {
        guard let url = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/users/me?context=edit") else {
            throw NSError(domain: "QuillPress.WP", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid WordPress URL."])
        }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue(authHeader(username: site.username, appPassword: appPassword), forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = json["name"] as? String,
              let uid = json["id"] as? Int else {
            throw NSError(domain: "QuillPress.WP", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected WordPress user response."])
        }
        return WPConnectionInfo(displayName: name, userId: uid, roles: (json["roles"] as? [String]) ?? [])
    }

    static func fetchCategories(site: WPSiteConfig) async throws -> [WPCategory] {
        guard let url = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/categories?per_page=100&orderby=count&order=desc") else {
            return []
        }
        let (data, resp) = try await URLSession.shared.data(from: url)
        try validateHTTP(resp, data: data)
        let decoded = try JSONDecoder().decode([WPCategory].self, from: data)
        return decoded.filter { $0.slug != "uncategorized" }
    }

    struct Term: Decodable, Identifiable {
        let id: Int
        let name: String
    }
    static func choices(site:WPSiteConfig, password:String, authors:Bool, query:String = "") async throws -> [Term] {
        let route = authors ? "users" : "tags"
        guard !password.isEmpty, var endpoint = URLComponents(string:"\(site.normalizedBaseURL)/wp-json/wp/v2/\(route)") else { throw StudioError("Connect this site first.") }
        endpoint.queryItems = [URLQueryItem(name:"per_page",value:"100"),URLQueryItem(name:"search",value:query),URLQueryItem(name:"_fields",value:"id,name")]
        guard let url = endpoint.url else { throw StudioError("Invalid site") }
        var request = URLRequest(url:url,timeoutInterval:15)
        request.setValue(authHeader(username:site.username,appPassword:password),forHTTPHeaderField:"Authorization")
        let (data,response) = try await URLSession.shared.data(for:request)
        try validateHTTP(response,data:data)
        return try JSONDecoder().decode([Term].self,from:data)
    }

    private struct PrivateListingDenied: Error {}

    static func fetchPosts(site: WPSiteConfig, appPassword: String, statuses: String = "draft,pending,future,publish,private", perPage: Int = 100, session: URLSession = .shared) async throws -> [ArticleDraft] {
        var all: [ArticleDraft] = []
        var page = 1
        repeat {
            let posts: [ArticleDraft], pages: Int
            do {
                (posts, pages) = try await fetchPage(site: site, appPassword: appPassword, statuses: statuses, perPage: perPage, page: page, session: session)
            } catch is PrivateListingDenied {
                return try await fetchPosts(site:site, appPassword:appPassword, statuses:"draft,pending,future,publish", perPage:perPage, session:session)
            }
            all += posts
            if page >= pages { break }
            page += 1
            try Task.checkCancellation()
        } while true
        return all
    }

    private static func fetchPage(site: WPSiteConfig, appPassword: String, statuses: String, perPage: Int, page: Int, session: URLSession) async throws -> ([ArticleDraft], Int) {
        guard let url = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/posts?status=\(statuses)&per_page=\(perPage)&context=edit&page=\(page)&orderby=id&order=desc") else {
            throw StudioError("Invalid blog URL")
        }
        var req = URLRequest(url: url, timeoutInterval: 25)
        if !appPassword.isEmpty {
            req.setValue(authHeader(username: site.username, appPassword: appPassword), forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await session.data(for: req)
        if statuses == "draft,pending,future,publish,private", let http = resp as? HTTPURLResponse,
           [400,403].contains(http.statusCode),
           let error = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
           ["rest_invalid_param","rest_forbidden_status","rest_forbidden"].contains(error["code"] as? String ?? "") {
            throw PrivateListingDenied()
        }
        try validateHTTP(resp, data: data)

        guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw StudioError("Invalid posts response") }
        let pages = Int((resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-WP-TotalPages") ?? "") ?? 1
        let posts = arr.compactMap { item -> ArticleDraft? in
            guard let id = item["id"] as? Int else { return nil }
            let titleObj = item["title"] as? [String: Any]
            let titleRaw = (titleObj?["raw"] as? String) ?? (titleObj?["rendered"] as? String) ?? "Untitled"
            let contentObj = item["content"] as? [String: Any]
            let contentRaw = (contentObj?["raw"] as? String) ?? (contentObj?["rendered"] as? String) ?? ""
            let excerptObj = item["excerpt"] as? [String: Any]
            let excerptRaw = (excerptObj?["raw"] as? String) ?? (excerptObj?["rendered"] as? String) ?? ""
            let slug = (item["slug"] as? String) ?? ""
            let statusStr = (item["status"] as? String) ?? "draft"
            let link = item["link"] as? String
            let cats = (item["categories"] as? [Int]) ?? []
            let meta = item["meta"] as? [String: Any]
            let takeaways = (meta?["_trakin_key_takeaways"] as? String) ?? ""
            let spotlight = (meta?["_trakin_spotlight_fact"] as? String) ?? ""
            let metaDesc = (meta?["_yoast_wpseo_metadesc"] as? String) ?? ""
            let featId = item["featured_media"] as? Int
            let featURL = (item["jetpack_featured_media_url"] as? String)
                ?? ((item["yoast_head_json"] as? [String: Any])?["og_image"] as? [[String: Any]])?.first?["url"] as? String

            let status: DraftStatus
            switch statusStr {
            case "private": status = .privatePost
            case "publish": status = .published
            case "future": status = .scheduled
            case "pending": status = .pendingReview
            default: status = .wpDraft
            }

            var scheduledDate: Date? = nil
            if status == .scheduled {
                if let gmt = item["date_gmt"] as? String {
                    scheduledDate = parseWPDate(gmt, isGMT: true)
                }
                if scheduledDate == nil, let local = item["date"] as? String {
                    scheduledDate = parseWPDate(local, isGMT: false)
                }
            }

            let parts = ArticleDraft.splitCredit(contentRaw)
            let cleanBodyHTML = EditorialHTMLConverter.fromWordPressHTML(parts.body)
            var draft = ArticleDraft(
                siteId: site.id,
                remoteWPId: id,
                title: titleRaw,
                slug: slug,
                excerpt: excerptRaw,
                htmlBody: cleanBodyHTML,
                keyTakeaways: takeaways,
                spotlightFact: spotlight,
                metaDescription: metaDesc,
                categoryIds: cats,
                featuredImageLocalPath: nil,
                featuredImageAlt: "",
                featuredMediaId: (featId ?? 0) > 0 ? featId : nil,
                remoteFeaturedImageURL: featId == 0 ? nil : featURL,
                status: status,
                scheduledDate: scheduledDate,
                publishedURL: link,
                sourceURL: "",
                sourceName: site.name,
                aiProviderUsed: nil,
                endSummary: "",
                includeEndSummary: false
            )
            draft.authorID = item["author"] as? Int
            draft.tagIDs = item["tags"] as? [Int]
            draft.remoteRevision = revision(item)
            draft.imageCredit = parts.credit
            draft.originalBody = (contentObj?["raw"] as? String).map { ArticleDraft.splitCredit($0).body }
            draft.originalEditorBody = cleanBodyHTML
            draft.remoteModified = (item["modified_gmt"] as? String).flatMap { parseWPDate($0, isGMT: true) }
            draft.syncedHash = draft.fingerprint
            return draft
        }
        return (posts, pages)
    }

    static func revision(_ item: [String:Any]) -> String? {
        guard let stamp = item["modified_gmt"] as? String,
              let body = (item["content"] as? [String:Any])?["raw"] as? String else { return nil }
        let fields = ["title","excerpt"].map { (item[$0] as? [String:Any])?["raw"] as? String ?? "" }
        return stamp + Data(SHA256.hash(data: Data(([body]+fields).joined(separator: "\u{0}").utf8))).base64EncodedString()
    }

    static func verify(_ draft: ArticleDraft, site: WPSiteConfig, password: String, session: URLSession = .shared) async throws {
        guard draft.siteId == site.id else { throw StudioError("Incorrect blog") }
        guard let id = draft.remoteWPId else { return }
        guard let revision = draft.remoteRevision,
              let url = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/posts/\(id)?context=edit") else {
            throw StudioError("Sync and compare this post before updating it.")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue(authHeader(username: site.username, appPassword: password), forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        try validateHTTP(response, data: data)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String:Any],
              json["id"] as? Int == id, Self.revision(json) == revision else {
            throw StudioError("WordPress changed. Sync and compare versions first.")
        }
    }

    private static func parseWPDate(_ raw: String, isGMT: Bool) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("0000-00-00") else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }
        if isGMT, let d = iso.date(from: trimmed + "Z") { return d }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = isGMT ? TimeZone(secondsFromGMT: 0) : .current
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss"] {
            df.dateFormat = fmt
            if let d = df.date(from: trimmed) { return d }
        }
        return nil
    }

    static func uploadImageData(_ imageData: Data, filename: String, altText: String, site: WPSiteConfig, appPassword: String) async throws -> (id: Int, sourceURL: String) {
        let cacheKey = site.id.uuidString + ":" + altText + ":" + Data(SHA256.hash(data:imageData)).base64EncodedString()
        if let cached = await UploadCache.shared.get(cacheKey) { return (cached.id, cached.source) }
        let payloadData: Data
        let contentType: String
        var cleanName = filename.isEmpty ? "image-\(Int(Date().timeIntervalSince1970)).jpg" : filename

        if let compressed = compressToJPEG(data: imageData, maxWidth: 1600) {
            payloadData = compressed
            contentType = "image/jpeg"
        } else {
            payloadData = imageData
            let detected = detectImageMIME(data: imageData)
            contentType = detected.mime
            if !cleanName.lowercased().hasSuffix(".\(detected.ext)") {
                let base = (cleanName as NSString).deletingPathExtension
                cleanName = "\(base.isEmpty ? "image" : base).\(detected.ext)"
            }
        }

        guard let url = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/media") else {
            throw NSError(domain: "QuillPress.WP", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid media endpoint."])
        }
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.httpMethod = "POST"
        req.setValue(authHeader(username: site.username, appPassword: appPassword), forHTTPHeaderField: "Authorization")
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.setValue("attachment; filename=\"\(cleanName)\"", forHTTPHeaderField: "Content-Disposition")
        req.httpBody = payloadData

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mediaId = json["id"] as? Int,
              let sourceURL = json["source_url"] as? String else {
            throw NSError(domain: "QuillPress.WP", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected media upload response."])
        }

        if !altText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let metaURL = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/media/\(mediaId)") {
            var altReq = URLRequest(url: metaURL, timeoutInterval: 20)
            altReq.httpMethod = "POST"
            altReq.setValue(authHeader(username: site.username, appPassword: appPassword), forHTTPHeaderField: "Authorization")
            altReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            altReq.httpBody = try? JSONSerialization.data(withJSONObject: ["alt_text": altText])
            let (altData, altResponse) = try await URLSession.shared.data(for: altReq)
            try validateHTTP(altResponse, data: altData)
        }
        await UploadCache.shared.put(cacheKey, id:mediaId, source:sourceURL)
        return (mediaId, sourceURL)
    }

    private static func detectImageMIME(data: Data) -> (mime: String, ext: String) {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 8, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 {
            return ("image/png", "png")
        }
        if bytes.count >= 12,
           bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46,
           bytes[8] == 0x57, bytes[9] == 0x45, bytes[10] == 0x42, bytes[11] == 0x50 {
            return ("image/webp", "webp")
        }
        if bytes.count >= 3, bytes[0] == 0x47, bytes[1] == 0x49, bytes[2] == 0x46 {
            return ("image/gif", "gif")
        }
        return ("image/jpeg", "jpg")
    }

    static func uploadMedia(localPath: String, altText: String, site: WPSiteConfig, appPassword: String) async throws -> (id: Int, sourceURL: String) {
        let fileURL = URL(fileURLWithPath: localPath)
        let rawData = try Data(contentsOf: fileURL)
        let baseName = fileURL.deletingPathExtension().lastPathComponent
        let cleanSlug = EditorialHTMLConverter.slugify(baseName.isEmpty ? "cover-image" : baseName)
        return try await uploadImageData(rawData, filename: "\(cleanSlug).jpg", altText: altText, site: site, appPassword: appPassword)
    }

    /// Scans inline WYSIWYG HTML for any embedded data:image/* tags and automatically uploads them to WordPress Media Library!
    static func uploadEmbeddedInlineImages(in html: String, site: WPSiteConfig, appPassword: String) async throws -> String {
        let pattern = #"src="(data:image/([a-zA-Z0-9+.-]+);base64,([^"]+))""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return html }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
        if matches.isEmpty { return html }

        var updated = html
        // Process in reverse order so string ranges stay valid
        for (idx, match) in matches.enumerated().reversed() {
            guard let fullRange = Range(match.range(at: 1), in: updated),
                  let b64Range = Range(match.range(at: 3), in: updated) else { continue }
            let b64String = String(updated[b64Range])
            guard let rawData = Data(base64Encoded: b64String, options: .ignoreUnknownCharacters), NSImage(data:rawData) != nil else { throw StudioError("Cannot read an inline image.") }
            let uploaded = try await uploadImageData(
                rawData,
                filename: "inline-image-\(Int(Date().timeIntervalSince1970))-\(idx).jpg",
                altText: "",
                site: site,
                appPassword: appPassword
            )
            updated.replaceSubrange(fullRange, with: uploaded.sourceURL)
        }
        return updated
    }

    static func publishOrUpdatePost(
        draft: ArticleDraft,
        targetWPStatus: String,
        scheduledDate: Date?,
        site: WPSiteConfig,
        appPassword: String,
        includeCustomEditorialMeta: Bool = false, session: URLSession = .shared
    ) async throws -> WPPublishResult {
        guard !appPassword.isEmpty else {
            throw NSError(domain: "QuillPress.WP", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not signed in to \(site.name). Open Preferences → Blogs to connect."])
        }

        try await verify(draft, site: site, password: appPassword, session: session)
        try draft.validateBody()
        // 1. Upload any embedded inline images to WordPress Media Library
        let resolvedHTML = draft.protectedBlocks ? draft.htmlBody : try await uploadEmbeddedInlineImages(in: draft.htmlBody, site: site, appPassword: appPassword)
        let resolvedBodyHTML = resolvedHTML
        let baseGutenbergHTML = EditorialHTMLConverter.toWordPressGutenbergHTML(resolvedBodyHTML)
        let gutenbergHTML = draft.publishBody(converted: baseGutenbergHTML)

        // 2. Upload featured cover image if local file or unuploaded remote OG image
        var mediaId = draft.featuredMediaId
        if let localPath = draft.featuredImageLocalPath, !localPath.isEmpty, mediaId == nil {
            let uploaded = try await uploadMedia(localPath: localPath, altText: draft.featuredImageAlt.isEmpty ? draft.title : draft.featuredImageAlt, site: site, appPassword: appPassword)
            mediaId = uploaded.id
        } else if mediaId == nil, let ogStr = draft.remoteFeaturedImageURL, !ogStr.isEmpty {
            guard let url = URL(string: ogStr), url.scheme == "https" else { throw StudioError("Choose an HTTPS cover image.") }
            let (bytes, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  NSImage(data: bytes) != nil else { throw StudioError("Cover download failed. Replace or remove it.") }
            mediaId = try await uploadImageData(bytes, filename: "cover.jpg", altText: draft.featuredImageAlt, site: site, appPassword: appPassword).id
        }

        let endpoint = draft.remoteWPId != nil
            ? "\(site.normalizedBaseURL)/wp-json/wp/v2/posts/\(draft.remoteWPId!)"
            : "\(site.normalizedBaseURL)/wp-json/wp/v2/posts"

        guard let url = URL(string: endpoint) else {
            throw NSError(domain: "QuillPress.WP", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid post endpoint."])
        }

        let cleanTitle = draft.title
        let cleanExcerpt = draft.excerpt
        let cleanTakeaways = draft.keyTakeaways
        let cleanSpotlight = draft.spotlightFact
        let cleanMetaDesc = draft.metaDescription

        var payload: [String: Any] = [
            "title": cleanTitle,
            "content": gutenbergHTML,
            "excerpt": cleanExcerpt,
            "status": targetWPStatus
        ]
        if !draft.slug.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["slug"] = draft.remoteWPId == nil ? EditorialHTMLConverter.slugify(draft.slug) : draft.slug
        }
        if let tags = draft.tagIDs { payload["tags"] = tags }
        if let author = draft.authorID { payload["author"] = author }
        if !draft.categoryIds.isEmpty {
            payload["categories"] = draft.categoryIds
        }
        if let attachment = draft.mediaForPost(mediaId) {
            payload["featured_media"] = attachment
        }
        // WordPress inherits date_gmt when changing status. Explicitly unschedule on Publish Now.
        let immediate = ["publish","private"].contains(targetWPStatus) && draft.status == .scheduled
        if let scheduledDate = immediate ? Date() : (targetWPStatus == "future" ? scheduledDate : nil) {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            payload["date_gmt"] = iso.string(from: scheduledDate)
        }

        var metaDict: [String: String] = [:]
        if includeCustomEditorialMeta {
            if !cleanTakeaways.isEmpty { metaDict["_trakin_key_takeaways"] = cleanTakeaways }
            if !cleanSpotlight.isEmpty { metaDict["_trakin_spotlight_fact"] = cleanSpotlight }
        }
        if !cleanMetaDesc.isEmpty { metaDict["_yoast_wpseo_metadesc"] = cleanMetaDesc }
        if !metaDict.isEmpty {
            payload["meta"] = metaDict
        }

        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue(authHeader(username: site.username, appPassword: appPassword), forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        if draft.remoteWPId != nil { try await verify(draft, site: site, password: appPassword, session: session) }

        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await session.data(for: req) }
        catch { throw UncertainPost() }
        if (resp as? HTTPURLResponse)?.statusCode ?? 500 >= 500 { throw UncertainPost() }
        try validateHTTP(resp, data: data)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let postId = json["id"] as? Int, json["status"] is String,
              draft.remoteWPId == nil || draft.remoteWPId == postId else {
            throw UncertainPost()
        }
        return WPPublishResult(
            postId: postId,
            link: (json["link"] as? String) ?? "",
            slug: (json["slug"] as? String) ?? draft.slug,
            status: (json["status"] as? String) ?? targetWPStatus,
            resolvedHTML: resolvedBodyHTML,
            remoteRevision: revision(json),
            serverBody: (json["content"] as? [String:Any])?["raw"] as? String,
            date: (json["date_gmt"] as? String).flatMap { parseWPDate($0, isGMT: true) },
            metaSaved: metaDict.allSatisfy { (json["meta"] as? [String:Any])?[$0.key] as? String == $0.value },
            featuredMediaId: mediaId
        )
    }

    static func compressToJPEG(data: Data, maxWidth: CGFloat) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        guard width > 0, height > 0 else { return nil }
        let scale = width > maxWidth ? (maxWidth / width) : 1.0
        let newW = max(1, Int(width * scale))
        let newH = max(1, Int(height * scale))

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: newW,
            pixelsHigh: newH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        // Composite onto solid white so transparent PNGs never turn black when encoded to JPEG
        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: newW, height: newH)).fill()
        NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
            .draw(in: NSRect(x: 0, y: 0, width: newW, height: newH))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.84])
    }

    // MARK: - WordPress Media Library Search (Related Blog Image Reuse)

    static func searchMedia(query: String, site: WPSiteConfig, appPassword: String?, perPage: Int = 16) async -> [WPMediaItem] {
        guard var comps = URLComponents(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/media") else { return [] }
        var items: [URLQueryItem] = [
            URLQueryItem(name: "media_type", value: "image"),
            URLQueryItem(name: "per_page", value: "\(perPage)"),
            URLQueryItem(name: "orderby", value: "date"),
            URLQueryItem(name: "order", value: "desc")
        ]
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            items.append(URLQueryItem(name: "search", value: trimmed))
        }
        comps.queryItems = items
        guard let url = comps.url else { return [] }

        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("QuillPress/1.0", forHTTPHeaderField: "User-Agent")
        if let pass = appPassword, !pass.isEmpty {
            req.setValue(authHeader(username: site.username, appPassword: pass), forHTTPHeaderField: "Authorization")
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        return arr.compactMap { item -> WPMediaItem? in
            guard let id = item["id"] as? Int,
                  let sourceURL = item["source_url"] as? String, !sourceURL.isEmpty else { return nil }
            let titleRaw = (item["title"] as? [String: Any])?["rendered"] as? String ?? ""
            let alt = (item["alt_text"] as? String) ?? ""
            let details = item["media_details"] as? [String: Any]
            let width = details?["width"] as? Int
            let height = details?["height"] as? Int
            let sizes = details?["sizes"] as? [String: Any]
            let thumb = ((sizes?["medium_large"] as? [String: Any])?["source_url"] as? String)
                ?? ((sizes?["medium"] as? [String: Any])?["source_url"] as? String)
                ?? sourceURL
            return WPMediaItem(
                id: id,
                title: titleRaw,
                altText: EditorialHTMLConverter.decodeEntities(alt),
                sourceURL: sourceURL,
                thumbnailURL: thumb,
                width: width,
                height: height
            )
        }
    }

    static func findBestRelatedMedia(title: String, category: String?, site: WPSiteConfig, appPassword: String?) async -> WPMediaItem? {
        let stopWords: Set<String> = [
            "the", "and", "for", "with", "from", "that", "this", "into", "over", "after", "about",
            "your", "what", "when", "where", "how", "why", "will", "says", "said", "warns", "new",
            "more", "than", "are", "was", "were", "has", "have", "can", "not", "all", "its", "their",
            "now", "out", "you", "they", "but", "who", "may", "could", "should", "would", "just", "here"
        ]
        let tokens = title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 && !stopWords.contains($0.lowercased()) }

        var candidateQueries: [String] = []
        if tokens.count >= 2 {
            candidateQueries.append(tokens.prefix(2).joined(separator: " "))
        }
        for tok in tokens.prefix(4) where !candidateQueries.contains(tok) {
            candidateQueries.append(tok)
        }
        if let cat = category?.trimmingCharacters(in: .whitespacesAndNewlines), !cat.isEmpty {
            candidateQueries.append(cat)
        }

        for q in candidateQueries {
            let results = await searchMedia(query: q, site: site, appPassword: appPassword, perPage: 8)
            // Prefer wide editorial photos (>= 480px wide, avoiding square favicons/avatars)
            if let wide = results.first(where: { ($0.width ?? 800) >= 480 && ($0.height ?? 320) >= 260 }) {
                return wide
            }
            if let fallback = results.first(where: { ($0.width ?? 600) >= 320 }) {
                return fallback
            }
        }
        return nil
    }

    // MARK: - Live WordPress Blog Theme Extractor (Mirrors Real Blog Look in WYSIWYG)

    static func fetchBlogThemeProfile(site: WPSiteConfig) async -> BlogThemeProfile {
        var profile = BlogThemeProfile(siteName: site.name)
        guard let homeURL = URL(string: site.normalizedBaseURL) else { return profile }

        var req = URLRequest(url: homeURL, timeoutInterval: 15)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 QuillPress/1.0", forHTTPHeaderField: "User-Agent")
        guard let (homeData, homeResp) = try? await URLSession.shared.data(for: req),
              let http = homeResp as? HTTPURLResponse, http.statusCode < 400,
              let homeHTML = String(data: homeData, encoding: .utf8) ?? String(data: homeData, encoding: .isoLatin1) else {
            return profile
        }

        // Collect Google Fonts <link> stylesheets from live blog
        let googleFontLinks = extractGoogleFontLinks(from: homeHTML)
        profile.googleFontLinks = googleFontLinks

        // Gather inline <style> blocks + up to 2 theme stylesheets from /wp-content/themes/
        var combinedCSS = extractInlineStyles(from: homeHTML)
        let themeCSSURLs = extractThemeStylesheetURLs(from: homeHTML, baseURL: homeURL)
        for cssURL in themeCSSURLs.prefix(2) {
            var cssReq = URLRequest(url: cssURL, timeoutInterval: 10)
            cssReq.setValue("Mozilla/5.0 QuillPress/1.0", forHTTPHeaderField: "User-Agent")
            if let (cssData, cssResp) = try? await URLSession.shared.data(for: cssReq),
               let cssHTTP = cssResp as? HTTPURLResponse, cssHTTP.statusCode < 400,
               let cssText = String(data: cssData, encoding: .utf8) {
                combinedCSS += "\n" + String(cssText.prefix(140_000))
            }
        }

        // 1. Background color
        if let bg = firstHexColor(in: combinedCSS, patterns: [
            #"--(?:wp--preset--color--(?:base|background|canvas)|bg|background|canvas|paper|surface-page)\s*:\s*(#[0-9a-fA-F]{3,6})"#,
            #"(?:body|html)\s*\{[^\}]{0,400}?background(?:-color)?\s*:\s*(#[0-9a-fA-F]{3,6})"#
        ]) {
            profile.backgroundHex = bg
        }

        let isDark = isColorDark(hex: profile.backgroundHex)
        profile.isDark = isDark
        profile.surfaceHex = isDark ? "#1C1E24" : "#F6F5F2"
        profile.borderHex = isDark ? "#2E313A" : "#E5E2DC"
        profile.inkHex = isDark ? "#F3F4F6" : "#18181B"
        profile.secondaryHex = isDark ? "#D1D5DB" : "#4B5563"
        profile.mutedHex = isDark ? "#9CA3AF" : "#6B7280"

        // 2. Primary Ink color (only apply if contrast matches background polarity)
        if let ink = firstHexColor(in: combinedCSS, patterns: [
            #"--(?:wp--preset--color--(?:contrast|ink|text|foreground)|ink|text-primary|body-color)\s*:\s*(#[0-9a-fA-F]{3,6})"#,
            #"body\s*\{[^\}]{0,400}?(?<![a-z-])color\s*:\s*(#[0-9a-fA-F]{3,6})"#
        ]), isColorDark(hex: ink) != isDark {
            profile.inkHex = ink
        }

        // 3. Brand Accent / Link color
        if let accent = firstHexColor(in: combinedCSS, patterns: [
            #"--(?:wp--preset--color--(?:primary|accent|vivid-red|brand)|accent|primary|brand|vermilion|link-color)\s*:\s*(#[0-9a-fA-F]{3,6})"#,
            #"(?:^|\s)a\s*\{[^\}]{0,260}?(?<![a-z-])color\s*:\s*(#[0-9a-fA-F]{3,6})"#,
            #"meta[^>]+name=['"]theme-color['"][^>]+content=['"](#[0-9a-fA-F]{3,6})['"]"#
        ]), !isNearGrayscale(hex: accent) {
            profile.accentHex = accent
        } else if let themeColor = firstHexColor(in: homeHTML, patterns: [
            #"meta[^>]+name=['"]theme-color['"][^>]+content=['"](#[0-9a-fA-F]{3,6})['"]"#
        ]), !isNearGrayscale(hex: themeColor) {
            profile.accentHex = themeColor
        }

        // 4. Typography (Google Font families or CSS font-family rules)
        let googleFamilies = extractGoogleFontFamilies(from: googleFontLinks)
        if let hFont = firstFontFamily(in: combinedCSS, patterns: [
            #"--(?:font-heading|font-editorial|font-serif|wp--preset--font-family--(?:heading|serif))\s*:\s*([^;\}]+)"#,
            #"(?:h1|h2|\.entry-title|\.post-title)\s*\{[^\}]{0,400}?font-family\s*:\s*([^;\}]+)"#
        ]) {
            profile.headingFont = hFont
        } else if let firstGF = googleFamilies.first {
            profile.headingFont = "\"\(firstGF)\", Georgia, serif"
        }

        if let bFont = firstFontFamily(in: combinedCSS, patterns: [
            #"--(?:font-body|font-sans|wp--preset--font-family--(?:body|sans))\s*:\s*([^;\}]+)"#,
            #"body\s*\{[^\}]{0,400}?font-family\s*:\s*([^;\}]+)"#
        ]) {
            profile.bodyFont = bFont
        } else if googleFamilies.count >= 2 {
            profile.bodyFont = "\"\(googleFamilies[1])\", -apple-system, BlinkMacSystemFont, sans-serif"
        } else if let firstGF = googleFamilies.first {
            profile.bodyFont = "\"\(firstGF)\", -apple-system, BlinkMacSystemFont, sans-serif"
        }

        // 5. Article Body Font Size & Max Width
        if let pxMatch = firstRegexCapture(in: combinedCSS, pattern: #"(?:\.entry-content|\.post-content|article\s+p|body)\s*\{[^\}]{0,300}?font-size\s*:\s*(\d{2})(?:\.\d+)?px"#),
           let px = Int(pxMatch), (15...22).contains(px) {
            profile.bodyFontSizePx = px
        }
        if let wMatch = firstRegexCapture(in: combinedCSS, pattern: #"(?:\.entry-content|\.post-content|\.article-body|\.single-post)\s*\{[^\}]{0,300}?max-width\s*:\s*(\d{3,4})px"#),
           let w = Int(wMatch), (620...920).contains(w) {
            profile.contentMaxWidthPx = w
        }

        profile.fetchedAt = Date()
        return profile
    }

    private static func extractGoogleFontLinks(from html: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"<link[^>]+href=['"](https://fonts\.googleapis\.com/css2?\?[^'"]+)['"]"#, options: [.caseInsensitive]) else {
            return []
        }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
        var urls: [String] = []
        for m in matches {
            if let r = Range(m.range(at: 1), in: html) {
                let decoded = EditorialHTMLConverter.decodeEntities(String(html[r]))
                if !urls.contains(decoded) { urls.append(decoded) }
            }
        }
        return Array(urls.prefix(4))
    }

    private static func extractGoogleFontFamilies(from links: [String]) -> [String] {
        var families: [String] = []
        guard let regex = try? NSRegularExpression(pattern: #"family=([^&:]+)"#, options: []) else { return [] }
        for link in links {
            for m in regex.matches(in: link, range: NSRange(link.startIndex..., in: link)) {
                if let r = Range(m.range(at: 1), in: link) {
                    let name = String(link[r]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String(link[r])
                    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty && !families.contains(clean) { families.append(clean) }
                }
            }
        }
        return families
    }

    private static func extractInlineStyles(from html: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"(?is)<style[^>]*>(.*?)</style>"#, options: []) else { return "" }
        return regex.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap {
            Range($0.range(at: 1), in: html).map { String(html[$0]) }
        }.joined(separator: "\n")
    }

    private static func extractThemeStylesheetURLs(from html: String, baseURL: URL) -> [URL] {
        guard let regex = try? NSRegularExpression(pattern: #"<link[^>]+rel=['"]stylesheet['"][^>]+href=['"]([^'"]+/wp-content/themes/[^'"]+\.css[^'"]*)['"]"#, options: [.caseInsensitive]) else {
            return []
        }
        var results: [URL] = []
        for m in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            if let r = Range(m.range(at: 1), in: html) {
                let href = EditorialHTMLConverter.decodeEntities(String(html[r]))
                if let resolved = URL(string: href, relativeTo: baseURL)?.absoluteURL, !results.contains(resolved) {
                    results.append(resolved)
                }
            }
        }
        return results
    }

    private static func firstRegexCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let r = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstHexColor(in text: String, patterns: [String]) -> String? {
        for p in patterns {
            if let raw = firstRegexCapture(in: text, pattern: p), let normalized = normalizeHex(raw) {
                return normalized
            }
        }
        return nil
    }

    private static func firstFontFamily(in text: String, patterns: [String]) -> String? {
        for p in patterns {
            if let raw = firstRegexCapture(in: text, pattern: p) {
                let cleaned = raw.replacingOccurrences(of: "!important", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty && !cleaned.lowercased().hasPrefix("var(") && cleaned.count <= 140 {
                    return cleaned
                }
            }
        }
        return nil
    }

    private static func normalizeHex(_ raw: String) -> String? {
        let hex = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        if hex.count == 3 {
            let chars = Array(hex)
            return "#\(chars[0])\(chars[0])\(chars[1])\(chars[1])\(chars[2])\(chars[2])".uppercased()
        }
        if hex.count == 6, UInt32(hex, radix: 16) != nil {
            return "#\(hex.uppercased())"
        }
        return nil
    }

    private static func rgbComponents(hex: String) -> (Double, Double, Double) {
        let clean = hex.replacingOccurrences(of: "#", with: "")
        guard let val = UInt32(clean, radix: 16) else { return (1, 1, 1) }
        return (Double((val >> 16) & 0xFF) / 255.0, Double((val >> 8) & 0xFF) / 255.0, Double(val & 0xFF) / 255.0)
    }

    private static func isColorDark(hex: String) -> Bool {
        let (r, g, b) = rgbComponents(hex: hex)
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance < 0.42
    }

    private static func isNearGrayscale(hex: String) -> Bool {
        let (r, g, b) = rgbComponents(hex: hex)
        let spread = max(r, g, b) - min(r, g, b)
        return spread < 0.14
    }

    private static func validateHTTP(_ response: URLResponse, data: Data) throws {
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let msg = json["message"] as? String {
                throw NSError(domain: "QuillPress.WP", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "WordPress (\(http.statusCode)): \(EditorialHTMLConverter.stripHTML(msg))"])
            }
            let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "QuillPress.WP", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "WordPress API Error (\(http.statusCode)): \(String(errText.prefix(200)))"])
        }
    }
}
