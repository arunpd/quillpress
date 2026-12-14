import Foundation

public enum EditorialHTMLConverter {
    /// Deterministic human-voice sanitizer: removes em-dashes, en-dashes, HTML dash entities, and spaced double-hyphen artifacts
    public static func stripLongDashes(_ input: String) -> String {
        var s = input
        // Normalize HTML dash entities first
        s = s.replacingOccurrences(of: "&mdash;", with: "\u{2014}", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "&#8212;", with: "\u{2014}")
        s = s.replacingOccurrences(of: "&#x2014;", with: "\u{2014}", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "&ndash;", with: "\u{2013}", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "&#8211;", with: "\u{2013}")
        s = s.replacingOccurrences(of: "&#x2013;", with: "\u{2013}", options: .caseInsensitive)

        // Strip leading em/en dashes at start of string, line, or immediately after an opening HTML tag
        s = s.replacingOccurrences(of: #"(?m)(^|>)\s*[\u2014\u2013]\s*"#, with: "$1", options: .regularExpression)

        // Replace inline em-dashes and spaced en-dashes with natural punctuation
        s = s.replacingOccurrences(of: " \u{2014} ", with: ", ")
        s = s.replacingOccurrences(of: "\u{2014} ", with: ", ")
        s = s.replacingOccurrences(of: " \u{2014}", with: ", ")
        s = s.replacingOccurrences(of: "\u{2014}", with: ", ")
        s = s.replacingOccurrences(of: " \u{2013} ", with: ", ")
        s = s.replacingOccurrences(of: "\u{2013}", with: "-")
        // Protect HTML comments (<!-- ... -->) when cleaning spaced double hyphens
        s = s.replacingOccurrences(of: " -- ", with: ", ")
        s = s.replacingOccurrences(of: ", ,", with: ",")
        return s
    }

    public static func slugify(_ raw: String) -> String {
        let lower = raw.lowercased()
        let allowed = CharacterSet.alphanumerics
        var tokens: [String] = []
        var current = ""
        for scalar in lower.unicodeScalars {
            if allowed.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                tokens.append(current)
                current = ""
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens.prefix(12).joined(separator: "-")
    }

    public static func stripHTML(_ html: String) -> String {
        var text = html
        text = text.replacingOccurrences(of: "(?is)<script[^>]*>.*?</script>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?is)<style[^>]*>.*?</style>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?is)<(p|div|h1|h2|h3|h4|li|br|blockquote|tr)[^>]*>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?is)<[^>]+>", with: " ", options: .regularExpression)
        text = decodeEntities(text)
        return text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decodeEntities(_ str: String) -> String {
        var result = str
        let namedMap: [(String, String)] = [
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&nbsp;", " "),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&mdash;", "\u{2014}"),
            ("&ndash;", "\u{2013}"),
            ("&hellip;", "\u{2026}"),
            ("&rsquo;", "\u{2019}"),
            ("&lsquo;", "\u{2018}"),
            ("&rdquo;", "\u{201D}"),
            ("&ldquo;", "\u{201C}"),
            ("&copy;", "\u{00A9}"),
            ("&reg;", "\u{00AE}"),
            ("&trade;", "\u{2122}")
        ]
        for (entity, replacement) in namedMap {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }

        // Decode decimal numeric entities (e.g. &#8217;, &#039;, &#8211;, &#8212;, &#8230;)
        if let decRegex = try? NSRegularExpression(pattern: #"&#(\d+);"#, options: []) {
            let matches = decRegex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: result),
                      let numRange = Range(match.range(at: 1), in: result),
                      let codePoint = UInt32(result[numRange]),
                      let scalar = UnicodeScalar(codePoint) else { continue }
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }

        // Decode hex numeric entities (e.g. &#x27;, &#x2019;)
        if let hexRegex = try? NSRegularExpression(pattern: #"&#[xX]([0-9a-fA-F]+);"#, options: []) {
            let matches = hexRegex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: result),
                      let hexRange = Range(match.range(at: 1), in: result),
                      let codePoint = UInt32(result[hexRange], radix: 16),
                      let scalar = UnicodeScalar(codePoint) else { continue }
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }

        // Decode &amp; last so double-encoded entities like &amp;lt; don't unescape into raw tags unexpectedly,
        // while URL query params like ?a=1&amp;b=2 become ?a=1&b=2 cleanly.
        result = result.replacingOccurrences(of: "&amp;", with: "&")
        return result
    }

