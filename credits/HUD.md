# HUD module: third-party files

All files are under `game/assets/third_party/google-fonts/`. The licence text of each family is in `OFL.txt` next to the font files.

| File | Name | Author | Source | Licence |
|---|---|---|---|---|
| `lilita-one/LilitaOne-Regular.ttf` | Lilita One | Juan Montoreano | https://github.com/google/fonts/tree/main/ofl/lilitaone | SIL Open Font License 1.1 |
| `barlow/Barlow-SemiBold.ttf` | Barlow SemiBold | Jeremy Tribby (The Barlow Project Authors) | https://github.com/google/fonts/tree/main/ofl/barlow | SIL Open Font License 1.1 |
| `barlow/Barlow-Bold.ttf` | Barlow Bold | Jeremy Tribby (The Barlow Project Authors) | https://github.com/google/fonts/tree/main/ofl/barlow | SIL Open Font License 1.1 |
| `barlow-condensed/BarlowCondensed-Bold.ttf` | Barlow Condensed Bold | Jeremy Tribby (The Barlow Project Authors) | https://github.com/google/fonts/tree/main/ofl/barlowcondensed | SIL Open Font License 1.1 |

Use in the game:

- Lilita One: titles and numbers (score, clock, speed, events, speech bubbles).
- Barlow SemiBold: text. It is also the project default font (`gui/theme/custom_font`), used by the interface.
- Barlow Bold: labels and names.
- Barlow Condensed Bold: the LED displays, stop pins and lettering on the shop signs in `game/assets/winter.scn`.

The fonts are not changed. "Lilita" is a Reserved Font Name: a changed version must use another name.

Icons, the logo, the LED displays and the minimap are drawn in code. They use no third-party files.
