"""Build the Seattle transit and venue data assets used by Human_app.

The application reads the resulting files locally. This script is the only
component that downloads the agency schedule and OpenStreetMap source snapshot.
"""
from __future__ import annotations

import argparse
import csv
import gzip
import io
import json
import tempfile
import zipfile
from collections import defaultdict
from contextlib import contextmanager
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, urlopen

from gtfs_geometry import encoded_points, read_shapes, shape_anchors, shape_distance

ROOT = Path(__file__).resolve().parents[1]
METRO_GTFS = "https://metro.kingcounty.gov/GTFS/google_transit.zip"
METRO_TERMS = "https://kingcounty.gov/en/dept/metro/rider-tools/mobile-and-web-apps"
SOUND_GTFS = "https://www.soundtransit.org/GTFS-rail/40_gtfs.zip"
SOUND_TERMS = (
    "https://www.soundtransit.org/help-contacts/business-information/"
    "open-transit-data-otd/transit-data-terms-use"
)
OSM_LICENSE = "https://www.openstreetmap.org/copyright"
OSM_ENDPOINT = "https://overpass-api.de/api/interpreter"
GEOFABRIK = "https://download.geofabrik.de/north-america/us/washington.html"
TIMEZONE = "America/Los_Angeles"
BBOX = (47.40, -122.46, 47.78, -122.12)
USER_AGENT = "HumanApp Seattle data generator (Android/iOS study app)"
WEEKDAYS = ("monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday")
DAY = timedelta(days=1)
FOOD_TYPES = {"restaurant", "cafe", "fast_food"}


def download(url):
    request = Request(url, headers={"User-Agent": USER_AGENT})
    with urlopen(request, timeout=90) as response:
        return response.read()


@contextmanager
def rows(archive, table):
    with archive.open(f"{table}.txt") as binary:
        with io.TextIOWrapper(binary, encoding="utf-8-sig", newline="") as text:
            yield csv.DictReader(text)


def gtfs_date(text):
    return datetime.strptime(text, "%Y%m%d").date()


def gtfs_seconds(text):
    hour, minute, second = map(int, text.split(":"))
    return hour * 3600 + minute * 60 + second


def source_time():
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def within_bounds(latitude, longitude):
    south, west, north, east = BBOX
    return south <= latitude <= north and west <= longitude <= east


def clean(value):
    return " ".join(str(value).split()) if value else None


def public_url(value):
    if not value:
        return None
    try:
        parts = urlsplit(value.strip())
        if parts.scheme in ("http", "https") and parts.hostname and not parts.username:
            return parts.geturl()
    except ValueError:
        pass
    return None


def service_dates(archive, first_day, last_day):
    available = defaultdict(set)
    if "calendar.txt" in archive.namelist():
        with rows(archive, "calendar") as table:
            for row in table:
                current = max(first_day, gtfs_date(row["start_date"]))
                end = min(last_day, gtfs_date(row["end_date"]))
                active = available[row["service_id"]]
                while current <= end:
                    if row[WEEKDAYS[current.weekday()]] == "1":
                        active.add(current)
                    current += DAY
    if "calendar_dates.txt" in archive.namelist():
        with rows(archive, "calendar_dates") as table:
            for row in table:
                day = gtfs_date(row["date"])
                if not first_day <= day <= last_day:
                    continue
                active = available[row["service_id"]]
                if row["exception_type"] == "1":
                    active.add(day)
                elif row["exception_type"] == "2":
                    active.discard(day)
    return {key: sorted(days) for key, days in available.items() if days}


def stop_index(archive, namespace):
    stops = {}
    with rows(archive, "stops") as table:
        for row in table:
            if row.get("location_type") not in (None, "", "0"):
                continue
            if not all((row["stop_name"], row["stop_lat"], row["stop_lon"])):
                continue
            latitude, longitude = float(row["stop_lat"]), float(row["stop_lon"])
            if within_bounds(latitude, longitude):
                stops[row["stop_id"]] = [
                    f"{namespace}:{row['stop_id']}",
                    row["stop_name"],
                    latitude,
                    longitude,
                    row.get("zone_id") or None,
                ]
    return stops


