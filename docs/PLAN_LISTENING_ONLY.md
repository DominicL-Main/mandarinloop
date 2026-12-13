# Plan — listen-and-speak mode (no characters)

**Status:** phase 2 code complete; CI is pending. Watch and Review use the pinyin display helper:
pinyin token chips, the word sheet, the Watch quick check, review faces, the
source line, deck rows, the deck CSV, the dictionary sheet, saved clip rows in
Me and the JSON export. The `studyScript` environment key is set once at the
app root. Full mode keeps the stored text. Learn remains. CI is the gate; this
machine has no Swift toolchain.

**Date:** 2026-12-13

**Goal:** let a learner choose a mode that teaches Mandarin by ear and voice
without teaching or testing Chinese characters. Pinyin, tone marks, tone
colours, English meanings and every audio feature stay.

This version replaces the earlier draft that hid pinyin too. The rule is now
**no hanzi**, not **no reading**. A learner in this mode still reads pinyin.

---

## 1. The rule

> In this mode, the learner never sees a Chinese character. Pinyin with tone
> marks, tone colours, English text and audio all stay. No exercise asks the
> learner to recognise, choose, build or write a character.

That gives three clear tests for every screen and every question:

1. **No hanzi.** No simplified or traditional characters, and no
   character-set picker (it prints 汉语 and 漢語).
2. **Pinyin stays.** The tone mark is always visible. Tone colours follow the
   learner's setting and are never the only signal.
3. **No character questions.** "Which word means water?", "what does nǐ hǎo
   mean?", "put these words in order", "which tone did you hear?" are allowed.
   "Which character is this?", "tap the right character", "write it" and
   "choose simplified or traditional" are not.

Pinyin is allowed because the learner asked for it. This is a character-free
mode, not a text-free mode.

### What this means for old content

Every field that currently holds hanzi needs a pinyin path:

| Field | Used by | Pinyin source today |
|---|---|---|
| `Lemma.hanzi` | word sheet, dictionary, review | `Lemma.pinyin` — exists |
| `ClipLine.hanzi` | watch, shadowing, review source | `ClipLine.pinyin` — exists |
| `Token.surface` | tappable subtitle words | `Token.pinyin` — exists |
| `chunk.hanzi` | chunk card | `chunk.pinyin` — exists |
| `speakRepeat.text` | speak step | `speakRepeat.pinyin` — exists |
| `TonePairSyllable.hanzi` | Tone Lab | `item.pinyin` — exists |
| `PlacementItem.prompt` | placement | **missing** — add `pinyin` |
| `buildSentence.tiles` | build step | **missing** — add `pinyinTiles` |
| `ReviewCard.front` / `.back` | review, deck | resolve from lemma or line |
| `RolePlayNPC.hanzi` | role-play | `RolePlayNPC.pinyin` — exists |
| Role-play `hints` | role-play | **Chinese** — add English hints |
| `chunk.note`, `TonePair.note` | lesson and Tone Lab | **mix hanzi and pinyin** — rewrite |

If a pinyin value is missing at runtime, never fall back to hanzi. Hide the
field, or skip the step and record the skip. A blank is better than a leak.

---

## 2. Who it is for

- A learner who wants spoken Mandarin for travel, family or work and does not
  want to learn characters yet.
- A learner who finds characters slow or confusing at the start.
- A learner who is happy to read pinyin and wants full lessons, review and
  speaking practice without a character drill.

It is not for a learner who cannot read Latin letters. Pinyin is written with
Latin letters, so this mode still needs some reading. Say that in the mode
description. Do not call it "no reading".

It does not teach handwriting, stroke order or character recognition. Those stay
in the full mode.

---

## 3. Success test

The mode is done when a new learner can do all of this without seeing one
Chinese character:

1. Pick the mode during onboarding and see it again in Settings.
2. Watch a clip: pinyin words are tappable, English is available, audio plays.
3. Finish all three Unit 1 lessons, including the word-order step in pinyin.
4. Review the four card kinds the app creates: pinyin meaning, listening,
   speaking, and a pinyin cloze.
5. Take the placement test by ear and by pinyin.
6. Finish the Unit 1 checkpoint in pinyin.
7. Shadow a line and see the contours and tone scores.
8. Finish one scripted role-play by speaking.
9. Switch to full mode and back, and keep lesson, review and streak progress.
10. Kill the app and resume at the same step and card.

