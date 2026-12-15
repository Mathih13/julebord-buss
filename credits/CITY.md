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
| Kvadraturen and Posebyen | Mapped street grid and footprints, laser roof estimates and a lighter house palette. The street kit distinguishes timber houses, masonry, office bands, schools and retail. Individual openings and shop widths are illustrative. |
| Kilden | Folded timber canopy over the glass foyer. Distant harbour silhouette at around 800 m. Christiansholm has no dedicated model. |
| Otra and Lundsbroa | Restored river channel, banks and separate bridge decks. Paired arched lamps and the red and cream corner building mark the east end. Railings and piers are simplified. |
| Oddernes kirke | White nave and tower with copper spire visible on the approach to the university. |
| University | Brick and glass UiA tower and wings, Studentsenteret, Gimlehallen and Kunnskapsparken. The street side of Gimlehallen has terracotta ribs, upper glazing and a recessed entrance. A low curved hall sits beside it. The main tower is over 300 m away. |
| Varoddbrua | Curved elevation profile, parallel decks, deeper concrete over the piers and a long central opening. |
| Sørlandssenteret | Measured perimeter, bands of glazing, white frames, red trim, entrance volumes and a separate rounded corner opposite the eastern stop. Unbranded. |

## Street survey

Contains data under the Norwegian Licence for Open Government Data (NLOD) from [Statens vegvesen, Vegbilder](https://dataut.vegvesen.no/nb/dataset/vegbilder), 2018–2025. The catalogue specifies NLOD without a version. The index selects planar cameras, transforms coordinates, projects them onto M1 and records review decisions. Street details and original models interpret observations from different years. The source images remain in the ignored local cache. They are never loaded by the game or applied as textures. The [2020 view of Henrik Wergelands gate from the west](https://commons.wikimedia.org/wiki/File:Henrik_Wergelands_gate_Kristiansand.jpg) (CC BY-SA 4.0, photographer credited on the file page) provided context only.

[Survey index](../tools/survey.json) distances are metres along the original 16,614 m Entur line. Each location links to the forward and reverse camera IDs when available. The 551 locations combine 333 samples at 50 m intervals, 25 stops including the first sample, and 194 junctions. Junctions use mapped vertices with at least three incident motor-road segments within 10 m of the route, including service roads. This definition can miss unmapped junctions or include ones on other levels. The matcher accepts offsets under 21 m, differences under 38 degrees and cameras from 38 m before to 23 m beyond the target in the viewing direction. It favours closer, better aligned, more recent approaches, with explicit level handling at Trekanten and Havnegata.

Of 787 distinct views, 763 are classed as road references. Four are on a lower road, 15 on parallel links or paths, four have severe glare and one has an unreliable position. These remain available for context. The report counts only reviewed road references. A reverse carriageway or tunnel bore can differ in elevation or alignment from the game. Grid coverage is a sample statistic, with no interpolation across gaps.

| Locations | Either direction | Both directions |
| --- | ---: | ---: |
| 50 m grid | 306 / 333 | 272 / 333 |
| Stops | 21 / 25 | 20 / 25 |
| Junctions | 174 / 194 | 155 / 194 |

No direct grid matches at 0–200 m, 1,550 m, 1,800–2,250 m, 3,800–3,900 m and 4,200–4,550 m. The stops without direct matches are Vågsbygd senter, Hannevika, Kolsdalen and Henrik Wergelands gate. Trekanten has a forward view only. The [street notes](../tools/streets.csv) give observations and limitations over half-open distance ranges. Views were inspected in contact sheets. This is a visual check of street form, not a survey of all individual properties or a demolition record.

[Facade overrides](../tools/facades.csv) use OSM ID, style, paint, storeys, eave height in metres and roof. Blank fields keep the inferred value. Of 6,884 ordinary buildings, 147 use overrides, 1,080 use the nearby kit with inferred attributes and 5,657 retain the distant exterior treatment. The existing clearance and road-overlap exclusions still apply. Private houses have generalised forms and colours. Some overrides describe groups from tags and laser heights where photos are missing. Only the high-street retail class receives projecting shop signs and awnings. Vertex colour alpha stores 16 times the storey count plus the style ID, with 255 reserved for the default treatment. Ground bake version 7 passes this to CUSTOM1.w. Landmarks have a separate glass and brick shader.

The 18 custom models include the rounded block by Vågsbygd, railway station, Lundsbroa corner, curved campus hall, Rona centre, petrol canopy and eastern shopping block added in this pass. [Roadside details](../tools/street_furniture.gd) use distances and signed offsets, positive right. Positions and sign destinations are approximate. The winter scene batches these decorations by location and visibility distance without adding collision. The camera check temporarily gives them a test layer and casts a ray to the bus at two-metre intervals on three lateral lines.

### Repeat the comparison

From the repository root, with the city imported, use a fresh render directory for each map revision. Reusing a directory skips existing renders. The image fetch takes time and uses only the selected IDs. Keep local sheets outside the checkout. ImageMagick 7 and DejaVu Sans are required for the final step.

```sh
uv run --script tools/street_survey.py --report
uv run --script tools/street_survey.py --download
godot --headless --audio-driver Dummy --path game --script ../tools/check_street_views.gd
godot --audio-driver Dummy --path game --resolution 768x432 --fixed-fps 60 --script ../tools/street_views.gd -- "$PWD/tools/survey.json" /tmp/m1-views
python3 tools/street_sheets.py /tmp/m1-views /tmp/m1-sheets
```

Add `--all` to the sheet command for every camera, including rejected views. Coordinates and heading come from WFS. Height above the game road (2.45 m), pitch from road slope and vertical field of view (57 degrees) are estimates. The bus is hidden and gameplay objects can still appear. Compare facade spacing and silhouettes with allowance for playable widths, winter planting, festive lighting and road changes.

To update the index after a survey or route change, use `uv run --script tools/street_survey.py --match --download` with the OSM extract in place. Fresh IDs start as `unreviewed`. After comparing, set each view to `road`, `lower`, `parallel`, `glare` or `position`, update the notes and rerun the report. The selected sheet positions may need adjustment. Temporary URLs are refreshed through WFS and stay in the ignored cache.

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
