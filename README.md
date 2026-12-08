# QuillPress

**A calm, open-core macOS writing & AI publishing studio for WordPress.**  
Inspired by Craft, Ghost, Ulysses, and the classic desktop spirit of Windows Live Writer, built natively in SwiftUI + AppKit + WebKit with zero Electron bloat.

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?style=flat-square)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange?style=flat-square)
![Core License: MIT](https://img.shields.io/badge/Core-MIT-green?style=flat-square)

---

## Download

- **Community Edition (Free, MIT Open Source):** Download the latest macOS DMG from [GitHub Releases](https://github.com/arunpd/quillpress/releases/latest) (`< 3 MB`).
- **QuillPress Pro:** Adds the 3-Tier URL-to-Story Extractor, Inline WYSIWYG Passage Copilot, Live RSS News Wire Hub, and Google SERP / Social Share Previews — learn more at [wpoid.com/quillpress-pro](https://wpoid.com/quillpress-pro/).

---

## Core (100% MIT Open Source)

- **Editorial Paper & Craft Design** — Switch instantly between **Paper** (warm ivory newsprint), **Studio** (crisp daylight), and **Midnight** (deep charcoal ink), with 1-click **Focus Mode (`⌘\`)**.
- **True Visual WYSIWYG Canvas** — Write with rendered serif headings, pull quotes, callout cards, tables, **floating selection toolbar with inline link editor**, **`/` slash commands**, and **drag-and-drop inline images** (automatically compressed and uploaded to WordPress Media Library on publish).
- **Clean WordPress Gutenberg Blocks** — Publishes valid, idempotent Gutenberg block markup so posts look crisp on *any* WordPress theme.
- **Smart WordPress Auto-Discovery** — Just type `yourblog.com` (even subdirectory installs like `/stories` are resolved automatically!), fetch real site favicons, and sign in securely via **Browser Sign-In (`quillpress://wp-callback`)** or WordPress credentials stored in macOS Keychain.
- **Bring Your Own AI (API Key or OAuth 2.0 PKCE)** — Supports **Google Gemini**, **Anthropic Claude**, **OpenAI**, **OpenRouter (1-click PKCE OAuth)**, and local **Ollama**, with deterministic human-voice em-dash sanitization.
- **`⌘K` Command Palette & Pre-Flight Publish Sheet (`⌘⇧P`)** — Publish Now, Save WP Draft, Submit for Review, or Schedule with live readiness scoring.

## Pro Studio Extensions

See [OPEN_CORE_ARCHITECTURE.md](OPEN_CORE_ARCHITECTURE.md) for the strict `Core/` vs `Pro/` open-core boundary. Commercial builds of [QuillPress Pro](https://wpoid.com/quillpress-pro/) plug in via `StudioExtensionRegistry` to add:

- **3-Tier URL-to-Story Article Extractor** (JSON-LD + DOM + Reader fallback)
- **Inline WYSIWYG AI Passage Copilot** (floating `✦ AI Rewrite ▾` + viewport-pinned Accept/Discard diff bar)
- **News Wire & RSS Discovery Hub** (magazine card grid with 1-click drafting)
- **Live Google SERP & Social Share Card Previews** (X, LinkedIn, WhatsApp)
- **Urgent 1-Click Publish** & **Custom Theme Meta Sync**

---

## Building from Source

Requires macOS 14+ and Swift 5.9+:

```bash
# Build MIT Open-Source Community Edition (dist/QuillPress.app + dist/QuillPress-1.0.0.dmg)
./scripts/build_app_bundle.sh core
```

*(Note: `Sources/QuillPressPro/` is maintained in a private commercial repository. Public clones automatically build the pure MIT Community Edition.)*

---

## Security & Privacy

- All WordPress credentials, AI API keys, and OAuth tokens are stored exclusively in **macOS Keychain** (`org.quillpress.QuillPress.secrets`).
- Zero telemetry, zero tracking — QuillPress talks directly from your Mac to your WordPress REST API and your chosen AI provider.

## License

- `Sources/QuillPressCore/` and `Sources/QuillPressApp/`: [MIT License](LICENSE).
- QuillPress Pro commercial extensions: Licensed separately via [wpoid.com/quillpress-pro](https://wpoid.com/quillpress-pro/).