    public static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    /// Converts Markdown (from AI or pasted notes) into clean semantic HTML for the WYSIWYG editor
    public static func markdownToCleanHTML(_ markdown: String) -> String {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "<p></p>" }
        // If already HTML (any standard block element), normalize lightly and return
        if trimmed.range(of: #"^(?i)<(p|h[1-6]|div|figure|ul|ol|blockquote|table|hr|section|article)\b"#, options: .regularExpression) != nil {
            return stripLongDashes(trimmed)
        }

        let lines = stripLongDashes(trimmed).components(separatedBy: .newlines)
        var out: [String] = []
        var i = 0

        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            if line.isEmpty { i += 1; continue }

            if line.hasPrefix("### ") {
                out.append("<h3>\(inlineMarkdown(String(line.dropFirst(4))))</h3>")
                i += 1
            } else if line.hasPrefix("## ") {
                out.append("<h2>\(inlineMarkdown(String(line.dropFirst(3))))</h2>")
                i += 1
            } else if line.hasPrefix("# ") {
                out.append("<h2>\(inlineMarkdown(String(line.dropFirst(2))))</h2>")
                i += 1
            } else if line == "---" || line == "***" || line == "___" {
                out.append("<hr>")
                i += 1
            } else if line.hasPrefix("> ") {
                var quoteLines: [String] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("> ") {
                    quoteLines.append(String(lines[i].trimmingCharacters(in: .whitespaces).dropFirst(2)))
                    i += 1
                }
                out.append("<blockquote><p>\(inlineMarkdown(quoteLines.joined(separator: " ")))</p></blockquote>")
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                var items: [String] = []
                while i < lines.count {
                    let l = lines[i].trimmingCharacters(in: .whitespaces)
                    if l.hasPrefix("- ") || l.hasPrefix("* ") {
                        items.append("<li>\(inlineMarkdown(String(l.dropFirst(2))))</li>")
                        i += 1
                    } else { break }
                }
                out.append("<ul>\(items.joined())</ul>")
            } else if line.range(of: #"^\d+\.\s+"#, options: .regularExpression) != nil {
                var items: [String] = []
                while i < lines.count {
                    let l = lines[i].trimmingCharacters(in: .whitespaces)
                    if let r = l.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
                        items.append("<li>\(inlineMarkdown(String(l[r.upperBound...])))</li>")
                        i += 1
                    } else { break }
                }
                out.append("<ol>\(items.joined())</ol>")
            } else if line.hasPrefix("|") && i + 1 < lines.count && lines[i + 1].contains("---") {
                let headers = splitTableRow(line)
                i += 2
                var rows: [[String]] = []
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(splitTableRow(lines[i]))
                    i += 1
                }
                let thead = "<thead><tr>" + headers.map { "<th>\(inlineMarkdown($0))</th>" }.joined() + "</tr></thead>"
                let tbody = "<tbody>" + rows.map { r in
                    "<tr>" + r.map { "<td>\(inlineMarkdown($0))</td>" }.joined() + "</tr>"
                }.joined() + "</tbody>"
                out.append("<table>\(thead)\(tbody)</table>")
            } else {
                var paraLines: [String] = [line]
                i += 1
                while i < lines.count {
                    let next = lines[i].trimmingCharacters(in: .whitespaces)
                    if next.isEmpty
                        || next.hasPrefix("#")
                        || next.hasPrefix("> ")
                        || next.hasPrefix("- ")
                        || next.hasPrefix("* ")
                        || next.hasPrefix("|")
                        || next == "---"
                        || next == "***"
                        || next == "___"
                        || next.range(of: #"^\d+\.\s+"#, options: .regularExpression) != nil {
                        break
                    }
                    paraLines.append(next)
                    i += 1
                }
                out.append("<p>\(inlineMarkdown(paraLines.joined(separator: " ")))</p>")
            }
        }
        return out.isEmpty ? "<p></p>" : out.joined(separator: "\n")
    }

    /// Converts clean editor HTML into standard WordPress Gutenberg Block markup that renders cleanly on ANY WP theme.
    /// Idempotent: safely normalizes any pre-existing Gutenberg comments, block classes, or table figure wrappers.
    public static func toWordPressGutenbergHTML(_ editorHTML: String) -> String {
        // Strip any pre-existing Gutenberg comments first so re-publishing is 100% idempotent
        var html = editorHTML
            .replacingOccurrences(of: "(?is)<!--\\s*/?wp:[^>]*-->", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?is)<script[^>]*>.*?</script>", with: "", options: .regularExpression)
            // Remove editor-only delete/control buttons if present
            .replacingOccurrences(of: "(?is)<button[^>]*class=[\"'][^\"']*(?:qp-fig-remove|qp-block-remove|qp-block-ctrl)[^\"']*[\"'][^>]*>.*?</button>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?is)<div[^>]*class=[\"'][^\"']*qp-block-controls[^\"']*[\"'][^>]*>.*?</div>", with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\s*contenteditable=(["'])(?:true|false)\1"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\s*data-placeholder=(["'])[^"']*\1"#, with: "", options: .regularExpression)
            // Remove empty placeholder figcaptions
            .replacingOccurrences(of: #"(?is)<figcaption[^>]*>\s*(?:<br\s*/?>\s*)*</figcaption>"#, with: "", options: .regularExpression)

        html = stripLongDashes(html)

        // Inject self-contained inline styles onto custom QuillPress editorial blocks so they look identical on ANY WordPress theme
        html = applyInlineStylesToEditorialBlocks(html)

        // Remove trailing / standalone empty paragraphs generated by contenteditable
        html = html.replacingOccurrences(of: #"(?is)(?:<p[^>]*>\s*(?:<br\s*/?>|&nbsp;|\u00A0)*\s*</p>\s*)+$"#, with: "", options: .regularExpression)
        html = html.trimmingCharacters(in: .whitespacesAndNewlines)

        // Normalize existing wp-block-table figures before wrapping so tables are never double-wrapped
        html = html.replacingOccurrences(
            of: #"(?is)<figure[^>]*class=["'][^"']*wp-block-table[^"']*["'][^>]*>\s*(<table\b.*?</table>)\s*</figure>"#,
            with: "$1",
            options: .regularExpression
        )

        // Cleanly wrap top-level editorial blocks without duplicating class attributes
        html = wrapBlockTag(html, tag: "h2", wpClass: "wp-block-heading", openComment: "<!-- wp:heading -->", closeComment: "<!-- /wp:heading -->")
        html = wrapBlockTag(html, tag: "h3", wpClass: "wp-block-heading", openComment: "<!-- wp:heading {\"level\":3} -->", closeComment: "<!-- /wp:heading -->")
        html = wrapBlockTag(html, tag: "blockquote", wpClass: "wp-block-quote", openComment: "<!-- wp:quote -->", closeComment: "<!-- /wp:quote -->")
        html = html.replacingOccurrences(
            of: #"(?is)<hr\b[^>]*/?>"#,
            with: "<!-- wp:separator -->\n<hr class=\"wp-block-separator has-alpha-channel-opacity\"/>\n<!-- /wp:separator -->",
            options: .regularExpression
        )
        html = html.replacingOccurrences(
            of: #"(?is)<table([^>]*)>(.*?)</table>"#,
            with: "<!-- wp:table -->\n<figure class=\"wp-block-table\"><table$1>$2</table></figure>\n<!-- /wp:table -->",
            options: .regularExpression
        )

        html = html.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return html.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func applyInlineStylesToEditorialBlocks(_ html: String) -> String {
        var out = html
        let styleMap: [(tags: String, className: String, inlineStyle: String)] = [
            ("div", "qp-summary-box", "margin:24px 0;padding:18px 22px;background:#F7F5F0;border:1px solid #E5DFD3;border-top:3px solid #C43B2B;border-radius:10px;"),
            ("div", "qp-takeaways-box", "margin:24px 0;padding:18px 22px;background:#F4F8F6;border:1px solid #D4E6DC;border-left:4px solid #2E6F52;border-radius:10px;"),
            ("div", "qp-callout-tip", "margin:24px 0;padding:16px 20px;background:#F2F8F5;border:1px solid #CBE2D6;border-left:4px solid #2E6F52;border-radius:10px;"),
            ("div", "qp-callout-warn", "margin:24px 0;padding:16px 20px;background:#FDF7EC;border:1px solid #EED9B3;border-left:4px solid #B45309;border-radius:10px;"),
            ("div", "qp-callout", "margin:24px 0;padding:16px 20px;background:#FAF6F0;border:1px solid #E6DDD0;border-left:4px solid #C43B2B;border-radius:10px;"),
            ("div", "qp-stat-box", "margin:24px 0;padding:20px 24px;background:#FAF8F5;border:1px solid #E6DFD3;border-radius:12px;text-align:center;"),
            ("div", "qp-stat-value", "font-size:36px;font-weight:800;line-height:1.15;color:#C43B2B;margin-bottom:6px;"),
            ("p", "qp-stat-caption", "font-size:15px;color:#555;margin:0;"),
            ("div", "qp-pros-cons", "margin:24px 0;display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:14px;"),
            ("div", "qp-pros-col", "padding:15px 18px;border-radius:10px;border:1px solid #D4E6DC;border-top:3px solid #26734E;background:#F4F8F6;"),
            ("div", "qp-cons-col", "padding:15px 18px;border-radius:10px;border:1px solid #F0D4D0;border-top:3px solid #C43B2B;background:#FDF5F4;"),
            ("div", "qp-faq-box", "margin:22px 0;padding:16px 20px;background:#FAF8F5;border:1px solid #E6DFD3;border-radius:10px;"),
            ("p", "qp-faq-q", "font-size:17px;font-weight:700;margin:0 0 8px 0;"),
            ("div", "qp-cta-wrap", "margin:26px 0;text-align:center;"),
            ("a", "qp-cta-btn", "display:inline-block;padding:11px 22px;border-radius:8px;background:#C43B2B;color:#FFFFFF;text-decoration:none;font-weight:700;"),
            ("div", "qp-block-label", "font-size:11px;font-weight:800;letter-spacing:0.08em;text-transform:uppercase;color:#C43B2B;margin-bottom:8px;"),
            ("p", "qp-source-credit", "margin-top:28px;padding-top:14px;border-top:1px solid #E6DFD3;font-size:0.92em;opacity:0.85;")
        ]

        for entry in styleMap {
            let pattern = "(?i)<(\(entry.tags))([^>]*\\bclass=[\"'][^\"']*\\b\(entry.className)\\b[^\"']*[\"'][^>]*)>"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            let matches = regex.matches(in: out, range: NSRange(out.startIndex..., in: out))
            for m in matches.reversed() {
                guard let fullRange = Range(m.range, in: out),
                      let tagRange = Range(m.range(at: 1), in: out),
                      let attrsRange = Range(m.range(at: 2), in: out) else { continue }
                let attrs = String(out[attrsRange])
                if attrs.lowercased().contains("style=") { continue }
                let tag = String(out[tagRange])
                out.replaceSubrange(fullRange, with: "<\(tag)\(attrs) style=\"\(entry.inlineStyle)\">")
            }
        }
        return out
    }

    private static func wrapBlockTag(_ html: String, tag: String, wpClass: String, openComment: String, closeComment: String) -> String {
        let pattern = "(?is)<\(tag)([^>]*)>(.*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return html }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
        var result = html
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let attrsRange = Range(match.range(at: 1), in: result),
                  let innerRange = Range(match.range(at: 2), in: result) else { continue }
            let attrs = ensureClass(wpClass, inAttributes: String(result[attrsRange]))
            let inner = String(result[innerRange])
            let replacement = "\(openComment)\n<\(tag)\(attrs)>\(inner)</\(tag)>\n\(closeComment)"
            result.replaceSubrange(fullRange, with: replacement)
        }
        return result
    }

    private static func ensureClass(_ className: String, inAttributes attrs: String) -> String {
        let pattern = #"(?i)\bclass=(["'])(.*?)\1"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: []),
           let match = regex.firstMatch(in: attrs, range: NSRange(attrs.startIndex..., in: attrs)),
           let fullRange = Range(match.range, in: attrs),
           let classesRange = Range(match.range(at: 2), in: attrs) {
            let existing = String(attrs[classesRange])
            let tokens = existing.split(whereSeparator: \.isWhitespace).map(String.init)
            if tokens.contains(className) {
                return attrs
            }
            let merged = (tokens + [className]).joined(separator: " ")
            var updated = attrs
            updated.replaceSubrange(fullRange, with: "class=\"\(merged)\"")
            return updated
        }
        return " class=\"\(className)\"\(attrs)"
    }

    // MARK: - Inshorts-Compatible 60-Word End-of-Article Summary Helpers

    /// Normalizes a 60-word summary into a clean, single-paragraph plain string with zero em-dashes or redundant "Summary:" prefix.
    public static func sanitizeEndSummary(_ raw: String) -> String {
        var text = stripHTML(raw)
        text = stripLongDashes(text)
        text = text.replacingOccurrences(of: #"(?i)^summary\s*[:\-]\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Formats the exact WordPress HTML block required for Trak.in / Inshorts syndication:
    /// `<p><strong>Summary</strong></p>\n\n<p>...</p>`
    public static func inshortsSummaryHTML(for summaryText: String) -> String {
        let clean = sanitizeEndSummary(summaryText)
        guard !clean.isEmpty else { return "" }
        return "<p><strong>Summary</strong></p>\n\n<p>\(escapeHTML(clean))</p>"
    }

    /// Extracts and strips any trailing `<p><strong>Summary</strong></p><p>...</p>` (or `<b>Summary</b>`) block from HTML.
    /// Safely handles optional trailing empty paragraphs, Gutenberg paragraph comments, or a trailing `qp-source-credit` paragraph.
    public static func extractEndSummary(from html: String) -> (bodyHTML: String, summaryText: String?) {
        let trailingPattern = #"(?is)(?:\s*<!--\s*wp:paragraph[^>]*-->\s*)?<p[^>]*>\s*<(?:strong|b)[^>]*>\s*Summary\s*:?\s*</(?:strong|b)>\s*</p>(?:\s*<!--\s*/wp:paragraph\s*-->\s*)?\s*(?:<!--\s*wp:paragraph[^>]*-->\s*)?<p[^>]*>(.*?)</p>(?:\s*<!--\s*/wp:paragraph\s*-->\s*)?(?:\s*<p[^>]*>\s*(?:<br\s*/?>|&nbsp;|\u00A0)*\s*</p>)*\s*$"#
        guard let regex = try? NSRegularExpression(pattern: trailingPattern, options: []) else {
            return (html, nil)
        }
        var working = html
        var extracted: String? = nil

        // Loop in case an older draft or AI output accidentally appended more than one trailing Summary block
        while let match = regex.firstMatch(in: working, range: NSRange(working.startIndex..., in: working)),
              let fullRange = Range(match.range, in: working),
              let innerRange = Range(match.range(at: 1), in: working) {
            let candidate = sanitizeEndSummary(String(working[innerRange]))
            if extracted == nil && !candidate.isEmpty {
                extracted = candidate
            }
            working.removeSubrange(fullRange)
            working = working.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Also handle a single inline `<p><strong>Summary</strong><br>...</p>` variant if present at the very end
        if extracted == nil {
            let brPattern = #"(?is)(?:\s*<!--\s*wp:paragraph[^>]*-->\s*)?<p[^>]*>\s*<(?:strong|b)[^>]*>\s*Summary\s*:?\s*</(?:strong|b)>\s*<br\s*/?>\s*(.*?)</p>(?:\s*<!--\s*/wp:paragraph\s*-->\s*)?\s*$"#
            if let brRegex = try? NSRegularExpression(pattern: brPattern, options: []),
               let match = brRegex.firstMatch(in: working, range: NSRange(working.startIndex..., in: working)),
               let fullRange = Range(match.range, in: working),
               let innerRange = Range(match.range(at: 1), in: working) {
                let candidate = sanitizeEndSummary(String(working[innerRange]))
                if !candidate.isEmpty {
                    extracted = candidate
                }
                working.removeSubrange(fullRange)
                working = working.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        let finalBody = working.isEmpty ? "<p></p>" : working
        return (finalBody, extracted)
    }

    /// Strips any trailing Inshorts-style Summary block from HTML.
    public static func stripEndSummary(from html: String) -> String {
        extractEndSummary(from: html).bodyHTML
    }

    /// Produces the final WordPress `post_content` HTML with the Inshorts Summary cleanly appended (when ON) or stripped (when OFF).
    public static func applyEndSummary(to publishHTML: String, summaryText: String, include: Bool) -> String {
        let stripped = stripEndSummary(from: publishHTML).trimmingCharacters(in: .whitespacesAndNewlines)
        let baseBody = stripped == "<p></p>" ? "" : stripped
        guard include else { return baseBody }
        let block = inshortsSummaryHTML(for: summaryText)
        guard !block.isEmpty else { return baseBody }
        if baseBody.isEmpty { return block }
        return "\(baseBody)\n\n\(block)"
    }

    /// Cleans imported WordPress HTML (strips Gutenberg comments and duplicate table wrappers) for crisp editing in QuillPress WYSIWYG
    public static func fromWordPressHTML(_ wpHTML: String) -> String {
        var clean = wpHTML.replacingOccurrences(of: "(?is)<!--\\s*/?wp:[^>]*-->", with: "", options: .regularExpression)
        clean = clean.replacingOccurrences(of: "(?is)<script[^>]*>.*?</script>", with: "", options: .regularExpression)
        clean = clean.replacingOccurrences(
            of: #"(?is)<figure[^>]*class=["'][^"']*wp-block-table[^"']*["'][^>]*>\s*(<table\b.*?</table>)\s*</figure>"#,
            with: "$1",
            options: .regularExpression
        )
        clean = clean.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        clean = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "<p></p>" : clean
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func inlineMarkdown(_ text: String) -> String {
        var s = escapeHTML(text)
        s = s.replacingOccurrences(of: #"\[([^\]]+)\]\((https?://[^\)]+)\)"#, with: "<a href=\"$2\" target=\"_blank\" rel=\"noopener\">$1</a>", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\*\*([^\*]+)\*\*"#, with: "<strong>$1</strong>", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\*([^\*]+)\*"#, with: "<em>$1</em>", options: .regularExpression)
        s = s.replacingOccurrences(of: #"`([^`]+)`"#, with: "<code>$1</code>", options: .regularExpression)
        return s
    }
}
