import math
import os
import subprocess
import sys

import osmium
import osmium.filter

_TOOLS_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', 'tools'))
if _TOOLS_DIR not in sys.path:
    sys.path.insert(0, _TOOLS_DIR)

import poi_groups
import road_labels
import route_labels
from pbf_utils import run_parallel_pbf

hknetworks = {}
national_park = {}
strict_protected = {}
summit_boards = {}
park_walks = set()
lone_clinics = set()  # ('n' | 'w' | 'r', id)
labelled_stops = set()  # node ids
city_hamlets = set()  # node ids
surplus_names = set()  # way ids, road_labels.py
parallel_names = {}  # way id -> name_par, road_labels.py
route_label_nodes = {}  # node id -> (route name, zoom), route_labels.py
labelled_routes = {}  # name -> name:en of the routes with such nodes
grouped_pois = {}  # ('n' | 'w' | 'r', id) -> tag of POIs a z16 capsule stands for, poi_groups.py

_ADDR_DROP_KEYS = (
    'addr:TW:dataset',
    'addr:country',
    'addr:province',
    'addr:city',
    'addr:district',
    'addr:postcode',
    'addr:hamlet',
    'addr:neighbourhood',
    'addr:place',
    'addr:street',
    'addr:housenumber',
    'addr:housenumber_1',
    'addr:floor',
    'addr:unit',
)
_TOUGH_VIS = frozenset(('bad', 'horrible', 'no'))
_TOUGH_SAC = frozenset(('demanding_alpine_hiking', 'difficult_alpine_hiking'))
_HEALTH_CENTRE = ('衛生所', '衛生室')
_TRAIL_HW = frozenset(('footway', 'path'))
_SIDEWALK = frozenset(('sidewalk', 'crossing', 'traffic_island', 'access_aisle'))
_TRAIL_KEYS = ('name', 'hknetwork', 'network', 'sac_scale', 'trail_visibility')
_MEDICAL = tuple(('amenity', v) for v in ('clinic', 'doctors', 'hospital', 'pharmacy'))
_LONE_CLINIC_M = 1000
_LONE_CLINIC_MAX_OTHERS = 2
_STOP_ROUTE_M = 150
_STOP_ALONE_M = 500
_STOP_ALONE_MAX_OTHERS = 3
_HAMLET_ROUTE_M = 150
_HAMLET_ROADS_M = 500
_HAMLET_CITY_ROADS = 12  # km of road per square km
_ROADS = frozenset((
    'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street',
    'primary_link', 'secondary_link',
))
_TOP_BAIYUE = frozenset(('玉山', '北大武山', '雪山主峰'))


class NationalParkLoader(osmium.SimpleHandler):
    def relation(self, r):
        if not r.members:
            return
        if r.tags['boundary'] == 'national_park':
            parks = {'name': r.tags['name'], 'name:en': r.tags['name:en']}
            for m in r.members:
                if m.role == 'outer' and m.type == 'w':
                    national_park[m.ref] = parks


class StrictProtectedLoader(osmium.SimpleHandler):
    def relation(self, r):
        if not r.members:
            return
        if r.tags['boundary'] == 'protected_area' and r.tags['protect_class'] == '1':
            ways = {'name': r.tags['name'], 'name:en': r.tags['name:en']}
            for m in r.members:
                if m.role == 'outer' and m.type == 'w':
                    strict_protected[m.ref] = ways


class SummitBoardLoader(osmium.SimpleHandler):
    def node(self, n):
        lon, lat = n.location.lon, n.location.lat
        summit_boards.setdefault((int(lon * 100), int(lat * 100)), []).append((lon, lat))


def near_summit_board(lon, lat, radius=100):
    # grid cells are 0.01 deg (~1 km), so the 3x3 neighbourhood covers radius
    cx, cy = int(lon * 100), int(lat * 100)
    cos_lat = math.cos(math.radians(lat)) * 111320
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            pts = summit_boards.get((cx + i, cy + j))
            if not pts:
                continue
            for x, y in pts:
                dx = (x - lon) * cos_lat
                dy = (y - lat) * 110540
                if math.hypot(dx, dy) < radius:
                    return True
    return False


def round_float(value):
    try:
        return str(round(float(value)))
    except ValueError:
        return None


