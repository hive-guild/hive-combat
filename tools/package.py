#!/usr/bin/env python3
"""Writes dist/HIVECombat-<version>.zip: the addon as a player installs it.

The package holds only HIVECombat/, with its media and licences. No old addon folder,
settings loader or development addon is shipped. Old settings are not imported.

The version is the TOC's. Nothing is uploaded from here. tools/release.py checks its zip against
the same manifest().

usage: python3 -I tools/package.py [--out DIR]
"""
import argparse
import hashlib
import importlib.util
import os
import re
import zipfile
from pathlib import Path

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = "HIVECombat"


def fail(message):
    raise SystemExit(message)


def toc(path):
    """A TOC's fields ("## Name: value") and the files it lists."""
    fields, files = {}, []
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        match = re.match(r"^##\s*([^:]+):\s*(.*?)\s*$", line)
        if match:
            fields[match.group(1)] = match.group(2)
        elif line.strip() and not line.startswith("#"):
            files.append(line.strip())
    return fields, files


def version(root=ROOT):
    return toc(os.path.join(root, ADDON, ADDON + ".toc"))[0].get("Version")


def names_expressway(path):
    """Whether a font file names Expressway anywhere in it (ASCII or UTF-16, either byte order)."""
    data = Path(path).read_bytes().lower()
    word = "expressway"
    return any(form in data for form in (word.encode("ascii"), word.encode("utf-16-be"), word.encode("utf-16-le")))


def check_addon(root):
    fields, listed = toc(os.path.join(root, ADDON, ADDON + ".toc"))
    if not fields.get("Version"):
        fail("the TOC has no version")
    if fields.get("SavedVariables") != "HIVECombatDB" or "SavedVariablesPerCharacter" in fields:
        fail("the only SavedVariables must be HIVECombatDB")
    for field in ("Dependencies", "RequiredDeps", "OptionalDeps"):
        if "HIVEProcs" in fields.get(field, ""):
            fail("no dependency on the old addon: " + field)
    if not os.path.isfile(os.path.join(root, ADDON, "LICENSE.txt")):
        fail("the addon licence is missing: LICENSE.txt")
    for name in listed:
        if not os.path.isfile(os.path.join(root, ADDON, name.replace("\\", "/"))):
            fail("the TOC lists a file that is not there: " + name)
    media = os.path.join(root, ADDON, "Media")
    if not os.path.isfile(os.path.join(media, "Overpass-OFL.txt")):
        fail("Overpass is shipped under the OFL: Media/Overpass-OFL.txt is missing")
    # The house font HIVE Highway (tools/house_font.py: Blue Highway Bold, CC0, with Overpass Bold's glyphs for what
    # it lacks, as a whole under the OFL) goes with its note: where it comes from, what was done, the licence texts.
    if not os.path.isfile(os.path.join(media, "HIVEHighway.ttf")):
        fail("the house font is missing: Media/HIVEHighway.ttf")
    if not os.path.isfile(os.path.join(media, "HIVEHighway-OFL.txt")):
        fail("HIVE Highway is shipped under the OFL: Media/HIVEHighway-OFL.txt is missing")
    # The windows' faces: Inter fitted to the client (tools/menu_font.py), Big Shoulders Display, Barlow Condensed with its
    # capitals spaced.
    if not os.path.isfile(os.path.join(media, "Menu-OFL.txt")):
        fail("the windows' fonts are shipped under the OFL: Media/Menu-OFL.txt is missing")
    if not os.path.isfile(os.path.join(media, "Brand/LICENSE-lucide.txt")):
        fail("the sidebar's symbols are Lucide's (ISC): Media/Brand/LICENSE-lucide.txt is missing")
    # The amount fonts are Overpass modified, under the same licence: they go with their note,
    # which names what was changed and points to the licence text.
    for name in ("HIVEAmount.ttf", "HIVEBlank.ttf", "HIVECount.ttf", "HIVEPush.ttf", "HIVECountParen.ttf", "HIVEAmount.txt"):
        if not os.path.isfile(os.path.join(media, name)):
            fail("the amount fonts ship with their licence note: Media/%s is missing" % name)
    # No other font goes along anywhere inside the addon folder: trial fonts never ship.
    known = {"overpass-bold.ttf", "hivehighway.ttf", "hiveamount.ttf", "hiveblank.ttf", "hivecount.ttf", "hivepush.ttf", "inter-regular.ttf", "inter-semibold.ttf",
             "bigshouldersdisplay-black.ttf", "barlowcondensed-boldcaps.ttf",
             "hivecountparen.ttf", "hivetimer.ttf"}
    addon_dir = os.path.join(root, ADDON)
    toc_set = {name.replace("\\", "/") for name in listed}
    doc_allow = {"HIVECombat.toc", "Bindings.xml", "LICENSE.txt", "Media/Overpass-OFL.txt", "Media/HIVEHighway-OFL.txt", "Media/Menu-OFL.txt",
                 "Media/Brand/LICENSE-lucide.txt",
                 "Media/HIVEAmount.txt"}
    corpus_parts = [Path(os.path.join(addon_dir, ADDON + ".toc")).read_text(encoding="utf-8", errors="ignore")]
    for name in toc_set:
        if name.lower().endswith(".lua"):
            raw = Path(os.path.join(addon_dir, name)).read_text(encoding="utf-8", errors="ignore")
            raw = re.sub(r"--\[(=*)\[.*?\]\1\]", "", raw, flags=re.S)
            cleaned = []
            for line in raw.splitlines():
                # Strip Lua line comments outside string literals so old comments cannot mask orphan media.
                in_q = None
                esc = False
                cut = len(line)
                for idx, ch in enumerate(line):
                    if in_q:
                        if esc:
                            esc = False
                        elif ch == "\\":
                            esc = True
                        elif ch == in_q:
                            in_q = None
                    elif ch in ('"', "'"):
                        in_q = ch
                    elif ch == "-" and idx + 1 < len(line) and line[idx + 1] == "-":
                        cut = idx
                        break
                cleaned.append(line[:cut])
            corpus_parts.append("\n".join(cleaned))
    corpus = "\n".join(corpus_parts).lower()
    for folder, _, files in os.walk(addon_dir):
        for name in files:
            full = os.path.join(folder, name)
            rel = os.path.relpath(full, addon_dir).replace(os.sep, "/")
            low = name.lower()
            if "expressway" in low:
                fail("Expressway font may not be shipped: " + full)
            if low.endswith((".ttf", ".otf")):
                if os.path.dirname(rel) != "Media" or low not in known:
                    fail("a font that is not the addon's lies in Media: " + rel)
                # Nor Expressway under another file's name: no font file may name it (its name table,
                # in one byte per letter or two).
                if names_expressway(full):
                    fail("Expressway font may not be shipped: " + full + " names it inside")
            if rel in doc_allow or rel in toc_set:
                continue
            if rel.startswith("Media/"):
                stem = os.path.splitext(low)[0]
                rel_no_ext = os.path.splitext(rel.lower())[0]
                subdir = os.path.dirname(rel).lower()
                referenced = (
                    low in corpus
                    or rel_no_ext in corpus
                    or rel_no_ext.replace("/", "\\") in corpus
                )
                if not referenced and subdir in ("media/brand", "media/shapes", "media/sounds"):
                    referenced = ('"' + stem + '"') in corpus or ("'" + stem + "'") in corpus
                if not referenced:
                    fail("unreferenced media file would ship in package: " + rel)
            else:
                fail("file not listed in TOC would ship in package: " + rel)
    # The house font is exactly what tools/house_font.py builds from the originals: no other font goes
    # along under its name.
    overpass = os.path.join(media, "Overpass-Bold.ttf")
    if not os.path.isfile(overpass):
        fail("Overpass is missing: Media/Overpass-Bold.ttf")
    if Path(os.path.join(media, "HIVEHighway.ttf")).read_bytes() != house_font_bytes(overpass):
        fail("the house font is not what tools/house_font.py builds: Media/HIVEHighway.ttf "
             "(python3 -I tools/house_font.py writes it)")
    timer = Path(media, "HIVETimer.ttf")
    if not timer.is_file() or timer.read_bytes() != _house_font.timer_font():
        fail("missing or changed timer font: run python3 -I tools/house_font.py --timer")
    return fields


