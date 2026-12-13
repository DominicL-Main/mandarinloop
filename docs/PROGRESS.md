# Progress log

One entry per milestone. Newest first.

## M0 — Scaffold & CI

**Status:** done. CI is green on the first run.

**Done**

- Repository skeleton per the build guide: `App/`, `Platform/`, `Features/`, `DesignSystem/`,
  `Resources/Seed/`, `Packages/MandarinCore/`, `Tests/`, `scripts/`, `docs/`, `.github/workflows/`.
- `project.yml` (XcodeGen) is the only project source; `.xcodeproj` is git-ignored and generated.
- `Packages/MandarinCore`: pure Foundation models (`Lemma`, `Clip`, `ClipLine`, `Token`, `Lesson`,
  `RolePlay`, `ContentManifest`, `JSONValue`) plus `PinyinFormatter` and `TextClassifier`, with tests.
- App shell: five tabs (Watch, Learn, Review, Speak, Me) in `NavigationStack`s, `AppEnvironment`
  injected with `@Observable`, honest placeholder screens (no fake data).
- Design tokens, tone colors, semantic colors as asset-catalog color sets (light + dark, AA contrast
  checked by script), placeholder 1024×1024 app icon.
- `PrivacyInfo.xcprivacy` (no tracking, no collected data, three accessed-API reasons declared).
- Seed content: 20 hand-authored HSK-1 lemmas and one 2-line text-card clip.
- Scripts: simulator picker, unsigned IPA + verification, signing preflight, signed archive,
  TestFlight upload, placeholder asset generator.
- Workflows: `ci.yml` (core tests on Linux + app build/test on the simulator),
  `build-ipa-unsigned.yml`, `release-testflight.yml`.

**Verified facts (checked 2026-12-12)**

- Runner label `macos-26` exists (arm64, Xcode 26.x default).
- GRDB latest 7.x release is 7.12.1; `from: "7.0.0"` resolves.

**CI (first run)**

- Repository: <https://github.com/DominicL-Main/mandarinloop> (public).
- Run: <https://github.com/DominicL-Main/mandarinloop/actions/runs/49047616804> — passed.
- Job `App build and tests (iOS simulator)` on `macos-26`: XcodeGen generated the project, the app
  built and the app tests passed on the simulator. This was the first compile of the code.
- Job `MandarinCore tests (Linux)` in `swift:6.0` (Docker): `swift test` passed.
- No compile fixes were needed.

**Not verified yet / open**

- `build-ipa-unsigned.yml` has not run yet, so the unsigned `.ipa` and `verify-ipa.sh` are unproven.
- Nothing was compiled on the build machine itself (no Swift toolchain): CI is the compiler.
