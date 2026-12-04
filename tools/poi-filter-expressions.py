#!/usr/bin/env python3
"""Print the osmium tags-filter expressions that keep what the POI writer uses.

Usage: poi-filter-expressions.py <poi-mapping.xml> <input.osm.pbf> > expressions

The mapsforge POI writer (0.28.0, geo-tags=false) makes POIs only of nodes and
ways with a tag in its mapping, and ignores relations. It still stores every
node of its input in a temporary SQLite table to place the ways, which is most
of its run time. Filtering its input with these expressions (osmium keeps the
nodes of the ways it keeps) gives the same POIs from a fraction of the nodes.

The writer compares tags case-insensitively (key and value lowercased, Locale
ENGLISH), and a mapping entry with no value matches any value of its key.
osmium compares exactly, so the expressions list the spellings found in the
input: `osmium tags-count` gives the keys, then the values of the keys that
lowercase to a mapping key.
"""

import subprocess
import sys
import xml.etree.ElementTree as ET

NS = "{http://mapsforge.org/poi-mapping}"
# Characters that osmium reads as syntax in an expression
SYNTAX = set(",*=!#\"/")


def expressible(s):
    """Whether osmium matches s as written: no syntax, no space at the ends (osmium strips it)."""
    return s and not SYNTAX & set(s) and s == s.strip()


def mapping_tags(path):
    """The mapping's tags, lowercased as the writer does: {key: {value, ...}}.

    A key whose set holds None also matches any value.
    """
    tags = {}
    for m in ET.parse(path).getroot().iter(NS + "mapping"):
        tag = m.get("tag", "").lower()
        key, sep, value = tag.partition("=")
        if not expressible(key) or (sep and not expressible(value)):
            sys.exit(f"{path}: cannot turn mapping tag {m.get('tag')!r} into an osmium expression")
        tags.setdefault(key, set()).add(value if sep else None)
    return tags


def tags_count(pbf, *expressions):
    """Run osmium tags-count; yield the "KEY" or "KEY", "VALUE" of each line, unquoted.

    Lines are COUNT<TAB>"KEY" with no expressions, COUNT<TAB>"KEY"<TAB>"VALUE"
    with KEY=* ones. osmium does not escape a tab or a line break in a key or
    value; such a tag cannot spell a mapping tag, so the broken lines it makes
    are skipped. Bytes that are not UTF-8 are decoded as surrogates: such a
    key or value cannot spell a mapping tag either, so it is never printed.
    osmium's errors go to the build log.
    """
    out = subprocess.run(["osmium", "tags-count", pbf, *expressions], check=True,
                         stdout=subprocess.PIPE, encoding="utf-8", errors="surrogateescape").stdout
    n = 2 if expressions else 1
    for line in out.split("\n"):
        fields = line.split("\t", n)[1:]
        if len(fields) == n and all(len(f) >= 2 and f[0] == f[-1] == '"' for f in fields):
            yield [f[1:-1] for f in fields]


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__.split("\n\n")[1])
    mapping, pbf = sys.argv[1:]
    tags = mapping_tags(mapping)

    keys = [k for (k,) in tags_count(pbf) if k.lower() in tags]
    whole = [k for k in keys if None in tags[k.lower()]]
    values = {}
    rest = [k for k in keys if k not in whole]
    if rest:
        for key, value in tags_count(pbf, *(k + "=*" for k in rest)):
            if value.lower() in tags[key.lower()]:
                values.setdefault(key, []).append(value)

    for key in sorted(whole):
        print(f"nw/{key}")
    for key in sorted(values):
        print(f"nw/{key}={','.join(sorted(values[key]))}")


if __name__ == "__main__":
    main()