def is_sidewalk(tags):
    return (
        tags.get('footway') in _SIDEWALK
        or tags.get('path') in ('sidewalk', 'crossing')
        or tags.get('cycleway') in ('sidewalk', 'crossing')
    )


def _in_rings(x, y, rings):
    # even-odd rule over all rings, so holes come out by themselves
    inside = False
    for ring in rings:
        x1, y1 = ring[-1]
        for x2, y2 in ring:
            if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                inside = not inside
            x1, y1 = x2, y2
    return inside


def _load_park_walks(infile):
    """Fill park_walks: footways with no name and no trail tag, at least 90% of
    whose length is inside one leisure=park. Needs hknetworks loaded."""
    parks = []
    walks = []
    fp = (
        osmium.FileProcessor(infile)
        .with_areas(osmium.filter.TagFilter(('leisure', 'park')))
        .with_filter(osmium.filter.EntityFilter(osmium.osm.WAY | osmium.osm.AREA))
        .with_filter(osmium.filter.TagFilter(('leisure', 'park'), ('highway', 'footway')))
    )
    for o in fp:
        tags = o.tags
        if isinstance(o, osmium.osm.Area):
            if tags.get('leisure') != 'park':
                continue
            rings = []
            for outer in o.outer_rings():
                rings.append([(n.lon, n.lat) for n in outer])
                rings.extend([(n.lon, n.lat) for n in inner] for inner in o.inner_rings(outer))
            parks.append(rings)
        elif (
            tags.get('highway') == 'footway'
            and o.id not in hknetworks
            and tags.get('area') != 'yes'
            and not any(k in tags for k in _TRAIL_KEYS)
            and not is_sidewalk(tags)
        ):
            walks.append((o.id, [(n.lon, n.lat) for n in o.nodes if n.location.valid()]))

    grid = {}  # 0.01 deg cells -> parks whose bounding box touches the cell
    for i, rings in enumerate(parks):
        xs = [p[0] for ring in rings for p in ring]
        ys = [p[1] for ring in rings for p in ring]
        for cx in range(math.floor(min(xs) * 100), math.floor(max(xs) * 100) + 1):
            for cy in range(math.floor(min(ys) * 100), math.floor(max(ys) * 100) + 1):
                grid.setdefault((cx, cy), []).append(i)

    for wid, pts in walks:
        total = 0.0
        inside = {}
        for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
            length = math.hypot((x2 - x1) * math.cos(math.radians(y1)), y2 - y1)
            total += length
            for k in (0.1, 0.3, 0.5, 0.7, 0.9):  # middles of five equal parts
                x, y = x1 + (x2 - x1) * k, y1 + (y2 - y1) * k
                for i in grid.get((math.floor(x * 100), math.floor(y * 100)), ()):
                    if _in_rings(x, y, parks[i]):
                        inside[i] = inside.get(i, 0.0) + length / 5
        if inside and max(inside.values()) >= 0.9 * total:
            park_walks.add(wid)


def _segment_distance(px, py, x1, y1, x2, y2):
    dx, dy = x2 - x1, y2 - y1
    sq = dx * dx + dy * dy
    k = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / sq)) if sq else 0.0
    return math.hypot(px - x1 - k * dx, py - y1 - k * dy)


def _points(infile, tag_filter):
    """(key, lon, lat, amenity) of every node and area with one of the tags; an
    area counts at the middle of its corners."""
    fp = (
        osmium.FileProcessor(infile)
        .with_areas(osmium.filter.TagFilter(*tag_filter))
        .with_filter(osmium.filter.EntityFilter(osmium.osm.NODE | osmium.osm.AREA))
        .with_filter(osmium.filter.TagFilter(*tag_filter))
    )
    for o in fp:
        if isinstance(o, osmium.osm.Area):
            key = ('w' if o.from_way() else 'r', o.orig_id())
            pts = [(n.lon, n.lat) for ring in o.outer_rings() for n in ring]
            if not pts:  # broken geometry
                continue
            lon = sum(p[0] for p in pts) / len(pts)
            lat = sum(p[1] for p in pts) / len(pts)
        else:
            key, lon, lat = ('n', o.id), o.location.lon, o.location.lat
        yield key, lon, lat, o.tags.get('amenity')


