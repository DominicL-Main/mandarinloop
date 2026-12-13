#!/usr/bin/env python3
"""Turn one raw clip into a draft clip JSON.

This is a development-laptop tool. It is never imported by the app and never
runs in CI. It transcribes with word timestamps, segments with jieba, adds
pinyin, maps words to stable lemma IDs and (optionally) extracts a reference
pitch contour.

The output is a DRAFT: `needsReview` is true on the clip and on every line.
`validate_content.py` rejects it until a human fixes the transcription,
translation and pinyin and removes the flags.

Example:
    python3 tools/ingest_clip.py --input raw/order-noodles.mov \
        --id clip_0100 --title "Ordering noodles" --level 1 --topic food \
        --out build/clips/clip_0100.json --media-url media/clip_0100.mp4
"""
from __future__ import annotations

import argparse
import json
import math
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEED = ROOT / "Resources" / "Seed" / "lemmas_seed.json"

POLYPHONE_OVERRIDES = {
    "行": "xíng",
    "了": "le",
    "的": "de",
    "得": "de",
    "着": "zhe",
    "还": "hái",
    "为": "wèi",
    "重": "zhòng",
    "长": "cháng",
}


def run(command: list[str]) -> None:
    print("+", " ".join(command))
    subprocess.run(command, check=True)


def load_seed() -> dict[str, int]:
    if not SEED.exists():
        return {}
    lemmas = json.loads(SEED.read_text(encoding="utf-8"))
    return {lemma["hanzi"]: lemma["id"] for lemma in lemmas}


def marked_pinyin(text: str) -> str:
    try:
        from pypinyin import Style, pinyin  # type: ignore
    except ImportError as error:
        raise SystemExit("pypinyin is required: pip install -r tools/requirements.txt") from error
    result = pinyin(text, style=Style.TONE, neutral_tone_with_five=False, errors=lambda value: value)
    syllables = []
    for item in result:
        syllable = item[0] if item else ""
        for hanzi, tone in POLYPHONE_OVERRIDES.items():
            if hanzi in text and syllable == hanzi:
                syllable = tone
        syllables.append(syllable)
    return " ".join(syllables)


def segments_from_whisper(media: Path, model_size: str) -> list[dict]:
    try:
        from faster_whisper import WhisperModel  # type: ignore
    except ImportError as error:
        raise SystemExit("faster-whisper is required unless --transcript is supplied") from error
    model = WhisperModel(model_size, device="auto", compute_type="int8")
    segments, _info = model.transcribe(str(media), language="zh", word_timestamps=True, vad_filter=True)
    output = []
    for segment in segments:
        words = []
        for word in segment.words or []:
            words.append({"text": word.word, "start": word.start, "end": word.end})
        output.append({
            "start": segment.start,
            "end": segment.end,
            "text": segment.text.strip(),
            "words": words,
        })
    return output


def transcript_from_file(path: Path) -> list[dict]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, list):
        raise SystemExit("--transcript must be a JSON array of lines")
    return data


def tokenize(text: str, start_ms: int, end_ms: int) -> list[dict]:
    try:
        import jieba  # type: ignore
    except ImportError as error:
        raise SystemExit("jieba is required: pip install -r tools/requirements.txt") from error
    words = [word for word in jieba.cut(text, cut_all=False) if word.strip()]
    if not words:
        return []
    span = max(1, end_ms - start_ms)
    total = sum(max(1, len(word)) for word in words)
    cursor = start_ms
    tokens = []
    for word in words:
        share = max(1, len(word)) / total
        duration = max(40, int(span * share))
        token_end = min(end_ms, cursor + duration)
        tokens.append({
            "s": word,
            "st": word,
            "p": marked_pinyin(word) if re.search(r"[\u3400-\u9fff]", word) else "",
            "lemma": None,
            "t": cursor,
            "e": token_end,
        })
        cursor = token_end
    if tokens:
        tokens[-1]["e"] = end_ms
    return tokens


