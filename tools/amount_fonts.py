"""The fonts an amount from a combat log line is shown with, all Overpass Bold (OFL) with
glyphs emptied, every table else kept (the variant that draws in game):

  HIVEAmount.ttf  the figures 0-9, every other glyph empty and a hair wide: a line set in it
                  shows its figures and the pictures in it (raid markers), nothing else.
  HIVEBlank.ttf   the figures emptied too: the same line set in it is as wide as its pictures
                  and its spaces, which is where the amount's field begins.
  HIVECount.ttf   the figures and the comma replaced by solid COUNT-em blocks; pair kerning
                  overlaps any two of them that stand side by side, so a numeric word fits the
                  field while separate numbers do not. The comma is one of them because the game
                  writes an amount of a thousand and more as "1,234" (BreakUpLargeNumbers): with
                  figures alone kerned it was two blocks, wider than the field, and what a client
                  does with a word that wide decided whether "1,234 (12 Blocked)" passed for one
                  number. A comma anywhere else in a line now counts as a figure would: that line
                  shows no amount. The period stays empty: it ends every line's school ("Physical.");
                  a German "1.234" is one block only where the client lays an empty glyph out as
                  nothing (Media.lua asks it). Used only for layout measurements, never on the screen.

And two for a line whose extra figures stand in parentheses ("412 Physical. (12 Blocked)",
"(140 Overkill)", "(7 Absorbed)"):

  HIVEPush.ttf        as HIVEAmount, its figures drawn PUSH_SHIFT to the right, and "(" a tiny
                      square at the end of an advance of PUSH_ADVANCE: everything behind a
                      parenthesis stands that far to the right, outside the amount's field. The
                      square sits at the end so that a "(" in a target's name is never in the field
                      either. An empty glyph adds nothing in the client, whatever its advance (a
                      wide empty "(" pushed nothing away): hence the square.
  HIVECountParen.ttf  as HIVECount, and "(" a tiny square an advance of a unit wide, kerned into
                      the figure behind it by a whole block: a number in parentheses ("(12",
                      "(1,050") falls together to a few pixels and is no numeric word. A line
                      with exactly one number outside parentheses takes three lines.
  The other three stay as they are: where the client does not do what these two need (Media.lua,
  PushWhy), the renderer goes on as before, with them.

What the client does with a font of this kind, measured in game: an empty glyph adds no width whatever
its advance (a wide empty "(" pushed nothing away, letters a hair wide add nothing), but every
space adds one pixel. The blank line therefore ends a pixel past the amount's beginning for
every space behind the amount ("... 412 Physical. (Critical)": two). So each figure of the
amount font is drawn SHIFT to the right of where it stands, its advance unchanged: the field
may begin that far into the amount without cutting a figure, and never begins before it, where
a raid marker ends. Media.lua's AMOUNT_SHIFT, COUNT_ADVANCE, PUSH_SHIFT and PUSH_ADVANCE are read for the fonts, and
Media.lua checks in game that the client lays a line out with them as it has to.

The files are built without a time of their own (the source's is kept), so that building them again
gives the same bytes.

usage: python3 -I tools/amount_fonts.py HIVECombat/Media/Overpass-Bold.ttf HIVECombat/Media [Media.lua]
"""
import os
import re
import sys

from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables._k_e_r_n import KernTable_format_0

HAIR = 1                      # an empty glyph's advance, in font units (of 2000 to the em)
KEPT_IN_BLANK = (0xA7, 0xB6)  # two signs no line has, so that no font is without any outline
DIGITS = tuple(range(0x30, 0x3A))
COUNTED = DIGITS + (0x2C,)    # the count font's blocks: the figures and the comma of "1,234"
PAREN = 0x28                  # "("
DOT = 100                     # the side of a parenthesis' square, in font units


def setting(media_lua, name):
    """A figure of Media.lua, in em: the one place it is set."""
    match = re.search(r"^local %s\s*=\s*([0-9.]+)" % name, open(media_lua, encoding="utf-8").read(), re.M)
    assert match, name + " not found in " + media_lua
    return float(match.group(1))


def build(source, target, family, keep_codepoints, shift=0, advance=None):
    font = TTFont(source, recalcTimestamp=False)
    cmap = font.getBestCmap()
    glyf = font["glyf"]
    keep = {cmap[cp] for cp in keep_codepoints}
    for name in list(keep):
        assert not glyf[name].isComposite(), name   # moved point by point below
    empty = TTGlyphPen(None).glyph()
    for name in font.getGlyphOrder():
        if name in keep:
            if shift:
                glyph = glyf[name]
                glyph.coordinates.translate((shift, 0))
                glyph.recalcBounds(glyf)
                wide, lsb = font["hmtx"][name]
                font["hmtx"][name] = (wide, lsb + shift)
            if advance:
                font["hmtx"][name] = (advance, font["hmtx"][name][1])
            continue
        glyf[name] = empty
        font["hmtx"][name] = (HAIR, 0)
    for tag in ("GSUB", "GPOS", "kern", "GDEF"):
        if tag in font:
            del font[tag]
    compact = family.replace(" ", "")
    names = {1: family, 3: family + " Bold", 4: family + " Bold", 6: compact + "-Bold", 16: family}
    for record in font["name"].names:
        if record.nameID in names:
            record.string = names[record.nameID]
    font.save(target)
    return sorted(keep)