def _load_lone_clinics(infile):
    """Fill lone_clinics: clinics with at most two other medical places within
    1 km, as in mountain villages. A city clinic always has more."""
    grid = {}  # 0.01 deg cells -> (key, lon, lat)
    clinics = []
    for key, lon, lat, amenity in _points(infile, _MEDICAL):
        grid.setdefault((math.floor(lon * 100), math.floor(lat * 100)), []).append((key, lon, lat))
        if amenity in ('clinic', 'doctors'):
            clinics.append((key, lon, lat))
    for key, lon, lat in clinics:
        mx, my = math.cos(math.radians(lat)) * 111320, 110540
        rx, ry = _LONE_CLINIC_M / mx, _LONE_CLINIC_M / my
        others = sum(
            k != key and math.hypot((x - lon) * mx, (y - lat) * my) < _LONE_CLINIC_M
            for cx in range(math.floor((lon - rx) * 100), math.floor((lon + rx) * 100) + 1)
            for cy in range(math.floor((lat - ry) * 100), math.floor((lat + ry) * 100) + 1)
            for k, x, y in grid.get((cx, cy), ())
        )
        if others <= _LONE_CLINIC_MAX_OTHERS:
            lone_clinics.add(key)


def _add_near(pts, grid, radius, near):
    """Add to near the keys of the points in grid within radius of the line."""
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        mx = math.cos(math.radians(y1)) * 111320
        my = 110540
        rx, ry = radius / mx, radius / my
        for cx in range(math.floor((min(x1, x2) - rx) * 100), math.floor((max(x1, x2) + rx) * 100) + 1):
            for cy in range(math.floor((min(y1, y2) - ry) * 100), math.floor((max(y1, y2) + ry) * 100) + 1):
                for key, lon, lat in grid.get((cx, cy), ()):
                    if key not in near and _segment_distance(
                        0, 0, (x1 - lon) * mx, (y1 - lat) * my, (x2 - lon) * mx, (y2 - lat) * my
                    ) < radius:
                        near.add(key)


def _load_bus_stops(infile):
    """{(cell x, cell y): [(id, lon, lat, name)]} of the named bus stops, in
    0.01 deg cells. Fills labelled_stops with those that have at most three
    other stop names within 500 m, as in the mountains; the two sides of a road
    share a name. A city stop nearly always has more."""
    grid = {}
    fp = (
        osmium.FileProcessor(infile, osmium.osm.NODE)
        .with_filter(osmium.filter.TagFilter(('highway', 'bus_stop'), ('highway', 'platform')))
    )
    for n in fp:
        if 'name' not in n.tags or (n.tags['highway'] == 'platform' and n.tags.get('bus') != 'yes'):
            continue
        lon, lat = n.location.lon, n.location.lat
        grid.setdefault((math.floor(lon * 100), math.floor(lat * 100)), []).append((n.id, lon, lat, n.tags['name']))
    for stops in grid.values():
        for id, lon, lat, name in stops:
            mx, my = math.cos(math.radians(lat)) * 111320, 110540
            rx, ry = _STOP_ALONE_M / mx, _STOP_ALONE_M / my
            others = {
                other
                for cx in range(math.floor((lon - rx) * 100), math.floor((lon + rx) * 100) + 1)
                for cy in range(math.floor((lat - ry) * 100), math.floor((lat + ry) * 100) + 1)
                for _, x, y, other in grid.get((cx, cy), ())
                if other != name and math.hypot((x - lon) * mx, (y - lat) * my) < _STOP_ALONE_M
            }
            if len(others) <= _STOP_ALONE_MAX_OTHERS:
                labelled_stops.add(id)
    return grid


def _load_hamlets(infile):
    """The named place=hamlet and quarter nodes, (id, lon, lat) by 0.01 deg cell."""
    grid = {}
    fp = (
        osmium.FileProcessor(infile, osmium.osm.NODE)
        .with_filter(osmium.filter.TagFilter(('place', 'hamlet'), ('place', 'quarter')))
    )
    for n in fp:
        if 'name' in n.tags:
            lon, lat = n.location.lon, n.location.lat
            grid.setdefault((math.floor(lon * 100), math.floor(lat * 100)), []).append((n.id, lon, lat))
    return grid


