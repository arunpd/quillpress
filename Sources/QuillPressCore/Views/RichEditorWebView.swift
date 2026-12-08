import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct InlineAIRewriteAction: Equatable {
    let token: UUID
    let requestId: String
    let text: String
    let accept: Bool
}

/// True Visual WYSIWYG Editorial Canvas (Craft / Ghost / Medium style)
/// Supports floating selection toolbar with inline link editor, `/` slash menu,
/// drag-and-drop & removable inline images, native SwiftUI AI rewrite diff bar bridge,
/// live theme switching, and unified document height.
struct RichEditorWebView: NSViewRepresentable {
    let draftId: UUID
    let revision: Int
    @Binding var html: String
    let theme: StudioTheme
    let enableInlineAICopilot: Bool
    @Binding var measuredHeight: CGFloat
    let pendingAIAction: InlineAIRewriteAction?
    let onContentChanged: (_ targetDraftId: UUID, _ newHTML: String) -> Void
    let onAIRewriteRequested: (_ reqId: String, _ draftId: UUID, _ selectedText: String, _ instruction: String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "editorChanged")
        controller.add(context.coordinator, name: "heightChanged")
        controller.add(context.coordinator, name: "pickImage")
        controller.add(context.coordinator, name: "aiRewrite")
        config.userContentController = controller

        let webView = NonScrollingWKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.webView = webView
        context.coordinator.loadedDraftId = draftId
        context.coordinator.loadedRevision = revision
        context.coordinator.loadedTheme = theme

        webView.loadHTMLString(
            Self.buildEditorShellHTML(theme: theme, enableInlineAICopilot: enableInlineAICopilot),
            baseURL: nil
        )
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self

        // Switch theme smoothly in-place without losing cursor/selection
        if context.coordinator.loadedTheme != theme {
            context.coordinator.loadedTheme = theme
            let p = theme.palette
            let js = """
            if (window.qpApplyTheme) {
                window.qpApplyTheme({
                    canvas: \(jsString(p.canvasHex)),
                    ink: \(jsString(p.inkHex)),
                    secondary: \(jsString(p.secondaryHex)),
                    muted: \(jsString(p.mutedHex)),
                    accent: \(jsString(p.accentHex)),
                    border: \(jsString(p.borderHex)),
                    surface: \(jsString(p.surfaceHex)),
                    dark: \(theme.isDark ? "true" : "false")
                });
            }
            """
            webView.evaluateJavaScript(js, completionHandler: nil)
        }

        // Only replace HTML when switching drafts or when AI/external code explicitly bumped revision
        if context.coordinator.loadedDraftId != draftId || context.coordinator.loadedRevision != revision {
            context.coordinator.loadedDraftId = draftId
            context.coordinator.loadedRevision = revision
            let content = html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "<p></p>" : html
            if context.coordinator.isLoaded {
                let js = "window.qpSetHTML && window.qpSetHTML(\(jsString(content)), \(jsString(draftId.uuidString)));"
                webView.evaluateJavaScript(js, completionHandler: nil)
            } else {
                webView.loadHTMLString(
                    Self.buildEditorShellHTML(theme: theme, enableInlineAICopilot: enableInlineAICopilot),
                    baseURL: nil
                )
            }
        }

