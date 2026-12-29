"""Choose which ways of a road carry its name.

Mapsforge captions every way with its name, and OSM cuts roads into many ways
(bridges, lanes, one per direction), so the same name came back every few
hundred metres. The ways found surplus here get the tag name_rep, and the
themes leave out their names up to zoom 15. Trails and tracks are not touched.

From zoom 16 on every way is named, but the carriageways of one road run side
by side and filled it with rows of the same name. Of those only one keeps
it, of the highest class and then the longest: it gets name_par=no, and the
others name_par=yes. Mapsforge starts a name at the end of the way, often at a
crossing where names collide; the one left has fewer places than the row had,
so the themes give it precedence.

Bus lanes mapped with a name of their own (羅斯福路公車專用道) get name_par=bus:
the themes write it only where no other road name wants the place.
"""

import math
import re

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
# which carriageway keeps the name; the rest of the classes come last
_RANKS = {v: i for i, v in enumerate(('motorway', 'trunk', 'primary', 'secondary', 'tertiary'))}
_BESIDE_M = 40  # between two carriageways of one road
_STEP_M = 10
_COVERED = 0.7  # the part of a way that must have a named one beside it
_COS_PARALLEL = math.cos(math.radians(25))
_CELL_M = 50
_BUS_LANE = re.compile('(公車|大客車)專用道')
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


def _samples(pts):
    """(x, y, direction) every _STEP_M along the line, the direction as a unit vector."""
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        length = math.hypot(x2 - x1, y2 - y1)
        if not length:
            continue
        ux, uy = (x2 - x1) / length, (y2 - y1) / length
        n = math.ceil(length / _STEP_M)
        for i in range(n):
            d = (i + 0.5) * length / n
            yield x1 + ux * d, y1 + uy * d, ux, uy


def _parallel(ways):
    """name_par by id for the carriageways of one name: yes for those beside one that
    keeps the name, no for the latter; the main and long ones keep it first.
    ways: [(rank, length, id, points)]."""
    grid = {}  # samples of the ways that keep the name, by _CELL_M cell

    def beside(x, y, ux, uy):
        cx, cy = math.floor(x / _CELL_M), math.floor(y / _CELL_M)
        for i in (cx - 1, cx, cx + 1):
            for j in (cy - 1, cy, cy + 1):
                for a, b, va, vb, by in grid.get((i, j), ()):
                    dx, dy = a - x, b - y
                    # beside it, not the next way along the same line
                    if (abs(dx * ux + dy * uy) <= _STEP_M and abs(dx * uy - dy * ux) <= _BESIDE_M
                            and abs(ux * va + uy * vb) >= _COS_PARALLEL):
                        return by
        return None

    out = {}
    for _, _, id, pts in sorted(ways, key=lambda w: (w[0], -w[1], w[2])):
        samples = list(_samples(pts))
        named = [by for by in (beside(*s) for s in samples) if by is not None]
        if len(named) >= _COVERED * max(1, len(samples)):
            out[id] = 'yes'
            out.update(dict.fromkeys(named, 'no'))
            continue
        for s in samples:
            grid.setdefault((math.floor(s[0] / _CELL_M), math.floor(s[1] / _CELL_M)), []).append((*s, id))
    return out


def surplus_ways(infile):
    """The ids of the ways whose name another way of the road shows nearby, and
    name_par by id for the carriageways side by side and the bus lanes."""
    names, scales, oneways, buses = {}, {}, {}, set()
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
        # one scale for all ways of a name: with their own, they would not fit together
        k = scales.setdefault(tags['name'], math.cos(math.radians(nodes[0][1])))
        pts = [(lon * k * 111320, lat * 111320) for lon, lat in nodes]
        length = sum(math.hypot(c - a, d - b) for (a, b), (c, d) in zip(pts, pts[1:]))
        text = _text_px(tags['name'], _SIZES[tags['highway']]) * _M_PER_PX * k
        names.setdefault(tags['name'], []).append((length, w.id, pts, text))
        if tags['highway'] != 'motorway' and _BUS_LANE.search(tags['name']):
            buses.add(w.id)
        if tags.get('oneway') in ('yes', '-1') or tags['highway'] in ('motorway', 'motorway_link'):
            rank = _RANKS.get(tags['highway'], len(_RANKS))
            oneways.setdefault(tags['name'], []).append((rank, length, w.id, pts))
    surplus, parallel = set(), {}
    for found in names.values():
        if len(found) > 1:
            surplus |= _surplus(found)
    for found in oneways.values():
        if len(found) > 1:
            parallel.update(_parallel(found))
    parallel.update((id, 'bus') for id in buses if parallel.get(id) != 'yes')
    return surplus, parallel
