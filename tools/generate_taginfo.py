#!/usr/bin/env python3
"""Generate docs/taginfo.json, the Taginfo project file for Taiwan TOPO.

Taginfo (https://taginfo.openstreetmap.org/projects) lists which OSM tags a
project reads. The list comes from the mapsforge tag mapping
(osm_scripts/tag-mapping.xml), minus what is not an OSM tag at all:

* tags the build makes up itself (contours, hiking-network markers, zoom
  levels, precompiled layers, ...): SYNTHETIC_KEYS / SYNTHETIC_TAGS;
* renamed values inherited from OpenAndroMaps (foot=ft_yes, mtb_scale=mtbs_2,
  ...). They were produced by OAM's osmosis tag-transform, which this build
  does not run (osm_scripts/tag-transform.xml is unused), so nothing carries
  them: DEAD_KEYS / DEAD_VALUE / DEAD_TAGS.

plus the tags read without a mapping entry: label keys and the tags
osm_scripts/process_osm.py looks at.

Usage: tools/generate_taginfo.py [-o docs/taginfo.json]
"""

import argparse
import json
import os
import re
import xml.etree.ElementTree as ET
from collections import defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
TAG_MAPPING = os.path.join(ROOT, 'osm_scripts', 'tag-mapping.xml')
DEFAULT_OUT = os.path.join(ROOT, 'docs', 'taginfo.json')
MAPPING_NS = '{http://mapsforge.org/tag-mapping}'

SITE_URL = 'https://rudymap.tw'
# rudymap.tw redirects to the kcwu mirror, not to GitHub Pages: serve the file raw.
DATA_URL = 'https://raw.githubusercontent.com/alpha-rudy/taiwan-topo/master/docs/taginfo.json'

PROJECT = {
    'name': 'Taiwan TOPO',
    'description': 'Hiking and topographic maps of Taiwan and other mountain '
    'regions for Garmin, Mapsforge and PMTiles apps.',
    'project_url': 'https://github.com/alpha-rudy/taiwan-topo',
    'doc_url': SITE_URL + '/',
    'contact_name': 'Rudy Chung',
    'contact_email': 'rudyboy.tw@gmail.com',
}

# Keys the build makes up itself: no mapper writes them.
SYNTHETIC_KEYS = {
    'bBoxWeight',  # area size class
    'cap',
    'zl',  # label zoom level, process_osm.py
    'meta',  # map version, meta/meta.osm
    'highlight',
    'hknetwork',  # ways of hiking routes, process_osm.py
    'hike_node',  # nodes of hiking routes, process_osm.py
    'walk',  # which footways show from which zoom, process_osm.py
    'bus_label',  # bus stops named a zoom earlier, process_osm.py
    'in_city',  # hamlets named later, process_osm.py
    'name_rep',  # roads named later, road_labels.py
    'name_par',  # carriageways named by another, road_labels.py
    'route_label',  # where hiking route names go, route_labels.py
    'food14', 'food15', 'food16', 'food16in',  # capsules, poi_groups.py
    'ads13', 'ads14', 'ads15', 'ads16', 'ads16in',
    'cycle_node',
    'is_in',  # process_osm.py marks peaks is_in=taiwan
    'incline_dir',
    'via_ferrata_flag',
}
SYNTHETIC_KEY = re.compile(r'^contour_')  # contour lines from the DEM

SYNTHETIC_TAGS = {
    ('natural', 'sea'),  # land/sea polygons
    ('natural', 'nosea'),
    ('boundary', 'map_inner'),
    ('boundary', 'strict_protected'),  # process_osm.py, from protect_class=1
    ('information', 'trail_milestone'),  # process_osm.py, from highway=milestone
    ('amenity', 'bicycle_rental_YouBike'),  # process_osm.py, from brand
    ('amenity', 'bicycle_rental_Moovo'),
    ('highway', 'motorway_junction_noref'),
    ('natural', 'giant_tree'),  # precompiled TFRI giant tree layer
    ('amenity', 'air_defense_shelter'),  # precompiled NPA shelter layer
}

