#!/usr/bin/env python3
"""Builds HIVE Highway (HIVECombat/Media/HIVEHighway.ttf), the house font of HIVE Combat, from free original
sources only.

Sources, both checked by their sha256 before anything is built:
  tools/fonts/blue-highway/Blue Highway Bd.otf  Blue Highway Bold 5.002 by Raymond Larabie (Typodermic), CC0 1.0,
                                                from Typodermic's own archive (tools/fonts/blue-highway/README.md)
  HIVECombat/Media/Overpass-Bold.ttf            Overpass Bold 4.000 as the addon ships it, SIL OFL 1.1

What is made of them:
  - Blue Highway's own glyphs, advances, kerning and substitutions. Its CFF outlines become TrueType ones
    (cu2qu, at most MAX_ERR units off the cubic curve; contours turned clockwise as TrueType draws them).
  - The scale: its capitals 0.70 em high, as Overpass Bold's (1400 of 2000), so that a size asked of
    either font gives letters of one height. Blue Highway's capitals are 718 units high: the em becomes
    round(718 / 0.70) = 1026 units (0.6998 em), and every outline, advance, kerning value and metric keeps
    its units, so they stay consistent with each other and nothing is rounded twice.
  - The characters Overpass Bold has and Blue Highway has not (Cyrillic, the rest of Latin Extended-A,
    Latin Extended-B and Additional, more punctuation and signs): Overpass's outlines, components
    resolved, scaled by 718 / 1400 to the same capital height, their advances with them. Control
    characters and the Private Use Area stay out: they mean nothing across two fonts.
  - The line: Blue Highway's own ascender and descender (960 and -240, its hhea and win values, no gap),
    the same in hhea, OS/2 typo (USE_TYPO_METRICS) and OS/2 win, so every client reads one line height.
  - Kerning: Blue Highway's own GPOS pairs, kept, and the same pairs flattened into a 'kern' table,
    because the game reads pair kerning from 'kern' only (tools/amount_fonts.py).
  - Names: family "HIVE Highway", where it comes from and its licences (CC0 for Blue Highway's part,
    the SIL Open Font License 1.1 for the whole, because of Overpass's glyphs). Overpass reserves no name.

The figures stand from the baseline to the capital height (0..718, round ones -10..728), the line from -240 to
960: the figures' middle is the line's within a unit, so UI.FigureDrop is 0 for this font (UI.lua).

Building again gives the same bytes (no time of its own, a fixed order), and
tools/package.py holds the shipped file to that. The bytes depend on the fontTools version: FONTTOOLS_VERSION is the
one the shipped file was built with, and every byte comparison first checks that it is the one installed
(fonttools_mismatch()), so an update says so instead of "not what tools/house_font.py builds". To move to another
fontTools: build again with it, commit the font and set FONTTOOLS_VERSION to that version.

usage: python3 -I tools/house_font.py            write HIVECombat/Media/HIVEHighway.ttf
       python3 -I tools/house_font.py --check    exit 1 unless the shipped file is what this builds
       python3 -I tools/house_font.py --out PATH
"""
import argparse
import functools
import hashlib
import io
import logging
import os
import shutil
import subprocess
import sys

import fontTools
from fontTools.fontBuilder import buildCmapSubTable
from fontTools.misc.roundTools import otRound
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables._k_e_r_n import KernTable_format_0

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "tools", "fonts", "blue-highway", "Blue Highway Bd.otf")
SOURCE_SHA256 = "a5be69737776727b3c5d239c77686a6387b3aea001e7232a50100d5d53e972f7"
OVERPASS = os.path.join(ROOT, "HIVECombat", "Media", "Overpass-Bold.ttf")
OVERPASS_SHA256 = "623f1f421fecc29095d76b3aa472c409e1b0b5db70ef2b3ba4b699546ce3d4af"
TARGET = os.path.join(ROOT, "HIVECombat", "Media", "HIVEHighway.ttf")
TIMER = os.path.join(ROOT, "HIVECombat", "Media", "HIVETimer.ttf")

