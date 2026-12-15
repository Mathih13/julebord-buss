# Kristiansand geometry

The city uses metres east and north of the Entur origin. Godot uses east, height above sea level, and south. All models are stylised interpretations for a racing game.

- Map geometry and tags © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [ODbL 1.0](https://opendatacommons.org/licenses/odbl/). Geofabrik Norway extract. The crossing table and derived map data are available under ODbL 1.0.
- Road links © [Statens vegvesen, Nasjonal vegdatabank](https://dataut.vegvesen.no/dataset/nasjonal-vegdatabank), [NLOD](https://data.norge.no/nlod/en/2.0). The [NVDB read API](https://nvdbapiles.atlas.vegvesen.no/) provides 3D line strings and road types. The game reprojects and smooths those profiles and adjusts them for clearance. The resulting geometry is our interpretation.
- Terrain and surface © [Kartverket](https://hoydedata.no/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The build samples 1 m DTM and DOM, cuts openings, simplifies the terrain, estimates roof shapes and positions trees.
- M1 and stops from [Entur](https://developer.entur.org/), [NLOD 2.0](https://data.norge.no/nlod/en/2.0). The build resamples the horizontal route at 10 m and adds height. At Strømsdalen it smooths two samples where the route doubles back inside the stop bay. The surveyed stop position is unchanged.
- The [Varoddbrua project description](https://www.vegvesen.no/nn/vegprosjekt/fullfort/varoddbrua/nyhetsarkiv/tar-byggingen-av-ny-varoddbru-lang-tid/) gives the main span and number of water piers. Pier positions and girder depth are approximate.

## Reading the audit

A common OSM node represents an at-grade connection. The audit retains intersecting ways without a shared node, including cycleways and footpaths. A view number identifies a 180 m square centred on the first crossing in the group. All assigned crossings are within 64 m of its centre. Orange in the middle rendering identifies decks. The right-hand relief is the first laser return, so trees, vehicles and buildings can hide the pavement.

`upper_mesh` and `lower_mesh` measure the exported surfaces. `separation` is the difference in elevation. `free_height` is the distance to the first surface overhead at the crossing point. It includes bridge thickness or the tunnel ceiling. These are point checks, not a guarantee of clearance across the full lane width.

The two NVDB columns preserve the nearest directional matches for inspection. They can select a different level at a junction or a distant path when a link is missing. In particular, at the rail terminal the M1 follows Havnegata below the elevated road. DTM and DOM can also record the upper deck instead of the road below. The fitting process uses both sources, shared nodes and the OSM order of levels. The M1 data in `tools/road_levels.py` identify the actual structures used, including the link towards Hannevika. Check these IDs when updating the OSM extract.

## Crossing checklist

The [crossing table](crossings.csv) contains all 564 point intersections without a shared node in the selected road and path classes within 900 m of M1. Of these, 553 have two measured road levels, 7 hit an area boundary and 4 have no evidence of grade separation. The last two categories are left at grade. A separate deck passes the check when its surface is over 2.5 m above the lower way and its underside leaves at least 3.5 m over a motor road or 2 m over a path. Those are game checks.

| Views | Main areas inspected |
| --- | --- |
| 1–24 | Vågsbygd, Trekanten and Vågsbygdporten |
| 25–38 | Hannevika, Kolsdalen and Vesterveien |
| 39–53 | Vesterbrua, Havnegata, the station approaches and the port |
| 54–71 | Baneheia, Kvadraturen and the harbour |
| 72–89 | Otra, Lund, Oddemarka and Oddernestunnelen |
| 90–99 | University approaches, Presteheia and Bjørndalssletta |
| 100–114 | Vige, Varoddbrua and Haumyrheitunnelen |
| 115–131 | Rona, Strømsdalen and Håneskrysset |
| 132–148 | Timeneskrysset, Sørlandssenteret and the eastern periphery |

The 148 views compare the two exported cities with the 1 m surface model and a 10 m Sentinel image. The satellite view is useful for the broad layout only. Neither view establishes the road profile inside a tunnel. The audit also prints errors for pairs with matching cost at most 3 on both ways and reference separation of at least 3.5 m over a motor road or 2 m over a path. The cost is horizontal distance in metres plus 22 times one minus the absolute cosine of the heading difference. This subset uses the reference matches alone. The measured levels are fitted to these sources, so residuals describe agreement with the inputs.

At Trekanten the M1 line switches carriageways faster than a bus can climb. The profile spreads this change over the approach, with a maximum grade of 8.5%. The M1 keeps its 13 m road ribbon, 18 m tunnels and 7 m tunnel roof. Other tunnels and decks use estimated roof heights and girder depths. Side-road ramps and portal edges, small path crossings and the collision between sample points can still differ from reality.

## Landmark checklist

The custom buildings have the prefix `landmark_`. The visibility estimates below use lines of sight from 4.5 m above the route towards the mesh, within about 50 degrees of forward. They exclude the game's trees, fog, motion and other vehicles. Distances refer to the centre of each building. The daylight inspection cameras also show buildings from the square or across the water to check their proportions.

| Place | Model and inspection |
| --- | --- |
| Ferry terminal and Rutebilstasjonen | Layered ferry facade and low glazed bus terminal with projecting canopy. Both have forward views within 90 m. Individual stop shelters still use the shared model. |
| Torvet | Brick Rådhus with arched bays, doorway and hipped roof within 25 m. Cathedral with clock tower, spire, transept and buttresses. Mainly the spire is visible from M1. The fountain and paving are omitted. |
| Kvadraturen and Posebyen | Mapped street grid and footprints, laser roof estimates and a lighter house palette. Individual historic facades remain generic. |
| Kilden | Folded timber canopy over the glass foyer. Distant harbour silhouette at around 800 m. Christiansholm has no dedicated model. |
| Otra and Lundsbroa | Restored river channel, banks and separate bridge decks. The railings and piers are simplified. |
| Oddernes kirke | White nave and tower with copper spire visible on the approach to the university. |
| University | Brick and glass UiA tower and wings, Studentsenteret, Gimlehallen and Kunnskapsparken. The three nearer buildings have views within 150 m. The main tower is over 300 m away. |
| Varoddbrua | Curved elevation profile, parallel decks, deeper concrete over the piers and a long central opening. |
| Sørlandssenteret | Measured perimeter, bands of glazing, white frames and entrance volumes. Unbranded. |

## Visual references

The game contains no photographs or satellite textures. The optional satellite sheets contain modified Copernicus Sentinel data 2026, [Sentinel-2 L2A on AWS](https://registry.opendata.aws/sentinel-2-l2a-cogs/), tile 32VMK, 15 July 2026. The optional render comparisons use the Kartverket surface model under CC BY 4.0. The following Wikimedia Commons photographs were consulted for appearance only. The file pages identify their authors and terms.

- [Torvet](https://commons.wikimedia.org/wiki/File:Domkirken_Kristiansand_NORWAY_nygotisk_Thrap-Meyer_1885_Cathedral_Neo-Gothic_church_2023-10-18_Torvet_Fontenen_T%C3%A5rn_tower_%C3%98vre_Torv_etc_DSC09862.jpg) (CC BY-SA 4.0)
- [Kilden](https://commons.wikimedia.org/wiki/File:Kilden_Performing_Arts_Centre_3.jpg) (CC BY-SA 4.0)
- [Rådhuset](https://commons.wikimedia.org/wiki/File:Kristiansand_City_Hall_01.jpg) (CC BY-SA 3.0)
- [Bus terminal](https://commons.wikimedia.org/wiki/File:Kristiansand_bus_terminal_1263_7_2019.jpg) (CC BY-SA 4.0)
- [Domkirken](https://commons.wikimedia.org/wiki/File:Kristiansand_domkirke_Agder_3.jpg) (CC BY-SA 4.0)
- [Harbour overview](https://commons.wikimedia.org/wiki/File:Kristiansand_havn_overview_2013.jpg) (CC BY-SA 3.0 no)
- [Lundsbroa](https://commons.wikimedia.org/wiki/File:Lundsbroa_2.jpg) (CC BY-SA 3.0)
- [Oddernes kirke](https://commons.wikimedia.org/wiki/File:Oddernes_kirke_B.JPG) (CC BY-SA 3.0)
- [Sørlandssenteret](https://commons.wikimedia.org/wiki/File:S%C3%B8rlandssenteret.JPG) (CC BY-SA 3.0)
- [University campus](https://commons.wikimedia.org/wiki/File:University_of_Agder_Campus_Kristiansand.JPG) (CC BY-SA 3.0)
- [Varoddbrua during construction](https://commons.wikimedia.org/wiki/File:Varoddbrua_nov_2020.jpg) (CC BY-SA 4.0)
