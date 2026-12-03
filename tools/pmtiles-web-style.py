#!/usr/bin/env python3
"""Point the unpacked PMTiles style folder's styles at the balancer.

A web page that opens STYLE_DIR/style.json from the balancer cannot use the
style's own paths: MapLibre GL JS refuses a relative sprite, reads relative
glyphs against the page instead of the style, and pmtiles:// names a file
next to the style while the archives sit one level up, beside the folder. So
every style in STYLE_DIR (a JSON file with "version": 8 and "sources") gets
absolute URLs under BASE (the balancer's /v1):

  glyphs, sprite      BASE/<folder name>/<path as written>
  pmtiles://NAME      pmtiles://BASE/NAME

Only the folder install publishes is changed; the style zip keeps relative
paths, for an app that unpacks it beside the archives. A reference that is
neither absolute nor one of the above (a relative tiles, video urls or
GeoJSON data URL) stops the run before any file is written: a style the page
cannot load is worse than no folder.

Usage: pmtiles-web-style.py STYLE_DIR BASE
"""
import json
import os
import re
import sys
import urllib.parse

ABSOLUTE = re.compile(r"^[a-z][a-z0-9+.-]*://", re.I)


def rewrite(style, folder_url, base):
    """Rewrite one style in place; the references it could not rewrite."""
    bad = []

    def resolve(path):
        return path if ABSOLUTE.match(path) else folder_url + "/" + path

    if "glyphs" in style:
        style["glyphs"] = resolve(style["glyphs"])
    sprite = style.get("sprite")
    if isinstance(sprite, str):
        style["sprite"] = resolve(sprite)
    elif isinstance(sprite, list):
        for s in sprite:
            s["url"] = resolve(s["url"])
    for name, source in style["sources"].items():
        url = source.get("url")
        if url and url.startswith("pmtiles://") and not ABSOLUTE.match(url[len("pmtiles://"):]):
            source["url"] = "pmtiles://" + base + "/" + url[len("pmtiles://"):]
        elif url and not ABSOLUTE.match(url):
            bad.append("%s url %s" % (name, url))
        # tiles and a video's urls are lists of URLs; GeoJSON data is a URL only
        # when it is a string (inline GeoJSON is an object, left as it is)
        for key in ("tiles", "urls", "data"):
            values = source.get(key)
            if key == "data" and not isinstance(values, str):
                continue
            values = [values] if isinstance(values, str) else values or []
            bad += ["%s %s %s" % (name, key, v) for v in values
                    if isinstance(v, str) and not ABSOLUTE.match(v)]
    return bad


def main(argv):
    if len(argv) != 2:
        sys.exit(__doc__)
    style_dir, base = argv
    base = base.rstrip("/")
    u = urllib.parse.urlsplit(base)
    if u.scheme not in ("http", "https") or not u.hostname:
        sys.exit("BASE must be an absolute http(s) URL with a host: " + base)
    folder_url = base + "/" + os.path.basename(os.path.normpath(style_dir))
    styles = {}
    for f in sorted(os.listdir(style_dir)):
        if not f.endswith(".json"):
            continue
        with open(os.path.join(style_dir, f), encoding="utf-8") as fp:
            doc = json.load(fp)
        if isinstance(doc, dict) and doc.get("version") == 8 and "sources" in doc:
            styles[f] = doc
    if not styles:
        sys.exit("no styles in " + style_dir)
    bad = []
    for f, doc in styles.items():
        bad += ["%s: %s" % (f, b) for b in rewrite(doc, folder_url, base)]
    if bad:
        sys.exit("relative references left: " + "; ".join(bad))
    for f, doc in styles.items():
        with open(os.path.join(style_dir, f), "w", encoding="utf-8") as fp:
            json.dump(doc, fp, ensure_ascii=False)
    print("pmtiles web style: %s point at %s" % (", ".join(styles), base), file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1:])