FAMILY = "HIVE Highway"
VERSION = "1.001"
CAP = 0.70            # capital height in em, as Overpass Bold's
MAX_ERR = 1.0         # cu2qu: furthest a quadratic curve may lie from the cubic, in font units
BUILT = 3878582400    # head.created/modified: 2026-11-27 00:00 UTC in seconds since 1904, fixed for the same bytes
EPOCH = BUILT - 2082844800   # same instant as Unix time for deterministic ttfautohint timestamps
TTFAUTOHINT_VERSION = "0.6.1"   # ttfautohint-py pinned version for reproducible TrueType hinting

COPYRIGHT = ("Blue Highway Bold by Raymond Larabie (Typodermic), dedicated to the public domain under CC0 1.0. "
             "Glyphs from Overpass Bold: Copyright 2021 The Overpass Project Authors "
             "(https://github.com/RedHatOfficial/Overpass).")
DESCRIPTION = ("The house font of the World of Warcraft addon HIVE Combat: Blue Highway Bold as TrueType, its "
               "capitals 0.70 em high, with the characters it does not have (Cyrillic among them) from Overpass "
               "Bold at the same capital height. Built by tools/house_font.py from the unchanged originals.")
LICENSE = ("Blue Highway Bold is dedicated to the public domain under CC0 1.0 "
           "(https://creativecommons.org/publicdomain/zero/1.0/). This Font Software as a whole holds glyphs of "
           "Overpass and is licensed under the SIL Open Font License, Version 1.1. This license is available with "
           "a FAQ at: https://openfontlicense.org")
LICENSE_URL = "https://openfontlicense.org"
DESIGNER = "Raymond Larabie (Blue Highway); Delve Withrington, Dave Bailey, Thomas Jockin (Overpass)"
FORBIDDEN = ("expressway", "ellesmere", "eui")   # in no name of the font, in any case
FONTTOOLS_VERSION = "4.69.1"   # the fontTools HIVEHighway.ttf was built with: other versions give other bytes


def fonttools_mismatch(installed=None):
    """None if the installed fontTools (or installed, to try) is the pinned one, else what to do about it. Asked before
    every byte comparison with the shipped file (tools/package.py, --check)."""
    installed = fontTools.version if installed is None else installed
    if installed == FONTTOOLS_VERSION:
        return None
    return ("fontTools %s installed, %s pinned: install %s (pip install fonttools==%s) or rebuild and commit the font"
            % (installed, FONTTOOLS_VERSION, FONTTOOLS_VERSION, FONTTOOLS_VERSION))


def sha256(path):
    with open(path, "rb") as handle:
        return hashlib.sha256(handle.read()).hexdigest()


def taken(cp):
    """Whether a codepoint of Overpass's may be added: no control character, nothing of the Private Use Area."""
    return not (cp < 0x20 or 0x7F <= cp <= 0x9F or 0xE000 <= cp <= 0xF8FF or 0xF0000 <= cp)


def flat_kerning(font):
    """Blue Highway's GPOS pair kerning as (left, right) -> value. Its one lookup has two subtables: pairs by
    glyph, then pairs by class; a pair the first does not name falls through to the second, as in a shaper."""
    pairs = {}
    order = font.getGlyphOrder()
    for lookup in font["GPOS"].table.LookupList.Lookup:
        assert lookup.LookupType == 2, "Blue Highway's GPOS is pair kerning only"
        for sub in lookup.SubTable:
            if sub.Format == 1:
                for left, pair_set in zip(sub.Coverage.glyphs, sub.PairSet):
                    for record in pair_set.PairValueRecord:
                        value = record.Value1.XAdvance if record.Value1 else 0
                        pairs.setdefault((left, record.SecondGlyph), value)
            else:
                classes = {}
                for name in order:
                    classes.setdefault(sub.ClassDef2.classDefs.get(name, 0), []).append(name)
                for left in sub.Coverage.glyphs:
                    row = sub.Class1Record[sub.ClassDef1.classDefs.get(left, 0)]
                    for index, record in enumerate(row.Class2Record):
                        value = record.Value1.XAdvance if record.Value1 else 0
                        if value:
                            for right in classes.get(index, ()):
                                pairs.setdefault((left, right), value)
    return {pair: value for pair, value in pairs.items() if value}