CI can prove parts of 1, 3, 4 and 9. The rest needs a device. See §10.

---

## 4. Entry points and switching

### Onboarding

Add the choice after the goal step and before the level step:
**"How do you want to learn?"**

- Card A: **Listen and speak** — "No characters. Pinyin, tones and audio.
  Hear it, say it."
- Card B: **Read along too** — "Characters, pinyin and tones, as today." (default)

The order matters. The flow today is goal → level → placement → display.
`PlacementItem.prompt` contains hanzi, so a learner who picks "I know some
Chinese" would read characters before reaching the choice. Put the mode first.

If the learner picks A:

- Skip the character-set picker. Keep the pinyin and tone-colour controls, and
  lock pinyin on.
- Keep the goal, level, daily time and first lesson steps. Retitle the display
  step to "Sounds and text" and drop its character-set question.
- Use the pinyin placement test (§6) once it exists. Until then, start at HSK 1
  with a note. Never show the character prompt to this learner.
- Change the first-lesson preview: show "nǐ hǎo", play it, show "hello". No
  hanzi.
- Keep `showHanzi` as stored. In this mode it is ignored and its toggle is
  hidden. Do not overwrite the value, so switching back works.
- Set `showPinyin = true` when onboarding finishes in this mode, and keep
  `showEnglish` and `toneColors` from the learner's choices.

### Settings

Settings → **Learning** gets a picker:

`Learning mode: Listen and speak · Read along too`

Footnote: "Listen and speak hides every Chinese character. Pinyin, tone marks
and English stay. You can change this at any time."

In this mode:

- Hide the **Characters** picker. It is a character choice and prints hanzi.
- Hide **Show Chinese characters**. It does nothing today.
- Force pinyin on: show the **Show pinyin** toggle on and disabled, with the
  note "Pinyin stays on in this mode." Do not change the stored value.
- Keep **Show English** and **Tone colours**.
- Keep the audio, reminder, downloads, AI and data sections.

### Switching

The mode is read at view load. Switching changes only how text is rendered, not
which cards or steps exist, so no step index or card queue needs to change.
Lesson progress stays valid. Review reloads its current card in the new script.

One exception: if a step depends on a field the current content pack lacks
(for example `pinyinTiles`), the step is skipped and recorded. See §6.

---

## 5. Screen-by-screen behaviour

| Screen | Today | Listen-and-speak mode | Size |
|---|---|---|---|
| Onboarding | Welcome and first lesson show hanzi; placement reads hanzi | Mode choice before level; pinyin first lesson; pinyin or ear placement; no character picker | M |
| Watch feed | Hanzi tokens, pinyin line, English, tap-to-define, hanzi cloze | Tappable **pinyin** word chips with tone colours, English, title, audio controls. Quick check becomes a pinyin cloze, or hides when the line has no pinyin | L |
| Word sheet | 64 pt hanzi, pinyin, gloss, examples | 40–44 pt pinyin with tone colours, English gloss, audio, examples in pinyin. No hanzi | M |
| Learn: `watch` | Hanzi, pinyin, English per line | Pinyin, English, play-all. No hanzi | S |
| Learn: `chunkCard` | 48 pt hanzi, pinyin, English, note | Pinyin 44 pt, English, cleaned note. No hanzi | S |
| Learn: `listenMatch` | Audio prompt, English options | No change. Already character-free | — |
| Learn: `toneDiscrim` | Hanzi and pinyin on each option, pinyin reveal | Pinyin with tone colours on each option and in the reveal. No hanzi | S |
| Learn: `speakRepeat` | Hanzi, pinyin, typed hanzi check, ASR transcript | Pinyin, audio, record. No hanzi, no transcript, no typed hanzi check | S |
| Learn: `buildSentence` | Hanzi tiles, hanzi answer | Show `pinyinTiles`, keep the same order check. Needs content (§7) | M |
| Learn: `recap` | English text | Unchanged | — |
| Placement | "What does 你好 mean?", English options | Play the word, show pinyin ("What does nǐ hǎo mean?"), English options | M |
| Unit checkpoint | Hanzi cloze prompt, hanzi options, hanzi feedback | Pinyin cloze prompt, pinyin options, pinyin feedback | M |
| Tone Lab | Pinyin card title and notes, hanzi and pinyin on each sound | Pinyin title, rewritten notes, pinyin sounds with tone colours. No hanzi | S |
| Pinyin chart | Pinyin and hanzi examples | Pinyin and mouth hints only. No hanzi captions | S |
| Review | Source snippet with hanzi and pinyin, hanzi front, hanzi answer | Source in pinyin and English. All four card kinds the app creates work in pinyin. Play buttons stay | L |
| Deck browser | Hanzi front and back | Pinyin word or pinyin prompt, English gloss, status and due date | M |
| Saved clips | First hanzi line | First pinyin line, English, play | S |
| Shadowing | Hanzi line, pinyin, English, picker by hanzi | Pinyin picker and line, English, contours. No hanzi | M |
| Role-play | Hanzi, pinyin, English, your own turn text, text field, ASR transcript | Pinyin and English bubbles, English hints, no transcript, no text field, mic only | L |
| AI chat | Hanzi reply, raw stream, corrections, typed input | Pinyin reply and English translation. Hide the hanzi, raw stream, raw fallback and corrections. Typed English only. No mic | M |
| Dictionary search | Placeholder invites hanzi and pinyin; rows show hanzi and pinyin | Search by pinyin or English. Rows show pinyin, gloss and play. No hanzi | M |
| Exports (CSV, JSON) | `card.front` and `card.back`, which hold hanzi | Pinyin and English strings only, same type and due fields | S |
| Me, stats, settings | Counts include every card kind; Settings shows charset and toggles | Counts unchanged (no cards are hidden). Settings as §4 | S |