def check(path, drawn_codepoints, source=None, shift=0, advance=None):
    """What the file holds, read back: only the named codepoints draw, all else is a hair wide,
    and a figure stands shift to the right of the source's, as wide as before or as advance says."""
    font = TTFont(path)
    cmap, glyf, hmtx = font.getBestCmap(), font["glyf"], font["hmtx"]
    drawn = {cmap[cp] for cp in drawn_codepoints}
    for cp, name in cmap.items():
        contours = glyf[name].numberOfContours
        if name in drawn:
            # Drawn and wide, but for the counting font's parenthesis: a unit wide, kerned away.
            assert contours != 0 and (hmtx[name][0] > 100 or cp == PAREN), (path, hex(cp), name)
        else:
            assert contours == 0 and hmtx[name][0] == HAIR, (path, hex(cp), name, contours, hmtx[name])
    if source:
        was = TTFont(source)
        for name in drawn:
            assert hmtx[name][0] == (advance or was["hmtx"][name][0]), name
            assert glyf[name].xMin == was["glyf"][name].xMin + shift == hmtx[name][1], name
            assert glyf[name].xMax == was["glyf"][name].xMax + shift, name
    return len(cmap)


def square(x0, y0, side):
    pen = TTGlyphPen(None)
    pen.moveTo((x0, y0))
    pen.lineTo((x0 + side, y0))
    pen.lineTo((x0 + side, y0 + side))
    pen.lineTo((x0, y0 + side))
    pen.closePath()
    return pen.glyph()


def set_kern(font, pairs):
    kern = newTable("kern")
    kern.version = 0
    table = KernTable_format_0()
    table.version, table.coverage = 0, 1
    table.kernTable = pairs
    kern.kernTables = [table]
    font["kern"] = kern


def build_count(source, target, advance, family="HIVE Count Words", paren=False):
    """One solid block per numeric run. Pair kerning overlaps any two adjacent blocks (the
    figures and the comma), so a multi-digit amount, "1,234" too, fits the field instead of
    being an oversized word the client clips. These glyphs are measurement-only and are never
    anchored on screen with digits in them. The client adds a small gap per glyph; Media.lua
    validates the resulting layout.
    paren: "(" a square a unit wide, kerned into each figure behind it by a whole block, so that
    a number in parentheses falls together (HIVECountParen).
    """
    build(source, target, family, COUNTED + ((PAREN,) if paren else ()), advance=advance)
    font = TTFont(target, recalcTimestamp=False)
    cmap = font.getBestCmap()
    names = [cmap[cp] for cp in COUNTED]
    height = round(font["head"].unitsPerEm * 0.75)
    for name in names:
        pen = TTGlyphPen(None)
        pen.moveTo((0, 0))
        pen.lineTo((advance, 0))
        pen.lineTo((advance, height))
        pen.lineTo((0, height))
        pen.closePath()
        font["glyf"][name] = pen.glyph()
        font["hmtx"][name] = (advance, 0)
    pairs = {(left, right): -advance for left in names for right in names}
    if paren:
        font["glyf"][cmap[PAREN]] = square(0, 0, DOT)
        font["hmtx"][cmap[PAREN]] = (HAIR, 0)
        for cp in DIGITS:
            pairs[(cmap[PAREN], cmap[cp])] = -advance
    set_kern(font, pairs)
    font.save(target)


def build_push(source, target, shift, push):
    """HIVEAmount's figures shifted by shift, and "(" a square at the end of an advance of push."""
    build(source, target, "HIVE Push", DIGITS + (PAREN,), shift)
    font = TTFont(target, recalcTimestamp=False)
    paren = font.getBestCmap()[PAREN]
    font["glyf"][paren] = square(push - 2 * DOT, 0, DOT)
    font["hmtx"][paren] = (push, push - 2 * DOT)
    font.save(target)
    return paren


def main():
    source, outdir = sys.argv[1], sys.argv[2]
    digits = DIGITS
    amount = os.path.join(outdir, "HIVEAmount.ttf")
    blank = os.path.join(outdir, "HIVEBlank.ttf")
    count = os.path.join(outdir, "HIVECount.ttf")
    push = os.path.join(outdir, "HIVEPush.ttf")
    paren = os.path.join(outdir, "HIVECountParen.ttf")
    units = TTFont(source)["head"].unitsPerEm
    media = sys.argv[3] if len(sys.argv) > 3 else os.path.join(os.path.dirname(os.path.abspath(outdir)), "Media.lua")
    shift = round(setting(media, "AMOUNT_SHIFT") * units)
    wide = round(setting(media, "COUNT_ADVANCE") * units)
    pushed = round(setting(media, "PUSH_SHIFT") * units)
    away = round(setting(media, "PUSH_ADVANCE") * units)
    assert wide < 65536 and away < 65536, "an advance is sixteen bits"
    build(source, amount, "HIVE Amount", digits, shift)
    build(source, blank, "HIVE Blank", KEPT_IN_BLANK)
    build_count(source, count, wide)
    build_push(source, push, pushed, away)
    build_count(source, paren, wide, "HIVE Count Parentheses", paren=True)
    print(amount, check(amount, digits, source, shift), "codepoints, figures drawn", shift, "units to the right")
    print(blank, check(blank, KEPT_IN_BLANK), "codepoints, none of a line's drawn")
    print(count, check(count, COUNTED), "codepoints, numeric runs (figures and comma)", wide, "units wide, pair-kerning enabled")
    print(push, check(push, DIGITS + (PAREN,)), "codepoints, figures drawn", pushed, "units to the right, \"(\" pushes", away)
    print(paren, check(paren, COUNTED + (PAREN,)), "codepoints, a number in parentheses falls together")


if __name__ == "__main__":
    main()
