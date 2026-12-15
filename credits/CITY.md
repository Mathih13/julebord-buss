# Kristiansand geometry

The city uses metres east and north of the Entur origin. Godot uses east, height above sea level, and south. All models are stylised interpretations for a racing game.

- Map geometry and tags © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/). Geofabrik Norway extract. The crossing table and derived map data are available under ODbL 1.0.
- Road links © [Statens vegvesen, Nasjonal vegdatabank](https://dataut.vegvesen.no/dataset/nasjonal-vegdatabank), [NLOD](https://data.norge.no/nlod/en/2.0). The [NVDB read API](https://nvdbapiles.atlas.vegvesen.no/) provides 3D line strings and road types. The game reprojects and smooths those profiles and adjusts them for clearance. The resulting geometry is our interpretation.
- Terrain and surface © [Kartverket](https://hoydedata.no/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The build samples 1 m DTM and DOM, cuts openings, simplifies the terrain, estimates roof shapes and positions trees.
- M1 and stops from [Entur](https://developer.entur.org/), [NLOD 2.0](https://data.norge.no/nlod/en/2.0). The build resamples the horizontal route at 10 m and adds height.
- The [Varoddbrua project description](https://www.vegvesen.no/nn/vegprosjekt/fullfort/varoddbrua/nyhetsarkiv/tar-byggingen-av-ny-varoddbru-lang-tid/) gives the main span and number of water piers. Pier positions and girder depth are approximate.

## Reading the audit

A common OSM node represents an at-grade connection. The audit retains intersecting ways without a shared node, including cycleways and footpaths. A view number identifies a 180 m square centred on the first crossing in the group. All assigned crossings are within 64 m of its centre. Orange in the middle rendering identifies decks. The right-hand relief is the first laser return, so trees, vehicles and buildings can hide the pavement.

`upper_mesh` and `lower_mesh` measure the exported surfaces. `separation` is the difference in elevation. `free_height` is the distance to the first surface overhead at the crossing point. It includes bridge thickness or the tunnel ceiling. These are point checks, not a guarantee of clearance across the full lane width.

The two NVDB columns preserve the nearest directional matches for inspection. They can select a different level at a junction or a distant path when a link is missing. In particular, at the rail terminal the M1 follows Havnegata below the elevated road. DTM and DOM can also record the upper deck instead of the road below. The fitting process uses both sources, shared nodes and the OSM order of levels. The M1 data in `tools/road_levels.py` identify the actual structures used, including the link towards Hannevika. Check these IDs when updating the OSM extract.
