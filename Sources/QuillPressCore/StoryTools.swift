import SwiftUI
import UniformTypeIdentifiers

struct SharedStory: Codable, Sendable {
    let id: UUID
    let title, body, excerpt, author, stage, notes, source: String
    init(_ d: ArticleDraft) {
        id = d.id; title = d.title; body = d.htmlBody; excerpt = d.excerpt
        author = d.assignment ?? ""; stage = d.stage ?? "Writing"; notes = d.notes ?? ""; source = d.sourceURL
    }
    func story(site: UUID?) -> ArticleDraft {
        var d = ArticleDraft.empty(siteId: site)
        d.title = title; d.htmlBody = body; d.excerpt = excerpt; d.assignment = author
        d.stage = stage; d.notes = notes; d.sourceURL = source
        return d
    }
}

enum Prose {
    static func replace(_ html: String, find: String, with replacement: String, punctuation: Bool = false) -> String {
        guard punctuation || !find.isEmpty,
              let pattern = try? NSRegularExpression(pattern: #"(?is)<!--.*?-->|<(pre|code|blockquote|q|script|style)\b[^>]*>.*?</\1\s*>|<[^>]*>|[^<]+"#) else { return html }
        var result = html
        for match in pattern.matches(in: html, range: NSRange(html.startIndex..., in: html)).reversed() {
            guard let range = Range(match.range, in: result), result[range].first != "<" else { continue }
            let text = String(result[range])
            result.replaceSubrange(range, with: punctuation ? EditorialHTMLConverter.stripLongDashes(text) : text.replacingOccurrences(of: EditorialHTMLConverter.escapeHTML(find), with: EditorialHTMLConverter.escapeHTML(replacement)))
        }
        return result
    }
    static func markdown(_ html: String) -> String {
        var text = html
        for level in 1...6 {
            text = text.replacingOccurrences(of: "(?is)<h\(level)\\b[^>]*>(.*?)</h\(level)>", with: String(repeating:"#",count:level) + " $1\n\n", options: .regularExpression)
        }
        for (tag, marker) in [("strong","**"),("em","*"),("b","**"),("i","*")] {
            text = text.replacingOccurrences(of: "(?is)<\(tag)>(.*?)</\(tag)>", with: marker+"$1"+marker, options:.regularExpression)
        }
        return text.replacingOccurrences(of: #"(?is)<p>(.*?)</p>"#, with:"$1\n\n", options:.regularExpression)
    }
    static func views(_ csv: String) throws -> [String:Int] {
        var totals: [String:Int] = [:]
        for row in csv.split(whereSeparator: \.isNewline) {
            if row.lowercased() == "url,views" { continue }
            guard let split = row.lastIndex(of: ","), let n = Int(row[row.index(after: split)...]), n >= 0,
                  n <= 1_000_000_000 else { throw StudioError("Use url,views and a nonnegative integer per row.") }
            totals[String(row[..<split])] = n
        }
        return totals
    }
}

extension AppState {
    var paidTools: Bool { _ = licenseRevision; return StudioExtensionRegistry.shared.has(.newsWireDiscovery) }
    func addStory(_ story: ArticleDraft) {
        drafts.insert(story, at: 0)
        openStory(story)
        saveStateImmediately()
    }
    func htmlCopy(_ story: ArticleDraft, site: UUID? = nil) {
        var next = story
        next.id = UUID(); next.disconnect()
        next.siteId = site ?? activeSite?.id
        next.categoryIds = []; next.featuredMediaId = nil; next.remoteFeaturedImageURL = nil
        next.originalBody = nil; next.originalEditorBody = nil
        next.htmlBody = story.htmlBody.replacingOccurrences(of: #"(?is)<!--\s*/?wp:.*?-->"#, with: "", options: .regularExpression)
        next.title += " (Copy)"; next.slug = ""; next.createdAt = Date(); next.updatedAt = Date()
        addStory(next)
    }
    func importFile(metrics: Bool = false, shared: Bool = false) {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = metrics ? [.commaSeparatedText, .plainText] : shared ? [.json] : [.html, .plainText, UTType(filenameExtension: "md") ?? .text]
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            let bytes = try Data(contentsOf: url)
            if shared {
                guard paidTools else { return }
                let payload = try JSONDecoder().decode(SharedStory.self, from: bytes)
                review(payload)
                return
            }
            guard let text = String(data: bytes, encoding: .utf8) else { throw StudioError("Choose a UTF-8 file.") }
            if metrics {
                guard paidTools else { return }
                desk.metrics.merge(try Prose.views(text)) { _, new in new }
                saveStateImmediately()
                return
            }
            var next = ArticleDraft.empty(siteId: activeSite?.id)
            next.title = url.deletingPathExtension().lastPathComponent
            next.htmlBody = ["html","htm"].contains(url.pathExtension.lowercased()) ? text : EditorialHTMLConverter.markdownToCleanHTML(text)
            addStory(next)
        } catch { errorToast = error.localizedDescription }
    }
    func exportFile(_ ext: String) {
        guard let story = selectedDraft else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = EditorialHTMLConverter.slugify(story.title.isEmpty ? "Story" : story.title) + "." + ext
        guard panel.runModal() == .OK, let target = panel.url else { return }
        do {
            if ext == "json" {
                guard paidTools else { return }
                try JSONEncoder().encode(SharedStory(story)).write(to: target, options: .atomic)
            } else {
                let body = story.publishBody(converted: story.htmlBody)
                let text = ext == "md" ? "# " + story.title + "\n\n" + Prose.markdown(body) : body
                try text.write(to: target, atomically: true, encoding: .utf8)
            }
            showToast("Exported " + target.lastPathComponent)
        } catch { errorToast = error.localizedDescription }
    }
    func cropCover(_ story: ArticleDraft, ratio: Double) {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.image]
        guard picker.runModal() == .OK, let url = picker.url, let store else { return }
        do {
            guard let image = NSImage(contentsOf: url), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw StudioError("Cannot read this image.") }
            let width = Double(cg.width), height = Double(cg.height)
            let w = min(width, height * ratio), h = w / ratio
            guard let cropped = cg.cropping(to: CGRect(x: (width-w)/2,y: (height-h)/2,width: w,height: h)),
                  let raw = NSBitmapImageRep(cgImage: cropped).representation(using: .jpeg, properties: [.compressionFactor: 0.94]),
                  let bytes = WordPressService.compressToJPEG(data: raw, maxWidth: 1920) else { throw StudioError("Could not crop image.") }
            let output = store.dir.appendingPathComponent(UUID().uuidString + ".jpg")
            try bytes.write(to: output, options:.atomic)
            mutateDraft(id: story.id, saveImmediately: true) {
                $0.featuredImageLocalPath = output.path; $0.remoteFeaturedImageURL = nil; $0.featuredMediaId = nil
                $0.featuredImageOrigin = "Cropped locally"
            }
            deskPanel = nil
        } catch { errorToast = error.localizedDescription }
    }
    func related(to story: ArticleDraft) -> [ArticleDraft] {
        let words: (String) -> Set<String> = { Set($0.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count > 3 }) }
        let keys = words(story.title + " " + story.excerpt)
        let candidates = activeSiteDrafts.filter { $0.status == .published && $0.id != story.id && $0.publishedURL?.hasPrefix("https://") == true }
        let ranked = candidates.map { ($0, keys.intersection(words($0.title)).count) }
        return ranked.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(6).map { $0.0 }
    }
}