def quadratic(glyph_set, name):
    pen = TTGlyphPen(None)
    glyph_set[name].draw(Cu2QuPen(pen, MAX_ERR, reverse_direction=True))
    return pen.glyph()


def scaled(glyph_set, name, scale):
    record = DecomposingRecordingPen(glyph_set)
    glyph_set[name].draw(record)
    pen = TTGlyphPen(None)
    record.replay(TransformPen(pen, (scale, 0, 0, scale, 0, 0)))
    return pen.glyph()


def set_names(font):
    name = newTable("name")
    name.names = []
    records = {
        0: COPYRIGHT,
        1: FAMILY,
        2: "Regular",
        3: "%s %s" % (FAMILY, VERSION),
        4: FAMILY,
        5: "Version %s; built by tools/house_font.py from Blue Highway Bold 5.002 and Overpass Bold 4.000" % VERSION,
        6: FAMILY.replace(" ", "") + "-Regular",
        8: "HIVE Combat",
        9: DESIGNER,
        10: DESCRIPTION,
        13: LICENSE,
        14: LICENSE_URL,
    }
    for name_id, text in sorted(records.items()):
        lowered = text.lower()
        assert not any(word in lowered for word in FORBIDDEN), (name_id, text)
        name.setName(text, name_id, 3, 1, 0x409)
    font["name"] = name


