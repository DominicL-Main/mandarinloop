#!/usr/bin/env python3
"""Validate bundled seed content and future packs.

The app must never show wrong subtitles. This validator is the gate before a
pack can be hosted or committed: it checks references, licences, timings,
pinyin coverage, review flags and role-play destinations.

Run from the repository root:

    python3 tools/validate_content.py
    python3 tools/validate_content.py --content Resources/Seed
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

SUPPORTED_STEPS = {
    "watch", "chunkCard", "listenMatch", "toneDiscrim",
    "speakRepeat", "buildSentence", "recap",
}
SUPPORTED_MEDIA = {"video", "textCard"}
LICENSES = {"own", "cc0", "cc-by", "cc-by-sa", "licensed"}


def load(path: Path, default):
    if not path.exists():
        return default
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def is_punctuation_only(text: str) -> bool:
    if not text:
        return True
    for character in text:
        if character.isspace():
            continue
        if character.isalnum() or "\u3400" <= character <= "\u9fff":
            return False
        if character in "，。！？、；：“”‘’（）《》…—,.!?;:\"'()[]":
            continue
        return False
    return True


class Validator:
    def __init__(self, root: Path, strict: bool = False):
        self.root = root
        self.strict = strict
        self.errors: list[str] = []
        self.warnings: list[str] = []

    def error(self, message: str) -> None:
        self.errors.append(message)

    def warn(self, message: str) -> None:
        self.warnings.append(message)

    def run(self) -> None:
        lemmas = load(self.root / "lemmas_seed.json", [])
        clips = load(self.root / "clips_seed.json", [])
        lessons_file = load(self.root / "lessons_unit1.json", {})
        roleplays = load(self.root / "roleplays.json", [])
        tone_pairs = load(self.root / "tone_pairs.json", [])
        ai_defaults = load(self.root / "ai_defaults.json", {})

        if not lemmas:
            self.error("lemmas_seed.json is missing or empty")
        if not clips:
            self.error("clips_seed.json is missing or empty")

        lemma_ids = set()
        hanzi_seen = set()
        for index, lemma in enumerate(lemmas):
            where = f"lemma[{index}]"
            lemma_id = lemma.get("id")
            if not isinstance(lemma_id, int) or lemma_id <= 0:
                self.error(f"{where}: missing positive integer id")
                continue
            if lemma_id in lemma_ids:
                self.error(f"{where}: duplicate lemma id {lemma_id}")
            lemma_ids.add(lemma_id)
            hanzi = lemma.get("hanzi", "")
            if not hanzi:
                self.error(f"{where} ({lemma_id}): empty hanzi")
            if hanzi in hanzi_seen:
                self.error(f"{where}: duplicate hanzi {hanzi}")
            hanzi_seen.add(hanzi)
            for key in ("pinyin", "pinyinNum", "pos"):
                if not isinstance(lemma.get(key), str) or not lemma.get(key):
                    self.error(f"{where} ({lemma_id}): missing {key}")
            if not isinstance(lemma.get("defs"), list) or not lemma.get("defs"):
                self.error(f"{where} ({lemma_id}): empty defs")
            hsk = lemma.get("hsk")
            if not isinstance(hsk, int) or not (0 <= hsk <= 6):
                self.error(f"{where} ({lemma_id}): hsk must be 0...6")
            if lemma.get("needsReview"):
                self.error(f"{where}: needsReview must be false before publishing")

        clip_ids = set()
        line_ids = set()
        for clip_index, clip in enumerate(clips):
            where = f"clip[{clip_index}]"
            clip_id = clip.get("id")
            if not isinstance(clip_id, str) or not clip_id:
                self.error(f"{where}: missing id")
                continue
            if clip_id in clip_ids:
                self.error(f"{where}: duplicate clip id {clip_id}")
            clip_ids.add(clip_id)
            where = f"clip {clip_id}"
            for key in ("title", "topic"):
                if not clip.get(key):
                    self.error(f"{where}: missing {key}")
            if not isinstance(clip.get("level"), int) or not (1 <= clip["level"] <= 6):
                self.error(f"{where}: level must be 1...6")
            media = clip.get("media") or {}
            if media.get("kind") not in SUPPORTED_MEDIA:
                self.error(f"{where}: media.kind must be video or textCard")
            license_data = clip.get("license") or {}
            license_id = license_data.get("id", "")
            if not license_id:
                self.error(f"{where}: missing license.id")
            elif license_id not in LICENSES and not license_id.startswith("licensed:"):
                self.error(f"{where}: unsupported license.id {license_id}")
            if license_id in {"cc-by", "cc-by-sa"} and not license_data.get("attribution"):
                self.error(f"{where}: {license_id} requires attribution")
            if clip.get("needsReview"):
                self.error(f"{where}: needsReview must be false before publishing")

            lines = clip.get("lines") or []
            if not lines:
                self.error(f"{where}: has no lines")
            last_end = -1
            for line_index, line in enumerate(lines):
                line_where = f"{where} line[{line_index}]"
                line_id = line.get("id")
                if not isinstance(line_id, str) or not line_id:
                    self.error(f"{line_where}: missing id")
                    continue
                if line_id in line_ids:
                    self.error(f"{line_where}: duplicate line id {line_id}")
                line_ids.add(line_id)
                start = line.get("startMs")
                end = line.get("endMs")
                if not isinstance(start, int) or not isinstance(end, int) or end <= start:
                    self.error(f"{line_where}: invalid timings")
                elif start < last_end:
                    self.warn(f"{line_where}: overlaps or goes backwards")
                last_end = max(last_end, end if isinstance(end, int) else last_end)
                for key in ("hanzi", "hanziTrad", "pinyin", "en"):
                    if not isinstance(line.get(key), str) or not line.get(key):
                        self.error(f"{line_where}: missing {key}")
                if line.get("needsReview"):
                    self.error(f"{line_where}: needsReview must be false before publishing")

                tokens = line.get("tokens") or []
                if not tokens:
                    self.error(f"{line_where}: has no tokens")
                content_tokens = 0
                for token_index, token in enumerate(tokens):
                    token_where = f"{line_where} token[{token_index}]"
                    surface = token.get("s", "")
                    if not surface:
                        self.error(f"{token_where}: missing surface")
                    if token.get("lemma") is not None:
                        content_tokens += 1
                        if token["lemma"] not in lemma_ids:
                            self.error(f"{token_where}: unknown lemma {token['lemma']}")
                        if not token.get("p"):
                            self.error(f"{token_where}: content token has no pinyin")
                    elif surface and not is_punctuation_only(surface):
                        self.warn(f"{token_where}: non-content token {surface!r} is not punctuation")
                if content_tokens == 0:
                    self.warn(f"{line_where}: no content tokens")

            duration = clip.get("durationMs")
            if not isinstance(duration, int) or duration <= 0:
                self.warn(f"{where}: durationMs should be positive")
            elif lines and last_end > duration + 1000:
                self.warn(f"{where}: line ends after durationMs")

        # Lessons and units
        units = [lessons_file.get("unit")] if lessons_file.get("unit") else []
        lessons = lessons_file.get("lessons", [])
        unit_ids = set()
        for unit in units:
            unit_id = unit.get("id")
            if not unit_id or unit_id in unit_ids:
                self.error(f"unit: missing or duplicate id {unit_id}")
            unit_ids.add(unit_id)
        lesson_ids = set()
        for index, lesson in enumerate(lessons):
            where = f"lesson[{index}]"
            lesson_id = lesson.get("id")
            if not lesson_id or lesson_id in lesson_ids:
                self.error(f"{where}: missing or duplicate id")
            lesson_ids.add(lesson_id)
            lesson_unit = lesson.get("unitID")
            if not lesson_unit and len(units) == 1:
                lesson_unit = units[0].get("id")
            if lesson_unit not in unit_ids:
                self.error(f"{where}: unknown unitID {lesson.get('unitID')}")
            if not lesson.get("steps"):
                self.error(f"{where}: no steps")
            for step_index, step in enumerate(lesson.get("steps", [])):
                step_where = f"{where} step[{step_index}]"
                step_type = step.get("type")
                if step_type not in SUPPORTED_STEPS:
                    self.warn(f"{step_where}: unknown step type {step_type!r} will be skipped")
                if step_type == "watch" and step.get("clipId") not in clip_ids:
                    self.error(f"{step_where}: unknown clip {step.get('clipId')}")
                for lemma_id in step.get("lemmaIds", []):
                    if lemma_id not in lemma_ids:
                        self.error(f"{step_where}: unknown lemma {lemma_id}")
                if step_type == "toneDiscrim" and not any(
                    pair.get("id") == step.get("pairId") for pair in tone_pairs
                ):
                    self.error(f"{step_where}: unknown tone pair {step.get('pairId')}")

        # Role-plays
        roleplay_ids = set()
        for index, roleplay in enumerate(roleplays):
            where = f"roleplay[{index}]"
            roleplay_id = roleplay.get("id")
            if not roleplay_id or roleplay_id in roleplay_ids:
                self.error(f"{where}: missing or duplicate id")
            roleplay_ids.add(roleplay_id)
            nodes = roleplay.get("nodes") or {}
            if roleplay.get("start") not in nodes:
                self.error(f"{where}: start node does not exist")
            for node_id, node in nodes.items():
                if not (node.get("npc") or {}).get("hanzi"):
                    self.error(f"{where} node {node_id}: missing npc.hanzi")
                for expectation in node.get("expect", []):
                    if expectation.get("next") not in nodes and expectation.get("next") != "end":
                        self.error(f"{where} node {node_id}: unknown next {expectation.get('next')}")
                    if not expectation.get("accept"):
                        self.error(f"{where} node {node_id}: empty accept list")
                fallback = node.get("fallbackNext")
                if fallback and fallback not in nodes:
                    self.error(f"{where} node {node_id}: unknown fallback {fallback}")

        # Tone pairs
        pair_ids = set()
        for index, pair in enumerate(tone_pairs):
            where = f"tonePair[{index}]"
            pair_id = pair.get("id")
            if not pair_id or pair_id in pair_ids:
                self.error(f"{where}: missing or duplicate id")
            pair_ids.add(pair_id)
            if len(pair.get("items", [])) < 2:
                self.error(f"{where}: needs at least two syllables")
            for item in pair.get("items", []):
                if item.get("tone") not in (1, 2, 3, 4, 5):
                    self.error(f"{where}: item tone must be 1...5")
                if not item.get("hanzi") or not item.get("pinyin"):
                    self.error(f"{where}: item missing hanzi/pinyin")

        if not ai_defaults.get("providers"):
            self.error("ai_defaults.json: no providers")
        if not isinstance(ai_defaults.get("consentTextVersion"), int):
            self.error("ai_defaults.json: consentTextVersion must be an integer")

        print(f"lemmas: {len(lemmas)}")
        print(f"clips: {len(clips)} ({sum(1 for c in clips if (c.get('media') or {}).get('kind') == 'textCard')} text cards)")
        print(f"lines: {len(line_ids)}")
        print(f"lessons: {len(lessons)}")
        print(f"role-plays: {len(roleplays)}")
        print(f"tone pair sets: {len(tone_pairs)}")

        if self.warnings:
            print(f"warnings: {len(self.warnings)}")
            for warning in self.warnings[:30]:
                print(f"  warning: {warning}")
        if self.errors:
            print(f"ERRORS: {len(self.errors)}", file=sys.stderr)
            for error in self.errors:
                print(f"  error: {error}", file=sys.stderr)
            raise SystemExit(1)
        if self.strict and self.warnings:
            print("strict mode: warnings are errors", file=sys.stderr)
            raise SystemExit(1)
        print("OK")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--content", type=Path, default=Path(__file__).resolve().parent.parent / "Resources" / "Seed")
    parser.add_argument("--strict", action="store_true", help="fail on warnings")
    args = parser.parse_args()
    if not args.content.exists():
        print(f"content directory not found: {args.content}", file=sys.stderr)
        raise SystemExit(2)
    Validator(args.content, strict=args.strict).run()


if __name__ == "__main__":
    main()
