# QuillPress

**A calm, open-core macOS writing & AI publishing studio for WordPress.**  
Inspired by Craft, Ghost, Ulysses, and the classic desktop spirit of Windows Live Writer, built natively in SwiftUI + AppKit + WebKit with zero Electron bloat.

![Platform: macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?style=flat-square)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange?style=flat-square)
![Core License: MIT](https://img.shields.io/badge/Core-MIT-green?style=flat-square)

![QuillPress macOS WordPress Studio Demo](https://wpoid.com/quillpress-pro/demo.gif)

Watch the full 1080p walkthrough on [YouTube](https://youtu.be/o3FYjSqQqbA) or explore [wpoid.com/quillpress-pro](https://wpoid.com/quillpress-pro/).

---

## Download & Install

- **Install via Homebrew (Free, MIT Open Source):**
  ```bash
  brew tap arunpd/tap
  brew install --cask arunpd/tap/quillpress
  ```
- **Direct DMG Download (Apple-Notarized):** Download the latest macOS DMG (`~3.7 MB`) from [GitHub Releases](https://github.com/arunpd/quillpress/releases/latest).
- **QuillPress Pro ($49 one-time, zero subscriptions):** Adds **Live WordPress "Blog Look" Theme Mirroring**, **Smart 3-Tier Featured Image Waterfall + AI Cover Art**, **1-Click AI Short Summary (TL;DR) & SEO/AEO/GEO Auto-Fix**, 3-Tier URL-to-Story Extraction, Inline WYSIWYG Passage Copilot, Live RSS News Wire Hub, and Google SERP / Social Share Previews at [wpoid.com/quillpress-pro](https://wpoid.com/quillpress-pro/).

---

## Core (100% MIT Open Source)

- **Editorial Paper & Craft Design:** Switch instantly between **Paper** (warm ivory newsprint), **Studio** (crisp daylight), and **Midnight** (deep charcoal ink), with 1-click **Focus Mode (`⌘\`)** and **`⌘K` Command Palette**.
- **True Visual WYSIWYG Canvas + 14+ Mid-Article Editorial Blocks:** Insert self-styled **Short Summary / TL;DR**, **Editorial Highlight**, **Pro Tip**, **Warning**, **Key Takeaways**, **Spotlight Stat**, **Pros & Cons**, **FAQ / Q&A**, **Pull Quote**, **Comparison Table**, **CTA Button**, and **Section Dividers** via the 1-click `+ Insert` ribbon or `/` slash menu, plus a floating selection toolbar with inline link editor.
- **Inshorts-Compatible 60-Word End-of-Article Summary:** Default ON for new and AI-drafted posts with a WYSIWYG toolbar toggle (`60w Summary ON/OFF`), live word-count badge, 1-click AI summary generator, and exact `<p><strong>Summary</strong></p>` WordPress HTML export.
- **WordPress Media Library Picker & Drag-and-Drop Images:** Browse and search your connected WordPress blog's existing media library for cover or inline photos, or drag-and-drop images directly into the canvas (auto-compressed and uploaded on publish).
- **Clean Self-Styled WordPress Gutenberg Blocks:** Publishes valid, idempotent Gutenberg block markup with self-contained editorial styles so posts look crisp on *any* WordPress theme.
- **Live 13-Point SEO · AEO · GEO Readiness Checklist:** Inspect Search Engine, Answer Engine, and Generative Engine readiness live inside Pre-Flight (`⌘⇧P`) before publishing, scheduling, or submitting for review.
- **Smart WordPress Auto-Discovery (Zero Plugins Required):** Just type `yourblog.com` (even subdirectory installs like `/stories` are resolved automatically), fetch real site favicons, and sign in securely via **Browser Sign-In (`quillpress://wp-callback`)** or WordPress Application Passwords stored in macOS Keychain.
- **Bring Your Own AI (API Key or OAuth 2.0 PKCE):** Supports **Google Gemini**, **Anthropic Claude**, **OpenAI**, **OpenRouter (1-click PKCE OAuth)**, and local **Ollama**, with deterministic human-voice em-dash sanitization.

## Pro Studio Extensions

See [OPEN_CORE_ARCHITECTURE.md](OPEN_CORE_ARCHITECTURE.md) for the strict `Core/` vs `Pro/` open-core boundary. Commercial builds of [QuillPress Pro](https://wpoid.com/quillpress-pro/) plug in via `StudioExtensionRegistry` to add:

- **Live WordPress "Blog Look" Theme Mirroring:** Mirror your connected blog's live Google Fonts, accent colors, column width, masthead, and author byline right inside the WYSIWYG canvas while writing.
- **Smart 3-Tier Featured Image Waterfall + AI Cover Generator:** Automatically pulls the cover image from the source URL (and appends a clean `Source:` attribution link), falls back to a related photo in your WordPress Media Library, or generates a unique 16:9 AI editorial cover via Gemini or OpenAI.
- **1-Click AI Short Summary (TL;DR) & SEO/AEO/GEO Auto-Fix:** Generate a top-of-article TL;DR box or auto-fix missing SEO, AEO, and GEO checklist items in a single click.
- **3-Tier URL-to-Story Article Extractor:** JSON-LD + Semantic DOM + Reader fallback.
- **Inline WYSIWYG AI Passage Copilot:** Floating `✦ AI Rewrite ▾` + viewport-pinned Accept/Discard diff bar.
- **News Wire & RSS Discovery Hub:** Magazine card grid with 1-click drafting.
- **Live Google SERP & Social Share Card Previews:** Real-time previews for Google, X, LinkedIn, and WhatsApp.
- **Urgent 1-Click Publish** & **Custom Theme Meta Sync**.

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
- Zero telemetry, zero tracking: QuillPress talks directly from your Mac to your WordPress REST API and your chosen AI provider.

## License

- `Sources/QuillPressCore/` and `Sources/QuillPressApp/`: [MIT License](LICENSE).
- QuillPress Pro commercial extensions: Licensed separately via [wpoid.com/quillpress-pro](https://wpoid.com/quillpress-pro/).