def _add_road_length(pts, grid, roads):
    """Add the length of the line's segments to roads[key] of the points in
    grid within _HAMLET_ROADS_M of the segment's middle."""
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        lon, lat = (x1 + x2) / 2, (y1 + y2) / 2
        mx, my = math.cos(math.radians(lat)) * 111320, 110540
        rx, ry = _HAMLET_ROADS_M / mx, _HAMLET_ROADS_M / my
        for cx in range(math.floor((lon - rx) * 100), math.floor((lon + rx) * 100) + 1):
            for cy in range(math.floor((lat - ry) * 100), math.floor((lat + ry) * 100) + 1):
                for key, x, y in grid.get((cx, cy), ()):
                    if math.hypot((x - lon) * mx, (y - lat) * my) < _HAMLET_ROADS_M:
                        roads[key] = roads.get(key, 0) + math.hypot((x2 - x1) * mx, (y2 - y1) * my)


def _load_near_trails(infile):
    """Add the bus stops near a hiking route to labelled_stops. Fill
    city_hamlets: the hamlets and quarters among dense roads, away from hiking
    routes; in Taiwan old place names all over the cities are place=hamlet,
    like the mountain villages. Needs hknetworks loaded."""
    stops = {
        cell: [(id, lon, lat) for id, lon, lat, _ in found]
        for cell, found in _load_bus_stops(infile).items()
    }
    hamlets = _load_hamlets(infile)
    roads = {}  # hamlet -> metres of road around
    trail_hamlets = set()
    if not stops and not hamlets:
        return

    fp = (
        osmium.FileProcessor(infile)
        .with_locations()
        .with_filter(osmium.filter.EntityFilter(osmium.osm.WAY))
        .with_filter(osmium.filter.KeyFilter('highway'))
    )
    for w in fp:
        if w.id in hknetworks:
            targets = (
                (stops, _STOP_ROUTE_M, labelled_stops),
                (hamlets, _HAMLET_ROUTE_M, trail_hamlets),
            )
        else:
            targets = ()
        is_road = w.tags.get('highway') in _ROADS
        if not targets and not is_road:
            continue
        pts = [(n.lon, n.lat) for n in w.nodes if n.location.valid()]
        for grid, radius, near in targets:
            _add_near(pts, grid, radius, near)
        if is_road:
            _add_road_length(pts, hamlets, roads)
    dense = _HAMLET_CITY_ROADS * 1000 * math.pi * (_HAMLET_ROADS_M / 1000) ** 2
    city_hamlets.update(k for k, length in roads.items() if length > dense and k not in trail_hamlets)


def _load_route_labels(infile):
    """Fill route_label_nodes and labelled_routes. Needs hknetworks loaded."""
    route_label_nodes.update(route_labels.choose(infile, hknetworks))
    names = {name for name, _ in route_label_nodes.values()}
    for networks in hknetworks.values():
        if networks[-1]['name'] in names:
            labelled_routes[networks[-1]['name']] = networks[-1]['name:en']


class HknetworkLoader(osmium.SimpleHandler):
    def relation(self, r):
        if not r.members:
            return
        if r.tags.get('access', '') == 'no':
            return
        network = {
            'name': r.tags['name'],
            'name:en': r.tags['name:en'],
            'network': r.tags['network'],
            'ref': r.tags.get('ref', ''),
        }
        for m in r.members:
            hknetworks.setdefault(m.ref, []).append(network)


def my_g_format(the_float):
    return f"{the_float:.2f}".rstrip('0').rstrip('.')


def _strip_disused_tags(tags):
    disused = None
    for k in tags:
        if k.startswith('disused:'):
            if disused is None:
                disused = [k]
            else:
                disused.append(k)
    if disused is not None:
        for k in disused:
            del tags[k]


