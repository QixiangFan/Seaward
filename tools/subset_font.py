#!/usr/bin/env python3
"""Subset Noto Sans SC to the characters the game uses.

The full CJK font is about 8 MB per weight, too heavy for the web build, and the
web build cannot fall back to system fonts. This keeps only the glyphs needed by
the strings in i18n/*.csv plus ASCII and common punctuation.

Run it after changing any translated text:

    python3 -m pip install fonttools
    python3 tools/subset_font.py

The source fonts are downloaded into tools/.cache/fonts on first use.
"""

import csv
import pathlib
import subprocess
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / ".cache" / "fonts"
OUT = ROOT / "fonts"
SOURCE_URL = "https://github.com/notofonts/noto-cjk/raw/main/Sans/SubsetOTF/SC/NotoSansSC-{weight}.otf"
WEIGHTS = ("Regular", "Bold")
EXTRA = "，。！？：；、“”‘’（）《》…—·～%↑↓←→　"


def collect_text() -> str:
    chars = {chr(c) for c in range(0x20, 0x7F)}
    chars.update(EXTRA)
    for path in sorted((ROOT / "i18n").glob("*.csv")):
        with path.open(encoding="utf-8", newline="") as handle:
            for row in csv.reader(handle):
                for cell in row:
                    chars.update(cell)
    chars.discard("\n")
    chars.discard("\r")
    return "".join(sorted(chars))


def main() -> int:
    CACHE.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(exist_ok=True)
    text = collect_text()
    text_file = CACHE / "subset-chars.txt"
    text_file.write_text(text, encoding="utf-8")
    for weight in WEIGHTS:
        source = CACHE / f"NotoSansSC-{weight}.otf"
        if not source.exists():
            print(f"downloading {source.name}")
            urllib.request.urlretrieve(SOURCE_URL.format(weight=weight), source)
        target = OUT / f"NotoSansSC-{weight}.subset.otf"
        subprocess.run(
            [
                sys.executable, "-m", "fontTools.subset", str(source),
                f"--text-file={text_file}",
                f"--output-file={target}",
                "--layout-features=*",
            ],
            check=True,
        )
        print(f"{target.relative_to(ROOT)}: {target.stat().st_size // 1024} KB")
    print(f"{len(text)} characters")
    return 0


if __name__ == "__main__":
    sys.exit(main())