Two rules for every screen:

1. **Do not hide a pinyin field with an empty replacement.** Use the pinyin
   helper. If it is empty, hide the whole line, not just the characters.
2. **Do not ask a character question.** The existing `recognize` card becomes a
   pinyin-to-meaning card. The `cloze` card becomes a pinyin cloze. The
   `buildSentence` step becomes a pinyin word-order step. None of them test
   character knowledge.

---

## 6. Architecture

### One display rule

Add to `Packages/MandarinCore`:

```swift
public enum LearningMode: String, Codable, CaseIterable, Sendable {
    case full
    case listenAndSpeak

    public var script: StudyScript {
        self == .listenAndSpeak ? .pinyin : .hanzi
    }
}

public enum StudyScript: String, Codable, Sendable {
    case hanzi
    case pinyin
}
```

Add one helper file in `MandarinCore` (Foundation only, no SwiftUI):

```swift
public enum StudyText {
    public static func word(_ lemma: Lemma, script: StudyScript, traditional: Bool = false) -> String
    public static func line(_ line: ClipLine, script: StudyScript, traditional: Bool = false) -> String
    public static func token(_ token: Token, script: StudyScript, traditional: Bool = false) -> String
    public static func note(_ note: String, script: StudyScript) -> String
}
```

- `.hanzi` returns the current values, so the full mode does not change.
- `.pinyin` returns `pinyin`, and returns `""` if the value is empty or
  contains a character. It never falls back to hanzi.
- For a note or hint, `.pinyin` hides the field when it contains hanzi. Cleaned
  content will not need that, but old packs might.

Add an `EnvironmentValues.studyScript` key in `DesignSystem`, with `.hanzi` as
the default, and set it once at the app root from `PreferencesStore`. Deep views
(`TokenFlowView`, review faces, deck rows) read it instead of each passing a new
parameter. `MandarinCore` stays free of SwiftUI.

### Watch: pinyin tokens

`TokenFlowView` gets `script`. In pinyin mode:

- Render each token's `pinyin` with `ToneColors.color(forPinyin:)`.
- Put a small space between tokens. Punctuation stays as punctuation.
- Tokens with a `lemmaID` stay tappable and open the same `WordSheet`.
- Hide the separate `TonePinyinText` line, because the chips already are the
  pinyin. Show English below.
- Accessibility label: "nǐ hǎo, hello" or "nǐ hǎo". Never the hanzi.

The `showPinyin` toggle is forced on in this mode, so the chips always render.
If a word token has no pinyin, show nothing for it; do not show its `surface`.
Punctuation keeps its mark.

### Review: the four created card kinds work

Do not filter the queue. Re-render each kind:

| Card kind | Front | Answer |
|---|---|---|
| `recognize` | `lemma.pinyin` | `lemma.gloss` plus audio |
| `listen` | audio button | `lemma.pinyin` and gloss |
| `produce` | `lemma.gloss` | `lemma.pinyin` plus audio |
| `cloze` | pinyin line with `___` | answer pinyin plus gloss |

- Build the review face from `lemmaID`, not from the stored `front`/`back`
  strings. `.back` contains hanzi for every kind. `front` does for `recognize`
  and `cloze`; `listen` is "Listen" and `produce` is the gloss. Never render
  either field in this mode.
- For the source snippet, use `line.pinyin` and `line.en`.
- Add one shared `PinyinCloze` helper in core with two entry points.
  `prompt(line:blankTokenIndex:)` replaces one token with `___`.
  `prompt(line:lemmaID:)` replaces every token with that lemma, which matches
  `UserDataStore.clozePrompt` today. Both join token pinyin with spaces and keep
  punctuation.
- `ClozeQuestion` gets a `pinyinPrompt` from the index entry point. Review
  cloze cards use the lemma entry point, so no blank index is stored and the
  `ReviewCard` schema does not change. The Unit checkpoint uses the index entry
  point with its own `tokenIndex`. The existing `prompt` stays for full mode.
- For a `cloze`, options render `lemma.pinyin` instead of `lemma.hanzi`.
- The deck browser uses the same helpers. Never print `card.back`. Its search
  matches pinyin and gloss through the lemma, not `card.front` or `card.back`.
- The Watch quick check uses `ClozeQuestion.pinyinPrompt` and `option.pinyin`.
  Hide the quick-check button when the line has no pinyin.
- Exports show the displayed strings. Change the Anki CSV and the JSON export so
  `front` and `back` hold pinyin and English, not the stored hanzi. Keep `type`
  and `due`. Pass the mode to `csv(mode:)` and `exportJSON(mode:)`. See
  `ReviewStatsView.csv` and `UserDataStore.exportJSON`.
- AI chat: never render `streamingText` or the raw `bubble.text` fallback. They
  carry raw JSON or hanzi. Show only the parsed pinyin and English.

This keeps all cards, all stats and the new-card budget unchanged. There is no
SwiftData schema change and no filtering.

### Learn

- `watch`, `chunkCard`, `toneDiscrim` and `speakRepeat` already carry pinyin.
  Render it with the helpers.
- `buildSentence` gains `pinyinTiles` in the payload, aligned by index with
  `tiles`. Render `pinyinTiles[index]` and keep the same `answer` comparison.
- If `pinyinTiles` is missing, skip the step and record the type. This needs a
  mode-aware `LessonRunner.isSupported(_:mode:)`; `LessonPlayerView` passes the
  mode to `currentStep`, `advance` and `completionRatio`. Do not render hanzi
  tiles.
- `LessonPlayerView.progressHeader` and `LearnView.lessonRow` print
  `lesson.steps.count` today. Use the supported count for the mode; otherwise
  they say "7 steps" while 6 run.
- `CheckpointQuestion` is a private struct in `UnitCheckpointView` with its own
  prompt. Build a pinyin prompt there with the shared helper, and render options
  and feedback in pinyin.
- Remove the typed answer check in `speakRepeat`. It compares typed text to
  hanzi and cannot work here. Keep "Continue without speaking".

### Placement

Extend `PlacementItem` with `pinyin` and `audioText`, and add a computed
`pinyinPrompt` such as `"What does nǐ hǎo mean?"`. Keep `prompt` for full mode.
The view shows `pinyinPrompt` and a play button speaks `audioText`. If `pinyin`
is missing, show an ear-only prompt and hide the text. Do not fall back to the
hanzi prompt.

### Role-play and AI

- Role-play NPC bubbles: pinyin and English. Your own turn: no text; show a
  "spoken" marker. Hide the ASR transcript.
- Hints: add `hintsEn` to role-play nodes. Until the content has them, hide
  hints and offer "Play the line again".
- No text field. The mode is speaking. Keep a clear "microphone unavailable"
  message and a way out.
- AI chat: show generated pinyin and the English translation. Hide
  `replyHanzi` and the correction list (it prints characters). Keep the typed
  input, change its prompt to "Write in English", and accept English only. No
  microphone exists today, so do not promise voice.
- Check that `.mandarinToLatin` keeps tone marks on a polyphonic reply. If it
  does not, hide the generated pinyin and show the English translation only.
  Never show toneless pinyin as if it had tones.

