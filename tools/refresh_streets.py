"""Pack Seattle-area OpenStreetMap streets and footways from a Geofabrik PBF."""

import argparse
from array import array
from collections import defaultdict
import gzip
import json
from pathlib import Path
import struct
import sys

import osmium


ROOT = Path(__file__).resolve().parents[1]
SCALE = 1_000_000
SOUTH, WEST, NORTH, EAST = (47400000, -122460000, 47780000, -122120000)
TILE = 25000
CELL = 3000

MAJOR = {
    "motorway", "motorway_link", "trunk", "trunk_link", "primary",
    "primary_link", "secondary", "secondary_link", "tertiary",
    "tertiary_link",
}
LOCAL = {"unclassified", "residential", "living_street", "service", "road"}
PATHS = {"footway", "pedestrian", "path", "steps", "track", "cycleway", "bridleway"}
PARK = {"park", "garden", "nature_reserve", "recreation_ground"}
RESTRICTED = {"no", "private", "customers", "destination", "use_sidepath"}
FOOT_ALLOWED = {"yes", "designated", "permissive", "official"}


def walkable(tags, road):
    if tags.get("area") == "yes" or tags.get("motorroad") == "yes":
        return False
    foot = tags.get("foot")
    if foot in FOOT_ALLOWED:
        return True
    if foot in RESTRICTED or tags.get("access") in RESTRICTED:
        return False
    if road in {"motorway", "motorway_link", "trunk", "trunk_link", "bridleway"}:
        return False
    if road in {"primary", "primary_link"} and tags.get("sidewalk") not in {
        "yes", "both", "left", "right",
    }:
        return False
    return road in MAJOR or road in LOCAL or road in PATHS


def point(location):
    return (round(location.lat * SCALE), round(location.lon * SCALE))


def within(latitude, longitude):
    return SOUTH <= latitude <= NORTH and WEST <= longitude <= EAST


def overlaps(first, second):
    return (
        max(first[0], second[0]) <= NORTH and min(first[0], second[0]) >= SOUTH
        and max(first[1], second[1]) <= EAST and min(first[1], second[1]) >= WEST
    )


