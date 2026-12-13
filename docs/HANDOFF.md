# Handoff — what only you (the human) can do

Everything in this repo builds and runs without the steps below **except**
signed distribution and the optional AI feature. The app is fully usable
offline with seed content and no key.

## 0. Do this first: rotate any token pasted in chat

GitHub tokens have appeared in this build conversation. Treat them as
compromised:

- Revoke them: GitHub → Settings → Developer settings → Personal access tokens → Revoke.
- Create a new **fine-grained** token for this one repository only, expiry 30–90 days,
  with *Contents: read/write*, *Workflows: read/write*, *Actions: read*, *Metadata: read*.
- Give the agent the token through `GH_TOKEN`, never in chat, a file, or a commit.

## 1. Repository and CI

- [x] Public repository: <https://github.com/DominicL-Main/mandarinloop>.
- [x] `ci.yml` runs on push: strict seed validation, core tests on Linux, app
      build and app tests on `macos-26`.
- [ ] Keep the repository public for free macOS runner minutes. On a private repo,
      macOS minutes are billed at 10× and the allowance is small.
- [ ] Read the latest CI run before a release. Do not trust an old green badge.

## 2. Run the app yourself

There is no Xcode on the build machine. On a Mac:

```bash
brew install xcodegen
xcodegen generate
open MandarinLoop.xcodeproj
```

Choose an iPhone simulator or a signed personal device, then:

1. Finish onboarding and check the first lesson.
2. Watch a text-card clip, tap a token, add it to the deck.
3. Review it with all four ratings and undo one.
4. Complete Unit 1 and check the app resumes after a kill.
5. Record shadowing on a real device, including the microphone-denied path.
6. Try a scripted role-play with typed and spoken input.
7. Open Settings → AI and confirm no request is possible without a key and
   consent. Use your own low-limit key for a test.
8. Confirm no analytics or unexpected network requests appear in a proxy.

Record what worked and what did not in `docs/PROGRESS.md`.

## 3. Apple Developer Program ($99/year)

- [ ] Enroll: <https://developer.apple.com/programs/enroll/>.
- [ ] Register an **explicit** Bundle ID with no capabilities (v1 needs no entitlements).
- [ ] Create the app record in App Store Connect with that Bundle ID.
- [ ] Users and Access → Integrations → App Store Connect API → create a team key with
      **App Manager**. Record Key ID and Issuer ID; download the `.p8` once.
- [ ] Team ID is under Membership details.
- [ ] *(manual signing only)* Apple Distribution certificate `.p12` and an App Store
      provisioning profile for the Bundle ID.

## 4. GitHub variables and secrets (you run these; never commit values)

```bash
gh variable set BUNDLE_ID     --repo OWNER/REPO --body "com.yourname.mandarinloop"
gh variable set APPLE_TEAM_ID --repo OWNER/REPO --body "ABCDE12345"
gh variable set PROFILE_NAME  --repo OWNER/REPO --body "MandarinLoop AppStore"   # manual mode only

# API mode
gh secret set ASC_KEY_ID     --repo OWNER/REPO --body "ABC123XYZ"
gh secret set ASC_ISSUER_ID  --repo OWNER/REPO --body "00000000-0000-0000-0000-000000000000"
base64 -i AuthKey_ABC123XYZ.p8 | gh secret set ASC_KEY_P8_BASE64 --repo OWNER/REPO

# Manual mode only
base64 -i dist.p12 | gh secret set P12_BASE64 --repo OWNER/REPO
gh secret set P12_PASSWORD      --repo OWNER/REPO
gh secret set KEYCHAIN_PASSWORD --repo OWNER/REPO --body "$(openssl rand -base64 24)"
base64 -i profile.mobileprovision | gh secret set PROFILE_BASE64 --repo OWNER/REPO
```

- [ ] Create a GitHub **Environment** named `production` with required reviewers,
      so signed releases need manual approval.

## 5. Workflows

| Workflow | How to run | Output |
|---|---|---|
| `ci.yml` | automatic on push/PR | strict content validation, core tests, simulator app build/tests |
| `build-ipa-unsigned.yml` | `gh workflow run build-ipa-unsigned.yml` or a `v*` tag | unsigned `.ipa` artifact |
| `release-testflight.yml` | `gh workflow run release-testflight.yml -f marketing_version=1.0.0 -f signing_mode=api -f upload=true` | signed `.ipa` + TestFlight upload |

