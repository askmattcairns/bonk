# Bonk

Personal macOS menu-bar app + CLI for accounting for a working day and capturing Thoughts. Spec: `docs/SPEC.md`. Domain terms: `GLOSSARY.md`.

## Build & test

Project layout: `project.yml` (XcodeGen spec, source of truth), `App/` (menu-bar app target `Bonk`), `CLI/` (command-line target `bonk-cli`, product `bonk`), `Packages/BonkCore/` (domain logic and markdown format, no UI). Never hand-edit `Bonk.xcodeproj` or `App/Info.plist`; they are generated and gitignored. Edit `project.yml` and regenerate.

```sh
# Domain tests (Swift Testing, no app); run from repo root
swift test --package-path Packages/BonkCore

# Generate the Xcode project (after any project.yml or file-layout change)
xcodegen generate

# Build the menu-bar app and the CLI
xcodebuild -project Bonk.xcodeproj -scheme Bonk -destination 'platform=macOS' -derivedDataPath build/DerivedData build
xcodebuild -project Bonk.xcodeproj -scheme bonk-cli -destination 'platform=macOS' -derivedDataPath build/DerivedData build

# Run
open build/DerivedData/Build/Products/Debug/Bonk.app
build/DerivedData/Build/Products/Debug/bonk --version
```

- Install and packaging: `scripts/install.sh` (Release build into `/Applications` and `~/.local/bin`) and `scripts/make-dmg.sh` (`build/Bonk-<version>.dmg`). See `README.md`. The installed copy opens at login, so quit it before running a Debug build.
- Domain logic goes in `BonkCore`, built test-first with Swift Testing. The app and the CLI go through its facade, `DataFolder`.
- The app is menu-bar only (`LSUIElement`), so it has no Dock icon; quit it from its menu.

## Agent skills

### Issue tracker

GitHub Issues on askmattcairns/bonk via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five roles (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at repo root. See `docs/agents/domain.md`.