def _load_metadata_from_file(infile):
    """Single C++-filtered pass to populate hknetworks, national_park,
    strict_protected, and summit_boards directly from the input OSM file."""
    fp = (
        osmium.FileProcessor(infile)
        .with_filter(osmium.filter.EntityFilter(osmium.osm.NODE | osmium.osm.RELATION))
        .with_filter(osmium.filter.KeyFilter('route', 'boundary', 'man_made'))
    )
    for o in fp:
        if isinstance(o, osmium.osm.Relation):
            if not o.members:
                continue
            tags = o.tags
            rtype = tags.get('type')
            if (
                rtype == 'route'
                and tags.get('route') == 'hiking'
                and 'name' in tags
                and 'network' in tags
            ):
                if tags.get('access', '') == 'no':
                    continue
                network = {
                    'name': tags['name'],
                    'name:en': tags['name:en'],
                    'network': tags['network'],
                    'ref': tags.get('ref', ''),
                }
                for m in o.members:
                    hknetworks.setdefault(m.ref, []).append(network)
            elif rtype == 'boundary' and 'name' in tags:
                boundary = tags.get('boundary')
                if boundary == 'national_park':
                    parks = {'name': tags['name'], 'name:en': tags['name:en']}
                    for m in o.members:
                        if m.role == 'outer' and m.type == 'w':
                            national_park[m.ref] = parks
                elif boundary == 'protected_area' and tags.get('protect_class') == '1':
                    ways = {'name': tags['name'], 'name:en': tags['name:en']}
                    for m in o.members:
                        if m.role == 'outer' and m.type == 'w':
                            strict_protected[m.ref] = ways
        elif isinstance(o, osmium.osm.Node) and o.tags.get('man_made') == 'summit_board':
            lon, lat = o.location.lon, o.location.lat
            summit_boards.setdefault((int(lon * 100), int(lat * 100)), []).append((lon, lat))


