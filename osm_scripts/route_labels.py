"""Choose where hiking route names are written.

The themes used to caption every way of a route with the route's name. Routes
are cut into short ways, so the same name came back every few metres, while the
long ways often showed none: the map writer clips ways to tiles, which moves
their caption. Here untagged nodes along the route carry the name instead,
a separate set for each Mapsforge zoom, picked so that the same name keeps its
distance and stays clear of peaks, place names, shelters and other icons.

Sizes are pixels of a Mapsforge map at tile size 512, where a caption of font
size 8 is 16 px high.
"""

import math

import osmium

HIKING_NETWORKS = frozenset(('iwn', 'nwn', 'rwn', 'lwn', 'uwn'))
ZOOMS = range(11, 18)  # the last one also serves the zooms above it
EVERY_ZOOM = 'all'

_GAP = 300  # between two labels of one route
_SPARE_GAP = 150  # between spare labels, given where none is sure to fit
_SPARE_LABELS = 3  # for a route's first label; other stretches take what fits
_FEW_NODES = 2 * len(ZOOMS)  # a route with fewer has one label for every zoom
_OBSTACLES = tuple((k, v) for k, values in (
    ('natural', ('peak', 'spring', 'hot_spring')),
    ('man_made', ('summit_board',)),
    ('place', ('city', 'town', 'village', 'suburb', 'quarter', 'hamlet')),
    ('railway', ('station', 'halt')),
    ('amenity', ('shelter', 'toilets', 'drinking_water', 'place_of_worship', 'bicycle_rental')),
    ('tourism', ('camp_site', 'alpine_hut', 'information', 'viewpoint', 'attraction')),
    ('highway', ('trailhead', 'emergency_access_point', 'milestone', 'bus_stop')),
    ('emergency', ('defibrillator',)),
) for v in values)
_CELL = 0.02  # degrees, of the grids
_DEG = 180 / math.pi


def _merc(lat):
    """Web Mercator y in degrees, so that x and y share one scale."""
    return math.asinh(math.tan(math.radians(lat))) * _DEG


def _half_width(text, size):
    return sum(size if ord(c) > 255 else size * 0.66 for c in text) / 2


def _obstacle(tags):
    """(half width, half height, first zoom) of what the theme draws for a
    point above the route names, or None."""
    name = tags.get('name', '')
    amenity, tourism = tags.get('amenity'), tags.get('tourism')
    if tags.get('natural') == 'peak' or tags.get('man_made') == 'summit_board':
        return (_half_width(name + ', 1000m', 18), 32, 12) if name else (14, 14, 12)
    place = tags.get('place')
    if name and place in ('city', 'town', 'village'):
        return _half_width(name, 20), 12, 12
    if name and place in ('suburb', 'quarter', 'hamlet'):
        return _half_width(name, 20), 12, 13
    if tags.get('railway') in ('station', 'halt'):
        return _half_width(name, 20), 26, 13
    if amenity == 'shelter' or tourism in ('camp_site', 'alpine_hut'):
        return 16, 16, 13
    if (
        amenity in ('toilets', 'drinking_water', 'place_of_worship')
        or tourism in ('information', 'viewpoint', 'attraction')
        or tags.get('highway') in ('trailhead', 'emergency_access_point', 'milestone')
        or tags.get('natural') in ('spring', 'hot_spring')
    ):
        return 14, 14, 14
    if (
        tags.get('highway') == 'bus_stop'
        or amenity == 'bicycle_rental'
        or tags.get('emergency') == 'defibrillator'
    ):
        return 12, 12, 15
    return None


def _cell(x, y):
    return math.floor(x / _CELL), math.floor(y / _CELL)


def _load_obstacles(infile):
    """{cell: [(x, y, half width, half height, first zoom)]}"""
    grid = {}

    def add(tags, x, y):
        size = _obstacle(tags)
        if size:
            grid.setdefault(_cell(x, y), []).append((x, y) + size)

    nodes = (
        osmium.FileProcessor(infile, osmium.osm.NODE)
        .with_filter(osmium.filter.KeyFilter(*{k for k, _ in _OBSTACLES}))  # the quick test first
        .with_filter(osmium.filter.TagFilter(*_OBSTACLES))
    )
    for n in nodes:
        add(n.tags, n.location.lon, _merc(n.location.lat))
    # icons of closed ways; the middle of the corners is near enough
    ways = (
        osmium.FileProcessor(infile)
        .with_locations()
        .with_filter(osmium.filter.EntityFilter(osmium.osm.WAY))
        .with_filter(osmium.filter.TagFilter(*(t for t in _OBSTACLES if t[0] in ('amenity', 'tourism'))))
    )
    for w in ways:
        pts = [(n.lon, n.lat) for n in w.nodes if n.location.valid()]
        if pts and w.is_closed():
            add(w.tags, sum(p[0] for p in pts) / len(pts), _merc(sum(p[1] for p in pts) / len(pts)))
    return grid


def _load_routes(infile, networks):
    """{name: {node id: (x, y)}} of the untagged nodes of the route ways. A way
    of several routes counts for the one whose name process_osm.py gives it."""
    routes = {}
    ways = (
        osmium.FileProcessor(infile)
        .with_locations()
        .with_filter(osmium.filter.EntityFilter(osmium.osm.WAY))
        .with_filter(osmium.filter.KeyFilter('highway'))
    )
    for w in ways:
        if w.id not in networks:
            continue
        route = networks[w.id][-1]
        if route['network'] not in HIKING_NETWORKS or any(
            w.tags.get(k, 'no') != 'no' for k in ('area', 'tunnel')
        ):
            continue
        nodes = routes.setdefault(route['name'], {})
        for n in w.nodes:
            if n.location.valid():
                nodes[n.ref] = (n.lon, _merc(n.lat))
    ids = {i for nodes in routes.values() for i in nodes}
    tagged = {
        n.id
        for n in osmium.FileProcessor(infile, osmium.osm.NODE)
        .with_filter(osmium.filter.EmptyTagFilter())
        .with_filter(osmium.filter.IdFilter(ids))
    }
    seen = set(tagged)
    for nodes in routes.values():  # a node carries one name
        for i in [i for i in nodes if i in seen]:
            del nodes[i]
        seen.update(nodes)
    return {name: nodes for name, nodes in routes.items() if nodes}


