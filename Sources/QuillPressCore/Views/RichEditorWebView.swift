import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// True Visual WYSIWYG Editorial Canvas (Craft / Ghost / Medium style)
/// Supports floating selection toolbar, `/` slash menu, drag-and-drop inline images,
/// inline AI passage rewrite diff bar, live theme switching, and unified document height.
struct RichEditorWebView: NSViewRepresentable {
    let draftId: UUID
    let revision: Int
    @Binding var html: String
    let theme: StudioTheme
    let enableInlineAICopilot: Bool
    @Binding var measuredHeight: CGFloat
    let onContentChanged: (String) -> Void
    let onRequestAIRewrite: (String, String) async throws -> String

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
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.webView = webView
        context.coordinator.loadedDraftId = draftId
        context.coordinator.loadedRevision = revision
        context.coordinator.loadedTheme = theme

        webView.loadHTMLString(Self.buildEditorShellHTML(initialHTML: html, theme: theme, enableInlineAICopilot: enableInlineAICopilot), baseURL: nil)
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
                webView.evaluateJavaScript("window.qpSetHTML && window.qpSetHTML(\(jsString(content)));", completionHandler: nil)
            } else {
                webView.loadHTMLString(Self.buildEditorShellHTML(initialHTML: content, theme: theme, enableInlineAICopilot: enableInlineAICopilot), baseURL: nil)
            }
        }
    }

    private func jsString(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value]),
           let str = String(data: data, encoding: .utf8),
           str.count >= 2 {
            return String(str.dropFirst().dropLast())
        }
        return "\"\""
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: RichEditorWebView
        weak var webView: WKWebView?
        var loadedDraftId: UUID?
        var loadedRevision: Int = -1
        var loadedTheme: StudioTheme = .paper
        var isLoaded = false

        init(_ parent: RichEditorWebView) {
            self.parent = parent
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            let content = parent.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "<p></p>" : parent.html
            webView.evaluateJavaScript("window.qpSetHTML && window.qpSetHTML(\(parent.jsString(content)));", completionHandler: nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "editorChanged":
                guard let newHTML = message.body as? String else { return }
                DispatchQueue.main.async {
                    if self.parent.html != newHTML {
                        self.parent.html = newHTML
                        self.parent.onContentChanged(newHTML)
                    }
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
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    do {
                        let rewritten = try await self.parent.onRequestAIRewrite(selectedText, instruction)
                        let js = "window.qpFinishAIRewrite && window.qpFinishAIRewrite(\(self.parent.jsString(reqId)), \(self.parent.jsString(rewritten)), null);"
                        _ = try? await self.webView?.evaluateJavaScript(js)
                    } catch {
                        let js = "window.qpFinishAIRewrite && window.qpFinishAIRewrite(\(self.parent.jsString(reqId)), null, \(self.parent.jsString(error.localizedDescription)));"
                        _ = try? await self.webView?.evaluateJavaScript(js)
                    }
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
            if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
                let b64 = data.base64EncodedString()
                let mime = url.pathExtension.lowercased() == "png" ? "image/png" : "image/jpeg"
                let dataURI = "data:\(mime);base64,\(b64)"
                let caption = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "-", with: " ")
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

    static func buildEditorShellHTML(initialHTML: String, theme: StudioTheme, enableInlineAICopilot: Bool) -> String {
        let p = theme.palette
        let safeInitial = initialHTML.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "<p></p>" : initialHTML
        let aiToolbarHTML = enableInlineAICopilot ? "<div class=\"sep\"></div><button id=\"aiMenuBtn\" class=\"ai-btn\">✦ AI Rewrite ▾</button>" : ""
        return """
        <!doctype html>
        <html>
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
            min-height: 440px;
            outline: none;
            font-size: 17px;
            line-height: 1.78;
            color: var(--ink);
            padding: 4px 2px 120px 2px;
            caret-color: var(--accent);
          }
          #editor:empty:before,
          #editor > p:only-child:empty:before {
            content: "Write your story, drop an image, or type / for blocks…";
            color: var(--muted);
            pointer-events: none;
            font-style: italic;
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
          #editor figure.qp-figure figcaption {
            margin-top: 9px;
            font-size: 13px;
            color: var(--muted);
            outline: none;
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
            box-shadow: 0 10px 30px rgba(0,0,0,0.24), 0 0 0 1px rgba(255,255,255,0.09);
            z-index: 9999;
            transform: translate(-50%, -100%);
            transition: opacity 0.12s ease;
            user-select: none;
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
          #aiSubmenu {
            position: fixed;
            display: none;
            flex-direction: column;
            min-width: 190px;
            background: #1C1B1A;
            color: #F8F6F1;
            padding: 6px;
            border-radius: 11px;
            box-shadow: 0 14px 36px rgba(0,0,0,0.28), 0 0 0 1px rgba(255,255,255,0.1);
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

          /* Inline AI Suggestion Diff Bar */
          #aiDiffBar {
            display: none;
            position: fixed;
            left: 12px;
            right: 12px;
            bottom: 12px;
            background: #1E1D1B;
            color: #F7F5F0;
            border-radius: 12px;
            padding: 14px 16px;
            box-shadow: 0 16px 40px rgba(0,0,0,0.32), 0 0 0 1px rgba(255,255,255,0.12);
            z-index: 10001;
            font-size: 13.5px;
          }
          #aiDiffTitle {
            font-size: 11px;
            font-weight: 700;
            letter-spacing: 0.06em;
            text-transform: uppercase;
            color: #FFAD96;
            margin-bottom: 6px;
          }
          #aiDiffText {
            line-height: 1.55;
            max-height: 140px;
            overflow-y: auto;
            margin-bottom: 12px;
            color: #FAF8F4;
          }
          #aiDiffActions {
            display: flex;
            gap: 8px;
            justify-content: flex-end;
          }
          #aiDiffActions button {
            border: none;
            border-radius: 7px;
            padding: 6px 13px;
            font-size: 12.5px;
            font-weight: 600;
            cursor: pointer;
          }
          #aiAcceptBtn { background: #C43B2B; color: #fff; }
          #aiDiscardBtn { background: rgba(255,255,255,0.12); color: #F4F1EA; }

          /* Slash Command Menu */
          #slashMenu {
            position: fixed;
            display: none;
            flex-direction: column;
            width: 240px;
            background: var(--bg);
            border: 1px solid var(--border);
            border-radius: 12px;
            padding: 6px;
            box-shadow: 0 14px 36px rgba(0,0,0,0.16);
            z-index: 9998;
            user-select: none;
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
          <div id="editor" contenteditable="true" spellcheck="true">\(safeInitial)</div>

          <div id="selectionToolbar">
            <button data-cmd="bold" title="Bold (⌘B)">B</button>
            <button data-cmd="italic" title="Italic (⌘I)"><i>I</i></button>
            <button data-cmd="h2" title="Heading 2">H2</button>
            <button data-cmd="h3" title="Heading 3">H3</button>
            <button data-cmd="quote" title="Pull Quote">❝</button>
            <button data-cmd="link" title="Insert Link">Link</button>
            \(aiToolbarHTML)
          </div>

          <div id="aiSubmenu">
            <button data-ai="Make this passage sharper, punchier, and more engaging while keeping every fact accurate.">✦ Make Punchier</button>
            <button data-ai="Rewrite this passage so it sounds 100% natural and human-written with zero AI clichés and zero em-dashes.">✦ Humanize Voice</button>
            <button data-ai="Tighten and shorten this passage by about 30% without losing key facts.">✦ Tighten & Shorten</button>
            <button data-ai="Expand this passage slightly with clearer explanation and editorial flow without inventing facts.">✦ Expand Clarity</button>
            <button data-ai="Fix any grammar, flow, or punctuation issues while keeping my exact tone.">✦ Polish Grammar</button>
          </div>

          <div id="aiDiffBar">
            <div id="aiDiffTitle">✦ AI Suggested Rewrite</div>
            <div id="aiDiffText"></div>
            <div id="aiDiffActions">
              <button id="aiDiscardBtn">Discard</button>
              <button id="aiAcceptBtn">Replace Selection</button>
            </div>
          </div>

          <div id="slashMenu">
            <div class="slash-header">Insert Block</div>
            <div class="slash-item active" data-block="h2"><span class="slash-badge">H2</span>Section Heading</div>
            <div class="slash-item" data-block="h3"><span class="slash-badge">H3</span>Subheading</div>
            <div class="slash-item" data-block="ul"><span class="slash-badge">•</span>Bullet List</div>
            <div class="slash-item" data-block="ol"><span class="slash-badge">1.</span>Numbered List</div>
            <div class="slash-item" data-block="quote"><span class="slash-badge">❝</span>Pull Quote</div>
            <div class="slash-item" data-block="callout"><span class="slash-badge">!</span>Editorial Callout</div>
            <div class="slash-item" data-block="image"><span class="slash-badge">🖼</span>Inline Image…</div>
            <div class="slash-item" data-block="table"><span class="slash-badge">⊞</span>Comparison Table</div>
            <div class="slash-item" data-block="hr"><span class="slash-badge">—</span>Section Divider</div>
          </div>

          <script>
            const editor = document.getElementById('editor');
            const toolbar = document.getElementById('selectionToolbar');
            const aiSubmenu = document.getElementById('aiSubmenu');
            const aiDiffBar = document.getElementById('aiDiffBar');
            const aiDiffTitle = document.getElementById('aiDiffTitle');
            const aiDiffText = document.getElementById('aiDiffText');
            const slashMenu = document.getElementById('slashMenu');
            const slashItems = Array.from(slashMenu.querySelectorAll('.slash-item'));

            let savedRange = null;
            let pendingSuggestion = null;
            let slashOpen = false;
            let slashIndex = 0;
            let notifyTimer = null;

            function postHeight() {
              const h = Math.max(editor.scrollHeight, document.documentElement.scrollHeight);
              window.webkit?.messageHandlers?.heightChanged?.postMessage(h);
            }

            function emitHTML() {
              clearTimeout(notifyTimer);
              notifyTimer = setTimeout(() => {
                window.webkit?.messageHandlers?.editorChanged?.postMessage(editor.innerHTML);
                postHeight();
              }, 110);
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
            };

            window.qpSetHTML = function(newHTML) {
              if (editor.innerHTML !== newHTML) {
                editor.innerHTML = newHTML || '<p></p>';
              }
              postHeight();
            };

            window.qpInsertImage = function(dataURI, caption) {
              editor.focus();
              if (savedRange) {
                const sel = window.getSelection();
                sel.removeAllRanges();
                sel.addRange(savedRange);
              }
              const fig = `<figure class="qp-figure"><img src="${dataURI}" alt="${caption || ''}"><figcaption contenteditable="true">${caption || 'Add a caption…'}</figcaption></figure><p><br></p>`;
              document.execCommand('insertHTML', false, fig);
              emitHTML();
              setTimeout(postHeight, 120);
            };

            window.qpFinishAIRewrite = function(reqId, text, err) {
              if (err) {
                aiDiffTitle.textContent = 'AI Rewrite Error';
                aiDiffText.textContent = err;
                document.getElementById('aiAcceptBtn').style.display = 'none';
                aiDiffBar.style.display = 'block';
                return;
              }
              pendingSuggestion = text;
              aiDiffTitle.textContent = '✦ AI Suggested Rewrite';
              aiDiffText.textContent = text;
              document.getElementById('aiAcceptBtn').style.display = 'inline-block';
              aiDiffBar.style.display = 'block';
            };

            document.getElementById('aiAcceptBtn').addEventListener('click', () => {
              if (pendingSuggestion && savedRange) {
                editor.focus();
                const sel = window.getSelection();
                sel.removeAllRanges();
                sel.addRange(savedRange);
                document.execCommand('insertHTML', false, pendingSuggestion);
                emitHTML();
              }
              aiDiffBar.style.display = 'none';
              pendingSuggestion = null;
            });

            document.getElementById('aiDiscardBtn').addEventListener('click', () => {
              aiDiffBar.style.display = 'none';
              pendingSuggestion = null;
            });

            // Selection Toolbar Positioning
            function updateToolbar() {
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
              const x = Math.min(Math.max(rect.left + rect.width / 2, 175), window.innerWidth - 175);
              const y = Math.max(rect.top - 10, 46);
              toolbar.style.left = x + 'px';
              toolbar.style.top = y + 'px';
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
                  const url = prompt('Enter URL:', 'https://');
                  if (url && url.trim()) document.execCommand('createLink', false, url.trim());
                }
                emitHTML();
              });
            });

            const aiMenuBtn = document.getElementById('aiMenuBtn');
            if (aiMenuBtn) {
              aiMenuBtn.addEventListener('click', () => {
                const r = toolbar.getBoundingClientRect();
                aiSubmenu.style.left = Math.min(r.right - 190, window.innerWidth - 200) + 'px';
                aiSubmenu.style.top = (r.bottom + 6) + 'px';
                aiSubmenu.style.display = aiSubmenu.style.display === 'flex' ? 'none' : 'flex';
              });
            }

            aiSubmenu.querySelectorAll('button[data-ai]').forEach(btn => {
              btn.addEventListener('click', () => {
                const instruction = btn.getAttribute('data-ai');
                const text = savedRange ? savedRange.toString().trim() : '';
                aiSubmenu.style.display = 'none';
                toolbar.style.display = 'none';
                if (!text) return;
                aiDiffTitle.textContent = '✦ AI Polishing Selection…';
                aiDiffText.textContent = 'Rewriting your selected passage in natural human voice…';
                document.getElementById('aiAcceptBtn').style.display = 'none';
                aiDiffBar.style.display = 'block';
                window.webkit?.messageHandlers?.aiRewrite?.postMessage({
                  id: String(Date.now()),
                  text: text,
                  instruction: instruction
                });
              });
            });

            // Slash Command Menu
            function openSlashMenu() {
              const sel = window.getSelection();
              if (!sel || !sel.rangeCount) return;
              const range = sel.getRangeAt(0);
              const rect = range.getBoundingClientRect();
              savedRange = range.cloneRange();
              slashIndex = 0;
              updateSlashSelection();
              slashMenu.style.left = Math.min(Math.max(rect.left, 12), window.innerWidth - 255) + 'px';
              slashMenu.style.top = Math.min(rect.bottom + 8, window.innerHeight - 280) + 'px';
              slashMenu.style.display = 'flex';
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
              // Remove the trigger '/' character in current block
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
                document.execCommand('insertHTML', false, '<table><thead><tr><th>Metric</th><th>Before</th><th>After</th></tr></thead><tbody><tr><td>Value</td><td>—</td><td>—</td></tr></tbody></table><p><br></p>');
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

            // Clean paste (strip ugly external styles while keeping readable text)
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
            window.addEventListener('load', () => setTimeout(postHeight, 60));
          </script>
        </body>
        </html>
        """
    }
}
