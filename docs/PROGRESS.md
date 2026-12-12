# Progress log

One entry per milestone. Newest first.

## M0 — Scaffold & CI

**Status:** code complete, waiting on the first CI run.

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

**Not verified yet / open**

- No Swift toolchain on the build machine, so nothing was compiled locally: the first CI run is the
  first compile. Expect fix-forward commits.
- The unsigned IPA artifact and `verify-ipa.sh` have not run yet.
- GitHub push blocked pending the human's answer about repository access (see HANDOFF).
