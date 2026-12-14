shader_type spatial;
render_mode unshaded, shadows_disabled;
// PEOPLE module: the lit poster in a bus shelter. Four drawings, made of simple shapes, no texture.
uniform int design = 0;
uniform float strength = 1.5;

float disc(vec2 p, vec2 centre, float radius) {
	return 1.0 - smoothstep(radius - 0.008, radius + 0.008, length(p - centre));
}

// A triangle with a flat bottom at `foot` and its tip `tall` above it.
float fir(vec2 p, vec2 foot, float half_width, float tall) {
	vec2 q = p - foot;
	return step(0.0, q.y) * step(q.y, tall) * step(abs(q.x), half_width * (1.0 - q.y / tall));
}

float heart(vec2 p, float size) {
	vec2 q = p / size;
	float a = q.x * q.x + q.y * q.y - 1.0;
	return step(a * a * a - q.x * q.x * q.y * q.y * q.y, 0.0);
}

float flake(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * vec2(1.14, 1.84);  // Metres from the middle, up is positive.
	vec3 c;
	if (design == 0) {  // A Christmas tree on red.
		c = mix(vec3(0.74, 0.07, 0.11), vec3(0.45, 0.03, 0.08), UV.y);
		c = mix(c, vec3(0.36, 0.2, 0.1), step(abs(p.x), 0.055) * step(-0.62, p.y) * step(p.y, -0.44));
		float tree = max(max(fir(p, vec2(0.0, -0.46), 0.4, 0.5), fir(p, vec2(0.0, -0.16), 0.31, 0.45)), fir(p, vec2(0.0, 0.12), 0.22, 0.4));
		c = mix(c, vec3(0.1, 0.56, 0.27), tree);
		c = mix(c, vec3(1.0, 0.84, 0.3), max(disc(p, vec2(0.0, 0.56), 0.075), max(disc(p, vec2(-0.14, -0.33), 0.04), disc(p, vec2(0.1, 0.02), 0.04))));
		c = mix(c, vec3(0.95, 0.95, 1.0), max(disc(p, vec2(0.16, -0.3), 0.04), max(disc(p, vec2(-0.08, -0.02), 0.04), disc(p, vec2(0.03, 0.3), 0.035))));
		c = mix(c, vec3(0.96, 0.97, 1.0), step(p.y, -0.62 + 0.04 * sin(p.x * 9.0)));
	} else if (design == 1) {  // A winter night: moon, snow, white hills.
		c = mix(vec3(0.16, 0.3, 0.62), vec3(0.05, 0.09, 0.27), 1.0 - UV.y);
		float moon = disc(p, vec2(0.2, 0.5), 0.19) * (1.0 - disc(p, vec2(0.29, 0.55), 0.17));
		c = mix(c, vec3(1.0, 0.9, 0.5), moon);
		vec2 cell = floor(p * 9.0);
		vec2 inside = fract(p * 9.0) - 0.5;
		float snow = step(0.62, flake(cell)) * (1.0 - smoothstep(0.1, 0.16, length(inside + (flake(cell + 7.0) - 0.5) * 0.5)));
		c = mix(c, vec3(1.0), snow * step(-0.4, p.y));
		c = mix(c, vec3(0.75, 0.84, 0.98), step(p.y, -0.38 + 0.09 * sin(p.x * 5.0 + 1.0)));
		c = mix(c, vec3(0.97, 0.98, 1.0), step(p.y, -0.55 + 0.07 * sin(p.x * 7.0 + 3.0)));
		c = mix(c, vec3(0.08, 0.3, 0.2), max(fir(p, vec2(-0.3, -0.5), 0.13, 0.36), fir(p, vec2(0.34, -0.6), 0.1, 0.28)));
	} else if (design == 2) {  // A gingerbread heart on cream.
		c = mix(vec3(0.99, 0.95, 0.85), vec3(0.95, 0.86, 0.7), UV.y);
		vec2 q = p - vec2(0.0, 0.02);
		c = mix(c, vec3(0.6, 0.33, 0.14), heart(q, 0.4));
		c = mix(c, vec3(1.0, 0.98, 0.94), heart(q, 0.34) * (1.0 - heart(q, 0.3)));
		c = mix(c, vec3(0.82, 0.1, 0.16), heart(q - vec2(0.0, 0.02), 0.12));
		c = mix(c, vec3(0.82, 0.1, 0.16), step(abs(abs(p.y) - 0.78), 0.035));
	} else {  // Candy stripes round a gold star.
		float stripe = step(0.5, fract((p.x + p.y) * 2.6));
		c = mix(vec3(0.97, 0.96, 0.93), vec3(0.8, 0.08, 0.14), stripe);
		c = mix(c, vec3(0.06, 0.34, 0.2), disc(p, vec2(0.0), 0.42));
		c = mix(c, vec3(0.97, 0.96, 0.93), disc(p, vec2(0.0), 0.42) * (1.0 - disc(p, vec2(0.0), 0.385)));
		float rays = clamp(0.004 / (abs(p.x) * abs(p.y) + 0.004), 0.0, 1.0) * (1.0 - smoothstep(0.2, 0.34, length(p)));
		c = mix(c, vec3(1.0, 0.84, 0.3), max(step(0.5, rays), disc(p, vec2(0.0), 0.09)));
	}
	ALBEDO = c * strength;
}
