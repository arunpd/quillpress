import Foundation

public enum EditorialHTMLConverter {
    /// Deterministic human-voice sanitizer: removes em-dashes, en-dashes, and double-hyphen artifacts
    public static func stripLongDashes(_ input: String) -> String {
        var s = input
        s = s.replacingOccurrences(of: " \u{2014} ", with: ", ")
        s = s.replacingOccurrences(of: "\u{2014} ", with: ", ")
        s = s.replacingOccurrences(of: " \u{2014}", with: ", ")
        s = s.replacingOccurrences(of: "\u{2014}", with: ", ")
        s = s.replacingOccurrences(of: " \u{2013} ", with: ", ")
        s = s.replacingOccurrences(of: "\u{2013}", with: "-")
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
        str.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#8217;", with: "'")
            .replacingOccurrences(of: "&#8216;", with: "'")
            .replacingOccurrences(of: "&#8220;", with: "\"")
            .replacingOccurrences(of: "&#8221;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    public static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// Converts Markdown (from AI or pasted notes) into clean semantic HTML for the WYSIWYG editor
    public static func markdownToCleanHTML(_ markdown: String) -> String {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "<p></p>" }
        // If already HTML, normalize lightly and return
        if trimmed.hasPrefix("<p") || trimmed.hasPrefix("<h2") || trimmed.hasPrefix("<div") || trimmed.hasPrefix("<figure") {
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
            } else if line == "---" || line == "***" {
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
                    if next.isEmpty || next.hasPrefix("#") || next.hasPrefix("> ") || next.hasPrefix("- ") || next.hasPrefix("* ") || next.hasPrefix("|") {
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

    /// Converts clean editor HTML into standard WordPress Gutenberg Block markup that renders cleanly on ANY WP theme
    public static func toWordPressGutenbergHTML(_ editorHTML: String) -> String {
        var html = stripLongDashes(editorHTML)
            .replacingOccurrences(of: "contenteditable=\"true\"", with: "")
            .replacingOccurrences(of: "contenteditable=\"false\"", with: "")
            .replacingOccurrences(of: "data-placeholder=\"[^\"]*\"", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Wrap top-level editorial blocks with clean Gutenberg comments so WP Block Editor edits them seamlessly
        html = html.replacingOccurrences(of: "(?is)<h2([^>]*)>(.*?)</h2>", with: "<!-- wp:heading -->\n<h2 class=\"wp-block-heading\"$1>$2</h2>\n<!-- /wp:heading -->", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?is)<h3([^>]*)>(.*?)</h3>", with: "<!-- wp:heading {\"level\":3} -->\n<h3 class=\"wp-block-heading\"$1>$2</h3>\n<!-- /wp:heading -->", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?is)<blockquote([^>]*)>(.*?)</blockquote>", with: "<!-- wp:quote -->\n<blockquote class=\"wp-block-quote\"$1>$2</blockquote>\n<!-- /wp:quote -->", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?is)<hr\\s*/?>", with: "<!-- wp:separator -->\n<hr class=\"wp-block-separator has-alpha-channel-opacity\"/>\n<!-- /wp:separator -->", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?is)<table([^>]*)>(.*?)</table>", with: "<!-- wp:table -->\n<figure class=\"wp-block-table\"><table$1>$2</table></figure>\n<!-- /wp:table -->", options: .regularExpression)

        return html
    }

    /// Cleans imported WordPress HTML (strips Gutenberg comments) for crisp editing in QuillPress WYSIWYG
    public static func fromWordPressHTML(_ wpHTML: String) -> String {
        var clean = wpHTML.replacingOccurrences(of: "(?is)<!--\\s*/?wp:[^>]*-->", with: "", options: .regularExpression)
        clean = clean.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "<p></p>" : clean
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespaces) }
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
