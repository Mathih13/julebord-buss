<img src="assets/icon.svg" width="64" height="64" alt="">

# julebord-buss

Created in [T3 Code](https://t3.codes).

## Data sources

The city and route are built from open data:

- **Map data** © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, available under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/). Extracted from a [Geofabrik](https://download.geofabrik.de/) export by `tools/extract_osm.py`.
- **Elevation data** © [Kartverket](https://www.kartverket.no/) ([hoydedata.no](https://hoydedata.no/)), available under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Downloaded by `tools/fetch_elevation.py`.
- **Route and stop data** from [Entur](https://developer.entur.org/) (national GTFS feed), available under the [Norwegian Licence for Open Government Data (NLOD) 2.0](https://data.norge.no/nlod/en/2.0). Extracted by `tools/extract_route.py`.
