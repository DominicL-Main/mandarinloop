# Mandarin Loop

A free, offline-first iPhone app that teaches Mandarin through short real-life clips,
tap-to-define subtitles, spaced repetition, and speaking practice with pitch feedback.

**Core loop:** Watch → Save → Review → Speak.

- No accounts, no servers, no analytics, no paid services.
- Works offline from first launch with bundled seed content (293 lemmas, 14 text-card clips, Unit 1, 4 role-plays).
- Optional AI conversation partner is bring-your-own-key (BYOK), consent-gated, and off by default.

## Status

| Milestone | State |
|---|---|
| M0 Scaffold & CI | done — CI and unsigned IPA green |
| M1 Content & dictionary | done — CI green, seed import test passes |
| M2 Watch + onboarding | done — CI green; paging feed, token sheet, save, known %, filters, resumable onboarding |
| M3 Review | done — CI green; scheduler, undo, stats, CSV export, due badge |
| M4 Learn | done — CI green; lesson runner, all step types, Tone Lab, pinyin chart, placement |
| M5 Speak (no AI) | done — CI green; recorder, YIN pitch, DTW, shadowing, scripted role-plays |
| M6 BYOK AI | done — CI green; Keychain, three codecs, streaming client, consent gate, setup wizard |
| M7 Me, Settings, polish | done — CI green; goals, stats, downloads, export/reset, acknowledgements |
| M8 Signed release | blocked on Apple Developer credentials and App Store Connect setup |
| M9 Content pipeline | done — strict seed validation in CI; ingest, dictionary, packs, manifest |

See `docs/PROGRESS.md` for the evidence and `docs/HANDOFF.md` for the human-only
steps (Apple account, signing secrets, hosting, store answers). The app layer is
compiled by CI; this Windows build machine has no Swift/Xcode toolchain.

Last code CI run for `v0.9.3`: [49065533340](https://github.com/DominicL-Main/mandarinloop/actions/runs/49065533340) —
strict content validation passed, core tests passed, and the iOS simulator app
build plus app tests passed. The [unsigned IPA run](https://github.com/DominicL-Main/mandarinloop/actions/runs/49066275744)
also passed; the verified 2.09 MB `MandarinLoop-unsigned.ipa` is attached to the
[v0.9.3 release](https://github.com/DominicL-Main/mandarinloop/releases/tag/v0.9.3).
See [docs/RELEASE.md](docs/RELEASE.md) for the exact size and SHA-256 checksum.
Runtime behaviour on a physical iPhone still needs a human pass; see the handoff.

## Requirements

- macOS with Xcode 16 or newer (the CI runner supplies it), plus [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- Dependencies are GRDB plus first-party Apple frameworks. No other runtime package.
- iOS 17.0+, iPhone only, portrait.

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

Run the content gate (Python 3.11+, no extra packages needed):

```bash
python3 tools/validate_content.py --strict
```

## What works without a network

- All seed clips, lessons, tone pairs, role-plays and dictionary search.
- TTS, recording, pitch extraction and on-device speech recognition (when the device supports zh-CN).
- Review scheduling, streaks, daily goals, stats, export and reset.

Network is used only for an optional content host (`CONTENT_BASE_URL`) and optional
BYOK AI calls after explicit consent. With no host and no key, the app makes no
network requests.

## AI conversation

Settings → AI lets the user choose Anthropic, an OpenAI-compatible endpoint, or Google
Gemini, paste their own key, test it by listing models, and grant a versioned
data-sharing consent. The key lives in the device-only Keychain; requests go directly
from the phone to the provider. The developer never receives messages or keys. Scripted
role-plays remain the zero-setup path and work offline. The app ships no guessed
model IDs: save a key, test it, and choose a model from the provider's live list.
Provider help URLs live in `Resources/Seed/ai_defaults.json`.

## Layout

```
Packages/MandarinCore   pure Swift logic, no UIKit/SwiftUI, unit-tested
App/                    app entry point, dependency container, app shell, preferences
Platform/               persistence, media, audio, AI, notifications, network config
Features/               Onboarding, Watch, Learn, Review, Speak, Me, Settings, Dictionary
DesignSystem/           tokens, tone colours, reusable views, custom FlowLayout
Resources/Seed/          bundled seed content (JSON)
Tests/                  app-level tests
tools/                  offline content pipeline (Python, dev laptop only)
scripts/                build and CI helpers
.github/workflows/      CI, unsigned IPA, signed TestFlight release
```

## Privacy

No account, no developer server, no analytics, no ads, no CloudKit. Progress and saved
words stay in SwiftData on the device. Audio is processed on device. The privacy
manifest declares no tracking and no collected data. See the in-app Acknowledgements
and privacy notes, and `docs/HANDOFF.md` for the App Store answers that the human must
make for the optional AI feature.

## License

App code: MIT. Bundled data carries its own licences; see the in-app Acknowledgements
screen and `Resources/Seed/README.md`. CC-CEDICT-derived packs are CC BY-SA 4.0 and
must keep attribution.
