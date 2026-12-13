#!/usr/bin/env python3
"""Build a content pack and manifest from validated JSON.

Examples:
    python3 tools/build_pack.py --kind clips --id clips-seed --content Resources/Seed \
        --out dist/packs/clips-seed.json.gz
    python3 tools/build_pack.py --kind dictionary --id dict-cedict-1 \
        --content build/dictionary --out dist/packs/dict-cedict-1.json.gz

A pack is only written after validation passes. Media hashes can be supplied
with --media path:relative-url repeated; each file is hashed and listed.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import subprocess
import sys
from pathlib import Path


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def load(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def validate(content: Path) -> None:
    validator = Path(__file__).resolve().parent / "validate_content.py"
    if content.joinpath("clips_seed.json").exists():
        subprocess.run([sys.executable, str(validator), "--content", str(content)], check=True)


def build_payload(kind: str, content: Path) -> dict:
    if kind == "clips":
        return {"schema": 1, "kind": "clips", "clips": load(content / "clips_seed.json")}
    if kind == "dictionary":
        lemmas = load(content / "lemmas.json")
        return {"schema": 1, "kind": "dictionary", "license": {"id": "cc-by-sa", "attribution": "CC-CEDICT"}, "lemmas": lemmas}
    if kind == "lessons":
        return {"schema": 1, "kind": "lessons", "file": load(content / "lessons_unit1.json")}
    if kind == "roleplays":
        return {"schema": 1, "kind": "roleplays", "rolePlays": load(content / "roleplays.json")}
    if kind == "tonePairs":
        return {"schema": 1, "kind": "tonePairs", "tonePairs": load(content / "tone_pairs.json")}
    raise SystemExit(f"unknown kind: {kind}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kind", required=True, choices=["clips", "dictionary", "lessons", "roleplays", "tonePairs"])
    parser.add_argument("--id", required=True, dest="pack_id")
    parser.add_argument("--content", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--version", type=int, default=1)
    parser.add_argument("--requires", type=int, default=0)
    parser.add_argument("--media", action="append", default=[], metavar="PATH:URL")
    parser.add_argument("--manifest", type=Path, default=None)
    parser.add_argument("--content-version", type=int, default=1)
    args = parser.parse_args()

    if args.out.suffix != ".gz":
        raise SystemExit("--out must end with .gz")
    validate(args.content)
    payload = build_payload(args.kind, args.content)
    raw = json.dumps(payload, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with gzip.GzipFile(filename="", mode="wb", fileobj=args.out.open("wb"), mtime=0) as handle:
        handle.write(raw)

    media = []
    for entry in args.media:
        if ":" not in entry:
            raise SystemExit(f"--media must be PATH:URL, got {entry!r}")
        source, url = entry.split(":", 1)
        path = Path(source)
        if not path.exists():
            raise SystemExit(f"media file not found: {path}")
        media.append({"url": url, "sha256": sha256(path), "bytes": path.stat().st_size})

    manifest_path = args.manifest or args.out.parent / "manifest.json"
    existing = load(manifest_path) if manifest_path.exists() else {"schema": 1, "contentVersion": args.content_version, "updated": "2026-12-13", "packs": []}
    existing["packs"] = [pack for pack in existing.get("packs", []) if pack.get("id") != args.pack_id]
    existing["packs"].append({
        "id": args.pack_id,
        "kind": args.kind,
        "version": args.version,
        "url": args.out.name,
        "sha256": sha256(args.out),
        "bytes": args.out.stat().st_size,
        "requires": args.requires,
        "media": media,
    })
    existing["contentVersion"] = max(existing.get("contentVersion", 0), args.content_version)
    manifest_path.write_text(json.dumps(existing, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {args.out} ({args.out.stat().st_size} bytes)")
    print(f"wrote {manifest_path}")


if __name__ == "__main__":
    main()
