# Content pipeline

Development-laptop tools. They are **not** installed in the app, run in CI, or
shipped. The app only reads the validated JSON/SQLite that comes from here.

## Install

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r tools/requirements.txt
```

`ffmpeg` must be on `PATH` for transcoding and F0 extraction.

## Validate everything

```bash
python3 tools/validate_content.py
```

The validator checks:

- unique lemma, clip and line IDs;
- every content token points at a real lemma;
- pinyin and English are present, timings are positive and ordered;
- every clip has a licence and attribution where the licence requires it;
- no `needsReview` flags remain;
- lessons only reference existing clips, lemmas and tone pairs;
- role-play destinations exist;
- tone-pair particles use tones 1–5.

It prints counts and exits non-zero on errors. `--strict` also fails warnings.
Add this command to a pre-commit hook or run it before hosting a pack.

## Add one video clip

```bash
python3 tools/ingest_clip.py \
  --input raw/order-noodles.mov \
  --id clip_0100 --title "Ordering noodles" --level 1 --topic food \
  --license own --creator "Self-produced" \
  --out build/clips/clip_0100.json \
  --media-url media/clip_0100.mp4
```

The script:

1. transcodes to a 720×1280 H.264 MP4 with fast-start (≈1 Mbps);
2. transcribes Mandarin with word timestamps (faster-whisper);
3. segments with jieba, adds pinyin (pypinyin + an explicit polyphone table);
4. maps words to lemma IDs from the seed registry;
5. extracts a 100 Hz semitone `refF0` contour when librosa is installed;
6. writes a **draft** with `needsReview: true`.

A human must then fix the transcription, translation and pinyin, add the clip’s
`en` translations, remove every `needsReview`, and run the validator. Never
publish a draft.

## Dictionary pack (CC-CEDICT)

```bash
python3 tools/build_dictionary.py --init-from-seed
python3 tools/build_dictionary.py \
  --cedict cedict_ts.u8 --hsk hsk_levels.csv --limit 5000 \
  --out build/dictionary/lemmas.json
```

- IDs are append-only. `tools/lemma_ids.json` is the registry; commit it.
- CC-CEDICT is **CC BY-SA 4.0**. The derived pack inherits that licence and
  must be attributed in the app’s Acknowledgements screen.
- Do not commit upstream CC-CEDICT files; download them at build time or keep
  them outside the repository.

## Build a pack and manifest

```bash
python3 tools/build_pack.py \
  --kind clips --id clips-seed-1 --content Resources/Seed \
  --out dist/packs/clips-seed-1.json.gz \
  --content-version 2
```

The output is gzipped deterministically (`mtime=0`), hashed with SHA-256, and
added to `dist/packs/manifest.json`. Upload the pack, its media and the manifest
to any static host, then set `contentBaseURLString` in
`Platform/Net/AppConfig.swift` and rebuild the app.

The app verifies SHA-256 before using a pack. If the host is down, the bundled
seed remains available; there is no fallback to a developer server because there
is no developer server.

## Seed content

The bundled seed is reproducible with:

```bash
python3 tools/build_seed.py
python3 tools/validate_content.py
```

Never hand-edit generated seed JSON without also changing `build_seed.py`.
