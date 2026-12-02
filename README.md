# Bonk

A macOS menu-bar app and CLI for accounting for a working day and capturing Thoughts. See [docs/SPEC.md](docs/SPEC.md) for what it does and [GLOSSARY.md](GLOSSARY.md) for its terms.

Bonk lives in the menu bar (brain icon) and has no Dock icon. Quit it from its menu.

## Requirements

- macOS 15 or later (Intel or Apple Silicon)
- To build from source: Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Install from source

```sh
scripts/install.sh
```

This builds Release copies of the app and the CLI, then:

- quits Bonk if it's running and moves any existing `/Applications/Bonk.app` to the Trash
- installs `Bonk.app` into `/Applications` and opens it
- installs the `bonk` CLI into `~/.local/bin` (set `BONK_CLI_DIR` to use another folder; it warns if the folder isn't on your `PATH`)

Run it again after pulling changes to update. Bonk turns on launch at login the first time it runs; you can change that in Settings.

## Make a DMG

```sh
scripts/make-dmg.sh
```

This writes `build/Bonk-<version>.dmg` (the version is `MARKETING_VERSION` in `project.yml`). It holds a universal `Bonk.app`, a link to `/Applications`, and the `bonk` CLI.

The app is ad-hoc signed, not signed with a Developer ID or notarized, so it's fine for your own Macs but Gatekeeper will block it the first time on a Mac it was downloaded or copied to.

### Installing from the DMG

1. Open the DMG and drag **Bonk** onto **Applications**.
2. Open Bonk. macOS refuses the first time, saying it can't verify the developer. Go to **System Settings → Privacy & Security**, scroll to the message about Bonk, and click **Open Anyway**. Or clear the quarantine flag from a terminal:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Bonk.app
   ```

3. Optional: install the CLI.

   ```sh
   mkdir -p ~/.local/bin
   cp "/Volumes/Bonk <version>/bonk" ~/.local/bin/
   xattr -d com.apple.quarantine ~/.local/bin/bonk 2>/dev/null
   bonk --version
   ```

## Build for development

```sh
xcodegen generate   # after any project.yml or file-layout change
xcodebuild -project Bonk.xcodeproj -scheme Bonk -destination 'platform=macOS' -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/Bonk.app
```

Quit the installed Bonk first, or you'll have two running. `Bonk.xcodeproj` and `App/Info.plist` are generated from `project.yml`; don't edit them by hand.

Domain tests:

```sh
swift test --package-path Packages/BonkCore
```

## Uninstall

Quit Bonk from its menu, then delete `/Applications/Bonk.app` and `~/.local/bin/bonk`. Your data stays in the data folder (default `iCloud Drive/Bonk/`).
