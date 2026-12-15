# NATURE module: third-party assets

One pack. All files are in `game/assets/third_party/kenney/holiday-kit/`.

| Field | Value |
| --- | --- |
| Name | Holiday Kit, version 2.0 |
| Author | Kenney (www.kenney.nl) |
| Source | https://kenney.nl/assets/holiday-kit |
| Licence | Creative Commons Zero (CC0 1.0), http://creativecommons.org/publicdomain/zero/1.0/ |
| Licence file | `game/assets/third_party/kenney/holiday-kit/License.txt` |

Credit is not mandatory for CC0. The pack asks for the credit "Kenney" or "www.kenney.nl" as support.

## Files copied from the pack

| File | Used for |
| --- | --- |
| `License.txt` | Licence text of the pack |
| `Textures/colormap.png` | Colour palette of all models (512 x 512) |
| `snowman.glb`, `snowman-hat.glb` | Snowmen |
| `present-a-cube.glb`, `present-a-rectangle.glb`, `present-a-round.glb` | Presents |
| `present-b-cube.glb`, `present-b-rectangle.glb`, `present-b-round.glb` | Presents |
| `reindeer.glb` | Reindeer herds beside the forest road |
| `lantern.glb` | Lanterns |
| `bench.glb` | Benches |
| `sled.glb`, `sled-long.glb` | Sleds |
| `candy-cane-red.glb`, `candy-cane-green.glb` | Candy canes at the shops |
| `cabin-fence.glb` | Fences |
| `nutcracker.glb` | Nutcrackers at the shops |
| `rocks-small.glb`, `rocks-medium.glb`, `rocks-large.glb` | Rocks with snow |

The models are unchanged. `game/nature.gd` scales them, merges their parts and adds snow in a shader at run time.

## Made in this repo, no third party

- Trees, light strings, the town Christmas tree, the star and the snow sticks: `game/nature_meshes.gd`, `game/nature.gd`.
- Shaders: `game/shaders/nature_common.gdshaderinc`, `nature_tree.gdshader`, `nature_twigs.gdshader`,
  `nature_bulbs.gdshader`, `nature_prop.gdshader`, `nature_pool.gdshader`.
- `game/data/nature.json`: written by `tools/nature_bake.gd` from `game/data/route.json`,
  `game/assets/city.glb` and `game/data/sky_roadside.json`. It is derived from the same OpenStreetMap and
  Kartverket data as the city, so the credits of those sources in the README cover it.

## Granite outcrops

The generated granite meshes reuse Poly Haven's Rock Face 03, by Dario Barresi and Rico Cilliers, CC0 1.0. The [GROUND credits](GROUND.md) list the files and source. The mesh geometry is generated in `game/nature_meshes.gd`.
