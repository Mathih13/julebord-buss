# PEOPLE module: third-party files

All files are under `game/assets/third_party/kenney/mini-characters/`. The licence text of the pack is in `License.txt` in that folder.

Pack: Mini Characters 2.0. Author: Kenney (www.kenney.nl). Source: https://kenney.nl/assets/mini-characters. Licence: Creative Commons Zero 1.0 (CC0).

| File | Name | Author | Source | Licence |
|---|---|---|---|---|
| `License.txt` | Licence text of the pack | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-female-a.glb` | Mini Characters: female A | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-female-b.glb` | Mini Characters: female B | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-female-c.glb` | Mini Characters: female C | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-female-d.glb` | Mini Characters: female D | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-female-e.glb` | Mini Characters: female E | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-female-f.glb` | Mini Characters: female F | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-male-a.glb` | Mini Characters: male A | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-male-b.glb` | Mini Characters: male B | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-male-d.glb` | Mini Characters: male D | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-male-e.glb` | Mini Characters: male E | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-male-f.glb` | Mini Characters: male F | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/character-male-g.glb` | Mini Characters: male G | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |
| `source_for_build/Textures/colormap.png` | Mini Characters: colour map | Kenney | https://kenney.nl/assets/mini-characters | CC0 1.0 |

Use in the game:

- The game does not load these files. The folder `source_for_build` has a `.gdignore` file, so Godot does not import it.
- `tools/build_people.py` reads them and writes the models that the game loads:
  `game/assets/models/passenger_00.glb` to `passenger_23.glb` and `game/assets/models/nisse.glb`.
- The script changes the Kenney models. It bakes the colour map into vertex colours, changes the colours of the clothes,
  and adds hats, scarves, skis, bags and the beard and belt of the nisse. The skeleton is the Kenney skeleton.
- The animations of the pack are not used. `game/people.gd` poses the skeleton in code.

Made by the PEOPLE module, with no third-party parts: `shelter.glb`, `cone.glb`, `snow.glb`, `ramp.glb`, `coffee.glb`,
`clock.glb`, `double.glb` (all from `tools/build_people.py`), the shaders `game/shaders/people_*.gdshader`, and the posters in the shelters.

The folder `game/assets/third_party/kenney/holiday-kit/` is not from the PEOPLE module.
