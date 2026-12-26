# Development

The Mac app uses SwiftUI, AppKit, PDFKit, Vision, Translation and WebKit. The plugin is under `Zotero/`. The project builds for Apple Silicon with a macOS 15 deployment target. Install the Apple command-line developer tools, Node.js 22 or newer and Python 3. Run commands from the repository root.

## Local build

```bash
./build.sh
./test.sh --ui
```

The build produces `dist/PaperDesk.app`, `dist/PaperDesk.xpi` and a Chinese user guide. The app contains the same XPI. The default build reads the prebuilt assets in `Renderer/`. Run `./test.sh` without the UI flag to skip window and renderer tests. Both test modes use fictional inputs with a local mock CLI. No external model is required.

Add `--loopback` to either test command to check HTTP redirects using a mock server bound to 127.0.0.1. For example, run `./test.sh --ui --loopback`. Neither a remote endpoint nor a real key is used.

## Renderer

When changing Web code, rebuild the offline resources before building the app.

```bash
(cd Web && npm ci --ignore-scripts && npm run build)
./build.sh
```

`Web/orca/` contains a [pinned source subset](../Web/orca/UPSTREAM.md). The bundler adapts React loading and localization for WebKit. Keep third-party notices and the upstream license intact. The bundler derives font copyright and reserved names from the WOFF2 metadata and appends the [official OFL 1.1 terms](https://openfontlicense.org/documents/OFL.txt). The app build checks them again. Review changes to prebuilt files alongside the TypeScript source and lockfile.

## Optional integration tests

`python3 Tests/zotero-local.py` launches a second, offline Zotero process with a test profile and a disposable library under Build. The probe exercises the toolbar and selection handoff, intercepting the final URL launch. The profile settings apply only to that test directory. The script assumes Zotero is installed in /Applications.

The live Codex probes in Tests are separate from the offline suite. Run them only if you intend to use your signed-in account and understand any associated costs.

## Preparing a version

1. Update the app version in `Info.plist` and the client version in `Sources/Agent.swift`. For a plugin change, also update `Zotero/manifest.json`. Forks should replace the project homepage and update address before distributing modified builds.
2. Build and test from a clean checkout. Run `python3 scripts/plugin.py --update-index` to regenerate `updates.json` for the intended release. Verify the XPI SHA-256, tag and asset name. The index only works after the matching release exists.
3. Package only the app, plugin, license and user guide. Keep test folders, local settings, chat transcripts, real PDFs and build caches out of releases. Do not tag or publish until the release has been reviewed.


## Local review copies

Run `python3 scripts/package.py --candidate rc2` in a Git checkout with all intended source changes staged. Use a new candidate name for each build. The script exports the index to a clean folder, builds from the exported source ZIP, verifies the XPI against the update index and prepares `review/<version>-<candidate>/`. It does not create commits, tags or remote objects. ZIP ordering, file modes, encoding and entry dates are fixed for identical inputs. Independent macOS builds may still vary in generated PDF metadata, executable UUIDs and signatures.

The plugin icon is tracked in `Zotero/icon.png` so a standalone plugin build does not depend on Swift. The asset generator writes a preview in `Build/icon.png`. Replace the tracked icon deliberately if updating the artwork.

Preserve the bundle identifier `local.paperdesk.reader`, Zotero plugin ID `reader@paperdesk.local` and Keychain service `local.paperdesk.translation` across in-place upgrades. Changing identifiers may require a migration for user preferences, updates or key access.
