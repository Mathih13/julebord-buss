# SKY module: third-party assets

None.

The SKY module adds no third-party files. The night sky, the northern lights, the snowfall, the street
lamps, the tunnel fixtures, the garlands and the confetti texture are made in code:

- `game/sky.gd`
- `game/shaders/sky_night.gdshader`, `sky_aurora.gdshader`, `sky_snow.gdshader`, `sky_glow.gdshader`,
  `sky_lamp.gdshader`, `sky_pool.gdshader`
- `game/data/sky_roadside.json`, measured from `game/assets/city.glb` and `game/data/route.json` by
  `tools/sky_roadside.gd`. It is derived from the same OpenStreetMap and Kartverket data as the city,
  so the credits of those sources in the README cover it.