class SeattleStreets(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.coords = {}
        self.edges = defaultdict(set)
        self.blocked = set()
        self.tiles = defaultdict(list)
        self.overview = []

    def node(self, node):
        if node.tags.get("foot") not in FOOT_ALLOWED and (
            node.tags.get("foot") in RESTRICTED
            or node.tags.get("access") in {"no", "private"}
            or node.tags.get("barrier") in {"wall", "fence"}
        ):
            self.blocked.add(node.id)

    def way(self, way):
        highway = way.tags.get("highway")
        if way.tags.get("natural") == "coastline":
            kind = 5
        elif highway in MAJOR:
            kind = 0
        elif highway in LOCAL:
            kind = 1
        elif highway in PATHS:
            kind = 2
        else:
            return
        nodes = list(way.nodes)
        if len(nodes) < 2 or any(not node.location.valid() for node in nodes):
            return
        coords = [point(node.location) for node in nodes]
        name = way.tags.get("name") or None
        if walkable(way.tags, highway):
            direction = way.tags.get("oneway:foot")
            for left, right, origin, destination in zip(
                nodes[:-1], nodes[1:], coords[:-1], coords[1:],
            ):
                if left.ref == right.ref or origin == destination:
                    continue
                if not overlaps(origin, destination) or (
                    left.ref in self.blocked or right.ref in self.blocked
                ):
                    continue
                self.coords[left.ref] = origin
                self.coords[right.ref] = destination
                self.edges[left.ref]
                self.edges[right.ref]
                if direction != "-1":
                    self.edges[left.ref].add(right.ref)
                if direction not in {"yes", "1", "true"}:
                    self.edges[right.ref].add(left.ref)
        section = []
        for origin, destination in zip(coords, coords[1:]):
            if overlaps(origin, destination):
                if not section:
                    section.append(origin)
                section.append(destination)
            elif section:
                self.feature(kind, name, section)
                section = []
        if section:
            self.feature(kind, name, section)

    def area(self, area):
        tags = area.tags
        if tags.get("natural") == "water" or tags.get("waterway") == "riverbank":
            kind = 4
        elif tags.get("leisure") in PARK or tags.get("landuse") == "recreation_ground":
            kind = 3
        else:
            return
        for ring in area.outer_rings():
            coords = [point(node.location) for node in ring if node.location.valid()]
            if len(coords) >= 4:
                self.feature(kind, tags.get("name") or None, coords)

    def feature(self, kind, name, coords):
        latitudes, longitudes = zip(*coords)
        low = (min(latitudes), min(longitudes))
        high = (max(latitudes), max(longitudes))
        if not overlaps(low, high):
            return
        feature = [kind, name, [coordinate for point in coords for coordinate in point]]
        if kind in {0, 4, 5} or (kind == 3 and len(coords) > 35):
            self.overview.append(feature)
        south, west = self.tile(max(low[0], SOUTH), max(low[1], WEST))
        north, east = self.tile(min(high[0], NORTH), min(high[1], EAST))
        for y in range(south, north + 1):
            for x in range(west, east + 1):
                self.tiles[(y, x)].append(feature)

    @staticmethod
    def tile(latitude, longitude):
        return ((latitude - SOUTH) // TILE, (longitude - WEST) // TILE)

    def export_graph(self, path):
        nodes = sorted(
            self.edges,
            key=lambda node: (
                (self.coords[node][0] - SOUTH) // CELL,
                (self.coords[node][1] - WEST) // CELL,
                *self.coords[node],
            ),
        )
        index = {node: i for i, node in enumerate(nodes)}
        coords, offsets, neighbors = array("i"), array("I", [0]), array("I")
        for node in nodes:
            coords.extend(self.coords[node])
            neighbors.extend(sorted(index[other] for other in self.edges[node]))
            offsets.append(len(neighbors))
        with gzip.GzipFile(path, "wb", compresslevel=6, mtime=0) as output:
            output.write(b"OSW1")
            output.write(struct.pack("<II", len(nodes), len(neighbors)))
            for values in (coords, offsets, neighbors):
                if sys.byteorder != "little":
                    values.byteswap()
                output.write(values.tobytes())
        return len(nodes), len(neighbors)

    def export_map(self, path):
        path.mkdir(parents=True, exist_ok=True)
        for (y, x), features in sorted(self.tiles.items()):
            write_features(path / f"{y}_{x}.json.gz", features)
        write_features(path / "overview.json.gz", self.overview)


def write_features(path, features):
    data = json.dumps(features, ensure_ascii=False, separators=(",", ":"))
    with gzip.GzipFile(path, "wb", compresslevel=6, mtime=0) as output:
        output.write(data.encode("utf-8"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbf", type=Path, help="Washington Geofabrik extract")
    parser.add_argument("--assets", type=Path, default=ROOT / "assets")
    options = parser.parse_args()
    filter_tags = [
        *(("highway", value) for value in sorted(MAJOR | LOCAL | PATHS)),
        *(("leisure", value) for value in sorted(PARK)),
        ("natural", "water"),
        ("natural", "coastline"),
        ("waterway", "riverbank"),
        ("landuse", "recreation_ground"),
        ("foot", "no"),
        ("access", "no"),
        ("access", "private"),
        ("barrier", "wall"),
        ("barrier", "fence"),
    ]
    with osmium.io.Reader(str(options.pbf)) as reader:
        snapshot = reader.header().get("osmosis_replication_timestamp")
    streets = SeattleStreets()
    streets.apply_file(
        str(options.pbf), locations=True, idx="sparse_mem_array",
        filters=[osmium.filter.TagFilter(*filter_tags)],
    )
    nodes, edges = streets.export_graph(options.assets / "service" / "seattle_walk.bin.gz")
    streets.export_map(options.assets / "streets")
    print(f"{snapshot}: {nodes:,} walking nodes, {edges:,} edges, {len(streets.tiles)} map tiles")


if __name__ == "__main__":
    main()