### Content guard

Add a small `CharacterFreeContent` helper for Swift tests and runtime guards.
Add the same rule to `tools/validate_content.py`; it is Python and cannot call
Swift:

- For fields this mode shows, fail if `TextClassifier.containsHanzi` is true.
- Cover `chunk.note`, `TonePair.note`, `hintsEn`, `PlacementItem.pinyin`,
  `buildSentence.pinyinTiles` and exported card strings.
- The runtime helper still hides a bad field, so a pack bug cannot leak hanzi.

---

## 7. Data, content and migration

### The preferences trap (do this first)

`UserPreferences` decodes with a plain `JSONDecoder()` and has no custom
`init(from:)`. Adding a non-optional `learningMode` makes decoding fail on every
existing install, because the stored JSON has no such key. `PreferencesStore`
then falls back to defaults. The learner silently loses goal, level, charset,
daily goal, toggles and onboarding step.

Do not ship that. Either make the field optional with a computed fallback, or
write a custom decoder that uses `decodeIfPresent` for every field. Add a test
with a checked-in old-version JSON fixture. This is the highest-risk item and it
is cheap to get right.

Also: `UserProfile` stores goal, level, charset and daily minutes. Do not add the
mode there. One source of truth: `UserPreferences`.

### Content changes

| Item | Change | Why |
|---|---|---|
| `Placement.swift` | Add `pinyin` and `audioText` to all 16 items | Placement is a reading screen today |
| `build_seed.py` | Add `pinyinTiles` to every `buildSentence` step | Tiles are hanzi today |
| `build_seed.py` | Rewrite `chunkCard.note` without hanzi | Notes print characters and pinyin |
| `build_seed.py` (tone pairs) | Rewrite notes without hanzi | Same |
| `build_seed.py` (role-plays) | Add `hintsEn` | Hints are Chinese today |
| `ToneLabView.swift` | Rewrite the third-tone note in pinyin only | It prints 你好 |
| `PinyinChartView.swift` | Hide the hanzi caption per entry | Chart is a reading aid |
| JSON Schemas | Allow `pinyinTiles` and `hintsEn` | New fields must validate |

Rules:

- Change `build_seed.py`, then regenerate. Do not hand-edit the JSON files.
- Lemma IDs stay append-only. Do not renumber.
- Bump `contentVersion` when step payloads change.
- Keep pinyin accurate. A wrong tone mark is worse than a hidden word.
- The strict validator must still pass, and the new character-free rule must
  pass on the bundled seed. Run it in `tools/validate_content.py`, not in Swift.

Pinyin is ambiguous without characters (`shì`, `shí`, `shǐ`, `shī`). That is a
real limit of this mode. The English gloss and the audio resolve most cases. Do
not add a character "just to disambiguate". If a word is unclear without
characters, use a different example sentence or add English context.

---

## 8. Audio quality, offline and failure

Audio is the core of this mode, and all of it is text-to-speech (TTS) today:
`TTSService`, `zh-CN` system voice, rate 0.38–0.48 (the default is 0.48).

- TTS prosody is not native. Tone sandhi is not guaranteed. The Tone Lab already
  states this; keep that warning.
- Some devices may lack a `zh-CN` voice, or the download may fail.
- Bluetooth latency and the silent switch can hide the audio.
- Play one line at a time on entry. Never autoplay a whole clip.

Mitigations:

- A "Test the sound" check when the mode is first picked. Play one line.
- If no `zh-CN` voice exists, explain it, link to Settings, and offer the full
  mode. Never fall back to a text-only screen.
- Default rate 0.42–0.46, slow replay 0.36.
- Check the audio session at implementation. TTS may obey the silent switch.
  If it does, set a playback category for speak actions and test that it does
  not stop the learner's music without warning.
- Do not claim native-quality audio in the store listing.

Later, optional: bundle a small set of recorded Unit 1 lines with a licence and
attribution. Out of scope here.

---

## 9. Accessibility and fallbacks

- VoiceOver: use pinyin, English and the action, never hanzi. "Play nǐ hǎo",
  "Answer: water", "Line 2 of 3". Do not let a Chinese accessibility label give
  a character answer, because characters are not taught here. Change the Tone
  Lab and pinyin chart labels, which include `item.hanzi` today, to pinyin only.