        // Apply or discard pending inline AI rewrite triggered from the native SwiftUI Diff Bar
        if let action = pendingAIAction, context.coordinator.lastAIActionToken != action.token {
            context.coordinator.lastAIActionToken = action.token
            if action.accept {
                let js = "window.qpApplyAIRewrite && window.qpApplyAIRewrite(\(jsString(action.requestId)), \(jsString(action.text)));"
                webView.evaluateJavaScript(js, completionHandler: nil)
            } else {
                let js = "window.qpDiscardAIRewrite && window.qpDiscardAIRewrite(\(jsString(action.requestId)));"
                webView.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        nsView.navigationDelegate = nil
        nsView.uiDelegate = nil
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "editorChanged")
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "heightChanged")
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "pickImage")
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "aiRewrite")
        coordinator.webView = nil
    }

    private func jsString(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value]),
           let str = String(data: data, encoding: .utf8),
           str.count >= 2 {
            return String(str.dropFirst().dropLast())
        }
        return "\"\""
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: RichEditorWebView
        weak var webView: WKWebView?
        var loadedDraftId: UUID?
        var loadedRevision: Int = -1
        var loadedTheme: StudioTheme = .paper
        var lastAIActionToken: UUID?
        var isLoaded = false

        init(_ parent: RichEditorWebView) {
            self.parent = parent
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            let content = parent.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "<p></p>" : parent.html
            let js = "window.qpSetHTML && window.qpSetHTML(\(parent.jsString(content)), \(parent.jsString(parent.draftId.uuidString)));"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }

        /// Prevent clicking links or dropping URLs from navigating WKWebView away from the editor shell
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if navigationAction.navigationType == .other && url.absoluteString == "about:blank" {
                decisionHandler(.allow)
                return
            }
            if let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme) {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        /// Fallback WKUIDelegate prompt handler (primary Link UI is inline in the floating toolbar)
        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            let alert = NSAlert()
            alert.messageText = prompt
            alert.addButton(withTitle: "Apply")
            alert.addButton(withTitle: "Cancel")
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
            field.stringValue = defaultText ?? ""
            alert.accessoryView = field
            let response = alert.runModal()
            completionHandler(response == .alertFirstButtonReturn ? field.stringValue : nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "editorChanged":
                let payloadHTML: String
                let payloadDraftId: UUID
                if let dict = message.body as? [String: Any],
                   let newHTML = dict["html"] as? String {
                    payloadHTML = newHTML
                    if let idStr = dict["draftId"] as? String, let parsed = UUID(uuidString: idStr) {
                        payloadDraftId = parsed
                    } else {
                        payloadDraftId = parent.draftId
                    }
                } else if let newHTML = message.body as? String {
                    payloadHTML = newHTML
                    payloadDraftId = parent.draftId
                } else {
                    return
                }
                DispatchQueue.main.async {
                    // Only bind directly to parent.html if we are still on the same draft;
                    // always route to UUID-safe onContentChanged so late debounces never corrupt another draft.
                    if self.parent.draftId == payloadDraftId && self.parent.html != payloadHTML {
                        self.parent.html = payloadHTML
                    }
                    self.parent.onContentChanged(payloadDraftId, payloadHTML)
                }

            case "heightChanged":
                guard let h = message.body as? Double else { return }
                let clamped = max(460, CGFloat(h) + 80)
                DispatchQueue.main.async {
                    if abs(self.parent.measuredHeight - clamped) > 4 {
                        self.parent.measuredHeight = clamped
                    }
                }

            case "pickImage":
                DispatchQueue.main.async { [weak self] in
                    self?.openImagePickerAndInsert()
                }

            case "aiRewrite":
                guard let dict = message.body as? [String: Any],
                      let reqId = dict["id"] as? String,
                      let selectedText = dict["text"] as? String,
                      let instruction = dict["instruction"] as? String else { return }
                let activeDraftId = parent.draftId
                DispatchQueue.main.async {
                    self.parent.onAIRewriteRequested(reqId, activeDraftId, selectedText, instruction)
                }

            default:
                break
            }
        }

        private func openImagePickerAndInsert() {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.jpeg, .png, .webP, .heic]
            panel.allowsMultipleSelection = false
            panel.prompt = "Insert Image"
            if panel.runModal() == .OK, let url = panel.url, let rawData = try? Data(contentsOf: url) {
                let ext = url.pathExtension.lowercased()
                let encodedData: Data
                let mime: String
                if ext == "png" {
                    encodedData = rawData
                    mime = "image/png"
                } else if ext == "webp" {
                    encodedData = rawData
                    mime = "image/webp"
                } else if ext == "heic" || ext == "heif" {
                    // Convert HEIC to JPEG so WKWebView always renders cleanly
                    if let converted = WordPressService.compressToJPEG(data: rawData, maxWidth: 1600) {
                        encodedData = converted
                    } else {
                        encodedData = rawData
                    }
                    mime = "image/jpeg"
                } else {
                    encodedData = rawData
                    mime = "image/jpeg"
                }
                let b64 = encodedData.base64EncodedString()
                let dataURI = "data:\(mime);base64,\(b64)"
                let caption = url.deletingPathExtension().lastPathComponent
                    .replacingOccurrences(of: "-", with: " ")
                    .replacingOccurrences(of: "_", with: " ")
                let js = "window.qpInsertImage && window.qpInsertImage(\(parent.jsString(dataURI)), \(parent.jsString(caption)));"
                webView?.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }

    /// Passes wheel scroll events cleanly to the parent SwiftUI ScrollView so the whole article scrolls as one paper sheet
    final class NonScrollingWKWebView: WKWebView {
        override func scrollWheel(with event: NSEvent) {
            nextResponder?.scrollWheel(with: event)
        }
    }

    static func buildEditorShellHTML(theme: StudioTheme, enableInlineAICopilot: Bool) -> String {
        let p = theme.palette
        let darkClass = theme.isDark ? "qp-dark" : ""
        let aiToolbarHTML = enableInlineAICopilot ? "<div class=\"sep\"></div><button id=\"aiMenuBtn\" class=\"ai-btn\" type=\"button\">✦ AI Rewrite ▾</button>" : ""
        return """
        <!doctype html>
        <html class="\(darkClass)">
        <head>
        <meta charset="utf-8">
        <style>
          :root {
            --bg: \(p.canvasHex);
            --ink: \(p.inkHex);
            --secondary: \(p.secondaryHex);
            --muted: \(p.mutedHex);
            --accent: \(p.accentHex);
            --border: \(p.borderHex);
            --surface: \(p.surfaceHex);
            --menu-bg: \(theme.isDark ? "#232328" : p.canvasHex);
          }
          html.qp-dark {
            --menu-bg: #232328;
          }
          * { box-sizing: border-box; }
          html, body {
            margin: 0;
            padding: 0;
            background: transparent;
            color: var(--ink);
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", sans-serif;
            -webkit-font-smoothing: antialiased;
            overflow: hidden;
          }
          #editor {
            min-height: 460px;
            outline: none;
            font-size: 17px;
            line-height: 1.78;
            color: var(--ink);
            padding: 4px 2px 180px 2px;
            caret-color: var(--accent);
            position: relative;
          }
          #editor.is-empty:before {
            content: "Write your story, drop an image, or type / for blocks…";
            color: var(--muted);
            pointer-events: none;
            font-style: italic;
            position: absolute;
            top: 4px;
            left: 2px;
          }
          #editor p {
            margin: 0 0 18px 0;
          }
          #editor h2 {
            font-family: "New York", Georgia, "Times New Roman", serif;
            font-size: 25px;
            font-weight: 700;
            line-height: 1.28;
            letter-spacing: -0.015em;
            margin: 34px 0 12px 0;
            color: var(--ink);
          }
          #editor h3 {
            font-family: "New York", Georgia, serif;
            font-size: 19.5px;
            font-weight: 700;
            line-height: 1.35;
            margin: 26px 0 10px 0;
            color: var(--ink);
          }
          #editor blockquote {
            margin: 24px 0;
            padding: 12px 20px;
            border-left: 3.5px solid var(--accent);
            background: var(--surface);
            border-radius: 0 10px 10px 0;
            font-family: "New York", Georgia, serif;
            font-style: italic;
            font-size: 18px;
            color: var(--secondary);
          }
          #editor blockquote p { margin: 0; }
          #editor .qp-callout {
            margin: 24px 0;
            padding: 16px 20px;
            background: var(--surface);
            border: 1px solid var(--border);
            border-left: 4px solid var(--accent);
            border-radius: 10px;
            font-size: 15.5px;
            line-height: 1.65;
          }
          #editor ul, #editor ol {
            margin: 0 0 20px 0;
            padding-left: 26px;
          }
          #editor li { margin-bottom: 8px; }
          #editor a {
            color: var(--accent);
            text-decoration: underline;
            text-underline-offset: 3px;
          }
          #editor hr {
            border: none;
            height: 1px;
            background: var(--border);
            margin: 32px 0;
          }
          #editor table {
            width: 100%;
            border-collapse: collapse;
            margin: 24px 0;
            font-size: 15px;
            border: 1px solid var(--border);
            border-radius: 8px;
            overflow: hidden;
          }
          #editor th, #editor td {
            border: 1px solid var(--border);
            padding: 10px 14px;
            text-align: left;
          }
          #editor th {
            background: var(--surface);
            font-weight: 600;
          }
          #editor figure.qp-figure {
            position: relative;
            margin: 26px 0;
            text-align: center;
          }
          #editor figure.qp-figure img {
            max-width: 100%;
            height: auto;
            border-radius: 10px;
            display: block;
            margin: 0 auto;
            box-shadow: 0 6px 24px rgba(0,0,0,0.08);
          }
          #editor figure.qp-figure .qp-fig-remove {
            position: absolute;
            top: 10px;
            right: 10px;
            width: 26px;
            height: 26px;
            border-radius: 50%;
            border: 1px solid rgba(255,255,255,0.25);
            background: rgba(20, 20, 22, 0.78);
            color: #fff;
            font-size: 14px;
            font-weight: 700;
            line-height: 1;
            cursor: pointer;
            opacity: 0;
            transition: opacity 0.14s ease, background 0.14s ease;
            display: flex;
            align-items: center;
            justify-content: center;
            user-select: none;
          }
          #editor figure.qp-figure:hover .qp-fig-remove {
            opacity: 1;
          }
          #editor figure.qp-figure .qp-fig-remove:hover {
            background: #C43B2B;
          }
          #editor figure.qp-figure figcaption {
            margin-top: 9px;
            font-size: 13px;
            color: var(--muted);
            outline: none;
            min-height: 18px;
          }
          #editor figure.qp-figure figcaption:empty:before {
            content: "Add a caption…";
            color: var(--muted);
            font-style: italic;
            opacity: 0.8;
          }
          #editor.drag-over {
            outline: 2px dashed var(--accent);
            outline-offset: 8px;
            border-radius: 10px;
          }

          /* Floating Selection Toolbar (Ghost / Medium inspired) */
          #selectionToolbar {
            position: fixed;
            display: none;
            align-items: center;
            gap: 2px;
            background: #1C1B1A;
            color: #F8F6F1;
            padding: 5px 7px;
            border-radius: 11px;
            border: 1px solid rgba(255,255,255,0.14);
            box-shadow: 0 10px 30px rgba(0,0,0,0.28);
            z-index: 9999;
            transform: translate(-50%, -100%);
            transition: opacity 0.12s ease;
            user-select: none;
          }
          #selectionToolbar.below {
            transform: translate(-50%, 0);
          }
          #selectionToolbar button {
            background: transparent;
            border: none;
            color: #F4F1EA;
            font-size: 12.5px;
            font-weight: 600;
            padding: 5px 8px;
            border-radius: 6px;
            cursor: pointer;
            font-family: -apple-system, sans-serif;
          }
          #selectionToolbar button:hover {
            background: rgba(255,255,255,0.14);
          }
          #selectionToolbar .sep {
            width: 1px;
            height: 16px;
            background: rgba(255,255,255,0.16);
            margin: 0 4px;
          }
          #selectionToolbar .ai-btn {
            color: #FFB69E;
          }

          /* Inline Link Popover inside WKWebView (never relies on window.prompt) */
          #linkPopover {
            position: fixed;
            display: none;
            align-items: center;
            gap: 6px;
            background: #1C1B1A;
            color: #F8F6F1;
            padding: 6px 8px;
            border-radius: 11px;
            border: 1px solid rgba(255,255,255,0.16);
            box-shadow: 0 14px 36px rgba(0,0,0,0.34);
            z-index: 10002;
          }
          #linkInput {
            width: 240px;
            background: rgba(255,255,255,0.10);
            border: 1px solid rgba(255,255,255,0.18);
            border-radius: 7px;
            color: #FAF8F4;
            font-size: 12.5px;
            padding: 5px 9px;
            outline: none;
            font-family: -apple-system, sans-serif;
          }
          #linkInput:focus {
            border-color: #E85A47;
          }
          #linkPopover button {
            border: none;
            border-radius: 6px;
            padding: 5px 9px;
            font-size: 12px;
            font-weight: 600;
            cursor: pointer;
            font-family: -apple-system, sans-serif;
          }
          #linkApplyBtn { background: #C43B2B; color: #fff; }
          #linkRemoveBtn { background: rgba(255,255,255,0.12); color: #F4F1EA; }
          #linkCancelBtn { background: transparent; color: #ABA79F; padding: 5px 6px; }

          #aiSubmenu {
            position: fixed;
            display: none;
            flex-direction: column;
            min-width: 196px;
            background: #1C1B1A;
            color: #F8F6F1;
            padding: 6px;
            border-radius: 11px;
            border: 1px solid rgba(255,255,255,0.16);
            box-shadow: 0 14px 36px rgba(0,0,0,0.32);
            z-index: 10000;
            user-select: none;
          }
          #aiSubmenu button {
            background: transparent;
            border: none;
            color: #F4F1EA;
            text-align: left;
            font-size: 12.5px;
            padding: 7px 10px;
            border-radius: 7px;
            cursor: pointer;
          }
          #aiSubmenu button:hover { background: rgba(255,255,255,0.12); }

          /* Slash Command Menu */
          #slashMenu {
            position: fixed;
            display: none;
            flex-direction: column;
            width: 244px;
            background: var(--menu-bg);
            border: 1px solid var(--border);
            border-radius: 12px;
            padding: 6px;
            box-shadow: 0 16px 38px rgba(0,0,0,0.22);
            z-index: 9998;
            user-select: none;
          }
          html.qp-dark #slashMenu {
            border-color: rgba(255,255,255,0.14);
            box-shadow: 0 18px 42px rgba(0,0,0,0.55);
          }
          .slash-header {
            font-size: 10.5px;
            font-weight: 700;
            letter-spacing: 0.06em;
            text-transform: uppercase;
            color: var(--muted);
            padding: 5px 10px 4px;
          }
          .slash-item {
            display: flex;
            align-items: center;
            gap: 10px;
            padding: 7px 10px;
            border-radius: 8px;
            cursor: pointer;
            color: var(--ink);
            font-size: 13px;
            font-weight: 500;
          }
          .slash-item:hover, .slash-item.active {
            background: var(--surface);
          }
          html.qp-dark .slash-item:hover, html.qp-dark .slash-item.active {
            background: rgba(255,255,255,0.08);
          }
          .slash-badge {
            width: 24px;
            height: 24px;
            border-radius: 6px;
            background: var(--surface);
            border: 1px solid var(--border);
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 11px;
            font-weight: 700;
            color: var(--accent);
            flex-shrink: 0;
          }
        </style>
        </head>
        <body>
          <div id="editor" contenteditable="true" spellcheck="true"></div>

          <div id="selectionToolbar">
            <button data-cmd="bold" type="button" title="Bold (⌘B)">B</button>
            <button data-cmd="italic" type="button" title="Italic (⌘I)"><i>I</i></button>
            <button data-cmd="h2" type="button" title="Heading 2">H2</button>
            <button data-cmd="h3" type="button" title="Heading 3">H3</button>
            <button data-cmd="quote" type="button" title="Pull Quote">❝</button>
            <button data-cmd="link" type="button" title="Insert Link">Link</button>
            \(aiToolbarHTML)
          </div>

          <div id="linkPopover">
            <input id="linkInput" type="url" placeholder="https://example.com" autocomplete="off" spellcheck="false" />
            <button id="linkApplyBtn" type="button">Apply</button>
            <button id="linkRemoveBtn" type="button" title="Remove link">Unlink</button>
            <button id="linkCancelBtn" type="button" title="Cancel">✕</button>
          </div>

          <div id="aiSubmenu">
            <button data-ai="Make this passage sharper, punchier, and more engaging while keeping every fact accurate." type="button">✦ Make Punchier</button>
            <button data-ai="Rewrite this passage so it sounds 100% natural and human-written with zero AI clichés and zero em-dashes." type="button">✦ Humanize Voice</button>
            <button data-ai="Tighten and shorten this passage by about 30% without losing key facts." type="button">✦ Tighten & Shorten</button>
            <button data-ai="Expand this passage slightly with clearer explanation and editorial flow without inventing facts." type="button">✦ Expand Clarity</button>
            <button data-ai="Fix any grammar, flow, or punctuation issues while keeping my exact tone." type="button">✦ Polish Grammar</button>
          </div>

          <div id="slashMenu">
            <div class="slash-header">Insert Block</div>
            <div class="slash-item active" data-block="h2"><span class="slash-badge">H2</span>Section Heading</div>
            <div class="slash-item" data-block="h3"><span class="slash-badge">H3</span>Subheading</div>
            <div class="slash-item" data-block="ul"><span class="slash-badge">•</span>Bullet List</div>
            <div class="slash-item" data-block="ol"><span class="slash-badge">1.</span>Numbered List</div>
            <div class="slash-item" data-block="quote"><span class="slash-badge">❝</span>Pull Quote</div>
            <div class="slash-item" data-block="callout"><span class="slash-badge">!</span>Editorial Callout</div>
            <div class="slash-item" data-block="image"><span class="slash-badge"><svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="2.5" width="12" height="11" rx="2"/><circle cx="5.7" cy="6.2" r="1.1"/><path d="M14 11l-3.2-3.2a1 1 0 0 0-1.4 0L4.5 13.5"/></svg></span>Inline Image…</div>
            <div class="slash-item" data-block="table"><span class="slash-badge">⊞</span>Comparison Table</div>
            <div class="slash-item" data-block="hr"><span class="slash-badge">—</span>Section Divider</div>
          </div>

          <script>
            const editor = document.getElementById('editor');
            const toolbar = document.getElementById('selectionToolbar');
            const linkPopover = document.getElementById('linkPopover');
            const linkInput = document.getElementById('linkInput');
            const linkApplyBtn = document.getElementById('linkApplyBtn');
            const linkRemoveBtn = document.getElementById('linkRemoveBtn');
            const linkCancelBtn = document.getElementById('linkCancelBtn');
            const aiSubmenu = document.getElementById('aiSubmenu');
            const slashMenu = document.getElementById('slashMenu');
            const slashItems = Array.from(slashMenu.querySelectorAll('.slash-item'));

            let activeDraftId = null;
            let savedRange = null;
            let activeAIReqId = null;
            let linkPopoverOpen = false;
            let slashOpen = false;
            let slashIndex = 0;
            let notifyTimer = null;

            function syncEmptyClass() {
              const hasMedia = !!editor.querySelector('img, table, hr, figure');
              const text = (editor.innerText || '').replace(/\\u00a0/g, ' ').trim();
              editor.classList.toggle('is-empty', !hasMedia && text.length === 0);
            }

            function postHeight() {
              const h = Math.max(editor.scrollHeight, document.documentElement.scrollHeight);
              window.webkit?.messageHandlers?.heightChanged?.postMessage(h);
            }

            function getCleanEditorHTML() {
              const clone = editor.cloneNode(true);
              clone.querySelectorAll('.qp-fig-remove').forEach(btn => btn.remove());
              return clone.innerHTML;
            }

            function emitHTML() {
              syncEmptyClass();
              const draftAtSchedule = activeDraftId;
              clearTimeout(notifyTimer);
              notifyTimer = setTimeout(() => {
                if (draftAtSchedule !== activeDraftId) return;
                window.webkit?.messageHandlers?.editorChanged?.postMessage({
                  draftId: draftAtSchedule,
                  html: getCleanEditorHTML()
                });
                postHeight();
              }, 110);
            }

            function attachFigureRemoveButtons() {
              editor.querySelectorAll('figure.qp-figure').forEach(fig => {
                if (!fig.querySelector('.qp-fig-remove')) {
                  const btn = document.createElement('button');
                  btn.className = 'qp-fig-remove';
                  btn.type = 'button';
                  btn.setAttribute('contenteditable', 'false');
                  btn.title = 'Remove image';
                  btn.textContent = '×';
                  fig.appendChild(btn);
                }
              });
            }

            editor.addEventListener('click', (e) => {
              const removeBtn = e.target.closest('.qp-fig-remove');
              if (removeBtn) {
                e.preventDefault();
                e.stopPropagation();
                const fig = removeBtn.closest('figure');
                if (fig) {
                  fig.remove();
                  emitHTML();
                  postHeight();
                }
              }
            });

            function sanitizeIncomingHTML(raw) {
              const tpl = document.createElement('template');
              tpl.innerHTML = raw || '<p></p>';
              tpl.content.querySelectorAll('script, iframe, object, embed').forEach(el => el.remove());
              return tpl.innerHTML || '<p></p>';
            }

            window.qpApplyTheme = function(t) {
              const root = document.documentElement.style;
              root.setProperty('--bg', t.canvas);
              root.setProperty('--ink', t.ink);
              root.setProperty('--secondary', t.secondary);
              root.setProperty('--muted', t.muted);
              root.setProperty('--accent', t.accent);
              root.setProperty('--border', t.border);
              root.setProperty('--surface', t.surface);
              root.setProperty('--menu-bg', t.dark ? '#232328' : t.canvas);
              document.documentElement.classList.toggle('qp-dark', !!t.dark);
            };

            window.qpSetHTML = function(newHTML, nextDraftId) {
              if (nextDraftId) activeDraftId = nextDraftId;
              clearTimeout(notifyTimer);
              activeAIReqId = null;
              closeLinkPopover();
              closeSlashMenu();
              toolbar.style.display = 'none';
              aiSubmenu.style.display = 'none';
              const safe = sanitizeIncomingHTML(newHTML);
              if (getCleanEditorHTML() !== safe) {
                editor.innerHTML = safe;
              }
              attachFigureRemoveButtons();
              syncEmptyClass();
              postHeight();
            };

            window.qpInsertImage = function(dataURI, caption) {
              editor.focus();
              if (savedRange) {
                const sel = window.getSelection();
                sel.removeAllRanges();
                sel.addRange(savedRange);
              }
              const fig = document.createElement('figure');
              fig.className = 'qp-figure';

              const img = document.createElement('img');
              img.src = dataURI;
              img.alt = caption || '';
              fig.appendChild(img);

              const cap = document.createElement('figcaption');
              cap.setAttribute('contenteditable', 'true');
              if (caption && caption.trim()) {
                cap.textContent = caption.trim();
              }
              fig.appendChild(cap);

              const removeBtn = document.createElement('button');
              removeBtn.className = 'qp-fig-remove';
              removeBtn.type = 'button';
              removeBtn.setAttribute('contenteditable', 'false');
              removeBtn.title = 'Remove image';
              removeBtn.textContent = '×';
              fig.appendChild(removeBtn);

              const pAfter = document.createElement('p');
              pAfter.appendChild(document.createElement('br'));

              const sel = window.getSelection();
              if (sel && sel.rangeCount > 0 && editor.contains(sel.getRangeAt(0).startContainer)) {
                const range = sel.getRangeAt(0);
                range.deleteContents();
                const frag = document.createDocumentFragment();
                frag.appendChild(fig);
                frag.appendChild(pAfter);
                range.insertNode(frag);
                const nextRange = document.createRange();
                nextRange.setStart(pAfter, 0);
                nextRange.collapse(true);
                sel.removeAllRanges();
                sel.addRange(nextRange);
              } else {
                editor.appendChild(fig);
                editor.appendChild(pAfter);
              }
              emitHTML();
              setTimeout(postHeight, 120);
            };

            window.qpApplyAIRewrite = function(reqId, text) {
              if (!reqId || reqId !== activeAIReqId) return;
              activeAIReqId = null;
              if (text && savedRange) {
                editor.focus();
                const sel = window.getSelection();
                sel.removeAllRanges();
                sel.addRange(savedRange);
                document.execCommand('insertHTML', false, sanitizeIncomingHTML(text));
                emitHTML();
              }
            };

            window.qpDiscardAIRewrite = function(reqId) {
              if (!reqId || reqId === activeAIReqId) {
                activeAIReqId = null;
              }
            };

            // Inline Link Popover Helpers
            function findAnchorInSelection() {
              const sel = window.getSelection();
              if (!sel || !sel.anchorNode) return null;
              let node = sel.anchorNode.nodeType === 1 ? sel.anchorNode : sel.anchorNode.parentElement;
              while (node && node !== editor) {
                if (node.tagName === 'A') return node;
                node = node.parentElement;
              }
              return null;
            }

            function normalizeSafeURL(raw) {
              const trimmed = (raw || '').trim();
              if (!trimmed) return null;
              if (/^(https?:|mailto:)/i.test(trimmed)) return trimmed;
              if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(trimmed)) return null; // reject javascript:, data:, etc.
              return 'https://' + trimmed;
            }

            function openLinkPopover() {
              if (!savedRange) return;
              const existingAnchor = findAnchorInSelection();
              linkInput.value = existingAnchor ? (existingAnchor.getAttribute('href') || '') : 'https://';
              linkRemoveBtn.style.display = existingAnchor ? 'inline-block' : 'none';

              const r = toolbar.getBoundingClientRect();
              const popW = 390;
              const left = Math.min(Math.max(r.left, 8), Math.max(8, window.innerWidth - popW - 8));
              const top = Math.max(8, r.top);
              linkPopover.style.left = left + 'px';
              linkPopover.style.top = top + 'px';
              linkPopover.style.display = 'flex';
              toolbar.style.display = 'none';
              aiSubmenu.style.display = 'none';
              linkPopoverOpen = true;
              setTimeout(() => {
                linkInput.focus();
                linkInput.select();
              }, 10);
            }

            function closeLinkPopover() {
              linkPopover.style.display = 'none';
              linkPopoverOpen = false;
            }

            function applyLinkFromPopover() {
              const safeURL = normalizeSafeURL(linkInput.value);
              closeLinkPopover();
              if (!safeURL || !savedRange) return;
              editor.focus();
              const sel = window.getSelection();
              sel.removeAllRanges();
              sel.addRange(savedRange);
              document.execCommand('createLink', false, safeURL);
              emitHTML();
            }

            linkApplyBtn.addEventListener('click', applyLinkFromPopover);
            linkRemoveBtn.addEventListener('click', () => {
              closeLinkPopover();
              if (!savedRange) return;
              editor.focus();
              const sel = window.getSelection();
              sel.removeAllRanges();
              sel.addRange(savedRange);
              document.execCommand('unlink', false, null);
              emitHTML();
            });
            linkCancelBtn.addEventListener('click', () => {
              closeLinkPopover();
              editor.focus();
            });
            linkInput.addEventListener('keydown', (e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                applyLinkFromPopover();
              } else if (e.key === 'Escape') {
                e.preventDefault();
                closeLinkPopover();
                editor.focus();
              }
            });

            // Selection Toolbar Positioning (auto-flips below line 1 so it never covers top text)
            function updateToolbar() {
              if (linkPopoverOpen) return;
              const sel = window.getSelection();
              if (!sel || sel.isCollapsed || !editor.contains(sel.anchorNode)) {
                toolbar.style.display = 'none';
                aiSubmenu.style.display = 'none';
                return;
              }
              const text = sel.toString().trim();
              if (!text) {
                toolbar.style.display = 'none';
                return;
              }
              const range = sel.getRangeAt(0);
              const rect = range.getBoundingClientRect();
              if (rect.width === 0 && rect.height === 0) return;

              savedRange = range.cloneRange();
              const x = Math.min(Math.max(rect.left + rect.width / 2, 185), Math.max(185, window.innerWidth - 185));
              if (rect.top < 54) {
                toolbar.classList.add('below');
                toolbar.style.left = x + 'px';
                toolbar.style.top = (rect.bottom + 10) + 'px';
              } else {
                toolbar.classList.remove('below');
                toolbar.style.left = x + 'px';
                toolbar.style.top = (rect.top - 10) + 'px';
              }
              toolbar.style.display = 'flex';
            }

            document.addEventListener('selectionchange', () => {
              setTimeout(updateToolbar, 15);
            });

            toolbar.addEventListener('mousedown', (e) => e.preventDefault());
            aiSubmenu.addEventListener('mousedown', (e) => e.preventDefault());

            toolbar.querySelectorAll('button[data-cmd]').forEach(btn => {
              btn.addEventListener('click', () => {
                const cmd = btn.getAttribute('data-cmd');
                if (cmd === 'bold') document.execCommand('bold');
                else if (cmd === 'italic') document.execCommand('italic');
                else if (cmd === 'h2') document.execCommand('formatBlock', false, 'h2');
                else if (cmd === 'h3') document.execCommand('formatBlock', false, 'h3');
                else if (cmd === 'quote') document.execCommand('formatBlock', false, 'blockquote');
                else if (cmd === 'link') {
                  openLinkPopover();
                  return;
                }
                emitHTML();
              });
            });

            const aiMenuBtn = document.getElementById('aiMenuBtn');
            if (aiMenuBtn) {
              aiMenuBtn.addEventListener('click', () => {
                const isOpen = aiSubmenu.style.display === 'flex';
                if (isOpen) {
                  aiSubmenu.style.display = 'none';
                  return;
                }
                const r = toolbar.getBoundingClientRect();
                aiSubmenu.style.visibility = 'hidden';
                aiSubmenu.style.display = 'flex';
                const menuW = aiSubmenu.offsetWidth || 196;
                const menuH = aiSubmenu.offsetHeight || 180;
                const left = Math.max(8, Math.min(r.right - menuW, window.innerWidth - menuW - 8));
                let top = r.bottom + 6;
                if (top + menuH > window.innerHeight - 12) {
                  top = Math.max(8, r.top - menuH - 6);
                }
                aiSubmenu.style.left = left + 'px';
                aiSubmenu.style.top = top + 'px';
                aiSubmenu.style.visibility = 'visible';
              });
            }

            aiSubmenu.querySelectorAll('button[data-ai]').forEach(btn => {
              btn.addEventListener('click', () => {
                const instruction = btn.getAttribute('data-ai');
                const text = savedRange ? savedRange.toString().trim() : '';
                aiSubmenu.style.display = 'none';
                toolbar.style.display = 'none';
                if (!text) return;
                const reqId = String(Date.now()) + '-' + Math.random().toString(36).slice(2, 7);
                activeAIReqId = reqId;
                window.webkit?.messageHandlers?.aiRewrite?.postMessage({
                  id: reqId,
                  text: text,
                  instruction: instruction
                });
              });
            });

            // Slash Command Menu (safe fallback rect when collapsed caret rect is 0,0)
            function getCaretRect(range) {
              let rect = range.getBoundingClientRect();
              if (rect && (rect.width > 0 || rect.height > 0 || rect.top > 0 || rect.left > 0)) {
                return rect;
              }
              const rects = range.getClientRects();
              if (rects && rects.length > 0) return rects[0];
              const node = range.startContainer;
              const el = node.nodeType === 1 ? node : node.parentElement;
              if (el && el.getBoundingClientRect) {
                return el.getBoundingClientRect();
              }
              return { left: 16, top: 24, bottom: 48, right: 16, width: 0, height: 24 };
            }

            function openSlashMenu() {
              const sel = window.getSelection();
              if (!sel || !sel.rangeCount) return;
              const range = sel.getRangeAt(0);
              const rect = getCaretRect(range);
              savedRange = range.cloneRange();
              slashIndex = 0;
              updateSlashSelection();
              // Measure real rendered menu dimensions so the bottom item is never clipped
              slashMenu.style.visibility = 'hidden';
              slashMenu.style.display = 'flex';
              const menuW = slashMenu.offsetWidth || 244;
              const menuH = slashMenu.offsetHeight || 346;
              const viewH = Math.max(window.innerHeight, editor.scrollHeight);
              const left = Math.min(Math.max(rect.left, 12), Math.max(12, window.innerWidth - menuW - 12));
              let top = rect.bottom + 8;
              if (top + menuH > viewH - 12) {
                const above = rect.top - menuH - 8;
                top = above >= 12 ? above : Math.max(12, viewH - menuH - 12);
              }
              slashMenu.style.left = left + 'px';
              slashMenu.style.top = top + 'px';
              slashMenu.style.visibility = 'visible';
              slashOpen = true;
            }

            function closeSlashMenu() {
              slashMenu.style.display = 'none';
              slashOpen = false;
            }

            function updateSlashSelection() {
              slashItems.forEach((el, i) => el.classList.toggle('active', i === slashIndex));
            }

            function executeSlashBlock(block) {
              closeSlashMenu();
              const sel = window.getSelection();
              if (sel && sel.anchorNode && sel.anchorNode.nodeType === 3) {
                const txt = sel.anchorNode.textContent || '';
                if (txt.trim() === '/') {
                  sel.anchorNode.textContent = '';
                } else if (txt.endsWith('/')) {
                  sel.anchorNode.textContent = txt.slice(0, -1);
                }
              }

              if (block === 'h2') document.execCommand('formatBlock', false, 'h2');
              else if (block === 'h3') document.execCommand('formatBlock', false, 'h3');
              else if (block === 'ul') document.execCommand('insertUnorderedList');
              else if (block === 'ol') document.execCommand('insertOrderedList');
              else if (block === 'quote') document.execCommand('formatBlock', false, 'blockquote');
              else if (block === 'callout') {
                document.execCommand('insertHTML', false, '<div class="qp-callout"><strong>Key Note:</strong> Add an important insight or highlight here.</div><p><br></p>');
              } else if (block === 'hr') {
                document.execCommand('insertHTML', false, '<hr><p><br></p>');
              } else if (block === 'table') {
                document.execCommand('insertHTML', false, '<table><thead><tr><th>Metric</th><th>Before</th><th>After</th></tr></thead><tbody><tr><td>Value</td><td>-</td><td>-</td></tr></tbody></table><p><br></p>');
              } else if (block === 'image') {
                savedRange = window.getSelection()?.rangeCount ? window.getSelection().getRangeAt(0).cloneRange() : null;
                window.webkit?.messageHandlers?.pickImage?.postMessage(true);
              }
              emitHTML();
            }

            slashItems.forEach((item, idx) => {
              item.addEventListener('mousedown', (e) => {
                e.preventDefault();
                executeSlashBlock(item.getAttribute('data-block'));
              });
              item.addEventListener('mouseenter', () => {
                slashIndex = idx;
                updateSlashSelection();
              });
            });

            editor.addEventListener('keydown', (e) => {
              if (slashOpen) {
                if (e.key === 'ArrowDown') {
                  e.preventDefault();
                  slashIndex = (slashIndex + 1) % slashItems.length;
                  updateSlashSelection();
                  return;
                } else if (e.key === 'ArrowUp') {
                  e.preventDefault();
                  slashIndex = (slashIndex - 1 + slashItems.length) % slashItems.length;
                  updateSlashSelection();
                  return;
                } else if (e.key === 'Enter') {
                  e.preventDefault();
                  executeSlashBlock(slashItems[slashIndex].getAttribute('data-block'));
                  return;
                } else if (e.key === 'Escape' || e.key === 'Backspace') {
                  closeSlashMenu();
                }
              }
            });

            editor.addEventListener('input', () => {
              const sel = window.getSelection();
              if (sel && sel.isCollapsed && sel.anchorNode && sel.anchorNode.nodeType === 3) {
                const lineText = (sel.anchorNode.textContent || '').trim();
                if (lineText === '/') {
                  openSlashMenu();
                } else if (slashOpen && !lineText.startsWith('/')) {
                  closeSlashMenu();
                }
              }
              emitHTML();
            });

            // Drag & Drop Inline Images directly onto the Editorial Paper!
            editor.addEventListener('dragover', (e) => {
              e.preventDefault();
              editor.classList.add('drag-over');
            });
            editor.addEventListener('dragleave', () => editor.classList.remove('drag-over'));
            editor.addEventListener('drop', (e) => {
              editor.classList.remove('drag-over');
              const files = e.dataTransfer?.files;
              if (!files || !files.length) return;
              const file = files[0];
              if (!file.type.startsWith('image/')) return;
              e.preventDefault();
              const reader = new FileReader();
              reader.onload = () => {
                const name = file.name.replace(/\\.[^.]+$/, '').replace(/[-_]+/g, ' ');
                window.qpInsertImage(reader.result, name);
              };
              reader.readAsDataURL(file);
            });

            // Clean paste (handle pasted images cleanly)
            editor.addEventListener('paste', (e) => {
              const items = e.clipboardData?.items;
              if (items) {
                for (const item of items) {
                  if (item.type.startsWith('image/')) {
                    e.preventDefault();
                    const blob = item.getAsFile();
                    const reader = new FileReader();
                    reader.onload = () => window.qpInsertImage(reader.result, '');
                    reader.readAsDataURL(blob);
                    return;
                  }
                }
              }
            });

            new ResizeObserver(() => postHeight()).observe(editor);
            window.addEventListener('load', () => {
              syncEmptyClass();
              setTimeout(postHeight, 60);
            });
          </script>
        </body>
        </html>
        """
    }
}
