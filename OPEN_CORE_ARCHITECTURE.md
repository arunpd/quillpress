# QuillPress edition boundary

The private workspace builds QuillPress and QuillPressProApp. SwiftPM includes the commercial provider, its executable and the entitlement tests only when Sources/QuillPressPro is present. The two entry points share the same local library and write lock. The 1.2 release keeps the original production library and Keychain service. The development editions Next and Studio remain separate.

| Area | Community | Activated Pro |
| --- | --- | --- |
| Writing, tabs, local history, Trash, backup and recovery | Yes | Yes |
| WordPress blogs, media, sync, pre-flight and offline queue | Yes | Yes |
| Markdown and HTML tools, cropping, text usage estimate | Yes | Yes |
| Basic AI writing and whole-story comparison | Yes | Yes |
| Feed reading, URL extraction, passage copilot and social previews | No | Yes |
| Planner, shared folder, assignments, CSV reporting and related links | No | Yes |
| Theme mirroring, assisted covers and editorial metadata | No | Yes |

The shared library includes shared presentation code, some paid tool implementations and capability checks. It never imports the commercial module. The commercial provider supplies extraction, feed discovery, passage rewriting, previews and device activation. The new workflow opens generated stories in pre-flight for review. Neither edition performs unattended live AI publication.

## Compatibility

The packaged callbacks are quillpress-core and quillpress-pro. Raw SwiftPM executables do not register URL schemes. Use packaged apps to test browser sign-in. The combined build exports Community using an explicit list of approved files.