# OAM tag-transform output that nothing here produces.
DEAD_KEYS = {'mtb_scale', 'mtb_scale_uphill', 'class_bicycle_mtb', 'class_bicycle_road'}
DEAD_VALUE = re.compile(r'^(acc|bic|cl|cw|emb|fd|ft|ld|ls|ne|ow_bic|rn|sr|tl|wr|wrn)_')
DEAD_TAGS = {('surface', 'raw'), ('surface', 'rough_paved'), ('surface', 'smooth_paved'), ('surface', 'winter')}

# Free-form values (numbers): list the key alone.
KEY_ONLY = {'ele', 'admin_level', 'capital', 'gauge', 'protect_class'}

# Read without a mapping entry: (key, value or None, object types, description).
EXTRA_TAGS = [
    ('name', None, [], 'Labels'),
    ('name:en', None, [], 'Labels of the English maps'),
    ('name:zh', None, [], 'Labels of the Chinese maps'),
    ('ref', None, [], 'Road numbers, summit board ranks'),
    ('ele', None, ['node'], 'Elevation added to summit labels'),
    ('addr:housenumber', None, ['node', 'way'], 'House numbers'),
    ('access', 'no', ['way'], 'Closed trails are labelled as closed'),
    ('route', 'hiking', ['relation'], 'Hiking routes, drawn on their member ways'),
    ('man_made', 'summit_board', ['node'], 'Summit boards, labelled with rank and elevation'),
    ('highway', 'milestone', ['node'], 'Trail distance markers'),
    ('information', 'route_marker', ['node'], 'Trail distance markers'),
    ('distance', None, ['node'], 'Distance shown on trail markers'),
    ('internet_access:operator', None, ['node'], 'Carriers at mobile signal spots'),
    ('brand', None, ['node', 'way'], 'Bicycle rental brand (YouBike, Moovo)'),
    ('boundary', 'national_park', ['relation'], None),
    ('boundary', 'protected_area', ['relation'], None),
    ('protect_class', None, ['relation'], 'protect_class=1 drawn as strict reserve'),
]


def keep(k, v):
    return not (
        k in SYNTHETIC_KEYS
        or SYNTHETIC_KEY.match(k)
        or (k, v) in SYNTHETIC_TAGS
        or k in DEAD_KEYS
        or DEAD_VALUE.match(v)
        or (k, v) in DEAD_TAGS
    )


def load_mapping(path):
    """(key, value) -> object types, from the mapsforge tag mapping."""
    root = ET.parse(path).getroot()
    tags = defaultdict(set)
    for section, types in (('pois', {'node'}), ('ways', {'way', 'area'})):
        for sec in root.findall(MAPPING_NS + section):
            for el in sec.iter(MAPPING_NS + 'osm-tag'):
                tags[(el.get('key'), el.get('value'))] |= types
    return tags


def build():
    found = {}  # (key, value) -> {'types': set, 'description': str}
    for (k, v), types in load_mapping(TAG_MAPPING).items():
        if not keep(k, v):
            continue
        if k in KEY_ONLY:
            v = None
        found.setdefault((k, v), {'types': set(), 'description': None})['types'] |= types
    for k, v, types, desc in EXTRA_TAGS:
        e = found.setdefault((k, v), {'types': set(), 'description': None})
        e['types'] |= set(types)
        e['description'] = e['description'] or desc

    tags = []
    for (k, v), e in sorted(found.items(), key=lambda kv: (kv[0][0], kv[0][1] or '')):
        item = {'key': k}
        if v is not None:
            item['value'] = v
        if e['types']:
            item['object_types'] = sorted(e['types'])
        if e['description']:
            item['description'] = e['description']
        tags.append(item)

    return {
        'data_format': 1,
        'data_url': DATA_URL,
        'project': PROJECT,
        'tags': tags,
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('-o', '--output', default=DEFAULT_OUT)
    args = ap.parse_args()
    data = build()
    with open(args.output, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write('\n')
    keys = {t['key'] for t in data['tags']}
    print(f"{args.output}: {len(data['tags'])} tags over {len(keys)} keys")


if __name__ == '__main__':
    main()