def fare_index(archive):
    if "fare_attributes.txt" not in archive.namelist():
        return {}, {}
    with rows(archive, "fare_attributes") as table:
        by_id = {
            row["fare_id"]: int(Decimal(row["price"]) * 100)
            for row in table if row["currency_type"] == "USD"
        }
    by_route = defaultdict(list)
    if "fare_rules.txt" in archive.namelist():
        with rows(archive, "fare_rules") as table:
            for row in table:
                route = row.get("route_id")
                fare = by_id.get(row["fare_id"])
                if route and fare is not None and not row.get("contains_id"):
                    by_route[route].append([
                        row.get("origin_id") or None,
                        row.get("destination_id") or None,
                        fare,
                    ])
    return by_id, by_route


def route_index(archive, fares):
    with rows(archive, "agency") as table:
        agencies = {row.get("agency_id", ""): row for row in table}
    result = {}
    with rows(archive, "routes") as table:
        for row in table:
            label = row["route_short_name"] or row["route_long_name"]
            agency = agencies[row.get("agency_id", "")]
            result[row["route_id"]] = [
                label,
                int(row["route_type"]),
                agency["agency_name"],
                public_url(agency["agency_url"]),
                fares.get(row["route_id"], []),
            ]
    return result


def collect_calls(archive, known_trips, known_stops):
    calls = defaultdict(list)
    with rows(archive, "stop_times") as table:
        for row in table:
            trip, stop = row["trip_id"], row["stop_id"]
            if trip not in known_trips or stop not in known_stops:
                continue
            if not row["arrival_time"] or not row["departure_time"]:
                continue
            flags = int(row.get("pickup_type") not in (None, "", "0"))
            flags |= int(row.get("drop_off_type") not in (None, "", "0")) << 1
            calls[trip].append((
                int(row["stop_sequence"]),
                stop,
                gtfs_seconds(row["arrival_time"]),
                gtfs_seconds(row["departure_time"]),
                flags,
                shape_distance(row.get("shape_dist_traveled")),
            ))
    return calls


def date_key(value):
    return value.year * 10000 + value.month * 100 + value.day


def append_feed(result, payload, namespace, url, terms, reference):
    with zipfile.ZipFile(io.BytesIO(payload)) as archive:
        feed = {}
        if "feed_info.txt" in archive.namelist():
            with rows(archive, "feed_info") as table:
                feed = next(table)
        # A train that leaves before midnight can still make stops after midnight.
        first_day = reference - DAY
        if feed.get("feed_start_date"):
            first_day = max(first_day, gtfs_date(feed["feed_start_date"]))
        last_day = (
            gtfs_date(feed["feed_end_date"])
            if feed.get("feed_end_date")
            else reference + timedelta(days=90)
        )
        calendars = service_dates(archive, first_day, last_day)
        if not any(reference in days for days in calendars.values()):
            raise RuntimeError(f"{namespace} feed has no service on {reference}")

        stops = stop_index(archive, namespace)
        trip_fares, route_fares = fare_index(archive)
        routes = route_index(archive, route_fares)
        with rows(archive, "trips") as table:
            trips = {
                row["trip_id"]: (
                    row["route_id"], row["service_id"], row.get("shape_id"),
                    trip_fares.get(row.get("fare_id")),
                )
                for row in table if row["service_id"] in calendars
            }
        calls = collect_calls(archive, trips, stops)
        shape_indices = {}
        alignments = {}
        shapes = {}
        if "shapes.txt" in archive.namelist():
            used = {trips[trip][2] for trip, entries in calls.items() if len(entries) >= 2}
            with rows(archive, "shapes") as table:
                shapes = read_shapes(table, used)
            for identifier, shape in shapes.items():
                shape_indices[identifier] = len(result["shapes"])
                result["shapes"].append(encoded_points(shape))
        lines = {}
        schedules = {}
        stations = {}
        for trip, entries in calls.items():
            if len(entries) < 2:
                continue
            route, service, shape_id, fare = trips[trip]
            if route not in lines:
                lines[route] = len(result["routes"])
                result["routes"].append(routes[route])
            if service not in schedules:
                schedules[service] = len(result["services"])
                result["services"].append([date_key(day) for day in calendars[service]])
            trip_calls = []
            entries.sort(key=lambda entry: entry[0])
            for _, stop, arrival, depart, flags, _ in entries:
                if stop not in stations:
                    stations[stop] = len(result["stops"])
                    result["stops"].append(stops[stop])
                call = [stations[stop], arrival, depart]
                if flags:
                    call.append(flags)
                trip_calls.append(call)
            alignment_index = None
            if shape_id in shapes:
                alignment_key = (shape_id, tuple((entry[1], entry[5]) for entry in entries))
                if alignment_key not in alignments:
                    points = [tuple(stops[entry[1]][2:4]) for entry in entries]
                    anchors = shape_anchors(shapes[shape_id], points, [entry[5] for entry in entries])
                    if anchors and sum(anchor is not None for anchor in anchors) >= 2:
                        alignments[alignment_key] = len(result["shapeAlignments"])
                        result["shapeAlignments"].append([shape_indices[shape_id], anchors])
                    else:
                        alignments[alignment_key] = None
                alignment_index = alignments[alignment_key]
            result["trips"].append([lines[route], schedules[service], trip_calls, alignment_index, fare])
    result["sources"].append({
        "namespace": namespace,
        "url": url,
        "terms": terms,
        "version": feed.get("feed_version"),
        "validThrough": last_day.isoformat(),
    })


