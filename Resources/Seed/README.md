# Seed content

Bundled, offline, no network. Imported into `content.sqlite` on first launch.

| File | Contents |
|---|---|
| `lemmas_seed.json` | Hand-authored HSK-1 vocabulary starter (self-written glosses, no third-party dictionary) |
| `clips_seed.json` | Text-card clips: synchronized subtitles, token timings, pinyin and English |

## Rules

- Everything here is self-produced (`"license": { "id": "own" }`), so it ships under the app's own terms.
- Pinyin and translations were written by hand and must stay accurate. Wrong subtitles destroy trust.
- Text cards carry no media file: the Watch tab renders subtitles and plays TTS. This keeps the app
  fully usable offline and in CI before any video exists.
- Lemma IDs are append-only. Never renumber an ID that has shipped.
- The full dictionary (CC-CEDICT derived) arrives later as a content pack and must carry
  CC BY-SA attribution in the Acknowledgements screen.