class MapsforgeHandler(osmium.SimpleHandler):
    def __init__(self, writer, strip_disused=False):
        osmium.SimpleHandler.__init__(self)
        self.writer = writer
        self.strip_disused = strip_disused

    def node(self, n):
        if len(n.tags) == 0:
            if n.id in route_label_nodes:
                name, zoom = route_label_nodes[n.id]
                self.writer.add_node(n.replace(tags={
                    'route_label': str(zoom),
                    'name': name,
                    'name:en': labelled_routes[name],
                }))
                return
            if n.id not in hknetworks:
                self.writer.add_node(n)
                return
            tags = {}
            had_tags = False
        else:
            tags = dict(n.tags)
            had_tags = True
            if self.strip_disused:
                _strip_disused_tags(tags)

        if n.id in hknetworks:
            self.handle_hknetwork_node(n.id, tags)

        if tags:
            if tags.get('man_made') == 'summit_board':
                self.handle_summit_board(tags)
            elif tags.get('natural') == 'peak':
                self.handle_peak(tags, n.location)
            elif tags.get('natural') == 'spring' and tags.get('drinking_water') == 'yes':
                self.handle_drinking_spring(tags)
            elif tags.get('information') == 'mobile':
                self.handle_mobile_sign(tags)
            elif (
                tags.get('highway') == 'milestone'
                and tags.get('tourism') == 'information'
                and tags.get('information') == 'route_marker'
            ):
                self.handle_trail_milestone(tags)
            elif tags.get('highway') == 'emergency_access_point':
                self.handle_eap(tags)
            elif tags.get('highway') == 'platform' and tags.get('bus') == 'yes':
                self.handle_bus_platform(tags)
            elif tags.get('amenity') == 'bicycle_rental':
                self.handle_bicycle_rental(tags)
            elif tags.get('amenity') in ('clinic', 'doctors'):
                self.handle_clinic(('n', n.id), tags)

            if n.id in labelled_stops:
                tags['bus_label'] = 'trail'
            if n.id in city_hamlets:
                tags['in_city'] = 'yes'

            if 'addr:housenumber' in tags:
                self.handle_house_number(tags)

            if ('n', n.id) in grouped_pois:
                tags[grouped_pois['n', n.id]] = 'yes'

            tags['osm_id'] = f"P/{n.id}"
            n = n.replace(tags=tags)
        elif had_tags:
            n = n.replace(tags=tags)
        self.writer.add_node(n)

    def way(self, w):
        if len(w.tags) == 0 and w.id not in national_park and w.id not in strict_protected:
            self.writer.add_way(w)
            return
        had_tags = len(w.tags) > 0
        tags = dict(w.tags)
        if had_tags and self.strip_disused:
            _strip_disused_tags(tags)

        if w.id in hknetworks and 'highway' in tags:
            self.handle_hknetwork_way(w.id, tags)
        if w.id in national_park:
            self.handle_national_park(w.id, tags)
        if w.id in strict_protected:
            self.handle_strict_protected(w.id, tags)

        if tags:
            if tags.get('highway') == 'footway':
                self.handle_walk(w.id, tags)

            if tags.get('amenity') == 'bicycle_rental':
                self.handle_bicycle_rental(tags)
            elif tags.get('amenity') in ('clinic', 'doctors'):
                self.handle_clinic(('w', w.id), tags)
            elif tags.get('highway') in _TRAIL_HW:
                if tags.get('access') == 'no':
                    self.handle_no_access_trail(tags)
                elif tags.get('trail_visibility') in _TOUGH_VIS or tags.get('sac_scale') in _TOUGH_SAC:
                    self.handle_tough_trail(tags)

            if w.id in surplus_names:
                tags['name_rep'] = 'yes'
            if w.id in parallel_names:
                tags['name_par'] = parallel_names[w.id]

            if 'addr:housenumber' in tags:
                self.handle_house_number(tags)

            if ('w', w.id) in grouped_pois:
                tags[grouped_pois['w', w.id]] = 'yes'

            tags['osm_id'] = f"W/{w.id}"
            w = w.replace(tags=tags)
        elif had_tags:
            w = w.replace(tags=tags)
        self.writer.add_way(w)

    def relation(self, r):
        if len(r.tags) == 0:
            self.writer.add_relation(r)
            return
        tags = dict(r.tags)
        if self.strip_disused:
            _strip_disused_tags(tags)

        if tags:
            if tags.get('amenity') == 'bicycle_rental':
                self.handle_bicycle_rental(tags)
            elif tags.get('amenity') in ('clinic', 'doctors'):
                self.handle_clinic(('r', r.id), tags)

            if 'addr:housenumber' in tags:
                self.handle_house_number(tags)

            if ('r', r.id) in grouped_pois:
                tags[grouped_pois['r', r.id]] = 'yes'

            tags['osm_id'] = f"R/{r.id}"
        r = r.replace(tags=tags)
        self.writer.add_relation(r)

    def handle_eap(self, tags):
        ## handle zl tag
        if tags.get('ref'):
            try:
                ref = int(tags.get('ref'))
                if ref % 4 == 1:
                    tags['zl'] = '0'
                elif ref % 2 == 1:
                    tags['zl'] = '1'
                else:
                    tags['zl'] = '2'
            except ValueError:
                tags['zl'] = '1'
        else:
            tags['zl'] = '1'

        if tags.get('name') is None:
            if tags.get('ref') is None:
                tags['name'] = '救援樁'
            else:
                tags['name'] = '樁' + tags['ref']
        if tags.get('name:en') is None:
            if tags.get('ref') is None:
                tags['name:en'] = 'emergency'
            else:
                tags['name:en'] = '#' + tags['ref']

    def handle_mobile_sign(self, tags):
        operator_tag = 'internet_access:operator'

        if tags.get(operator_tag):
            operator = tags.get(operator_tag)

            name = '通訊點 ('
            if '中華' in operator:
                name += '中華,'
            if '遠傳' in operator:
                name += '遠傳,'
            if '星' in operator:
                name += '台星,'
            if '哥' in operator:
                name += '台哥大,'
            if '亞太' in operator:
                name += '亞太,'
            name = name.rstrip(',')  # get rid the last ','
            name += ',112)'
            tags['name'] = name

            en_name = 'mobile ('
            if '中華' in operator:
                en_name += 'CHT,'
            if '遠傳' in operator:
                en_name += 'FET,'
            if '星' in operator:
                en_name += 'T STAR,'
            if '哥' in operator:
                en_name += 'TWM,'
            if '亞太' in operator:
                en_name += 'A+,'
            en_name = en_name.rstrip(',')
            en_name += ',112)'
            tags['name:en'] = en_name

    def handle_drinking_spring(self, tags):
        if tags.get('name') is None:
            tags['name'] = '取水點'
        if tags.get('name:en') is None:
            tags['name:en'] = 'water'

    def handle_bus_platform(self, tags):
        tags['highway'] = 'bus_stop'
        tags.pop('bus')

    def handle_trail_milestone(self, tags):
        tags.pop('highway')
        tags.pop('tourism')
        tags['information'] = 'trail_milestone'

        name = ''
        # name += tags.get('network', '')  default removed network
        if tags.get('distance'):
            try:
                distance = float(tags.get('distance'))
                name += my_g_format(distance) + 'K'
                distance_n = int(round(distance, 1) * 10.0)
                if distance_n % 10 == 0:
                    tags['zl'] = '0'
                elif distance_n % 5 == 0:
                    tags['zl'] = '1'
                else:
                    tags['zl'] = '2'
            except ValueError:
                name += tags.get('distance')
        else:
            tags['zl'] = '1'

        if name:
            tags['name'] = name
            tags['name:en'] = name

    def handle_peak(self, tags, location):
        tags.pop('name', None)
        tags.pop('name:en', None)
        tags.pop('name:zh', None)
        tags['is_in'] = 'taiwan'
        # the nearby summit_board already shows ele in its name
        if near_summit_board(location.lon, location.lat):
            tags.pop('ele', None)

    def handle_summit_board(self, tags):
        ref = tags.get('ref')
        name = tags.get('name')
        if ref is not None:
            if name is None or '百岳#' not in ref:
                del tags['ref']
            else:
                # Split ref by semicolon and extract classification names (before '#')
                ref_parts = ref.split(';')
                classifications = set()
                for part in ref_parts:
                    if '#' in part:
                        classification = part.split('#')[0]
                        classifications.add(classification)

                # Check for exact classification names
                has_baiyue = '百岳' in classifications
                has_xiaobaiyue = '小百岳' in classifications

                if has_baiyue:
                    # Baiyue takes priority
                    if name in _TOP_BAIYUE:
                        tags['zl'] = '0'
                        tags['cat'] = 'baiyue'
                    else:
                        tags['zl'] = '1'
                        tags['cat'] = 'baiyue'
                elif has_xiaobaiyue:
                    tags['zl'] = '2'
                    tags['cat'] = 'xiaobaiyue'

                tags['ref'] = f'({ref})'

        ele = tags.get('ele')
        if ele is not None and name is not None:
            ele = round_float(ele.split(';')[0])
            if ele is not None:
                # name:zh too: complete_name.py fills it, and zh-preferring apps read it
                for k in ('name', 'name:en', 'name:zh'):
                    if tags.get(k):
                        tags[k] = f'{tags[k]}, {ele}m'

    def handle_hknetwork_node(self, id, tags):
        for network in hknetworks[id]:
            tags['hike_node'] = network['network']

    def handle_hknetwork_way(self, id, tags):
        for network in hknetworks[id]:
            tags['hknetwork'] = network['network']
            tags['ref'] = network['name']
            tags['ref:en'] = network['name:en']
        if tags['ref'] in labelled_routes:
            tags['route_label'] = 'no'  # written on nodes instead

    def handle_national_park(self, id, tags):
        tags['name'] = national_park[id]['name']
        tags['name:en'] = national_park[id]['name:en']
        tags['type'] = 'boundary'
        tags['boundary'] = 'national_park'

    def handle_strict_protected(self, id, tags):
        tags['name'] = strict_protected[id]['name']
        tags['name:en'] = strict_protected[id]['name:en']
        tags['type'] = 'boundary'
        tags['boundary'] = 'strict_protected'

    def handle_bicycle_rental(self, tags):
        brand = tags.get('brand', '').lower()
        if 'youbike' in brand:
            tags['amenity'] = 'bicycle_rental_YouBike'
        elif 'moovo' in brand:
            tags['amenity'] = 'bicycle_rental_Moovo'

    def handle_house_number(self, tags):
        if tags.get('addr:full') is None:
            tags['addr:full'] = (
                tags.get('addr:city', '').replace('臺', '台')
                + tags.get('addr:district', '')
                + tags.get('addr:place', '')
                + tags.get('addr:street', '')
                + tags.get('addr:housenumber', '')
                + tags.get('addr:floor', '')
                + tags.get('addr:unit', '')
            )

        # removes rest
        for k in _ADDR_DROP_KEYS:
            tags.pop(k, None)

    def handle_clinic(self, key, tags):
        # Clinics show late to keep cities clear, but a public health centre is
        # often the only one in a mountain township, and a clinic with hardly any
        # other around may be the only help near: keep both with the hospitals.
        name = tags.get('name', '')
        if key in lone_clinics or any(x in name for x in _HEALTH_CENTRE):
            tags['amenity'] = 'hospital'

    def handle_walk(self, id, tags):
        # tag-mapping.xml keeps a bare highway=footway from z16 on; this tag
        # brings the way in earlier. Sidewalks and crossings get none.
        if not is_sidewalk(tags):
            tags['walk'] = 'park' if id in park_walks else 'trail'

    def handle_tough_trail(self, tags):
        if 'name' in tags:
            tags['name'] = tags['name'] + ' (艱難路線)'
            tags['name:en'] = tags['name:en'] + ' (tough)'
        else:
            tags['name'] = '(艱難路線)'
            tags['name:en'] = '(tough)'

    def handle_no_access_trail(self, tags):
        if 'name' in tags:
            tags['name'] = tags['name'] + ' (已封閉)'
            tags['name:en'] = tags['name:en'] + ' (closed)'
        else:
            tags['name'] = '(已封閉)'
            tags['name:en'] = '(closed)'


