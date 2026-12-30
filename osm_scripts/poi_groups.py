"""Group dense POIs into capsules that carry a number.

At city zooms the restaurants, and in their overlay the air-raid shelters, used
to cover the map with one icon each. Here near ones are put together, and a new
node per group carries what the capsule says: how many restaurants there are, or
how many people the shelters hold. Each zoom has its own set of nodes:

    food14, food15, food16 = 1, 5, 10, 50, 100              restaurants, at least
    ads13 ... ads16 = 0, 100, 1000, ... 100000              people, at least

At z16 only groups of five or more get a capsule. Their members are tagged
food16in / ads16in, so that the theme leaves them out at that zoom; the others
keep their own icon. From z17 on everything is drawn by itself.

Sizes are pixels of a Mapsforge map at tile size 256.
"""

import collections
import heapq
import math
import re

import numpy as np
import osmium

NODE_BASE = 170000000000  # block 7 of the id layout in tools/osmium-append.sh

_RADIUS = 34.4  # of a group; in Taiwan 600 m at z13, 300 m, 150 m, 75 m at z16
_WIDE = 1.5 * _RADIUS  # the shelters are denser
_JOIN = 1.5  # a point just outside a circle still joins, up to this many radii
_LAST_ZOOM, _LAST_MIN = 16, 5  # smaller groups stay icons at the last zoom
_HARD, _SOFT = 1000, 60  # costs of covering something, against pixels moved
_HEIGHT = 20
_CELL = 80
_GRID = np.array([(i * 12, j * 10) for i in range(-4, 5) for j in range(-4, 5)], float)
_MAX_SPOTS = 60  # members tried as the place of a capsule

# kind: ({zoom: radius}, numbers, capsule widths, whether the theme draws it whatever is there)
_FOOD = (
    'food', {14: _RADIUS, 15: _RADIUS, 16: _RADIUS}, (100, 50, 10, 5, 1),
    {100: 51, 50: 43, 10: 43, 5: 35, 1: 35}, False,
)
_ADS = (
    'ads', {13: _WIDE, 14: _WIDE, 15: _WIDE, 16: _RADIUS}, (100000, 50000, 20000, 10000, 5000, 1000, 100, 0),
    {100000: 55, 50000: 47, 20000: 47, 10000: 47, 5000: 47, 1000: 47, 100: 53, 0: 18}, True,
)

_PEOPLE_KEYS = (  # the counties' lists name the column differently
    'desc:可容納人數', 'desc:容量', 'desc:容量自動計算', 'desc:新計算容量值', 'desc:新計算容量', 'desc:分配容量',
)
_AREA_TAGS = tuple((k, v) for k, values in (
    ('amenity', ('restaurant', 'shelter', 'police', 'fire_station', 'embassy', 'bus_station',
                 'bicycle_rental', 'toilets', 'drinking_water')),
    ('tourism', ('camp_site', 'alpine_hut', 'wilderness_hut')),
    ('railway', ('station', 'halt')),
) for v in values)
_NODE_TAGS = tuple((k, v) for k, values in (
    ('amenity', ('air_defense_shelter',)),
    ('information', ('mobile',)),
    ('highway', ('bus_stop',)),
    ('place', ('city', 'town', 'village', 'suburb', 'quarter', 'neighbourhood', 'hamlet', 'locality', 'islet',
               'island')),
) for v in values)


def _text_width(text):
    return sum(13 if ord(c) > 255 else 8 for c in text)


def _obstacle(tags):
    """(cost, width, first zoom) of what a capsule should not cover, or None."""
    amenity, name = tags.get('amenity'), tags.get('name', '')
    if tags.get('information') == 'mobile' or tags.get('tourism') in ('camp_site', 'alpine_hut', 'wilderness_hut'):
        return _HARD, 16, 13
    if amenity == 'shelter':
        return _HARD, 16, 15
    if tags.get('railway') in ('station', 'halt'):
        return _HARD, max(16, _text_width(name)), 13
    if amenity in ('police', 'fire_station', 'embassy', 'bus_station'):
        return _HARD, 16, 14
    if amenity in ('bicycle_rental', 'toilets', 'drinking_water') or tags.get('highway') == 'bus_stop':
        return _SOFT, 16, 15
    if name and 'place' in tags:
        return _HARD, _text_width(name), 13
    return None


