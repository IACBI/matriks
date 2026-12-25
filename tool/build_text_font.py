"""Rebuilds assets/fonts/Roboto-Regular.ttf, -Medium.ttf and -Bold.ttf.

Flutter web has one text font of its own, Roboto Regular, and draws every
heavier weight by smearing it. It skips that download when the app bundles a
family named Roboto, so this bundles three real weights under that name,
subset to the characters the app can show: the scripts of its interface
languages other than Chinese, and whatever else its strings and sources use.
Other platforms draw text with their own system font and never ask for this
family.

Source: the Roboto files the Flutter SDK ships (Apache License 2.0; see
assets/fonts/LICENSE-Roboto.txt).

Usage: python3 tool/build_text_font.py <flutter>/bin/cache/artifacts/material_fonts
Requires fontTools. Run it again when a test reports a missing character.
"""
import pathlib
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
STYLES = ['Regular', 'Medium', 'Bold']

# Whole scripts, so text a learner types (a search) needs no runtime download.
RANGES = [
    (0x0020, 0x007E),  # Basic Latin
    (0x00A0, 0x017F),  # Latin-1 and Latin Extended-A: Turkish, Spanish
    (0x0370, 0x03FF),  # Greek: λ
    (0x0400, 0x045F),  # Cyrillic: Russian
    (0x2010, 0x2027),  # dashes, quotation marks, bullet, ellipsis
]


def used_codepoints() -> set[int]:
    sources = [
        p for p in (ROOT / 'lib/l10n').glob('app_*.arb') if p.stem != 'app_zh'
    ]
    for folder in ('lib', 'packages/matrix_engine/lib'):
        sources += [
            p for p in (ROOT / folder).rglob('*.dart')
            if 'generated' not in p.parts
        ]
    return {
        ord(ch) for path in sources for ch in path.read_text(encoding='utf-8')
    }


def main(folder: str) -> None:
    wanted = used_codepoints()
    for start, end in RANGES:
        wanted.update(range(start, end + 1))
    for style in STYLES:
        font = TTFont(pathlib.Path(folder) / f'roboto-{style.lower()}.ttf')
        # The rest comes from MatriksSymbols and MatriksCJK.
        codepoints = sorted(wanted & font.getBestCmap().keys())
        options = subset.Options()
        options.name_IDs = ['*']
        options.layout_features = ['*']
        options.notdef_outline = True
        # A third of the file, and only the web build draws this family.
        options.hinting = False
        subsetter = subset.Subsetter(options=options)
        subsetter.populate(unicodes=codepoints)
        subsetter.subset(font)
        out = ROOT / f'assets/fonts/Roboto-{style}.ttf'
        font.save(out)
        print(f'{out.name}: {len(codepoints)} glyphs, {out.stat().st_size} bytes')


if __name__ == '__main__':
    main(sys.argv[1])