def _process_shard(args):
    in_shard, out_shard, strip_disused = args
    writer = osmium.SimpleWriter(out_shard, overwrite=True)
    MapsforgeHandler(writer, strip_disused=strip_disused).apply_file(in_shard)
    writer.close()


def _run_serial(infile, outfile, strip_disused=False):
    writer = osmium.SimpleWriter(outfile, overwrite=True)
    MapsforgeHandler(writer, strip_disused=strip_disused).apply_file(infile)
    writer.close()


def _insert_nodes(capsules, outfile):
    """Add the capsules to outfile; their ids are above all others in it."""
    nodes, merged = f'{outfile}.capsules.osm.pbf', f'{outfile}.merged.osm.pbf'
    try:
        poi_groups.write_nodes(capsules, nodes)
        insert = os.path.join(_TOOLS_DIR, 'pbf-insert-nodes.py')
        code = subprocess.run([sys.executable, insert, outfile, nodes, merged]).returncode
        if code == 2:  # not laid out for a plain insertion
            code = subprocess.run(['osmium', 'merge', '--no-progress', '-O', '-o', merged, outfile, nodes]).returncode
        if code:
            sys.exit(f'process_osm.py: cannot add the capsules to {outfile}')
        os.replace(merged, outfile)
    finally:
        for path in (nodes, merged):
            if os.path.exists(path):
                os.unlink(path)


