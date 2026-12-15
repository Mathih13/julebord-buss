# GROUND module: third-party assets

Eight PBR textures from Poly Haven. All are CC0 1.0 Universal (public domain), see https://polyhaven.com/license.
All files are under `game/assets/third_party/polyhaven/<id>/`. Each directory has a `LICENSE.txt`.

| Directory | Files | Name | Author | Source | Licence |
|---|---|---|---|---|---|
| `snow_02/` | `snow_02_ar.webp`, `snow_02_nor.jpg` | Snow 02 | Rob Tuytel | https://polyhaven.com/a/snow_02 | CC0 1.0 |
| `asphalt_02/` | `asphalt_02_ar.webp`, `asphalt_02_nor.jpg` | Asphalt 02 | Rob Tuytel | https://polyhaven.com/a/asphalt_02 | CC0 1.0 |
| `asphalt_snow/` | `asphalt_snow_ar.webp`, `asphalt_snow_nor.jpg` | Asphalt Snow | eye-candy.xyz | https://polyhaven.com/a/asphalt_snow | CC0 1.0 |
| `red_brick_03/` | `red_brick_03_ar.webp`, `red_brick_03_nor.jpg` | Red Brick 03 | Rob Tuytel | https://polyhaven.com/a/red_brick_03 | CC0 1.0 |
| `painted_plaster_wall/` | `painted_plaster_wall_ar.webp`, `painted_plaster_wall_nor.jpg` | Painted Plaster Wall | Amal Kumar | https://polyhaven.com/a/painted_plaster_wall | CC0 1.0 |
| `white_planks_clean/` | `white_planks_clean_ar.webp`, `white_planks_clean_nor.jpg` | White Planks Clean | Rob Tuytel | https://polyhaven.com/a/white_planks_clean | CC0 1.0 |
| `concrete_wall_008/` | `concrete_wall_008_ar.webp`, `concrete_wall_008_nor.jpg` | Concrete Wall 008 | Dario Barresi and Charlotte Baglioni | https://polyhaven.com/a/concrete_wall_008 | CC0 1.0 |
| `rock_face_03/` | `rock_face_03_ar.webp`, `rock_face_03_nor.jpg` | Rock Face 03 | Dario Barresi and Rico Cilliers | https://polyhaven.com/a/rock_face_03 | CC0 1.0 |

## Changes to the files

The files are changed copies of the 1K maps (1024 x 1024):

- `<id>_ar.webp` holds the diffuse map in RGB and the roughness map in alpha.
- `<id>_nor.jpg` is the OpenGL normal map.

## Use in the game

- Snow 02: the normal map gives the grain and the drifts of all snow. No shader uses `snow_02_ar.webp`.
- Asphalt 02 and Asphalt Snow: the road surface and the frost on it.
- Red Brick 03, Painted Plaster Wall, White Planks Clean, Concrete Wall 008: the four wall materials of the buildings.
- Concrete Wall 008: also the tunnel tubes, the bridge rails and the pillars.
- Rock Face 03: the steep terrain faces.

## Not third-party

`game/ground/ground_noise.png` is made by the GROUND module (a tiling noise from a script). It has no third-party content.
