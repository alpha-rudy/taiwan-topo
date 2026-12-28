"""Choose which ways of a road carry its name.

Mapsforge captions every way with its name, and OSM cuts roads into many ways
(bridges, lanes, one per direction), so the same name came back every few
hundred metres. The ways found surplus here get the tag name_rep, and the
themes leave out their names up to zoom 15. Trails and tracks are not touched.
"""

import math

import osmium

_GAP_M = 1000  # between two captions of one name
_REPEAT_M = 1100  # between the captions Mapsforge repeats along a long way

# highway value -> font size of the caption in MOI_OSM.xml
_SIZES = {
    **dict.fromkeys(('service', 'road', 'pedestrian', 'unclassified', 'residential',
                     'living_street', 'tertiary', 'tertiary_link'), 7),
    **dict.fromkeys(('secondary', 'secondary_link', 'primary', 'primary_link',
                     'trunk', 'trunk_link', 'motorway_link'), 9),
    'motorway': 10,
}
_M_PER_PX = 40075016.686 / (512 * 2 ** 15)  # at the equator, zoom 15, tile size 512


def _text_px(name, size):
    return sum(2 * size if ord(c) > 255 else 1.2 * size for c in name)


def _along(pts, d):
    """The point d metres along the line."""
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        length = math.hypot(x2 - x1, y2 - y1)
        if length and d <= length:
            return x1 + (x2 - x1) * d / length, y1 + (y2 - y1) * d / length
        d -= length
    return pts[-1]


def _surplus(ways):
    """The ids of the ways of one name to leave without it, the long ways
    keeping theirs first. ways: [(length, id, points, text length)], metres."""
    grid = {}  # captions placed, by _GAP_M cell

    def near(x, y):
        cx, cy = math.floor(x / _GAP_M), math.floor(y / _GAP_M)
        return any(
            math.hypot(x - a, y - b) < _GAP_M
            for i in (cx - 1, cx, cx + 1)
            for j in (cy - 1, cy, cy + 1)
            for a, b in grid.get((i, j), ())
        )

    out = set()
    for length, id, pts, text in sorted(ways, key=lambda w: (-w[0], w[1])):
        d = min(text, length) / 2  # the first caption is at the start of the way
        if near(*_along(pts, d)):
            out.add(id)
            continue
        while d <= length:
            x, y = _along(pts, d)
            grid.setdefault((math.floor(x / _GAP_M), math.floor(y / _GAP_M)), []).append((x, y))
            d += text + _REPEAT_M
    return out


def surplus_ways(infile):
    """Way ids of roads whose name another way of the road shows nearby."""
    names = {}
    ways = (
        osmium.FileProcessor(infile)
        .with_locations()
        .with_filter(osmium.filter.EntityFilter(osmium.osm.WAY))
        .with_filter(osmium.filter.TagFilter(*(('highway', v) for v in _SIZES)))
        .with_filter(osmium.filter.KeyFilter('name'))
    )
    for w in ways:
        tags = w.tags
        # the themes write no name along areas and tunnels
        if tags.get('area', 'no') != 'no' or tags.get('tunnel', 'no') != 'no':
            continue
        nodes = [(n.lon, n.lat) for n in w.nodes if n.location.valid()]
        if len(nodes) < 2:
            continue
        k = math.cos(math.radians(nodes[0][1]))
        pts = [(lon * k * 111320, lat * 111320) for lon, lat in nodes]
        length = sum(math.hypot(c - a, d - b) for (a, b), (c, d) in zip(pts, pts[1:]))
        text = _text_px(tags['name'], _SIZES[tags['highway']]) * _M_PER_PX * k
        names.setdefault(tags['name'], []).append((length, w.id, pts, text))
    out = set()
    for found in names.values():
        if len(found) > 1:
            out |= _surplus(found)
    return out
