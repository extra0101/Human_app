# Seattle planning data

`seattle.json.gz` indexes published General Transit Feed Specification schedules for Seattle and nearby parts of King County. It covers stops within the bounds 47.40°–47.78° north and 122.46°–122.12° west. The application reads calendar exceptions and the advertised service end date. Calls requiring a pickup or drop-off arrangement are excluded for that action. Ride paths use the selected trip's published GTFS shape between the boarding and exit stops. Posted prices come from matching GTFS fare rules or trip fare IDs and show the adult single-ride fare before transfer credits or discounts.

`seattle_stops.json.gz` contains the same stop records for place suggestions. The refresh script writes both files from the same service snapshot.

Transit scheduling, geographic, and real-time data provided by permission of King County. Read the [King County Transit Data Terms of Use](https://kingcounty.gov/en/dept/metro/rider-tools/mobile-and-web-apps) and [Sound Transit Transit Data Terms of Use](https://www.soundtransit.org/help-contacts/business-information/open-transit-data-otd/transit-data-terms-use). The bundled timetable contains scheduled service. Live delays and cancellations are available from the individual agencies.

`seattle_places.json.gz` contains named restaurants, cafés and fast-food venues from OpenStreetMap. The data includes diet, opening-hours, address and website tags when contributors supplied them. Confirm hours, menu and prices with the venue. © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). This venue database is available under the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

`seattle_addresses.json.gz` contains street addresses, cities, postal codes and coordinates within the transit coverage bounds. Address data provided by permission of King County. See the [official address catalog](https://www5.kingcounty.gov/SDC?Layer=address_point) and [GIS data terms](https://kingcounty.gov/en/dept/kcit/data-information-services/gis-center/about/terms-conditions-copyrights). The app searches the bundled data on the device.

Named search uses the bundled restaurant locations and looks up verified landmark addresses in the King County index. UW publishes the street addresses for [Husky Stadium](https://gohuskies.com/sports/2017/7/28/facility-rental-club-husky) and the [Mechanical Engineering Building](https://www.me.washington.edu/about/contact).

`seattle_walk.bin.gz` and the tiles in `../streets/` contain the Seattle-area street network from the November 29, 2026 OpenStreetMap snapshot. Walking routes use connected mapped streets and footpaths with pedestrian access. The planner estimates time from this distance. The map draws the same area's named roads, paths, parks and bodies of water. The routing and map databases are © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) under the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

## Refresh the assets

From the repository root, run `python tools/refresh_seattle.py --transit-only` to refresh the timetable. It downloads the current official Metro and Sound Transit ZIPs. `--gtfs-file` and `--sound-file` accept local copies of those feeds.

For the venue asset, download the [Geofabrik Washington PBF extract](https://download.geofabrik.de/north-america/us/washington.html), install pyosmium with `python -m pip install osmium`, then run `python tools/refresh_seattle.py --places-only --osm-pbf path/to/washington-latest.osm.pbf`. The script can also read a saved Overpass response with `--osm-file` or query a configurable Overpass endpoint at build time. The app reads both assets locally.

To update the address index, install Requests with `python -m pip install requests`, then run `python tools/refresh_addresses.py` from the repository root.

To refresh the walking and street map assets, install pyosmium and run `python tools/refresh_streets.py path/to/washington-latest.osm.pbf` with the same Geofabrik extract.
