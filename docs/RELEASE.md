# Release record — v0.9.3

This is the authoritative record for the latest verified build. If a number
here differs from another document, use this file.

## Source

- Code tag: `v0.9.3`
- Code commit: `5693fa7` — "Add the unit checkpoint and production review cards"
- Documentation commit: `511ef80` and later docs-only commits. The tag points
  at the code commit; documentation changes after the tag do not change the app.

## Verification

| Check | Result |
|---|---|
| Core and app CI run [49065533340](https://github.com/DominicL-Main/mandarinloop/actions/runs/49065533340) | passed |
| Strict seed validation in that run | passed |
| `swift test` in that run | passed |
| XcodeGen, app build and app tests on the simulator | passed |
| Unsigned IPA run [49066275744](https://github.com/DominicL-Main/mandarinloop/actions/runs/49066275744) | passed |
| Archive, `verify-ipa.sh` and artifact upload | passed |
| Release asset attached | yes |

The app test suite includes a seed import test: it loads the bundled 293 lemmas
and 14 clips into a temporary GRDB database and checks that `nihao` finds 你好.

## Artifact

- Release: [v0.9.3](https://github.com/DominicL-Main/mandarinloop/releases/tag/v0.9.3)
- File: `MandarinLoop-unsigned.ipa`
- Exact size: 2,187,772 bytes (GitHub shows 2.09 MB)
- SHA-256:
  `e3fca7cf06747b6dae159269f0ed60db643d66b03c29a6eb777bf32d6b25c2e2`

The archive contains `Info.plist`, the app binary, `Assets.car`,
`PrivacyInfo.xcprivacy`, and all six seed JSON files: lemmas, clips, lessons,
role-plays, tone pairs and AI defaults. The checksum above was computed from
the downloaded release asset.

The IPA is unsigned. It cannot be installed as-is. A sideloading tool must
re-sign it with a personal Apple ID. Free Apple IDs normally expire apps after
7 days. That is a test path, not distribution.

## Not verified

- No physical iPhone run. Microphone input, on-device zh-CN speech recognition,
  voice quality, scroll performance and accessibility at large text sizes still
  need a human device pass.
- No live AI provider call. Codec fixtures and the consent gate are tested, but
  no key was used.
- No signed IPA or TestFlight upload. This needs an Apple Developer account and
  the secrets in `docs/HANDOFF.md`.