_house_font = None


def house_font_bytes(overpass):
    """HIVE Highway as tools/house_font.py builds it, once per process. The Overpass in the tree checked must be the
    one it is built from (the tool checks its sources by their sha256); the sources are this repository's."""
    global _house_font
    if _house_font is None:
        spec = importlib.util.spec_from_file_location("house_font", os.path.join(ROOT, "tools", "house_font.py"))
        _house_font = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(_house_font)
    # Other fontTools versions build other bytes: say that, not that the shipped file is wrong.
    mismatch = _house_font.fonttools_mismatch()
    if mismatch:
        fail(mismatch)
    if hashlib.sha256(Path(overpass).read_bytes()).hexdigest() != _house_font.OVERPASS_SHA256:
        fail("Media/Overpass-Bold.ttf is not the Overpass the house font is built from (tools/house_font.py)")
    return _house_font.built()


def manifest(root=ROOT):
    """Every file of the package, checked: (path in the zip, path on disk), sorted."""
    check_addon(root)
    out = []
    for folder, _, files in os.walk(os.path.join(root, ADDON)):
        for name in files:
            path = os.path.join(folder, name)
            out.append((os.path.relpath(path, root).replace(os.sep, "/"), path))
    for name, _ in out:
        if not name.startswith(ADDON + "/"):
            fail("not part of the package: " + name)
    return sorted(out)


def build(out=None, root=ROOT):
    files = manifest(root)
    out = out or os.path.join(root, "dist")
    os.makedirs(out, exist_ok=True)
    target = os.path.join(out, "%s-%s.zip" % (ADDON, version(root)))
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for name, path in files:
            z.write(path, name)
    print("%s: %d files, %.0f kB" % (target, len(files), os.path.getsize(target) / 1024))
    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", help="the folder for the zip (dist/ if not given)")
    build(parser.parse_args().out)


if __name__ == "__main__":
    main()