def venue_snapshot(payload):
    source = json.loads(payload)
    if source.get("remark") or not source.get("elements"):
        raise RuntimeError("OpenStreetMap query failed or returned no restaurant records")
    places = []
    for element in source["elements"]:
        tags = element["tags"]
        point = element.get("center", element)
        latitude, longitude = point["lat"], point["lon"]
        if not within_bounds(latitude, longitude):
            continue
        places.append(venue(f"{element['type']}:{element['id']}", tags, latitude, longitude))
    return place_asset(
        places, source.get("osm3s", {}).get("timestamp_osm_base"), "OpenStreetMap via Overpass"
    )


def venue(identifier, tags, latitude, longitude):
    street = clean(" ".join(filter(None, (tags.get("addr:housenumber"), tags.get("addr:street")))))
    city = clean(tags.get("addr:city"))
    address = ", ".join(filter(None, (street, city))) if street else None
    website = public_url(tags.get("website:menu")) or public_url(tags.get("website"))
    website = website or public_url(tags.get("contact:website"))
    return [
        identifier,
        clean(tags["name"]),
        round(latitude, 6),
        round(longitude, 6),
        tags["amenity"],
        clean(tags.get("cuisine")),
        clean(tags.get("diet:vegetarian")),
        website,
        address,
        clean(tags.get("diet:vegan")),
        clean(tags.get("opening_hours")),
    ]


def venues_from_pbf(path):
    import osmium

    pois = []

    class NamedFoodVenues(osmium.SimpleHandler):
        def node(self, node):
            if (node.tags.get("amenity") in FOOD_TYPES and node.tags.get("name") and
                    node.location.valid() and within_bounds(node.location.lat, node.location.lon)):
                pois.append(venue(f"node:{node.id}", node.tags, node.location.lat, node.location.lon))

        def way(self, way):
            if way.tags.get("amenity") not in FOOD_TYPES or not way.tags.get("name"):
                return
            coordinates = [(node.lat, node.lon) for node in way.nodes if node.location.valid()]
            if not coordinates:
                return
            latitude, longitude = zip(*coordinates)
            center_lat = (min(latitude) + max(latitude)) / 2
            center_lon = (min(longitude) + max(longitude)) / 2
            if within_bounds(center_lat, center_lon):
                pois.append(venue(f"way:{way.id}", way.tags, center_lat, center_lon))

    with osmium.io.Reader(str(path)) as reader:
        snapshot = reader.header().get("osmosis_replication_timestamp")
    food = osmium.filter.TagFilter(*[("amenity", value) for value in sorted(FOOD_TYPES)])
    NamedFoodVenues().apply_file(
        str(path), locations=True, idx="sparse_mem_array", filters=[food]
    )
    return place_asset(pois, snapshot or None, GEOFABRIK)


