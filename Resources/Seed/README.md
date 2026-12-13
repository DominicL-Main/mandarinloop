# Seed content

Bundled, offline, no network. Imported into `content.sqlite` on first launch and
available on a fresh install with no downloads.

| File | Contents |
|---|---|
| `lemmas_seed.json` | 293 self-authored HSK-1 starter lemmas (IDs 1001+, append-only) |
| `clips_seed.json` | 14 text-card clips, 56 lines, synchronized tokens, pinyin and English |
| `lessons_unit1.json` | Unit 1, 3 lessons, all seven step types |
| `roleplays.json` | 4 scripted role-plays, no AI required |
| `tone_pairs.json` | 21 minimal-pair and tone-combination sets |
| `ai_defaults.json` | Per-provider model defaults, console/help links and consent version |

## Rules

- Everything here is self-produced (`"license": { "id": "own" }`), so it ships under the app's own terms.
- Pinyin and translations were written by hand and must stay accurate. Wrong subtitles destroy trust.
- Text cards carry no media file: the Watch tab renders subtitles and plays TTS. This keeps the app
  fully usable offline and in CI before any video exists.
- Lemma IDs are append-only. Never renumber an ID that has shipped. `tools/lemma_ids.json` is the registry.
- The full dictionary (CC-CEDICT derived) arrives later as a content pack and must carry
  CC BY-SA attribution in the Acknowledgements screen.

## Regenerate and validate

```bash
python3 tools/build_seed.py
python3 tools/validate_content.py --strict
```

`build_seed.py` is the source of truth. Do not hand-edit these JSON files without
changing the generator. The validator runs in CI on every push.