def _people(tags):
    for key in _PEOPLE_KEYS:
        number = re.fullmatch(r'(\d+)(\.\d+)?', re.sub(r'[,\s人]', '', tags.get(key, '')))
        if number:
            return int(number[1])
    number = re.search(r'\((\d+)\)$', tags.get('name', ''))
    return int(number[1]) if number else 0


def _load(infile, late_places):
    """(restaurants, shelters, obstacles). The first two are {key: (lon, lat,
    weight)}, an obstacle is (lon, lat, cost, width, first zoom)."""
    food, ads, obstacles, seen = {}, {}, [], set()
    fp = (
        osmium.FileProcessor(infile)
        .with_areas(osmium.filter.TagFilter(*_AREA_TAGS))
        .with_filter(osmium.filter.EntityFilter(osmium.osm.NODE | osmium.osm.AREA))
        .with_filter(osmium.filter.TagFilter(*_AREA_TAGS, *_NODE_TAGS))
    )
    for o in fp:
        if isinstance(o, osmium.osm.Area):
            key = ('w' if o.from_way() else 'r', o.orig_id())
            pts = [(n.lon, n.lat) for ring in o.outer_rings() for n in ring]
            if not pts:  # broken geometry
                continue
            # the middle of the box, where Mapsforge puts the icon
            lon, lat = ((min(c) + max(c)) / 2 for c in zip(*pts))
        else:
            key, lon, lat = ('n', o.id), o.location.lon, o.location.lat
        amenity = o.tags.get('amenity')
        if amenity == 'restaurant':
            food[key] = lon, lat, 1
        elif amenity == 'air_defense_shelter':
            tags = dict(o.tags)
            # some places are listed twice; count their people once
            same = (lon, lat, frozenset(tags.items()))
            ads[key] = lon, lat, 0 if same in seen else _people(tags)
            seen.add(same)
        obstacle = _obstacle(o.tags)
        if obstacle and not (key[0] == 'n' and key[1] in late_places):
            obstacles.append((lon, lat, *obstacle))
    return food, ads, obstacles


def _project(points, zoom):
    """Web Mercator pixels at zoom, y down."""
    p = np.asarray(points, float).reshape(-1, 2)
    size = 256 * 2 ** zoom
    y = 0.5 - np.arcsinh(np.tan(np.radians(p[:, 1]))) / (2 * math.pi)
    return np.column_stack(((p[:, 0] + 180) / 360 * size, y * size))


def _unproject(x, y, zoom):
    size = 256 * 2 ** zoom
    return x / size * 360 - 180, math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * y / size))))


