<img src="assets/icon.svg" width="64" height="64" alt="">

# julebord-buss

Created in [T3 Code](https://t3.codes).

## Graphics

The game builds the scene in code (`game/main.gd`). Six modules hold the graphics:

| Module | Files | What it draws |
|---|---|---|
| GROUND | `game/ground/` | The materials of the city mesh: snow, roads, buildings, water, bridges, tunnels and the route line |
| SKY | `game/sky.gd`, `game/shaders/sky_*` | Night sky, moon, fog, post effects, snowfall, street lamps and garlands |
| NATURE | `game/nature.gd`, `game/nature_meshes.gd`, `game/shaders/nature_*` | Trees, Christmas lights and roadside decoration |
| VEHICLES | `game/vehicle_fx.gd`, `game/shaders/vehicle_*` | Lights, destination display and effects of the buses and the cars |
| PEOPLE | `game/people.gd`, `game/shaders/people_*` | Stops, shelters, passengers and course items |
| HUD | `game/hud/`, `game/minimap.gd` | Menus, displays, projected stop pins, action effects, minimap and results screen |

Each module has a switch at the top of its main file (`ENABLED`, or `SHOW` in `game/hud/hud_view.gd`). `game/sky.gd` has one constant for each effect. Set a switch to `false` to measure the cost of a module.

The default preset includes the winter streets, illuminated bridges and tunnels, forest groves and action effects. On slower machines, `--quality=low` disables MSAA and ambient occlusion. The high preset enables close tree meshes, volumetric fog and screen-space reflections.

A test run can change the graphics without an edit. Put the arguments after `--`:

```sh
godot --path game -- --quality=low            # or --quality=high
godot --path game -- --sky-off=ssao,glow      # or --sky-off=all for the plain light
godot --path game -- --sky-on=volumetric,ssr  # costly effects that are off by default
godot --path game -- --nature=off             # or a list: --nature=trees,lights,props
godot --path game -- --ground-off             # the flat shader on the city mesh
```

### Graphics checks

Run the following from the repo root after import. The benchmark draws the 3D scene at twice the window resolution on each axis. It advances animation in 1/60 s steps and skips presentation to measure uncapped GPU time. Each route position gets 50 warm-up draws followed by 120 samples from the Godot viewport GPU timer. The frame tour and action shots run at the window resolution and use a temporary score file.

```sh
godot --path game --resolution 1920x1080 --disable-vsync --fixed-fps 60 --script ../tools/graphics_run.gd
godot --path game --fixed-fps 60 --script ../tools/graphics_run.gd -- --frames=/tmp/siste-tour
godot --path game --fixed-fps 60 --script ../tools/graphics_run.gd -- --frames=/tmp/siste-tour --actions
```

The action run boards the first group, holds the throttle and handbrake through a turn, releases into turbo, takes the first ramp and stages a car hit through the game's normal hit callback. The regular autopilot remains the check for round results.

### Generated files

Scripts make the models and the placement data. Run them from the repo root:

| Files | Script |
|---|---|
| Buses and cars in `game/assets/models/` | `blender --background --factory-startup --python tools/build_vehicles.py` |
| Passengers, nisse, shelter and course items in `game/assets/models/` | `blender --background --factory-startup --python tools/build_people.py` |
| `game/data/sky_roadside.json` (street lamps, garlands) | `godot --headless --path game --script ../tools/sky_roadside.gd` |
| `game/data/nature.json` (trees, decoration) | `godot --headless --path game --script ../tools/nature_bake.gd` |
| `game/assets/winter.scn` (facade details, tunnel arches and bridge lights) | `godot --headless --path game --script ../tools/build_winter.gd` |
| `game/data/groves.json` (additional trees, lights and granite) | `godot --headless --path game --script ../tools/groves.gd` |

After changing the map, import the new city before running these last two generators. Run the grove generator after the lamp and nature bakes. It reads their placements to reserve space around props. The winter scene reads deck quads and the facade coordinates of imported buildings. Both layers contain only visual detail. The terrain cut uses tunnel intervals and heights from the route at runtime.

Notes:

- The models were built with Blender 5.3. The game runs on Godot 4.7.
- Godot adds vertex data to `city.glb` when it imports the file (`game/ground/ground_import.gd`). If `VERSION` in `game/ground/ground_bake.gd` changes, delete `game/.godot/imported/city.glb-*` to force a new import.
- The nature bake checks final prop positions against stop zones. Run `godot --headless --path game --script ../tools/nature_bake.gd -- --verify` to check the saved positions.
- `tools/build_models.py` is superseded and stops with a message. `person_a.glb` to `person_d.glb` are not used.

## Controls

| | Keyboard | Gamepad (Xbox / PlayStation) |
|---|---|---|
| Gas, brake | W, S or arrows | RT, LT / R2, L2 |
| Steer | A, D or arrows | Left stick or D-pad |
| Drift | Space + steering | A / Cross, or a shoulder button, + steering |
| Horn | H | X / Square |
| Back on the road | R | Y / Triangle |
| Leave the round | Esc | View / Share |
| Menus | Arrows, Enter, Esc | Stick or D-pad, A / Cross, B / Circle |

On a gamepad, write the team name with the stick: up and down change the letter, right adds one and left deletes. X / Square gives a random name from `teams` in `game/chatter/jokes.json`. The help on the screen follows the device that was used last. Connect the gamepad before or during the game.

## Jokes

Passengers speak in text bubbles only. The lines are in `game/chatter/jokes.json`, and the game reads the file at start. Add a text, or a list of texts for a conversation. `stops` holds jokes for one stop, `places` holds jokes for a stretch of the route in metres, and `chat` is the small talk between stops.

## Sound

The SOUND module in `game/audio/` handles music, effects, 3D traffic and passengers, stop announcements and the mix. Set `ENABLED` in `game/audio/sound.gd` to `false` or run `godot --path game -- --sound-off` to skip the module. The only voice is the announcement of the next stop. Passengers speak in text bubbles. The module uses the camera's tunnel transition and looks up announcements by the stop names from the route.

**F2** cycles all sound and **F3** cycles music through 100%, 70%, 40%, 15% and off. The game shows both levels and remembers them in `user://sound.cfg`. On keyboards with media keys, hold Fn if needed.

| Audio in `game/assets/sounds/` | Author, source and licence |
| --- | --- |
| `menu.ogg`, `drive.ogg`, `hurry.ogg`, `result.ogg`, `record.ogg` | *Snø på taket* by the *Siste Buss* contributors, original compositions and performances generated with `tools/sound/score.py`, CC0 1.0 |
| All WAVs, `wind.ogg`, `city.ogg`, `crowd.ogg` | *Siste Buss* contributors, original synthesis in `tools/sound/motors.py` and `tools/sound/effects.py`, CC0 1.0 |
| `voice/*.ogg` and `voice/index.json` | *Siste Buss* contributors, `tools/sound/voices.py`, CC0 1.0 for the rendered speech. Uses Michael Hansen / Rhasspy's [Piper Norwegian talesyntese](https://huggingface.co/rhasspy/piper-voices/blob/58a8b9408e89ae616f72cdef2df05ebce43aa58d/no/no_NO/talesyntese/medium/MODEL_CARD) at build time (MIT repository, CC0 training data and base). Stop names from Entur, NLOD 2.0. |

[Sound credits](credits/SOUND.md) list every file, source and licence. The game runs with the checked-in files. To regenerate them, install FFmpeg with libvorbis and run the following from the repo root.

```sh
uv run --script tools/build_sounds.py  # optional --only music, --only effects or --only voices
godot --headless --path game --import
godot --headless --path game --script res://audio/test_audio.gd
```

The voice build downloads a pinned model to `~/.cache/siste-buss` (override with `--cache`). Rebuild voices if stop names change. Keep the tracked Godot import settings for the loop points. To record a regular-speed round to a new WAV without playing sound on the speakers, run the following with the station volume turned up in the game.

```sh
godot --headless --path game --script ../tools/record_sound.gd -- --autopilot --wav=/tmp/round.wav
```

## Third-party assets

| Asset | Author | Licence | Location |
|---|---|---|---|
| [Holiday Kit 2.0](https://kenney.nl/assets/holiday-kit) (roadside decoration) | [Kenney](https://www.kenney.nl) | CC0 1.0 | `game/assets/third_party/kenney/holiday-kit/` |
| [Mini Characters 2.0](https://kenney.nl/assets/mini-characters) (source of the passengers and the nisse) | [Kenney](https://www.kenney.nl) | CC0 1.0 | `game/assets/third_party/kenney/mini-characters/` |
| [Snow 02](https://polyhaven.com/a/snow_02), [Asphalt 02](https://polyhaven.com/a/asphalt_02), [Red Brick 03](https://polyhaven.com/a/red_brick_03), [White Planks Clean](https://polyhaven.com/a/white_planks_clean) | Rob Tuytel, Poly Haven | CC0 1.0 | `game/assets/third_party/polyhaven/` |
| [Asphalt Snow](https://polyhaven.com/a/asphalt_snow) | eye-candy.xyz, Poly Haven | CC0 1.0 | `game/assets/third_party/polyhaven/` |
| [Painted Plaster Wall](https://polyhaven.com/a/painted_plaster_wall) | Amal Kumar, Poly Haven | CC0 1.0 | `game/assets/third_party/polyhaven/` |
| [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008) | Dario Barresi and Charlotte Baglioni, Poly Haven | CC0 1.0 | `game/assets/third_party/polyhaven/` |
| [Rock Face 03](https://polyhaven.com/a/rock_face_03) | Dario Barresi and Rico Cilliers, Poly Haven | CC0 1.0 | `game/assets/third_party/polyhaven/` |
| [Lilita One](https://github.com/google/fonts/tree/main/ofl/lilitaone) (font) | Juan Montoreano | SIL OFL 1.1 | `game/assets/third_party/google-fonts/lilita-one/` |
| [Barlow](https://github.com/google/fonts/tree/main/ofl/barlow) and [Barlow Condensed](https://github.com/google/fonts/tree/main/ofl/barlowcondensed) (fonts) | Jeremy Tribby, The Barlow Project Authors | SIL OFL 1.1 | `game/assets/third_party/google-fonts/` |
| Inter (font, only the letter shapes on the vehicles) | Rasmus Andersson | SIL OFL 1.1 | Comes with Blender, not in the repo |

The winter scene uses Barlow Condensed Bold for its shop signs. Granite outcrops reuse Rock Face 03. Each folder has its licence file. The files in `credits/` give the details for each module: the files, the changes and the use in the game.

## Data sources

The city and route are built from open data:

- **Map data** © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, available under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/). Extracted from a [Geofabrik](https://download.geofabrik.de/) export by `tools/extract_osm.py`.
- **Elevation data** © [Kartverket](https://www.kartverket.no/) ([hoydedata.no](https://hoydedata.no/)), available under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Downloaded by `tools/fetch_elevation.py`.
- **Route and stop data** from [Entur](https://developer.entur.org/) (national GTFS feed), available under the [Norwegian Licence for Open Government Data (NLOD) 2.0](https://data.norge.no/nlod/en/2.0). Extracted by `tools/extract_route.py`.
- **3D road network** © [Statens vegvesen, Nasjonal vegdatabank](https://dataut.vegvesen.no/dataset/nasjonal-vegdatabank) (NLOD). The build matches road segments to NVDB heights, fits junctions together and checks bridges and tunnels independently of the terrain.
- **Street survey** © [Statens vegvesen, Vegbilder](https://dataut.vegvesen.no/nb/dataset/vegbilder) (NLOD), 2018–2025. Our camera index, building interpretations and roadside models use these references. An additional [view from the west of Henrik Wergelands gate](https://commons.wikimedia.org/wiki/File:Henrik_Wergelands_gate_Kristiansand.jpg) (CC BY-SA 4.0) and earlier Commons references are listed in [CITY.md](credits/CITY.md#street-survey). No street photos ship with the game.

### Rebuilding Kristiansand

Keep the input route in `data/m1_route.json`. From the repository root, run these steps in order. The first three commands create local caches. Use the same input snapshots for identical results.

```sh
uv run --script tools/extract_osm.py norway-latest.osm.pbf
uv run --script tools/fetch_elevation.py
uv run --script tools/fetch_nvdb.py
uv run --script tools/build_city.py
uv run --script tools/audit_city.py --out /tmp/city-audit
godot --headless --path game --import
godot --headless --path game --script ../tools/sky_roadside.gd
godot --headless --path game --script ../tools/nature_bake.gd
godot --headless --path game --import
godot --headless --path game --script ../tools/build_winter.gd
godot --headless --path game --script ../tools/groves.gd
```

The [street survey](credits/CITY.md#street-survey) can be replayed separately. The normal build needs no images or image-service access.

The audit raycasts the exported mesh at one-metre intervals on three driving lines and at mapped crossings. Pass `--before /path/to/old.glb` to produce orthographic comparisons with the previous city and the laser surface. See [city data and verification notes](credits/CITY.md).

After inspecting a new audit, copy its `crossings.csv` to `credits/crossings.csv` before running the Godot checks. The next commands use a previous GLB for comparison. Keep the images outside the repository.

```sh
godot --headless --path game --script ../tools/check_levels.gd
uv run --script tools/audit_city.py --before /tmp/before.glb --out /tmp/city-audit
uv run --script tools/city_satellite.py /tmp/city-audit
godot --path game --resolution 960x540 --script ../tools/city_views.gd -- /tmp/before.glb /tmp/city-views
uv run --script tools/city_comparison.py /tmp/city-views /tmp/city-audit/comparison.png
```

The satellite comparison reads a single true-colour window from Copernicus Sentinel-2. It is optional. The daylight renders include the custom buildings generated by `tools/landmarks.py`. The reference column projects the 1 m Kartverket surface from the same cameras.