def place_asset(places, snapshot, source):
    # A venue can be mapped both as an interior node and as a building outline.
    # Keep the richest tagged record if both identify the same nearby business.
    unique = defaultdict(list)
    candidates = sorted(
        places, key=lambda place: (-sum(value is not None for value in place[5:]), place[0])
    )
    for place in candidates:
        if not place[1]:
            continue
        matching = unique[place[1].casefold()]
        nearby_duplicate = any(
            abs(place[2] - other[2]) < .00020 and abs(place[3] - other[3]) < .00030
            for other in matching
        )
        if not nearby_duplicate:
            matching.append(place)
    venues = [place for same_name in unique.values() for place in same_name]
    if len(venues) < 200:
        raise RuntimeError(f"OpenStreetMap returned only {len(venues)} venues")
    return {
        "places": sorted(venues, key=lambda place: (place[1].casefold(), place[0])),
        "generatedAt": source_time(),
        "snapshotAt": snapshot,
        "source": source,
        "attribution": "© OpenStreetMap contributors",
        "license": OSM_LICENSE,
    }


def download_osm(endpoint):
    bbox = ",".join(map(str, BBOX))
    query = f'[out:json][timeout:35];nwr["amenity"~"^(restaurant|cafe|fast_food)$"]["name"]({bbox});out center;'
    return download(f"{endpoint}?{urlencode({'data': query})}")


def save_asset(output, value):
    with tempfile.NamedTemporaryFile(dir=output.parent, delete=False) as temporary:
        pending = Path(temporary.name)
        with gzip.GzipFile(filename="", mode="wb", fileobj=temporary, compresslevel=6, mtime=0) as compressed:
            with io.TextIOWrapper(compressed, encoding="utf-8") as text:
                json.dump(value, text, ensure_ascii=False, separators=(",", ":"))
    pending.replace(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--as-of", type=date.fromisoformat, default=date.today())
    parser.add_argument("--gtfs-file", type=Path, help="Use a downloaded Metro feed")
    parser.add_argument("--sound-file", type=Path, help="Use a downloaded Sound Transit feed")
    places_source = parser.add_mutually_exclusive_group()
    places_source.add_argument("--osm-file", type=Path, help="Use a saved Overpass JSON query result")
    places_source.add_argument("--osm-pbf", type=Path, help="Read a local Geofabrik OSM extract with pyosmium")
    parser.add_argument("--overpass-endpoint", default=OSM_ENDPOINT)
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument("--transit-only", action="store_true", help="Refresh schedules and keep the venue snapshot")
    scope.add_argument("--places-only", action="store_true", help="Refresh the venue snapshot only")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "assets" / "service")
    options = parser.parse_args()
    options.output_dir.mkdir(parents=True, exist_ok=True)

    network = {
        "stops": [],
        "routes": [],
        "trips": [],
        "shapes": [],
        "shapeAlignments": [],
        "services": [],
        "sources": [],
        "generatedAt": source_time(),
        "timezone": TIMEZONE,
    }
    if not options.places_only:
        metro = options.gtfs_file.read_bytes() if options.gtfs_file else download(METRO_GTFS)
        sound = options.sound_file.read_bytes() if options.sound_file else download(SOUND_GTFS)
        append_feed(network, metro, "metro", METRO_GTFS, METRO_TERMS, options.as_of)
        append_feed(network, sound, "sound", SOUND_GTFS, SOUND_TERMS, options.as_of)
        active_days = [day for schedule in network["services"] for day in schedule]
        network["serviceStart"] = min(active_days)
        network["serviceEnd"] = max(active_days)
        save_asset(options.output_dir / "seattle.json.gz", {"network": network})
        save_asset(options.output_dir / "seattle_stops.json.gz", {"stops": network["stops"]})
        print(f"{len(network['stops']):,} stops, {len(network['routes']):,} routes, "
              f"{len(network['trips']):,} trips, {network['serviceStart']}-{network['serviceEnd']}")

    if not options.transit_only:
        if options.osm_pbf:
            places = venues_from_pbf(options.osm_pbf)
        else:
            source = options.osm_file.read_bytes() if options.osm_file else download_osm(options.overpass_endpoint)
            places = venue_snapshot(source)
        save_asset(options.output_dir / "seattle_places.json.gz", places)
        print(f"{len(places['places']):,} restaurants, cafés and takeout venues")


if __name__ == "__main__":
    main()
