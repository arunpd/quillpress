import AppKit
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
    let featuredMediaId: Int?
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

        if iconURL == nil, let host = URL(string: resolvedBase)?.host {
            iconURL = "https://www.google.com/s2/favicons?domain=\(host)&sz=128"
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

    static func fetchPosts(site: WPSiteConfig, appPassword: String, statuses: String = "draft,pending,future,publish", perPage: Int = 25) async throws -> [ArticleDraft] {
        guard let url = URL(string: "\(site.normalizedBaseURL)/wp-json/wp/v2/posts?status=\(statuses)&per_page=\(perPage)&context=edit") else {
            return []
        }
        var req = URLRequest(url: url, timeoutInterval: 25)
        if !appPassword.isEmpty {
            req.setValue(authHeader(username: site.username, appPassword: appPassword), forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        guard let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { item -> ArticleDraft? in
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

            return ArticleDraft(
                siteId: site.id,
                remoteWPId: id,
                title: EditorialHTMLConverter.stripHTML(titleRaw),
                slug: slug,
                excerpt: EditorialHTMLConverter.stripHTML(excerptRaw),
                htmlBody: EditorialHTMLConverter.fromWordPressHTML(contentRaw),
                keyTakeaways: takeaways,
                spotlightFact: spotlight,
                metaDescription: metaDesc,
                categoryIds: cats,
                featuredImageLocalPath: nil,
                featuredImageAlt: "",
                featuredMediaId: (featId ?? 0) > 0 ? featId : nil,
                remoteFeaturedImageURL: featURL,
                status: status,
                scheduledDate: scheduledDate,
                publishedURL: link,
                sourceURL: "",
                sourceName: site.name,
                aiProviderUsed: nil
            )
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
            _ = try? await URLSession.shared.data(for: altReq)
        }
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
            guard let rawData = Data(base64Encoded: b64String, options: .ignoreUnknownCharacters) else { continue }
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
        includeCustomEditorialMeta: Bool = false
    ) async throws -> WPPublishResult {
        guard !appPassword.isEmpty else {
            throw NSError(domain: "QuillPress.WP", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not signed in to \(site.name). Open Preferences → Blogs to connect."])
        }

        // 1. Upload any embedded inline images to WordPress Media Library
        let resolvedHTML = try await uploadEmbeddedInlineImages(in: draft.htmlBody, site: site, appPassword: appPassword)
        let gutenbergHTML = EditorialHTMLConverter.toWordPressGutenbergHTML(resolvedHTML)

        // 2. Upload featured cover image if local file or unuploaded remote OG image
        var mediaId = draft.featuredMediaId
        if let localPath = draft.featuredImageLocalPath, !localPath.isEmpty, mediaId == nil {
            let uploaded = try await uploadMedia(localPath: localPath, altText: draft.featuredImageAlt.isEmpty ? draft.title : draft.featuredImageAlt, site: site, appPassword: appPassword)
            mediaId = uploaded.id
        } else if mediaId == nil, let ogStr = draft.remoteFeaturedImageURL, let ogURL = URL(string: ogStr),
                  let (ogData, resp) = try? await URLSession.shared.data(from: ogURL),
                  let http = resp as? HTTPURLResponse, http.statusCode < 400, ogData.count > 4000 {
            if let uploaded = try? await uploadImageData(
                ogData,
                filename: "\(EditorialHTMLConverter.slugify(draft.title.isEmpty ? "cover" : draft.title)).jpg",
                altText: draft.featuredImageAlt.isEmpty ? draft.title : draft.featuredImageAlt,
                site: site,
                appPassword: appPassword
            ) {
                mediaId = uploaded.id
            }
        }

        let endpoint = draft.remoteWPId != nil
            ? "\(site.normalizedBaseURL)/wp-json/wp/v2/posts/\(draft.remoteWPId!)"
            : "\(site.normalizedBaseURL)/wp-json/wp/v2/posts"

        guard let url = URL(string: endpoint) else {
            throw NSError(domain: "QuillPress.WP", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid post endpoint."])
        }

        let cleanTitle = EditorialHTMLConverter.stripLongDashes(draft.title)
        let cleanExcerpt = EditorialHTMLConverter.stripLongDashes(draft.excerpt)
        let cleanTakeaways = EditorialHTMLConverter.stripLongDashes(draft.keyTakeaways)
        let cleanSpotlight = EditorialHTMLConverter.stripLongDashes(draft.spotlightFact)
        let cleanMetaDesc = EditorialHTMLConverter.stripLongDashes(draft.metaDescription)

        var payload: [String: Any] = [
            "title": cleanTitle,
            "content": gutenbergHTML,
            "excerpt": cleanExcerpt,
            "status": targetWPStatus
        ]
        if !draft.slug.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["slug"] = EditorialHTMLConverter.slugify(draft.slug)
        }
        if !draft.categoryIds.isEmpty {
            payload["categories"] = draft.categoryIds
        }
        if let mediaId {
            payload["featured_media"] = mediaId
        }
        if targetWPStatus == "future", let scheduledDate {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            payload["date"] = iso.string(from: scheduledDate)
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

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let postId = json["id"] as? Int else {
            throw NSError(domain: "QuillPress.WP", code: 500, userInfo: [NSLocalizedDescriptionKey: "Unexpected WordPress publish response."])
        }
        return WPPublishResult(
            postId: postId,
            link: (json["link"] as? String) ?? "",
            slug: (json["slug"] as? String) ?? draft.slug,
            status: (json["status"] as? String) ?? targetWPStatus,
            resolvedHTML: resolvedHTML,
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