def build(source=SOURCE, overpass=OVERPASS):
    """The font, as bytes."""
    for path, digest in ((source, SOURCE_SHA256), (overpass, OVERPASS_SHA256)):
        if sha256(path) != digest:
            raise SystemExit("not the source this font is built from: %s (sha256 %s)" % (path, sha256(path)))
    # Blue Highway's head holds an odd creation time that fontTools reads as Unix time and says so; it is replaced.
    logging.getLogger("fontTools.ttLib.tables._h_e_a_d").setLevel(logging.ERROR)
    font = TTFont(source, recalcTimestamp=False)
    other = TTFont(overpass)
    os2 = font["OS/2"]
    cap = os2.sCapHeight
    upm = otRound(cap / CAP)
    scale = cap / other["OS/2"].sCapHeight

    # Blue Highway's own glyphs as TrueType outlines, in its own order.
    order = list(font.getGlyphOrder())
    cubic = font.getGlyphSet()
    glyf = newTable("glyf")
    glyf.glyphOrder = order
    glyf.glyphs = {name: quadratic(cubic, name) for name in order}
    kerning = flat_kerning(font)
    del font["CFF "]
    if "DSIG" in font:
        del font["DSIG"]
    font.sfntVersion = "\x00\x01\x00\x00"   # TrueType outlines, no longer "OTTO"

    # Overpass's characters that Blue Highway does not have, by codepoint; a glyph two codepoints share is taken once.
    mapping = dict(font.getBestCmap())
    hmtx = font["hmtx"].metrics
    other_cmap, other_set, other_hmtx = other.getBestCmap(), other.getGlyphSet(), other["hmtx"].metrics
    added = {}
    for cp in sorted(other_cmap):
        if cp in mapping or not taken(cp):
            continue
        source_name = other_cmap[cp]
        if source_name not in added:
            new = source_name
            while new in glyf.glyphs:
                new += ".op"
            glyf.glyphs[new] = scaled(other_set, source_name, scale)
            order.append(new)
            hmtx[new] = (otRound(other_hmtx[source_name][0] * scale), 0)
            added[source_name] = new
        mapping[cp] = added[source_name]
    font.setGlyphOrder(order)
    glyf.glyphOrder = order
    font["glyf"] = glyf
    font["loca"] = newTable("loca")
    for name in order:
        glyph = glyf[name]
        glyph.recalcBounds(glyf)
        hmtx[name] = (hmtx[name][0], glyph.xMin if glyph.numberOfContours else 0)

    cmap = newTable("cmap")
    cmap.tableVersion = 0
    bmp = {cp: name for cp, name in mapping.items() if cp <= 0xFFFF}
    cmap.tables = [buildCmapSubTable(bmp, 4, 0, 3), buildCmapSubTable(bmp, 4, 3, 1)]
    if len(bmp) < len(mapping):
        cmap.tables += [buildCmapSubTable(mapping, 12, 0, 4), buildCmapSubTable(mapping, 12, 3, 10)]
    font["cmap"] = cmap

    kern = newTable("kern")
    kern.version = 0
    table = KernTable_format_0()
    table.version, table.coverage = 0, 1
    table.kernTable = dict(sorted(kerning.items()))
    assert 14 + 6 * len(kerning) < 0x10000, "one format 0 subtable holds the pairs"
    kern.kernTables = [table]
    font["kern"] = kern

    maxp = font["maxp"]
    maxp.tableVersion = 0x00010000
    for field in ("maxZones", "maxTwilightPoints", "maxStorage", "maxFunctionDefs", "maxInstructionDefs",
                  "maxStackElements", "maxSizeOfInstructions", "maxComponentElements"):
        setattr(maxp, field, 0)
    maxp.maxZones = 1

    post = font["post"]
    post.formatType = 2.0
    post.extraNames = []
    post.mapping = {}
    post.glyphOrder = order

    head = font["head"]
    head.unitsPerEm = upm
    head.glyphDataFormat = 0
    head.fontRevision = float(VERSION)
    head.created = head.modified = BUILT

    hhea = font["hhea"]
    ascent, descent = hhea.ascent, hhea.descent   # 960, -240: Blue Highway's line, as its win values
    assert (os2.usWinAscent, -os2.usWinDescent) == (ascent, descent), "Blue Highway's hhea and win agree"
    hhea.lineGap = 0
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ascent, descent, 0
    os2.usWinAscent, os2.usWinDescent = ascent, -descent
    os2.fsSelection |= 1 << 7   # USE_TYPO_METRICS: typo is the line, as hhea
    os2.recalcUnicodeRanges(font)
    os2.recalcCodePageRanges(font)
    os2.recalcAvgCharWidth(font)
    os2.updateFirstAndLastCharIndex(font)
    set_names(font)

    out = io.BytesIO()
    font.save(out, reorderTables=True)
    raw = out.getvalue()

    # TrueType autohinting (fpgm/prep/cvt/gasp + per-glyph instructions): without hinting and a gasp table,
    # WoW's FreeType rasterizer leaves vertical/horizontal stems unaligned (uneven 1px/2px strokes at 12-18 px).
    # Quantized stem widths (mode 0) match Overpass Bold's crisp screen rendering while keeping all metrics intact.
    hinted = autohint(raw)
    final = TTFont(io.BytesIO(hinted), recalcTimestamp=False)
    # Bit 3 (0x0008): force ppem to integer values for scaler math (matching Overpass Bold, keeps 1.25x windows crisp).
    final["head"].flags |= 0x0008
    final["head"].created = final["head"].modified = BUILT
    done = io.BytesIO()
    final.save(done, reorderTables=True)
    return done.getvalue()


_HINT_HELPER = (
    "import sys, ttfautohint\n"
    "data = sys.stdin.buffer.read()\n"
    "out = ttfautohint.ttfautohint(\n"
    "    in_buffer=data, no_info=True, hint_composites=True, epoch=%d,\n"
    "    gray_stem_width_mode=0, gdi_cleartype_stem_width_mode=0, dw_cleartype_stem_width_mode=0,\n"
    ")\n"
    "sys.stdout.buffer.write(out)\n"
) % EPOCH


