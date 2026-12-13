# Progress log

One entry per milestone. Newest first.

## Current verification — 2026-12-13

- CI run [49065533340](https://github.com/DominicL-Main/mandarinloop/actions/runs/49065533340)
  passed on commit `5693fa7`. `MandarinCore tests (Linux)` passed strict seed
  validation and `swift test`. `App build and tests (iOS simulator)` passed:
  XcodeGen generated the project, the app compiled, and the app tests ran on the
  simulator.
- The app test suite includes a seed content import test: it loads the bundled
  293 lemmas and 14 clips, imports into a temporary GRDB database and checks
  that `nihao` finds 你好.
- Unsigned IPA run [49066275744](https://github.com/DominicL-Main/mandarinloop/actions/runs/49066275744)
  passed on commit `5693fa7`. The archive, verification script and upload all
  succeeded. The asset is `MandarinLoop-unsigned.ipa` (2.09 MB) on the
  [v0.9.3 release](https://github.com/DominicL-Main/mandarinloop/releases/tag/v0.9.3).
  Verification covered `Info.plist`, the app binary, `Assets.car`,
  `PrivacyInfo.xcprivacy`, all six seed JSON files and the AI defaults. The
  exact byte count and SHA-256 are in [RELEASE.md](RELEASE.md).
- No device run has happened. CI success is compile-and-simulator evidence, not
  proof of microphone, ASR or voice behaviour on hardware.

## M9 — Content pipeline

**Status:** implemented.

- `tools/validate_content.py` is the publishing gate: unique IDs, lemma
  references, token pinyin, timings, licences, `needsReview` flags, lesson
  references, role-play destinations and tone values. CI runs it with
  `--strict` on every push.
- `tools/ingest_clip.py`: ffmpeg transcode (720×1280 H.264, fast-start), word
  timestamps, jieba segmentation, pypinyin with an explicit polyphone table,
  seed lemma mapping, 100 Hz reference F0, draft output with `needsReview`.
- `tools/build_dictionary.py`: CC-CEDICT parser, HSK enrichment, append-only
  `tools/lemma_ids.json` registry, CC BY-SA attribution retained.
- `tools/build_pack.py`: deterministic gzip, SHA-256, media hashing and
  `manifest.json` generation.
- JSON Schemas for clip, lesson, role-play and manifest; `tools/README.md`.
- Bundled seed validates strictly: 293 lemmas, 14 clips, 56 lines, 3 lessons,
  4 role-plays, 21 tone sets.

## M8 — Signed release

**Status:** blocked on the human (Apple Developer Program, App Store Connect and
the GitHub secrets in `docs/HANDOFF.md`). The unsigned IPA workflow exists and
passed in M0. No signed build was attempted because there are no credentials in
this environment.

## M7 — Me, Settings, downloads and accessibility

**Status:** implemented; simulator run pending.

- Me: streak, daily goal ring, words known, estimated HSK, weekly summary,
  achievements, saved clips, settings and acknowledgements.
- Settings: character set, pinyin/subtitle toggles, tone colours, level, daily
  goal, speed, local reminders, downloads, AI, JSON export, delete learning data.
- Downloads: cache limit, clear cache, verified video downloads, honest empty
  state because the seed has no video media.
- Empty/error states, Dynamic Type-friendly text styles, 44 pt controls, tone
  colours never the only signal, VoiceOver labels on tokens and controls.
- Localisation catalog exists at `Resources/Localizable.xcstrings`.

## M6 — BYOK AI

**Status:** implemented; no request has been sent to a real provider from a
device.

- Three pure codecs (Anthropic, OpenAI-compatible, Gemini), recorded SSE
  fixtures and tests for streaming, usage and errors.
- `ProviderClient` streams with URLSession and calls `AIConsentPolicy` before
  building a request; consent is enforced below the UI.
- Keychain: generic password, `WhenUnlockedThisDeviceOnly`, no iCloud sync.
  Key values are never logged or written to SwiftData/UserDefaults.
- Setup wizard: provider, key, test-by-listing-models, model choice, versioned
  consent, daily token cap, delete key.
- AI chat uses `PromptBuilder`, local pinyin generation, a 20-turn cap and
  recoverable error messages. `ReplyValidator` checks the unknown-word fraction;
  an over-hard reply is retried once with the first reply in context. A reply that
  still exceeds the limit gets an above-your-level warning. Scripted role-plays
  remain the default offline path.

## M5 — Speak without AI

**Status:** implemented; microphone, on-device ASR and voice quality are
unverified on hardware.

- Recorder writes a short CAF take, runs the pure YIN tracker and removes the
  temporary file after use.
- Shadowing: native/reference contour, overlaid learner contour, DTW contour and
  timing scores, per-syllable tone verdicts, clear mic-denied state.
- Scripted role-plays: fuzzy lemma-set matching, hints, typed or spoken input,
  offline, no key.
- `SpeechRecognizerService` requires on-device zh-CN support and never falls
  back to server recognition. Simulator/no-mic paths are guarded.

## M4 — Learn

**Status:** implemented; lesson resume and all steps are exercised only through
compilation so far.

- Unit 1 path with unlocked/completed states and today's lesson.
- `LessonRunner` state persisted after each step; unknown step types are skipped
  and logged in state.
- Seven step views: watch, chunk card, listen-match, tone discrimination,
  speak-repeat, build-sentence, recap.
- Unit checkpoint after all Unit 1 lessons: five bundled cloze questions, a score,
  and missed words added to the review deck.
- Tone Lab (21 pairs), pinyin chart with mouth-position notes, ten-question
  adaptive placement test.

## M3 — Review

**Status:** implemented.

- `SimpleScheduler` (SM-2 style) behind the `Scheduler` protocol; four ratings
  with next-interval previews, undo, session summary. The daily new-card budget
  persists per calendar day and the due badge respects it.
- Card source lines, TTS for listening cards, due badge, browse/suspend/delete,
  Anki-compatible CSV via `ShareLink`.
- Stats: retention, deck size, streak, 14-day Swift Charts forecast.
- Ratings append `ReviewLogEntry`; card state is updated in the same transaction.

## M2 — Watch and onboarding

**Status:** implemented; no device scroll-performance test yet.

- Paging vertical feed with one owner `AVPlayer`; text-card clips work without
  media and use synchronized TTS lines.
- Tap-token `WordSheet`, tone colours plus diacritics, add-to-deck, I-know-this,
  save clip, known %, source attribution, speed and replay.
- `FeedRanker` filtering by level/topic/saved; dictionary search from Watch.
- Every fourth clip shows a quick-check button; it opens a skippable cloze built
  from the clip's first line and never blocks the feed.
- Resumable six-step onboarding (welcome, goal, level/placement, display, daily
  time, first lesson); notification permission is requested only after the
  first lesson. Microphone is requested only when a speaking action is tapped.

## M1 — Content and dictionary

**Status:** core and app import test verified in CI.

- `MandarinCore` models, `PinyinFormatter` and a large pinyin test suite
  (including `lüè`, `nǚ`, `liú`, `guì`, neutral tones, apostrophes).
- Seed content: 293 lemmas, 14 text-card clips, 56 subtitle lines, Unit 1 with
  3 lessons, 4 role-plays and 21 tone-pair sets. Generated by
  `tools/build_seed.py`; strict validation passes.
- GRDB content database with FTS5-trigram attempt, `LIKE` fallback and toneless
  pinyin search. `nihao` finds 你好 without a network or third-party dictionary.
- Content import is versioned and idempotent; a failed import leaves seed search
  working.
- Core tests passed in CI run 49059357011 (`MandarinCore tests (Linux)`).

## M0 — Scaffold and CI

**Status:** done. CI passed in run 49047616804; the unsigned IPA workflow passed
in run 49055384491.

- Repository skeleton, `project.yml`, pure Swift package, five-tab shell, design
  tokens, placeholder icon, privacy manifest, scripts, three workflows,
  `.gitignore`, README and HANDOFF.
- The macOS runner generated the project, built the app and ran app tests.
- No compile fixes were needed for the shell.

## Verification notes

- The build machine has no Swift, Xcode, `gh` or Docker. CI is the compiler.
- The app has not been run by a human on a device yet. All runtime behaviour
  claims above are implementation claims, not device observation.
- No secrets, API keys, certificates or model/provider tokens are committed.
- No video is bundled. The app is complete offline with text cards and TTS.
