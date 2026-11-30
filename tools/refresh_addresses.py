"""Build the offline King County street address index used by Human_app.

Install requests before running this script. The phone searches the resulting
asset locally, without sending typed addresses to a service.
"""
from __future__ import annotations

import argparse
import gzip
import io
import json
import re
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parents[1]
LAYER = (
    "https://services.arcgis.com/Ej0PsM5Aw677QF1W/arcgis/rest/services/"
    "ADDRESS_POINT_642/FeatureServer/0"
)
CATALOG = "https://www5.kingcounty.gov/SDC?Layer=address_point"
TERMS = (
    "https://kingcounty.gov/en/dept/kcit/data-information-services/gis-center/"
    "about/terms-conditions-copyrights"
)
ATTRIBUTION = "Data provided by permission of King County"
# Use the same bounds as the bundled transit timetable.
SOUTH, WEST, NORTH, EAST = 47.40, -122.46, 47.78, -122.12
STREET_FIELDS = ("ADDR_HN", "ADDR_PD", "ADDR_PT", "ADDR_SN", "ADDR_ST", "ADDR_SD")
ADDRESS_FIELDS = (*STREET_FIELDS, "CTYNAME", "POSTALCTYNAME", "ZIP5")
QUERY = {
    "f": "json",
    "where": "1=1",
    "geometry": f"{WEST},{SOUTH},{EAST},{NORTH}",
    "geometryType": "esriGeometryEnvelope",
    "inSR": "4326",
    "spatialRel": "esriSpatialRelIntersects",
}


def read_json(url, params):
    for attempt in range(4):
        try:
            with requests.get(
                url,
                params=params,
                headers={"User-Agent": "HumanApp Seattle data generator"},
                timeout=60,
            ) as response:
                response.raise_for_status()
                data = response.json()
            if "error" in data:
                raise RuntimeError(data["error"])
            return data
        except (requests.RequestException, ValueError, RuntimeError):
            if attempt == 3:
                raise
            time.sleep(2**attempt)


def page(offset, page_size, count):
    limit = min(page_size, count - offset)
    response = read_json(
        f"{LAYER}/query",
        {
            **QUERY,
            "outFields": ",".join(ADDRESS_FIELDS),
            "returnGeometry": "true",
            "outSR": "4326",
            "resultType": "standard",
            "orderByFields": "OBJECTID",
            "resultOffset": offset,
            "resultRecordCount": limit,
        },
    )
    features = response["features"]
    if len(features) != limit:
        raise RuntimeError(f"Expected {limit} address points at {offset}, got {len(features)}")
    return features


def cleaned(value):
    return " ".join(str(value).upper().split()) if value is not None else ""


def address(feature):
    attributes = feature["attributes"]
    number = cleaned(attributes.get("ADDR_HN"))
    name = cleaned(attributes.get("ADDR_SN"))
    if not number or not number[0].isdigit() or not name:
        return None

    # The layer also publishes units and parcel data. Retain only the street
    # components above and one public point per city/address/ZIP combination.
    street = " ".join(filter(None, (cleaned(attributes.get(key)) for key in STREET_FIELDS)))
    city = cleaned(attributes.get("CTYNAME")) or cleaned(attributes.get("POSTALCTYNAME"))
    zip_code = cleaned(attributes.get("ZIP5"))
    if not re.fullmatch(r"[0-9]{5}", zip_code):
        zip_code = None
    point = feature.get("geometry")
    if point is None or not (SOUTH <= point["y"] <= NORTH and WEST <= point["x"] <= EAST):
        return None
    return street, city, zip_code, round(point["y"], 6), round(point["x"], 6)


def data_revision(metadata):
    return metadata.get("editingInfo", {}).get("dataLastEditDate")


def build_snapshot(workers):
    metadata = read_json(LAYER, {"f": "json"})
    revision = data_revision(metadata)
    count = read_json(f"{LAYER}/query", {**QUERY, "returnCountOnly": "true"})["count"]
    page_size = min(16_000, metadata["standardMaxRecordCount"])
    addresses = {}
    print(f"Reading {count:,} public address points ({page_size:,} per request)", flush=True)
    with ThreadPoolExecutor(max_workers=workers) as pool:
        pages = pool.map(lambda offset: page(offset, page_size, count), range(0, count, page_size))
        for index, features in enumerate(pages, start=1):
            for feature in features:
                if row := address(feature):
                    addresses.setdefault(row[:3], row)
            print(f"Processed {min(index * page_size, count):,} of {count:,}", flush=True)

    if revision != data_revision(read_json(LAYER, {"f": "json"})):
        raise RuntimeError("The county published a new revision during download. Run again.")
    updated = None
    if revision is not None:
        updated = datetime.fromtimestamp(revision / 1000, timezone.utc).isoformat()
    return {
        "version": 1,
        "source": CATALOG,
        "terms": TERMS,
        "attribution": ATTRIBUTION,
        "sourceUpdatedAt": updated,
        "addresses": sorted(addresses.values(), key=lambda row: (row[0], row[1], row[2] or "")),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "assets/service/seattle_addresses.json.gz")
    parser.add_argument("--workers", type=int, choices=range(1, 7), default=6)
    options = parser.parse_args()
    snapshot = build_snapshot(options.workers)
    options.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=options.output.parent, delete=False) as temporary:
        pending = Path(temporary.name)
        try:
            with gzip.GzipFile(fileobj=temporary, filename="", mode="wb", mtime=0) as binary:
                with io.TextIOWrapper(binary, encoding="utf-8") as text:
                    json.dump(snapshot, text, ensure_ascii=False, separators=(",", ":"))
        except BaseException:
            temporary.close()
            pending.unlink(missing_ok=True)
            raise
    pending.replace(options.output)
    print(f"Wrote {len(snapshot['addresses']):,} street addresses to {options.output}")


if __name__ == "__main__":
    main()