- Dynamic Type: pinyin words are shorter than hanzi blocks but a line is longer.
  Test the largest sizes; let chips wrap.
- Reduce Motion: no change.
- Mic denied: speaking steps show "Listen again" and "Continue without
  speaking". No type box, because the mode is speaking. Do not switch to a
  character prompt.
- Speech recognition unavailable: hide the transcript. Say the recording was
  kept and the check was not possible. Pitch scoring still works.
- No `zh-CN` voice: block the mode with a clear message and an exit.
- Offline: no change. No request is added.

---

## 10. Test plan

### Core tests (Linux CI, `swift test`)

- `LearningMode.script` maps to `.pinyin` only for the new mode.
- `StudyText.word`, `.line`, `.token` and `.note` return pinyin, never hanzi,
  and return empty when a pinyin value is missing or contains a character.
- `PinyinCloze.prompt(line:lemmaID:)` blanks every matching token, matching
  `UserDataStore.clozePrompt`.
- `PinyinCloze.prompt(line:blankTokenIndex:)` replaces the right token and
  keeps the spaces and tone marks.
- `PlacementItem.pinyinPrompt` is used only in this mode; `prompt` stays for
  full mode. All 16 items have a non-empty `pinyin` and `audioText`, and no
  hanzi in the pinyin prompt.
- `LessonRunner.isSupported(_:mode:)` and `completionRatio(_:state:mode:)` skip
  a `buildSentence` step with no `pinyinTiles` and record the type.

### App and content tests (iOS simulator CI)

- `UserPreferences` (app target, not core) decodes an old fixture with no
  reset, falling back to `.full` for a future mode value or a wrong type.
- `PreferencesStore` round-trips `.listenAndSpeak` and keeps the charset value.
- CSV and JSON exports contain no hanzi in this mode.
- Seed content check: `chunk.note`, tone notes, `hintsEn` and pinyin tiles
  contain no hanzi.
- A debug content audit lists every string the mode can show from the content
  models and fails on a hanzi code point. It does not inspect SwiftUI views.
- There is no UI test target in `Tests/`. Do not promise screen-level
  automation; the device pass covers rendered screens.

### Device pass (human, the only proof of audio)

On a real iPhone, with the ring/silent switch in both positions:

1. First sound plays; voice present.
2. Onboarding in this mode; no hanzi on any step.
3. One full lesson, including the pinyin word-order step.
4. One review session with the four card kinds the app creates.
5. Placement and Unit checkpoint.
6. Shadowing; mic permission, contour, tone scores.
7. Role-play by voice; mic denied and speech recognition unavailable.
8. Switch modes mid-lesson and mid-week; progress stays.
9. Export the deck as CSV and all data as JSON; no hanzi in either file.
10. Airplane mode; all of the above still works.

Record the result in `docs/PROGRESS.md`. CI is not audio evidence, and this build
machine has no device or Xcode.

---

## 11. Delivery phases and exit gates

Rough estimates for one developer. Planning numbers, not promises.

| Phase | Work | Exit gate | Est. |
|---|---|---|---|
| 0. Decide | D1–D5 accepted. Rule fixed. No code | Agreed rule and scope | done |
| 1. Shell | `LearningMode`, `StudyScript`, `StudyText`, preference migration and test, Settings picker and onboarding choice are in. The environment key moves to phase 2 | Mode survives relaunch; old fixture decodes; full mode unchanged. Internal build only | 2 days (code done) |
| 2. Watch and Review | Pinyin token chips, word sheet, review faces, pinyin cloze, source snippet, deck and saved rows, dictionary, and the `studyScript` environment key | One clip and one full review with zero hanzi | 4 days |
| 3. Learn | Step pinyin, pinyin tiles and seed update, placement, checkpoint, notes, content guard | All Unit 1 lessons and the checkpoint finish with zero hanzi | 4 days |
| 4. Speak and practice | Shadowing, role-play, Tone Lab, pinyin chart, AI chat | One shadow and one role-play by voice, zero hanzi | 3 days |
| 5. Polish and release | VoiceOver, screen audit, docs, `PROGRESS.md`, store note, device pass, auditor pass | Device checklist passed; audit gaps closed | 2 days |

Total: about 16–18 working days, without recorded audio and without new content
packs. Phase 1 started with the migration and the display rule together. Settings and
onboarding are now wired.