def main():
    if len(sys.argv) < 3:
        print(f"Usage: python {sys.argv[0]} <infile> <outfile> [prefix]")
        sys.exit(-1)
    infile = sys.argv[1]
    outfile = sys.argv[2]
    prefix = sys.argv[3] if len(sys.argv) > 3 else None
    capsules = []

    if prefix is not None:
        # Legacy mode: load metadata from pre-filtered osmfilter .osm files
        hknetworks_file = f"{prefix}_hknetworks.osm" if prefix else "hknetworks.osm"
        national_park_file = f"{prefix}_national_park.osm" if prefix else "national_park.osm"
        strict_protected_file = f"{prefix}_strict_protected.osm" if prefix else "strict_protected.osm"
        summit_board_file = f"{prefix}_summit_board.osm" if prefix else "summit_board.osm"

        HknetworkLoader().apply_file(hknetworks_file)
        NationalParkLoader().apply_file(national_park_file)
        StrictProtectedLoader().apply_file(strict_protected_file)
        SummitBoardLoader().apply_file(summit_board_file)
        strip_disused = False
    else:
        _load_metadata_from_file(infile)
        _load_park_walks(infile)
        _load_near_trails(infile)
        _load_lone_clinics(infile)
        _load_route_labels(infile)
        surplus, parallel = road_labels.surplus_ways(infile)
        surplus_names.update(surplus)
        parallel_names.update(parallel)
        capsules, members = poi_groups.choose(infile, city_hamlets)
        grouped_pois.update(members)
        strip_disused = True

    workers = int(os.environ.get('PROCESS_OSM_WORKERS', '0')) or (os.cpu_count() or 1)
    ran_parallel, _ = run_parallel_pbf(
        infile,
        outfile,
        _process_shard,
        workers,
        extra_args=(strip_disused,),
        tmp_prefix='.process_osm_',
    )
    if not ran_parallel:
        _run_serial(infile, outfile, strip_disused=strip_disused)
    if capsules:
        _insert_nodes(capsules, outfile)


if __name__ == '__main__':
    main()