def _group(xy, radius, least):
    """Lists of indices into xy: circles over the densest spots first, then
    every point joins the nearest centre. Groups below least are left out."""
    grid = collections.defaultdict(list)
    for i, (x, y) in enumerate(xy):
        grid[int(x // radius), int(y // radius)].append(i)

    def within(x, y):
        cx, cy = int(x // radius), int(y // radius)
        return [
            j for a in (cx - 1, cx, cx + 1) for b in (cy - 1, cy, cy + 1) for j in grid.get((a, b), ())
            if math.hypot(xy[j][0] - x, xy[j][1] - y) <= radius
        ]

    near = [within(x, y) for x, y in xy]
    free = [True] * len(xy)
    centres = collections.defaultdict(list)
    heap = [(-len(n), i) for i, n in enumerate(near)]
    heapq.heapify(heap)
    while heap:
        count, i = heapq.heappop(heap)
        if not free[i]:
            continue
        members = [j for j in near[i] if free[j]]
        if len(members) < least:
            continue
        if len(members) != -count:
            heapq.heappush(heap, (-len(members), i))
            continue
        centres[int(xy[i][0] // radius), int(xy[i][1] // radius)].append(i)
        for j in members:
            free[j] = False
    groups = collections.defaultdict(list)
    for i, (x, y) in enumerate(xy):
        cx, cy = int(x // radius), int(y // radius)
        best = min((
            (math.hypot(xy[j][0] - x, xy[j][1] - y), j)
            for a in range(cx - 2, cx + 3) for b in range(cy - 2, cy + 3) for j in centres.get((a, b), ())
        ), default=(math.inf, 0))
        if best[0] <= _JOIN * radius:
            groups[best[1]].append(i)
    return [g for g in groups.values() if len(g) >= least]


def _spot(members, width, placed, always):
    """Where to put a capsule: near the middle of its members, close to one of
    them, and clear of the obstacles and capsules in placed."""
    middle = members.mean(0)
    spots = members[::math.ceil(len(members) / _MAX_SPOTS)]
    cand = np.vstack((spots, middle + _GRID))
    cost = np.hypot(*(cand - middle).T)
    cost[len(spots):] += 15  # a real place is the better spot
    dist = np.sqrt(((cand[:, None] - spots[None]) ** 2).sum(2)).min(1)
    cost += np.maximum(0, dist - 10) * 4
    # Mapsforge 0.25 draws an icon wider than high too far up, by half the
    # difference; other apps may not, so both places are kept clear
    lift = (width - 18) / 2
    cx, cy = int(middle[0] // _CELL), int(middle[1] // _CELL)
    near = [q for a in range(cx - 2, cx + 3) for b in range(cy - 2, cy + 3) for q in placed.get((a, b), ())]
    if near:
        q = np.array(near)
        dx = np.abs(cand[:, None, 0] - q[None, :, 0])
        up = cand[:, None, 1] - q[None, :, 1]
        # capsules are all drawn too far up, by nearly the same
        top = _HEIGHT + np.where(q[:, 4] > 0, 0, lift)
        cost += ((dx < (width + q[:, 3]) / 2 + 2) & (up < top) & (up > -_HEIGHT)) @ q[:, 2]
    if not always:
        # an icon over a tile's edge is dropped when the next tile was drawn
        # first, and so is one under a name that reaches over the edge
        x, y = (cand % 256).T
        cost += 400 * ((x < width / 2 + 2) | (x > 254 - width / 2) | (y < 11 + lift) | (y > 245))
        cost += 20 * ((x < width / 2 + 40) | (x > 216 - width / 2))
    return cand[cost.argmin()]


def _capsules(points, obstacles, kind, members_in):
    name, zooms, numbers, widths, always = kind
    keys = sorted(points)
    lonlat = [points[k][:2] for k in keys]
    weight = [points[k][2] for k in keys]
    for zoom, radius in zooms.items():
        xy = _project(lonlat, zoom)
        placed = collections.defaultdict(list)
        seen = [o for o in obstacles if o[4] <= zoom]
        for (x, y), o in zip(_project([o[:2] for o in seen], zoom), seen):
            placed[int(x // _CELL), int(y // _CELL)].append((x, y, o[2], o[3], 0))
        groups = _group(xy.tolist(), radius, _LAST_MIN if zoom == _LAST_ZOOM else 1)
        for total, g in sorted(((sum(weight[i] for i in g), g) for g in groups), key=lambda t: (-t[0], t[1])):
            number = next(n for n in numbers if total >= n)
            x, y = _spot(xy[g], widths[number], placed, always)
            placed[int(x // _CELL), int(y // _CELL)].append((x, y, _HARD, widths[number], 1))
            yield (*_unproject(x, y, zoom), {f'{name}{zoom}': str(number)})
            if zoom == _LAST_ZOOM:
                for i in g:
                    members_in[keys[i]] = f'{name}{zoom}in'


def choose(infile, late_places=()):
    """(capsules, members): the capsules as (lon, lat, tags), and {('n' | 'w' |
    'r', id): tag} of the POIs a z16 capsule stands for. late_places are nodes
    whose names show after the capsules."""
    food, ads, obstacles = _load(infile, late_places)
    capsules, members = [], {}
    for points, kind in ((food, _FOOD), (ads, _ADS)):
        if points:
            capsules.extend(_capsules(points, obstacles, kind, members))
    return capsules, members


def write_nodes(capsules, outfile):
    writer = osmium.SimpleWriter(outfile, overwrite=True)
    for i, (lon, lat, tags) in enumerate(capsules):
        writer.add_node(osmium.osm.mutable.Node(id=NODE_BASE + i, location=(lon, lat), tags=tags))
    writer.close()
