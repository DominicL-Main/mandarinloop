# Mandarin Loop

A free, offline-first iPhone app that teaches Mandarin through short real-speech video clips,
tap-to-define subtitles, spaced repetition, and speaking practice with tone feedback.

**Core loop:** Watch → Save → Review → Speak.

- No accounts, no servers, no analytics, no paid services.
- Works offline from first launch with bundled seed content.
- Optional AI conversation partner is bring-your-own-key (BYOK) and consent-gated.

## Status

| Milestone | State |
|---|---|
| M0 Scaffold & CI | in progress |
| M1 Content & dictionary | not started |
| M2 Watch + onboarding | not started |
| M3 Review | not started |
| M4 Learn | not started |
| M5 Speak (no AI) | not started |
| M6 BYOK AI | not started |
| M7 Me, Settings, polish | not started |
| M8 Signed release | blocked on Apple credentials |
| M9 Content hosting | not started |

See `docs/PROGRESS.md` for the log and `docs/HANDOFF.md` for what only a human can do.

## Requirements

- macOS with Xcode 16 or newer (the CI runner supplies it), plus [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- No other tooling: dependencies are GRDB plus first-party Apple frameworks.

## Build

```bash
brew install xcodegen
xcodegen generate          # creates MandarinLoop.xcodeproj from project.yml
open MandarinLoop.xcodeproj
```

The `.xcodeproj` is generated and ignored by git. `project.yml` is the source of truth.

Run the pure-logic tests (any OS with Swift):

```bash
swift test --package-path Packages/MandarinCore
```

## Layout

```
Packages/MandarinCore   pure Swift logic, no UIKit/SwiftUI, unit-tested
App/                    app entry point, app shell, config
Platform/               iOS implementations (persistence, media, audio, AI, net)
Features/               one folder per screen area
DesignSystem/           design tokens, colors, reusable views
Resources/Seed/         bundled seed content (JSON)
Tests/                  app-level tests
tools/                  offline content pipeline (Python, dev laptop only)
scripts/                build and CI helpers
.github/workflows/      CI, unsigned IPA, signed TestFlight release
```

## License

App code: MIT. Bundled data carries its own licenses; see the in-app Acknowledgements
screen and `Resources/Seed/README.md`.
