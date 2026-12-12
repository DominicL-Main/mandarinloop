#!/usr/bin/env python3
"""Generate the placeholder app icon and the semantic color assets.

Run from anywhere:  python3 scripts/make-placeholder-assets.py
Standard library only, so it works on a bare CI runner or laptop.

The colors are chosen to meet WCAG AA text contrast (4.5:1) against their own
background; the script checks that and fails if a value drifts.
"""

import json
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App" / "Assets.xcassets"

# name: (light hex on white, dark hex on #0E1116)
COLORS = {
    "Background": ("#FFFFFF", "#0E1116"),
    "Surface": ("#F4F6F9", "#171B22"),
    "TextPrimary": ("#12161C", "#F2F4F7"),
    "TextSecondary": ("#4E5766", "#A7B0BC"),
    "AccentColor": ("#B23A22", "#FF8A6B"),
    "Success": ("#1B7F3B", "#4ED08A"),
    "Warning": ("#8A5300", "#FFB454"),
    "Danger": ("#B3261E", "#FF6B5E"),
    "Tone1": ("#C62828", "#E58C8C"),
    "Tone2": ("#1B7F3B", "#7BD69B"),
    "Tone3": ("#1A5FD0", "#8AB4F8"),
    "Tone4": ("#7A3FD0", "#C4A3F5"),
    "ToneNeutral": ("#616B7A", "#B3BCC8"),
}

LIGHT_BG = "#FFFFFF"
DARK_BG = "#0E1116"
TONE_NAMES = ["Tone1", "Tone2", "Tone3", "Tone4"]


def hex_to_rgb(value):
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def rgb_to_hex(rgb):
    return "#%02X%02X%02X" % tuple(max(0, min(255, round(c))) for c in rgb)


def relative_luminance(rgb):
    channels = []
    for c in rgb:
        c = c / 255.0
        channels.append(c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4)
    r, g, b = channels
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = relative_luminance(hex_to_rgb(a)), relative_luminance(hex_to_rgb(b))
    lighter, darker = max(la, lb), min(la, lb)
    return (lighter + 0.05) / (darker + 0.05)


def components(value):
    r, g, b = hex_to_rgb(value)
    return {
        "alpha": "1.000",
        "red": "0x%02X" % r,
        "green": "0x%02X" % g,
        "blue": "0x%02X" % b,
    }


def colorset(name, light, dark):
    payload = {
        "colors": [
            {"color": {"color-space": "srgb", "components": components(light)}, "idiom": "universal"},
            {
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "color": {"color-space": "srgb", "components": components(dark)},
                "idiom": "universal",
            },
        ],
        "info": {"author": "xcode", "version": 1},
    }
    write_json(ASSETS / f"{name}.colorset" / "Contents.json", payload)


def write_json(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def write_text(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


# MARK: - PNG output (no third-party libraries)

def png_chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path, width, height, rows):
    raw = b"".join(b"\x00" + row for row in rows)
    png = b"\x89PNG\r\n\x1a\n"
    png += png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += png_chunk(b"IDAT", zlib.compress(raw, 9))
    png += png_chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def inside_rounded_rect(x, y, x0, y0, x1, y1, radius):
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = min(max(x, x0 + radius), x1 - radius)
    cy = min(max(y, y0 + radius), y1 - radius)
    return (x - cx) ** 2 + (y - cy) ** 2 <= radius * radius


def icon_rows(size=1024):
    """Dark card with four tone-coloured bars: a placeholder, not a brand."""
    top = hex_to_rgb("#101720")
    bottom = hex_to_rgb("#1D2836")
    bars = [
        (200, 470, "Tone1", 420),
        (368, 470, "Tone2", 620),
        (536, 470, "Tone3", 300),
        (704, 470, "Tone4", 520),
    ]
    bar_width = 120
    radius = 60
    bottom_y = 720

    drawn = []
    for x0, _, name, height in bars:
        rgb = hex_to_rgb(COLORS[name][1])
        drawn.append((x0, bottom_y - height, x0 + bar_width, bottom_y, radius, rgb))

    rows = []
    for y in range(size):
        t = y / (size - 1)
        bg = tuple(top[i] + (bottom[i] - top[i]) * t for i in range(3))
        row = bytearray()
        for x in range(size):
            color = bg
            for (x0, y0, x1, y1, r, rgb) in drawn:
                if inside_rounded_rect(x, y, x0, y0, x1, y1, r):
                    color = rgb
                    break
            row.extend(int(round(c)) for c in color)
        rows.append(bytes(row))
    return rows


def main():
    # App icon
    write_json(
        ASSETS / "AppIcon.appiconset" / "Contents.json",
        {
            "images": [
                {"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    write_png(ASSETS / "AppIcon.appiconset" / "icon-1024.png", 1024, 1024, icon_rows())

    # Catalog root
    write_json(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})

    # Semantic colors
    failures = []
    for name, (light, dark) in COLORS.items():
        colorset(name, light, dark)
        light_contrast = contrast(light, LIGHT_BG)
        dark_contrast = contrast(dark, DARK_BG)
        status = "ok"
        if name in TONE_NAMES or name.startswith("Text"):
            if light_contrast < 4.5 or dark_contrast < 4.5:
                status = "FAIL"
                failures.append(name)
        print(f"{name:14s} light {light} {light_contrast:4.1f}:1   dark {dark} {dark_contrast:4.1f}:1  {status}")

    if failures:
        raise SystemExit("Contrast too low for: " + ", ".join(failures))

    print("Wrote app icon and", len(COLORS), "color sets to", ASSETS)


if __name__ == "__main__":
    main()
