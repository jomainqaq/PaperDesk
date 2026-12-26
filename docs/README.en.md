# PaperDesk

[中文](../README.md) · [Development](development.md)

A native macOS PDF reader with a Codex side panel and an optional Zotero plugin. Read the original PDF, translate a selection from English into Simplified Chinese, annotate passages, and compare papers with page references. The app interface is in Chinese.

![Two fictional papers in the native reader with a translation popup and a sample comparison](paperdesk.png)

## Getting started

1. Use an Apple Silicon Mac running macOS 15 or newer. Launch `PaperDesk.app` from the archive or [build from source](development.md). The macOS build is ad hoc signed and has not been notarized.
2. Choose the sample papers or press **⌘O** to open PDFs. Prepare the system language packs under Settings for on-device translation.
3. For chat, install and sign in to [Codex CLI](https://github.com/openai/codex). Select the model and reasoning effort below the prompt. Page links refer to physical PDF pages. Check them against the paper.
4. To connect Zotero, open PaperDesk once. In Zotero, choose **Tools → Plugins → gear → Install Plugin From File** and select `PaperDesk.xpi`. Reopen any existing PDF tab. Click **打开精读** to continue at the current page or **问 Codex** to put selected text in the draft.

Zotero highlights and underlines are imported as read-only snapshots. PaperDesk notes are local and can be exported to Markdown. The plugin requires a local PDF. It uses a temporary handoff file and a custom URL scheme.

If macOS asks for verification, check the file identity and checksum and consult [Apple’s guidance](https://support.apple.com/102445). A new ad hoc build may require renewed Keychain approval. Verify the app and endpoint before granting access or saving a replacement API key.

## Privacy

PaperDesk stores plain-text indexes, chat history, annotations and generated files in `~/Library/Application Support/PaperDesk/`. Opening the chat panel starts your local Codex CLI. When you send a question, page excerpts and any included selections or images are supplied to Codex. It can access the full-text index in its workspace and use configured tools. PaperDesk leaves the CLI web-search policy unchanged. Turning off search does not make model or tool calls offline. Review provider terms and tool permissions before processing confidential papers.

Translation uses Apple language packs by default. If you enable external API translation, selected text goes to your configured endpoint. Translation requests reject redirects and use no cookie jar or response cache. Model calls may incur charges. Avoid attaching real documents, conversation files, private keys or local configurations to public issue reports.

Original code is available under the [MIT License](../LICENSE). See the [Orca license](../Web/orca/LICENSE) and [third-party notices](../Renderer/THIRD_PARTY_NOTICES.txt).