class _Zoom:
    """The labels of one zoom."""

    def __init__(self, scale, zoom, obstacles):
        self.scale = scale  # px per degree
        self.zoom = zoom
        self.obstacles = obstacles
        self.labels = {}  # cell -> [(x, y, half width)]

    def hits(self, x, y, half):
        """How much a label there would run into."""
        k, zoom = self.scale, self.zoom
        x1, y1 = _cell(x - (half + 110) / k, y - 60 / k)
        x2, y2 = _cell(x + (half + 110) / k, y + 60 / k)
        found = 0
        for cx in range(x1, x2 + 1):
            for cy in range(y1, y2 + 1):
                for ox, oy, w, h, first in self.obstacles.get((cx, cy), ()):
                    if zoom >= first and abs(ox - x) * k < half + w + 7 and abs(oy - y) * k < 16 + h:
                        found += 1
                for ox, oy, w in self.labels.get((cx, cy), ()):
                    if abs(ox - x) * k < half + w + 4 and abs(oy - y) * k < 20:
                        found += 3
        return found

    def add(self, x, y, half):
        self.labels.setdefault(_cell(x, y), []).append((x, y, half))

    def clear_of(self, x, y, placed, gap):
        gap /= self.scale
        return all(math.hypot(x - a, y - b) >= gap for a, b in placed)

    def thin(self, nodes, used):
        """The nodes, one per 12 px square."""
        k, seen = self.scale / 12, set()
        for i, x, y in nodes:
            square = int(x * k), int(y * k)
            if i not in used and square not in seen:
                seen.add(square)
                yield i, x, y


def _place(routes, zoom, used):
    """[(name, node id)] of the labels at a zoom; adds the nodes to used."""
    out = []
    placed = {name: [] for name in routes}  # all labels of the route
    free = {name: [] for name in routes}  # those sure to fit
    # nodes of a route from its middle outwards; the short routes choose first
    candidates = {name: list(zoom.thin(nodes, used)) for name, nodes in routes.items()}

    def put(name, half, node, fits):
        i, x, y = node
        used.add(i)
        out.append((name, i))
        placed[name].append((x, y))
        if fits:
            free[name].append((x, y))
        zoom.add(x, y, half)

    def put_spares(name, half, nodes, most=None):
        """Labels where they hit the least, for the map to draw what fits."""
        gap = max(_SPARE_GAP, 2 * half + 10)
        scored = sorted((zoom.hits(n[1], n[2], half), at, n) for at, n in enumerate(nodes))
        for h, _, node in scored:
            if zoom.clear_of(node[1], node[2], placed[name], gap):
                put(name, half, node, h == 0)
                if len(placed[name]) == most:
                    return

    halves = {name: _half_width(name, 16) for name in routes}
    for name, nodes in candidates.items():
        half = halves[name]
        sure = next((n for n in nodes if zoom.hits(n[1], n[2], half) == 0), None)
        if sure:
            put(name, half, sure, True)
        else:
            put_spares(name, half, nodes, _SPARE_LABELS)
    for name, nodes in candidates.items():
        for node in nodes:
            _, x, y = node
            if zoom.clear_of(x, y, placed[name], _GAP) and zoom.hits(x, y, halves[name]) == 0:
                put(name, halves[name], node, True)
    # stretches left without a sure label
    for name, nodes in candidates.items():
        put_spares(name, halves[name], [
            n for n in nodes
            if n[0] not in used and zoom.clear_of(n[1], n[2], free[name], 2 * _GAP)
        ])
    return out


def choose(infile, networks):
    """{node id: (route name, zoom)}, where zoom is one of ZOOMS or EVERY_ZOOM.
    networks is hknetworks of process_osm.py. A route without a usable node is
    not in the result."""
    routes = _load_routes(infile, networks)
    if not routes:
        return {}
    obstacles = _load_obstacles(infile)
    chosen = {}
    ordered = {}
    for name, nodes in sorted(routes.items(), key=lambda r: (len(r[1]), r[0])):
        cx = sum(p[0] for p in nodes.values()) / len(nodes)
        cy = sum(p[1] for p in nodes.values()) / len(nodes)
        ordered[name] = sorted(
            ((i, x, y) for i, (x, y) in nodes.items()),
            key=lambda n: (math.hypot(n[1] - cx, n[2] - cy), n[0]),
        )
    few = {name: nodes for name, nodes in ordered.items() if len(nodes) < _FEW_NODES}
    many = {name: nodes for name, nodes in ordered.items() if name not in few}
    zooms = [_Zoom(512 * 2 ** z / 360, z, obstacles) for z in ZOOMS]
    for name, nodes in few.items():
        half = _half_width(name, 16)
        i, x, y = min(nodes, key=lambda n: sum(z.hits(n[1], n[2], half) for z in zooms))
        chosen[i] = name, EVERY_ZOOM
        for z in zooms:
            z.add(x, y, half)
    used = set()
    for z in zooms:
        for name, i in _place(many, z, used):
            chosen[i] = name, z.zoom
    return chosen
