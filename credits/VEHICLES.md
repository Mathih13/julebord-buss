# Credits: VEHICLES module

## Third-party files in the repository

None. The VEHICLES module added no third-party file.

`tools/build_vehicles.py` makes all vehicle models from code:

- `game/assets/models/bus.glb`, `minibus.glb`, `longbus_front.glb`, `longbus_rear.glb`
- `game/assets/models/car_blue.glb`, `car_grey.glb`, `car_red.glb`, `car_white.glb`, `car_green.glb`,
  `car_taxi.glb`, `car_black.glb`, `car_orange.glb`
- `game/assets/models/car_parked_a.glb` to `car_parked_e.glb`

The models have no textures. The game makes the picture of the destination display at run time (`game/vehicle_fx.gd`).

## Build-time tool data

| Item | Use | Source | Licence |
| --- | --- | --- | --- |
| Inter (font) | The script makes the lettering on the vehicles ("Agder Kaos Trafikk", "TAXI") from this font. The models contain the letter shapes as meshes. The font file is not in the repository. | The font that comes with Blender 5.3 (`datafiles/fonts/Inter.woff2`). Inter is by Rasmus Andersson. | SIL Open Font License 1.1 |

The fleet name "Agder Kaos Trafikk" is a parody name. The models do not use the logo or the livery of a real operator.