Phase 1 code status on 2026-12-13: `LearningMode`, `StudyScript`, `StudyText`,
the preference migration test, the Settings picker and the onboarding choice
are in. The learning screens are unchanged. CI is the gate.

Phase 2 status on 2026-12-13: the `studyScript` environment key, pinyin token
chips, the word sheet, the Watch quick check, `PinyinCloze`, review faces, the
source line, deck rows, the deck CSV, the dictionary sheet, saved clip rows in
Me and the JSON export are in. Learn, placement, Tone Lab, the pinyin chart and
Speak are not.
The pinyin and full-mode checks run in CI on the phase 2 pull request.
Pinyin mode hides any gloss, title or English line that still holds a
character, and a stale cloze card shows only the blank. The JSON export writes
the pinyin and English card text in pinyin mode and keeps the stored text in
full mode.

Do not ship a user-facing or TestFlight build before the phase 4 gate. Phases
1–3 would expose the choice while Speak still shows hanzi.

---

## 12. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Pinyin is ambiguous without characters | A learner cannot tell words apart | Audio, English context, better example sentences; never add characters as a hint |
| Hanzi leaks on a screen or in a voice label | Breaks the promise and trust | One display helper, runtime hide, seed content check, screen audit, manual sweep |
| Content pinyin is wrong | Teaches a wrong tone | Hand-check the rewritten notes, hints and placement items; strict validation; native review later |
| TTS quality or missing voice | The mode feels broken | Voice check at entry, clear failure state, slow replay, recorded audio later |
| Preferences decode failure on upgrade | Silent loss of all settings | Optional field or custom decoder, old-JSON fixture test, phase 1 |
| Role-play loses the typed fallback | A learner with no mic cannot finish | Clear mic-denied message and a way back; scripted demo on device |
| AI pinyin comes from a transform | Polyphones may show a wrong or toneless reading | Check tone marks; hide the pinyin if they drop; hide corrections; keep AI optional |
| Scope creep into "no text" or "teach characters" | Endless work or a broken promise | The rule in §1; D2 decision |
| No device test here | Audio and layout claims are unproven | Human device pass is a release gate |

---

## 13. Decisions (accepted)

Accepted on 2026-12-13. All five use the recommended answer.

| ID | Decision | Accepted answer |
|---|---|---|
| D1 | Are English meanings visible? | Yes. The mode hides characters, not English, and the UI is English |
| D2 | Is there a "show characters" reveal inside a lesson? | No. Only the Settings switch, with a short confirmation |
| D3 | Is `buildSentence` in v1? | Yes, with pinyin tiles, in phase 3. Skipping it would leave a hole in every Unit 1 lesson |
| D4 | Is AI chat in this mode? | Yes, with pinyin and English, typed English only, no voice. Character corrections stay hidden |
| D5 | Mode name | "Listen and speak", with the line "No characters. Pinyin and tones stay." |

A mode with no pinyin or no English is a different project. Do not mix the rules.

---

## 14. Out of scope

- Teaching characters at any point in this mode: flashcards, stroke order,
  handwriting, character-set choice.
- A text-free or audio-only mode. This mode reads pinyin.
- Recorded native audio, video packs and new content beyond the field updates.
- A separate app, account or paywall.
- Localisation of the new strings. New strings go into
  `Resources/Localizable.xcstrings`.
- Changing the AI provider flow or adding a microphone to AI chat.

---

## 15. Definition of done

- [ ] The rule in §1 is unchanged and enforced by one display helper.
- [x] Onboarding and Settings both set and show the mode.
- [x] An old preferences file decodes with no reset (test).
- [ ] Pinyin with tone marks is visible wherever a word or line appears.
- [ ] No hanzi on any screen or in any export in this mode, including
      onboarding, placement, Review source lines, Tone Lab, the pinyin chart,
      search, the deck, the Watch quick check and CSV/JSON export.
- [ ] Every card kind the app creates works in pinyin; the queue is not filtered.
- [ ] Every Unit 1 step runs, including the pinyin word-order step.
- [ ] Placement and the Unit checkpoint run without characters.
- [ ] No character question is asked anywhere.
- [ ] Mic-denied and no-voice paths are clear and never fall back to characters.
- [ ] Core, app and content tests pass in CI.
- [ ] Device pass recorded in `docs/PROGRESS.md`.
- [ ] Store and privacy text do not overclaim.