def autohint(data):
    """Run pinned FreeType ttfautohint deterministically on TTF bytes."""
    try:
        import ttfautohint
        if getattr(ttfautohint, "__version__", None) == TTFAUTOHINT_VERSION:
            return ttfautohint.ttfautohint(
                in_buffer=data, no_info=True, hint_composites=True, epoch=EPOCH,
                gray_stem_width_mode=0, gdi_cleartype_stem_width_mode=0, dw_cleartype_stem_width_mode=0,
            )
    except ImportError:
        pass
    uv = shutil.which("uv") or os.path.expanduser("~/.local/bin/uv")
    if not os.path.isfile(uv):
        raise SystemExit("ttfautohint-py==%s (or uv) is required to build HIVEHighway.ttf" % TTFAUTOHINT_VERSION)
    spec = "ttfautohint-py==%s" % TTFAUTOHINT_VERSION
    for extra in (("--offline",), ()):
        proc = subprocess.run(
            [uv, "run", *extra, "--with", spec, "python3", "-c", _HINT_HELPER],
            input=data, capture_output=True,
        )
        if proc.returncode == 0 and proc.stdout:
            return proc.stdout
    raise SystemExit("ttfautohint failed: %s" % proc.stderr.decode("utf-8", "replace").strip())


@functools.lru_cache(maxsize=4)
def built(source=SOURCE, overpass=OVERPASS):
    """build(), once per process for the same sources (tools/package.py asks for every tree it checks)."""
    return build(source, overpass)


@functools.lru_cache(maxsize=1)
def timer_font():
    """Make Overpass's tabular alternates available to a WoW FontString without OpenType switches."""
    from fontTools import subset
    if sha256(OVERPASS) != OVERPASS_SHA256:
        raise SystemExit("Unexpected Overpass source for HIVE Timer")
    font = TTFont(OVERPASS, recalcTimestamp=False)
    original = font.getBestCmap().copy()
    for table in font["cmap"].tables:
        if table.isUnicode():
            for cp in range(48, 58):
                if cp in table.cmap:
                    table.cmap[cp] = original[cp] + ".tf"
    # The normal colon is centred on lowercase letters. Centre its two
    # dots vertically on the 1400-unit lining figures and leave a little air.
    colon = font["glyf"]["colon"]
    colon.removeHinting()
    colon.coordinates.translate((57, 226))
    font["hmtx"]["colon"] = (600, 135)
    opts = subset.Options()
    opts.layout_features = []
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 8, 9, 13, 14]
    keep = subset.Subsetter(opts)
    keep.populate(text=" 0123456789:.,")
    keep.subset(font)
    names = {1: "HIVE Timer", 2: "Bold", 3: "HIVE Timer Bold 1.000", 4: "HIVE Timer Bold",
             5: "Version 1.000", 6: "HIVETimer-Bold"}
    for record in font["name"].names:
        if record.nameID in names:
            record.string = names[record.nameID].encode(record.getEncoding())
    out = io.BytesIO()
    font.save(out)
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", default=TARGET, help="where to write the font (HIVECombat/Media/HIVEHighway.ttf)")
    parser.add_argument("--timer", action="store_true", help="build the tabular timer font in place of Highway")
    parser.add_argument("--check", action="store_true", help="only compare the file at --out with a fresh build")
    args = parser.parse_args()
    mismatch = fonttools_mismatch()
    if args.check and mismatch:
        print(mismatch)
        sys.exit(1)
    if args.timer and args.out == TARGET:
        args.out = TIMER
    data = timer_font() if args.timer else build()
    if args.check:
        with open(args.out, "rb") as handle:
            same = handle.read() == data
        print("%s: %s" % (args.out, "as built" if same else "NOT what tools/house_font.py builds"))
        sys.exit(0 if same else 1)
    with open(args.out, "wb") as handle:
        handle.write(data)
    font = TTFont(io.BytesIO(data))
    print("%s: %d glyphs, %d codepoints, %d units to the em, sha256 %s" % (
        args.out, len(font.getGlyphOrder()), len(font.getBestCmap()), font["head"].unitsPerEm,
        hashlib.sha256(data).hexdigest()))
    if mismatch:
        print("built with fontTools %s: commit the font and set FONTTOOLS_VERSION = \"%s\" in tools/house_font.py"
              % (fontTools.version, fontTools.version))


if __name__ == "__main__":
    main()
