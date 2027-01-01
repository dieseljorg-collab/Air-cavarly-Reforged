#!/usr/bin/env python3
"""Compress the model textures for phone GPUs (ETC2; S3TC on a PC).

A texture that Godot extracts from a glTF is imported "lossless": the phone unpacks it to four
bytes a pixel (21 MB for one 2048 px map) and reads all of that for every pixel it draws.
VRAM compression keeps it at half a byte or a byte a pixel on the GPU. The editor switches a
texture over by itself when it is used in 3D, but only when somebody opens it in the editor,
which a headless build never does.

Sets compress/mode=2 in every texture under models/ and textures/soldiers/, normal maps marked as such, and caps
normal / roughness maps at 1024 px (the colour maps keep their size). Safe to run again; the
APK build runs it so newly added models are covered:
    python3 tools/perf/phone_textures.py [--check]
"""
import re
import sys
from pathlib import Path

# Smaller files are colour palettes (a few pixels a colour): nothing to save, and block
# compression would bleed one colour into the next.
TINY = 4096
ROOT = Path(__file__).resolve().parents[2]


def fixed(text: str, name: str) -> str:
    def put(key: str, value: int) -> None:
        nonlocal text
        text = re.sub(rf"(?m)^{re.escape(key)}=.*$", f"{key}={value}", text)

    low = name.lower()
    normal = "normal" in low
    put("compress/mode", 2)
    put("mipmaps/generate", "true")
    if normal:
        put("compress/normal_map", 1)
    if normal or "metallicroughness" in low or "specular" in low:
        put("process/size_limit", 1024)
    return text


def main() -> int:
    check = "--check" in sys.argv[1:]
    changed = []
    for f in sorted([*(ROOT / "models").rglob("*.import"), *(ROOT / "textures/soldiers").rglob("*.import")]):
        text = f.read_text()
        if 'importer="texture"' not in text:
            continue
        if (f.parent / f.stem).stat().st_size < TINY:
            continue
        new = fixed(text, f.name)
        if new != text:
            changed.append(f.name)
            if not check:
                f.write_text(new)
    print(f"{len(changed)} model textures {'need' if check else 'set to'} phone compression")
    return 1 if check and changed else 0


if __name__ == "__main__":
    sys.exit(main())
