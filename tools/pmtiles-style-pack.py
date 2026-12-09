#!/usr/bin/env python3
"""Fill the PMTiles style zip's folder: the styles, their glyphs, the version.

Writes each style into OUT_DIR with metadata "taiwan-topo:version" set to
VERSION (and "taiwan-topo:schema" to the environment's PMTILES_SCHEMA, the code
the archives carry too, see tools/pmtiles-schema-check.py), copies each range listed in RANGES_FILE (one "start-end" per line, "#" starts a
comment) of every fontstack the styles name from GLYPHS_DIR into
OUT_DIR/glyphs/<fontstack>/, and writes VERSION to OUT_DIR/version.txt. An
offline app draws CJK text with the phone's own font, so the list holds the
other ranges the regions' names use; a fontstack or range missing from
GLYPHS_DIR stops the run.

Every region draws with these styles, so nothing in them is per region: the
DEM's content version is in each archive's metadata (tools/pmtiles-build.sh).

Usage: pmtiles-style-pack.py OUT_DIR VERSION GLYPHS_DIR RANGES_FILE STYLE.json...
"""
import json
import os
import shutil
import sys


def main(argv):
    if len(argv) < 5 or not argv[1]:
        sys.exit(__doc__)
    out_dir, version, glyphs_dir, ranges_file = argv[:4]
    styles = argv[4:]
    with open(ranges_file) as f:
        ranges = [line.strip() for line in f if line.strip() and not line.startswith("#")]
    if not ranges:
        sys.exit("no ranges in " + ranges_file)
    fonts = set()
    for path in styles:
        with open(path) as f:
            style = json.load(f)
        style.setdefault("metadata", {})["taiwan-topo:version"] = version
        if os.environ.get("PMTILES_SCHEMA"):
            style["metadata"]["taiwan-topo:schema"] = int(os.environ["PMTILES_SCHEMA"])
        for layer in style["layers"]:
            stack = layer.get("layout", {}).get("text-font")
            if stack:
                fonts.add(",".join(stack))
        with open(os.path.join(out_dir, os.path.basename(path)), "w") as f:
            json.dump(style, f, ensure_ascii=False)
    missing = []
    for font in sorted(fonts):
        os.makedirs(os.path.join(out_dir, "glyphs", font), exist_ok=True)
        for r in ranges:
            src = os.path.join(glyphs_dir, font, r + ".pbf")
            if not os.path.isfile(src) or os.path.getsize(src) == 0:
                missing.append(src)
                continue
            shutil.copy(src, os.path.join(out_dir, "glyphs", font))
    if missing:
        sys.exit("missing glyphs: " + ", ".join(missing))
    with open(os.path.join(out_dir, "version.txt"), "w") as f:
        f.write(version + "\n")
    print("pmtiles style pack: %d styles, fontstacks %s, version %s"
          % (len(styles), sorted(fonts), version), file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1:])
