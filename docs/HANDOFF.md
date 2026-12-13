# Handoff — what only you (the human) can do

Everything in this repo builds and runs without these steps. They are needed for a signed
release, an App Store listing, and hosting content later.

## 0. Do this first: rotate the token you pasted in chat

A GitHub personal access token was pasted into the build conversation. Treat it as compromised:

- Revoke it: GitHub → Settings → Developer settings → Personal access tokens → Revoke.
- Create a new **fine-grained** token for this one repository only, expiry 30–90 days, with:
  *Contents: read/write*, *Workflows: read/write* (needed to push `.github/workflows`),
  *Actions: read*, *Metadata: read*. Add *Secrets*/*Variables* only if you want the agent to set them —
  recommended: you set them yourself.
- Give the token to the agent through your environment (`GH_TOKEN`), never in chat or in a file.

A second token was pasted in chat on 2026-12-13 as well; revoke that one too.

## 1. Repository

- [x] Create an empty repository: <https://github.com/DominicL-Main/mandarinloop> (public).
- [x] Push `main`. `scripts/push-to-github.sh` creates the repo with the API and pushes.
- [ ] `Settings → Actions → General`: allow Actions (the default already lets `ci.yml` run).

## 2. Apple Developer Program ($99/year)

- [ ] Enroll: <https://developer.apple.com/programs/enroll/>
- [ ] Register an **explicit** Bundle ID, no capabilities (v1 needs no entitlements).
- [ ] Create the app record in App Store Connect with that Bundle ID.
- [ ] Users and Access → Integrations → App Store Connect API → create a team key with the
      **App Manager** role. Record Key ID and Issuer ID, and download the `.p8` (only once).
- [ ] Team ID is under Membership details.
- [ ] *(manual signing mode only)* Apple Distribution certificate exported as `.p12`, and an
      App Store provisioning profile for the Bundle ID.

## 3. GitHub variables and secrets (you run these; never commit values)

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

- [ ] Create an Environment named `production` with required reviewers, so signed releases need approval.

## 4. Workflows

| Workflow | How to run | Output |
|---|---|---|
| `ci.yml` | automatic on push/PR to `main` | core tests + simulator build/test |
| `build-ipa-unsigned.yml` | `gh workflow run build-ipa-unsigned.yml` (or a `v*` tag) | unsigned `.ipa` artifact |
| `release-testflight.yml` | `gh workflow run release-testflight.yml -f marketing_version=1.0.0 -f signing_mode=api -f upload=true` | signed `.ipa` + TestFlight upload |

Download artifacts: Actions → pick the run → Artifacts. Artifacts expire (7/14/30 days).

An unsigned IPA cannot be installed as-is. Sideloading tools re-sign it with a personal Apple ID;
free IDs typically expire the app after 7 days. That is a test stop-gap, not distribution.

## 5. App Store answers that are yours to make

- **App Privacy labels.** Suggested, accurate starting point: *Data not collected* for the base app,
  because nothing reaches a developer server and there are no analytics. If you ship BYOK AI, the
  app sends the user's text to a provider the user chooses with the user's own key: disclose this
  in the privacy policy and answer the questionnaire consistently (Apple's own guidance on
  third-party AI processing may require an entry — decide and document it).
- **Age rating.** The generative-AI conversation feature can affect the rating. Answer honestly.
- **Review notes.** Say the app is fully usable with no key and no account. If reviewers should try
  AI chat, supply a low-limit test key in the review notes — never in the repo.
- **Privacy policy URL and support URL** are required.

## 6. Content hosting (optional, later)

- [ ] Host `manifest.json`, packs and media on any static host (Cloudflare R2/Pages, GitHub Pages).
- [ ] Put the base URL in `Platform/Net/AppConfig.swift` (`contentBaseURLString`).
      Empty means: bundled seed only, zero network calls.
- [ ] Packs must carry a licence and attribution. CC-CEDICT is CC BY-SA 4.0: the derived dictionary
      pack inherits that licence and must be listed in Acknowledgements.

## 7. Open `[VERIFY]` items

- [ ] Apple's current minimum SDK/Xcode for App Store uploads (checked at release time).
- [ ] Current text of App Review Guidelines §5.1.2(i) on third-party AI data sharing.
- [ ] Privacy-manifest required-reason codes (`CA92.1`, `C617.1`, `E174.1`) against Apple's list.
- [ ] `xcrun altool --upload-app` still works in the chosen Xcode; else switch to Transporter.
- [ ] On-device `SFSpeechRecognizer` supports zh-CN on your minimum iOS version.
- [ ] swift-fsrs package name, latest tag and licence (only needed to swap the scheduler).

## 8. Known limitations right now

- Five tabs are placeholders; only the shell, design system, seed data and pinyin logic exist.
- The app has never been compiled on this machine (no Swift toolchain). CI is the compiler.
- No video content yet: seed clips are text cards, played with TTS.
