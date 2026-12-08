# QuillPress Open-Core Architecture

QuillPress uses a strict **module-isolated Open-Core architecture** so the MIT open-source core (`QuillPressCore` + `QuillPressApp`) is 100% standalone, clean, and free of any references to proprietary code.

```text
QuillPress/
├── LICENSE                         # MIT License (applies to Core & Community App)
├── Package.swift                   # Auto-detects whether Sources/QuillPressPro exists
└── Sources/
    ├── QuillPressCore/             # [MIT] Complete open-source studio library
    │   ├── Extensibility/
    │   │   └── StudioExtensionPoint.swift  # Pure protocol boundary (zero Pro imports)
    │   ├── DesignSystem.swift      # Paper / Studio / Midnight themes
    │   ├── Models.swift
    │   ├── AppState.swift
    │   ├── Services/               # WordPress Auto-Discovery, Gutenberg HTML, Keychain, OAuth, AI
    │   └── Views/                  # MainStudioView, WYSIWYG RichEditorWebView, PublishSheetView, ⌘K
    ├── QuillPressApp/              # [MIT] Community Edition macOS executable
    │   └── QuillPressApp.swift
    │
    ├── QuillPressPro/              # [Commercial — see LICENSE-PRO.md] Plug-in module
    │   ├── LICENSE-PRO.md
    │   ├── ProModule.swift         # Registers ProExtensionProvider into StudioExtensionRegistry
    │   ├── Discovery/              # 3-tier URL Article Extractor + RSS News Wire Hub
    │   ├── Copilot/                # Inline WYSIWYG passage-level AI rewrite engine
    │   ├── Publishing/             # Live Google SERP & X/LinkedIn/WhatsApp Social Cards
    │   └── Settings/               # Pro License & Team Edition view
    └── QuillPressProApp/           # [Commercial] Pro macOS executable
        └── QuillPressProApp.swift  # Calls QuillPressProModule.register() at startup
```

---

## Feature Boundary

| Capability | Community (`Core/` · MIT) | Pro (`Pro/` · Commercial) |
| --- | :---: | :---: |
| Editorial Paper, Studio & Midnight Themes + Focus Mode (`⌘\`) | Yes | Yes |
| Visual WYSIWYG Canvas + `/` Slash Menu + Drag-and-Drop Inline Images | Yes | Yes |
| Clean WordPress Gutenberg Block Export + Auto Media Upload | Yes | Yes |
| Smart WordPress Auto-Discovery (`/stories`) + Browser Sign-In (`quillpress://`) | Yes | Yes |
| BYOK + OAuth 2.0 PKCE AI Drafting (Gemini, Claude, OpenAI, OpenRouter, Ollama) | Yes | Yes |
| Human-Voice Em-Dash Sanitizer & Editorial Readiness Ring | Yes | Yes |
| `⌘K` Command Palette & Publish Pre-Flight (Draft / Review / Schedule / Publish) | Yes | Yes |
| **3-Tier URL-to-Story Article Extractor** (JSON-LD + DOM + Reader fallback) | — | **Pro** |
| **Inline WYSIWYG Passage AI Copilot** (Floating `✦ AI Rewrite ▾` + Inline Diff) | — | **Pro** |
| **News Wire & RSS Discovery Hub** (Magazine card grid + 1-click drafting) | — | **Pro** |
| **Live Google Search (SERP) & Social Share Card Previews** | — | **Pro** |
| **Urgent 1-Click Draft & Live Publish** | — | **Pro** |
| **Custom Theme Meta Sync** (Key Takeaways & Spotlight Callout) | — | **Pro** |

---

## How to Publish the Public MIT GitHub Repo

`Package.swift` automatically detects whether `Sources/QuillPressPro/` is present:

1. **Public MIT Repo (`github.com/arunpd/quillpress`):** Include everything **except** `Sources/QuillPressPro/` and `Sources/QuillPressProApp/`. Anyone cloning the repo runs `swift build` or `./scripts/build_app_bundle.sh core` and gets a clean, fully functional MIT macOS app with zero broken buttons or dead code.
2. **Private Pro Repo (`wpoid.com/quillpress-pro`):** Keep `Sources/QuillPressPro/` and `Sources/QuillPressProApp/` in a private repository (or private submodule mounted into `Sources/`). Running `./scripts/build_app_bundle.sh pro` automatically builds `QuillPress Pro.app` and `QuillPress-Pro-1.0.0.dmg`.
