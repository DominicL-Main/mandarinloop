#!/usr/bin/env python3
"""Build a dictionary pack from CC-CEDICT and an optional HSK list.

The app never downloads CC-CEDICT directly. This tool runs on a development
machine, keeps IDs append-only in `tools/lemma_ids.json`, and writes a
JSON file suitable for `build_pack.py`.

CC-CEDICT is CC BY-SA 4.0. The derived pack must keep the attribution and be
listed in the app's Acknowledgements screen.

Examples:
    python3 tools/build_dictionary.py --init-from-seed
    python3 tools/build_dictionary.py --cedict cedict_ts.u8 --hsk hsk_levels.csv \
        --out build/dictionary/lemmas.json --limit 5000
"""
from __future__ import annotations

import argparse
import csv
import gzip
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SEED = ROOT / "Resources" / "Seed" / "lemmas_seed.json"
REGISTRY = ROOT / "tools" / "lemma_ids.json"
NEW_ID_START = 100_000

CEDICT = re.compile(r"^(\S+)\s+(\S+)\s+\[([^\]]+)\]\s+/(.*)/$")


def load(path: Path, default):
    if not path.exists():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


def save(path: Path, value) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def numbered_to_marked(numbered: str) -> str:
    """Small local converter; pypinyin is used when installed."""
    try:
        from pypinyin import pinyin, Style  # type: ignore
        syllables = numbered.replace("u:", "ü").split()
        output = []
        for syllable in syllables:
            letters = re.sub(r"[0-9]", "", syllable)
            tone = next((int(ch) for ch in reversed(syllable) if ch.isdigit()), 0)
            marked = pinyin(letters, style=Style.TONE3, neutral_tone_with_five=True, errors=lambda x: x)
            if marked and marked[0]:
                output.append(marked[0][0])
            else:
                output.append(letters + (str(tone) if tone else ""))
        return " ".join(output)
    except Exception:
        return numbered


def load_hsk(path: Path | None) -> dict[str, int]:
    if not path or not path.exists():
        return {}
    levels: dict[str, int] = {}
    if path.suffix.lower() == ".json":
        data = json.loads(path.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            for level, words in data.items():
                if isinstance(words, list):
                    for word in words:
                        levels[str(word)] = int(level)
        return levels
    with path.open("r", encoding="utf-8") as handle:
        reader = csv.reader(handle)
        for row in reader:
            if len(row) >= 2:
                try:
                    levels[row[0].strip()] = int(row[1])
                except ValueError:
                    continue
    return levels


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cedict", type=Path)
    parser.add_argument("--hsk", type=Path)
    parser.add_argument("--registry", type=Path, default=REGISTRY)
    parser.add_argument("--out", type=Path, default=ROOT / "build" / "dictionary" / "lemmas.json")
    parser.add_argument("--limit", type=int, default=0)
    parser.add_argument("--init-from-seed", action="store_true", help="only copy bundled seed IDs into the registry")
    args = parser.parse_args()

    registry = load(args.registry, {"version": 1, "next_id": NEW_ID_START, "lemmas": {}})
    registry.setdefault("lemmas", {})
    registry.setdefault("next_id", NEW_ID_START)
    seed = load(SEED, [])

    if args.init_from_seed:
        for lemma in seed:
            registry["lemmas"].setdefault(lemma["hanzi"], lemma["id"])
        registry["next_id"] = max(registry["next_id"], max((lemma["id"] for lemma in seed), default=0) + 1)
        save(args.registry, registry)
        print(f"registry has {len(registry['lemmas'])} lemma IDs")
        return

    if not args.cedict:
        raise SystemExit("--cedict is required unless --init-from-seed is used")
    hsk = load_hsk(args.hsk)
    seed_by_hanzi = {lemma["hanzi"]: lemma for lemma in seed}
    entries = []
    seen: set[str] = set()
    with args.cedict.open("r", encoding="utf-8") as handle:
        for line in handle:
            if line.startswith("#") or not line.strip():
                continue
            match = CEDICT.match(line.strip())
            if not match:
                continue
            traditional, simplified, pinyin, defs = match.groups()
            if simplified in seen:
                continue
            seen.add(simplified)
            existing_id = registry["lemmas"].get(simplified)
            if existing_id is None:
                if simplified in seed_by_hanzi:
                    existing_id = seed_by_hanzi[simplified]["id"]
                else:
                    existing_id = registry["next_id"]
                    registry["next_id"] += 1
                registry["lemmas"][simplified] = existing_id
            definitions = [part.replace("/", "; ").strip() for part in defs.split("/") if part.strip()]
            if not definitions:
                continue
            entries.append({
                "id": existing_id,
                "hanzi": simplified,
                "hanziTrad": traditional,
                "pinyin": numbered_to_marked(pinyin),
                "pinyinNum": pinyin.lower(),
                "pos": "",
                "hsk": hsk.get(simplified, 0),
                "freq": len(entries) + 1,
                "defs": definitions[:4],
                "isProper": False,
                "license": "cc-by-sa",
            })
            if args.limit and len(entries) >= args.limit:
                break

    if not entries:
        raise SystemExit("no CC-CEDICT entries parsed; check the file format")
    save(args.registry, registry)
    save(args.out, entries)
    print(f"wrote {args.out} with {len(entries)} lemmas")
    print(f"registry now has {len(registry['lemmas'])} IDs (never renumber these)")


if __name__ == "__main__":
    main()
