shader_type canvas_item;
// HUD module: a dot matrix display. The texture holds the picture. Each cell reads it once, at its
// centre, so every LED is fully on or off, like the destination display of a bus.

uniform vec2 cells = vec2(96.0, 20.0);  // LEDs across and down.
uniform vec3 face : source_color = vec3(0.012, 0.012, 0.018);
uniform vec3 unlit : source_color = vec3(0.115, 0.07, 0.022);
uniform float radius = 0.41;  // Of one cell.
uniform float glow = 0.5;
uniform float reveal = 1.0;  // Share of the columns that are switched on. Used for the wipe when the text changes.

void fragment() {
	vec2 p = UV * cells;
	vec2 id = floor(p);
	vec2 f = p - id - 0.5;
	float soft = fwidth(p.x) * 0.75;
	float dot_shape = 1.0 - smoothstep(radius - soft, radius + soft, length(f));
	vec3 own = vec3(0.0);
	vec3 halo = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 step_to = vec2(float(x), float(y));
			vec2 cell = id + step_to;
			if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= cells.x || cell.y >= cells.y) {
				continue;
			}
			vec3 picture = texture(TEXTURE, (cell + 0.5) / cells).rgb;
			float level = max(picture.r, max(picture.g, picture.b));
			float on = smoothstep(0.3, 0.55, level) * step(cell.x, reveal * cells.x);
			vec3 light = picture / max(level, 0.001) * on;
			float away = length(f - step_to);
			halo += light * exp(-away * away * 2.4);
			if (x == 0 && y == 0) {
				own = light;
			}
		}
	}
	float lit = max(own.r, max(own.g, own.b));
	vec3 colour = face + mix(unlit, own, lit) * dot_shape + halo * glow * 0.3;
	COLOR = vec4(colour, 1.0);
}