def extract_f0(media: Path, max_seconds: float = 45.0) -> list[float] | None:
    """Semitone contour at 100 Hz relative to the speaker's median F0."""
    try:
        import librosa  # type: ignore
        import numpy as np  # type: ignore
    except ImportError:
        print("warning: librosa/numpy not installed; refF0 omitted", file=sys.stderr)
        return None
    try:
        with tempfile.TemporaryDirectory() as directory:
            wav = Path(directory) / "audio.wav"
            run([
                "ffmpeg", "-y", "-i", str(media), "-vn", "-ac", "1",
                "-ar", "22050", "-t", str(max_seconds), str(wav),
            ])
            samples, sample_rate = librosa.load(wav, sr=22050, mono=True)
        f0, voiced_flag, _ = librosa.pyin(
            samples,
            fmin=librosa.note_to_hz("C2"),
            fmax=librosa.note_to_hz("C7"),
            sr=sample_rate,
            frame_length=2048,
            hop_length=int(sample_rate * 0.01),
        )
        values = np.asarray(f0, dtype=float)
        voiced = values[np.isfinite(values) & (values > 0)]
        if voiced.size < 10:
            return None
        reference = float(np.median(voiced))
        semitones = np.full(values.shape, np.nan)
        mask = np.isfinite(values) & (values > 0)
        semitones[mask] = 12 * np.log2(values[mask] / reference)
        # 100 Hz is already the hop; interpolate unvoiced holes up to 8 frames.
        for index in range(1, len(semitones) - 1):
            if not np.isfinite(semitones[index]) and np.isfinite(semitones[index - 1]):
                following = index
                while following < len(semitones) and not np.isfinite(semitones[following]):
                    following += 1
                if following < len(semitones) and following - index <= 8:
                    left = semitones[index - 1]
                    right = semitones[following]
                    for offset in range(index, following):
                        fraction = (offset - index + 1) / (following - index + 1)
                        semitones[offset] = left + (right - left) * fraction
        return [round(float(value), 3) for value in semitones if math.isfinite(value)]
    except Exception as error:
        print(f"warning: reference F0 extraction failed: {error}", file=sys.stderr)
        return None


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--id", required=True)
    parser.add_argument("--title", required=True)
    parser.add_argument("--level", type=int, default=1)
    parser.add_argument("--topic", default="daily")
    parser.add_argument("--creator", default="Self-produced")
    parser.add_argument("--license", default="own")
    parser.add_argument("--attribution", default="")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--transcript", type=Path, help="JSON array of reviewed/draft lines")
    parser.add_argument("--media-url", default=None)
    parser.add_argument("--model", default="small")
    parser.add_argument("--skip-transcode", action="store_true")
    parser.add_argument("--no-f0", action="store_true")
    args = parser.parse_args()

    if args.level < 1 or args.level > 6:
        raise SystemExit("--level must be 1...6")
    if not args.input.exists():
        raise SystemExit(f"input not found: {args.input}")
    if args.license in {"cc-by", "cc-by-sa"} and not args.attribution:
        raise SystemExit("that licence requires --attribution")

    with tempfile.TemporaryDirectory() as directory:
        media = Path(directory) / f"{args.id}.mp4"
        if args.skip_transcode:
            media = args.input
        else:
            run([
                "ffmpeg", "-y", "-i", str(args.input),
                "-vf", "scale=720:1280:force_original_aspect_ratio=decrease,pad=720:1280:(ow-iw)/2:(oh-ih)/2",
                "-c:v", "libx264", "-profile:v", "main", "-preset", "slow", "-crf", "28",
                "-maxrate", "1000k", "-bufsize", "2000k", "-pix_fmt", "yuv420p",
                "-movflags", "+faststart", "-c:a", "aac", "-b:a", "64k", str(media),
            ])

        lines_source = transcript_from_file(args.transcript) if args.transcript else segments_from_whisper(media, args.model)
        if not lines_source:
            raise SystemExit("transcription produced no lines")

        seed = load_seed()
        lines = []
        for index, segment in enumerate(lines_source):
            text = segment.get("text", "").strip()
            if not text:
                continue
            start_ms = int(round(float(segment.get("start", 0)) * 1000))
            end_ms = int(round(float(segment.get("end", 0)) * 1000))
            if end_ms <= start_ms:
                end_ms = start_ms + 1000
            tokens = tokenize(text, start_ms, end_ms)
            for token in tokens:
                if token["s"] in seed:
                    token["lemma"] = seed[token["s"]]
            line_id = f"{args.id}_l{index + 1}"
            lines.append({
                "id": line_id,
                "idx": index,
                "startMs": start_ms,
                "endMs": end_ms,
                "hanzi": text,
                "hanziTrad": text,
                "pinyin": marked_pinyin(text),
                "en": segment.get("en", ""),
                "tokens": tokens,
                "refF0": None if args.no_f0 else extract_f0(media),
                "needsReview": True,
            })

        if not lines:
            raise SystemExit("no non-empty lines")

        clip = {
            "id": args.id,
            "version": 1,
            "title": args.title,
            "level": args.level,
            "topic": args.topic,
            "durationMs": max(line["endMs"] for line in lines),
            "media": {
                "kind": "video",
                "url": args.media_url,
                "sha256": None,
                "bytes": media.stat().st_size,
            },
            "creator": args.creator,
            "license": {"id": args.license, "attribution": args.attribution},
            "lines": lines,
            "quiz": [],
            "isSeed": False,
            "needsReview": True,
        }
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(clip, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"wrote draft {args.out}")
        print("DRAFT: fix pinyin, translations and timings, set needsReview false, then run validate_content.py")
        if not args.media_url:
            print("note: no --media-url; add it before packaging")


if __name__ == "__main__":
    main()