Download artifacts from Actions → run → Artifacts. They expire (7/14/30 days).
The current verified unsigned build is on the
[v0.9.3 release](https://github.com/DominicL-Main/mandarinloop/releases/tag/v0.9.3):
`MandarinLoop-unsigned.ipa` (2.09 MB / 2,187,772 bytes). Check its SHA-256
against [RELEASE.md](RELEASE.md) before installing. It is not installable as-is;
sideloading tools re-sign it with a personal Apple ID. Free IDs typically expire
apps after 7 days. That is a test stop-gap, not distribution.

**Before the first signed upload**, confirm:

- The bundle ID and App Store Connect record match.
- Build numbers strictly increase. `github.run_number` does; if a higher number
  was ever uploaded, add a `BUILD_OFFSET` variable.
- The app icon, privacy manifest, all seed JSON and usage strings are present.
  `scripts/verify-ipa.sh` checks the archive.
- Apple's current minimum Xcode/SDK for uploads and the current
  `altool`/Transporter path (the workflow notes both).

## 6. App Store answers that are yours to make

- **App Privacy labels.** Base app: no data collected, no tracking. The app has
  no developer server, analytics, ads or accounts. If BYOK AI is enabled by the
  user, the app sends typed/transcribed text to a provider the user chose with
  the user's own key. Disclose this in the privacy policy and answer the
  questionnaire consistently; Apple's guidance on third-party AI processing may
  require an entry. This is your decision and your legal review.
- **Age rating.** Generative-AI conversation can affect the rating. Answer honestly.
- **Review notes.** The app is fully usable without a key or account. If review
  needs to try AI, put a low-limit test key in the review notes only — never in
  the repo.
- **Privacy policy and support URLs** are required. Host a static page describing
  local data, optional content downloads (IP visible to the static host), local
  microphone processing and optional BYOK AI. Appendix C of the build guide has
  a starting outline.
- **Consent text** is versioned in `Resources/Seed/ai_defaults.json` and enforced
  by `AIConsentPolicy`. Bump `consentTextVersion` whenever the wording changes.

## 7. Content hosting (optional)

- [ ] Host `manifest.json`, packs and media on a static host (Cloudflare R2/Pages,
      GitHub Pages, or Apple-hosted Background Assets if you accept its constraints).
- [ ] Put the HTTPS base URL in `Platform/Net/AppConfig.swift`
      (`contentBaseURLString`). Empty means seed-only and zero content requests.
- [ ] Build packs with `tools/build_pack.py`; upload the gzip, media and manifest.
- [ ] Packs must carry a licence and attribution. CC-CEDICT is CC BY-SA 4.0; the
      derived dictionary inherits it and must stay in Acknowledgements.
- [ ] A host outage must leave the app on bundled seed. Test it by pointing at a
      dead host and confirming the feed still works.

## 8. Open `[VERIFY]` items

- [ ] Apple's current minimum SDK/Xcode for App Store uploads.
- [ ] Current App Review Guidelines §5.1.2 wording on third-party AI data sharing.
- [ ] Privacy-manifest required-reason codes (`CA92.1`, `C617.1`, `E174.1`) against
      Apple's current list.
- [ ] `xcrun altool --upload-app` in the chosen Xcode; else use Transporter or fastlane.
- [ ] On-device `SFSpeechRecognizer` supports zh-CN on the minimum iOS/devices.
      If it does not, the app disables ASR-dependent checks; pitch scoring still works.
- [ ] Provider docs: current Anthropic `anthropic-version`, OpenAI parameter names
      (`max_tokens` vs `max_completion_tokens`), Gemini endpoints and header, free-tier
      terms. The app ships no model IDs; users pick from the provider's live list
      after a key test. Put verified recommended IDs in `Resources/Seed/ai_defaults.json`
      only after checking them against the provider.
- [ ] swift-fsrs package name, tag and licence if you choose to swap `SimpleScheduler`.
- [ ] Every dataset licence used by a real pack (CC-CEDICT, Tatoeba, Common Voice).

## 9. Known limitations right now

- The app has never been run on a physical iPhone from this build environment.
  CI compiles it and runs app unit tests in the simulator, but scroll performance,
  voice quality, microphone permission dialogs and on-device zh-CN ASR need a human.
- Seed media is text cards only. Video download and playback paths compile but
  have no bundled video to exercise.
- The AI path has no live provider test here: no key, no consent, and no network
  from the build environment. Codec fixtures and the consent gate are unit-tested.
- Signed TestFlight upload is blocked on the secrets above.
- Content packs are not hosted; `CONTENT_BASE_URL` is empty by design.
- `SimpleScheduler` is used, not FSRS. FSRS is optional later and must not be
  hand-rolled.
