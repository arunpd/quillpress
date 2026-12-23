# QuillPress

**A native Mac writing studio for WordPress.** Write offline, keep drafts across multiple blogs and decide when to send each story to WordPress.

[Download the latest release](https://github.com/arunpd/quillpress/releases/latest) · [See the workspace](https://wpoid.com/quillpress/) · [Explore Pro](https://wpoid.com/quillpress-pro/)

![The QuillPress writing workspace](docs/editor.png)

## Classic · 1.3

- **Classic** opens with a story list, inline featured image controls and a formatting bar. Use the top-left sidebar button to reach the full library and workspace tools.
- **Focus** hides the panels while keeping Preview and Publish within reach. Toggle it with Command–Backslash.
- **Inspector** puts the featured image, slug and connected WordPress fields beside your draft. Toggle it with Option–Command–I.
- **Publishing** now opens on Publish Now for ordinary drafts. Check the destination, author and visibility before the second click. Choose WP Draft to keep a post unpublished. Changes to published, private or scheduled visibility still require extra confirmation.
- **Image credits** appear at the end of the post. Review source image use when choosing the image, or leave it out. Removing an existing featured image now clears it on WordPress when you update the post.

![The collapsible Inspector](docs/inspector.png)

## Writing and publishing

- Adjust type, line spacing and page width. Resize the library, switch tabs, or hide the panels with Focus.
- Compare edits, recover discarded stories and keep local snapshots. Check the destination before publishing.
- Preview desktop and mobile layouts. Save a WordPress draft, request review, schedule a story or publish privately.
- Bring your own AI provider or configure Ollama. Writing works without AI.

## Start writing

The release DMG is for Apple Silicon and macOS 14 or newer. Open the DMG and drag QuillPress into Applications. Open a sample or press Command-N for a blank page. Command-S saves locally. Use Command-K to find actions.

To publish, connect a site with HTTPS, REST API access and WordPress application passwords. Start with a test draft. Press Command-Shift-P to check the destination, author, visibility and time zone. A queued item stays on your Mac until you review and submit it.

![Local story preview](docs/preview.png)

## Upgrading safely

Quit both editions and back up the whole folder at `~/Library/Application Support/QuillPress`. Install the same edition over the old app. The first upgrade from 1.0 saves a separate before-1.2 copy inside the library folder. Keep it private because older settings can contain OAuth client secrets. Open only one edition at a time. If you need to revert, quit both apps and preserve any new work before restoring the complete original folder and previous installer.

If a library fails to open, keep a copy before trying recovery. If a request times out, check WordPress before resubmitting. Simple Gutenberg paragraphs and headings support text edits. Complex blocks are protected. An HTML copy can lose block attributes, references and dynamic content. Check your actual theme in WordPress.

## Editions

| Feature | Community | Pro |
| --- | --- | --- |
| Native editor, imports, local history, Trash and publishing | Yes | Yes |
| Basic AI writing and comparison | Yes | Yes |
| Blog Look, News Wire, selection rewriting, assisted covers | — | Yes |
| Editorial calendar, shared snapshots and CSV insights | — | Yes |

Community is MIT licensed. Pro is distributed separately. Solo costs $49 for two Macs and Newsroom costs $149 for up to ten seats. Both are one-time licenses including v1.x updates. External AI providers can charge separately.

## Build and contribute

Use a current Swift toolchain with Swift Testing on macOS. Run `scripts/check.sh` for the offline suite or `scripts/local.sh` to package a development build. Use a separate macOS test account when running locally built apps because they share production storage paths. The optional integration test only targets a disposable local WordPress Playground instance on port 19354.

Please include reproduction steps, macOS version and sample content in issues. Remove private articles, credentials and customer data. Run tests before opening a pull request. Report sensitive issues privately to hello@wpoid.com.

## Network and privacy

Stories are stored locally in plain text. Keychain holds credentials. Connecting a blog sends content to your WordPress site. AI features send requested content to the provider you select. Remote images can contact their source hosts. Optional update checks send version and edition to WPOID.
