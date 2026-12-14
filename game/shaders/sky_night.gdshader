shader_type sky;
// SKY module. December night over a coastal town: deep blue gradient, stars, a faint Milky Way,
// a moon with a halo, thin moonlit clouds and a warm town glow at the horizon.
// No TIME and no LIGHT0 in here on purpose: the radiance map (ambient light and reflections) is then
// made once, not every frame. The northern lights move, so they are a mesh of their own (sky_aurora).
// The colour uniforms are sRGB values, as a colour picker shows them.

uniform vec3 zenith_color : source_color = vec3(0.010, 0.022, 0.065);
uniform vec3 mid_color : source_color = vec3(0.030, 0.060, 0.150);
uniform vec3 horizon_color : source_color = vec3(0.095, 0.150, 0.270);
uniform vec3 ground_color : source_color = vec3(0.020, 0.030, 0.060);
uniform vec3 town_glow_color : source_color = vec3(1.0, 0.78, 0.55);
uniform float town_glow = 0.028;
uniform vec3 moon_direction = vec3(0.5, 0.5, 0.7);  // Towards the moon, world space.
uniform vec3 moon_color : source_color = vec3(1.0, 0.96, 0.86);
uniform float moon_radius = 0.027;  // Radians. The real moon is 0.0045: this one is a stage moon.
uniform float moon_energy = 3.0;
uniform float moon_halo = 0.10;
uniform float star_energy = 1.7;
uniform float milky_way = 0.5;
uniform float cloud_cover = 0.36;  // 0 clear sky, 1 overcast.
uniform float cloud_energy = 1.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float fbm(vec3 p) {
	float sum = 0.0;
	float gain = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise3(p) * gain;
		p = p * 2.03 + vec3(17.1, 3.7, 9.2);
		gain *= 0.5;
	}
	return sum;
}

// One star per cell of a 3D grid cut by the unit sphere. `size` is the star radius in cells.
vec3 star_layer(vec3 dir, float cells, float chance, float size) {
	vec3 p = dir * cells;
	vec3 id = floor(p);
	vec3 rnd = hash33(id);
	if (rnd.z > chance) {
		return vec3(0.0);
	}
	vec3 centre = id + 0.2 + 0.6 * hash33(id + 11.0);
	float d = length(p - centre);
	float bright = pow(rnd.x, 5.0) * 4.0 + 0.25;
	float core = smoothstep(size, 0.0, d);
	vec3 tint = mix(vec3(0.72, 0.82, 1.0), vec3(1.0, 0.86, 0.68), rnd.y);
	return tint * core * core * bright;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = dir.y;
	// Base gradient. The horizon is the brightest part of a night sky over a lit town.
	float h = clamp(up, 0.0, 1.0);
	vec3 base = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, h));
	base = mix(base, zenith_color, smoothstep(0.15, 0.85, h));
	vec3 below = mix(horizon_color, ground_color, smoothstep(0.0, -0.25, up));
	vec3 col = up >= 0.0 ? base : below;

	// Warm glow of the town, strongest in the first degrees above the horizon.
	float low = exp(-abs(up) * 13.0);
	col += town_glow_color * town_glow * low * (0.75 + 0.25 * noise3(vec3(dir.xz * 3.0, 1.0)));

	vec3 moon_dir = normalize(moon_direction);
	float to_moon = acos(clamp(dot(dir, moon_dir), -1.0, 1.0));

	// Clouds: thin bands, lit from above by the moon and from below by the town.
	float cloud = 0.0;
	vec3 cloud_col = vec3(0.0);
	if (up > -0.02) {
		vec2 plane = dir.xz / (max(up, 0.0) + 0.16);
		float n = fbm(vec3(plane * vec2(0.55, 1.1) + vec2(4.0, 1.5), 0.5));
		n += 0.35 * fbm(vec3(plane * 2.3, 4.0)) - 0.17;
		cloud = smoothstep(1.0 - cloud_cover - 0.12, 1.0 - cloud_cover + 0.28, n + 0.42);
		cloud *= smoothstep(-0.02, 0.06, up);
		float moonlit = 0.35 + 1.6 * exp(-to_moon * 3.0);
		cloud_col = vec3(0.050, 0.075, 0.140) * moonlit;
		cloud_col += town_glow_color * town_glow * 0.5 * exp(-max(up, 0.0) * 8.0);
		cloud_col *= cloud_energy * (0.55 + 0.9 * n);
		// Low clouds sink into the haze of the horizon.
		cloud_col = mix(cloud_col, col, exp(-max(up, 0.0) * 7.0) * 0.85);
	}

	if (!AT_CUBEMAP_PASS && up > -0.05) {
		// Stars thin out near the horizon, where the air is thick and the town is bright.
		float clear = smoothstep(-0.02, 0.35, up) * (1.0 - cloud * 0.92);
		// The Milky Way: a tilted band with more and brighter stars and a faint mist.
		vec3 band_axis = normalize(vec3(0.35, 0.45, -0.82));
		float band = exp(-pow(dot(dir, band_axis) * 3.6, 2.0));
		float mist = fbm(dir * 7.0 + 3.0) * band;
		col += vec3(0.055, 0.065, 0.10) * mist * milky_way * clear;
		vec3 stars = star_layer(dir, 70.0, 0.10, 0.10) * 2.4;
		stars += star_layer(dir.zxy, 150.0, 0.16 + 0.25 * band, 0.16) * 1.1;
		stars += star_layer(dir.yzx, 280.0, 0.22 + 0.45 * band, 0.26) * 0.55;
		col += stars * star_energy * clear;
	}

	col = mix(col, cloud_col, cloud * 0.85);

	// Moon: disc with soft craters, a tight corona and a wide halo. Clouds dim the disc a little.
	if (up > -0.1) {
		float disc = smoothstep(moon_radius, moon_radius * 0.93, to_moon);
		vec3 across = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
		vec3 upward = cross(across, moon_dir);
		vec2 face = vec2(dot(dir, across), dot(dir, upward)) / moon_radius;
		float maria = fbm(vec3(face * 1.7 + 5.0, 2.0));
		float limb = sqrt(max(1.0 - dot(face, face), 0.0));
		vec3 surface = moon_color * (0.55 + 0.45 * limb) * (0.62 + 0.75 * maria);
		col = mix(col, surface * moon_energy, disc * (1.0 - cloud * 0.5));
		float corona = exp(-to_moon * 26.0) * 0.55 + exp(-to_moon * 6.0) * 0.16 + exp(-to_moon * 1.6) * 0.05;
		col += vec3(0.62, 0.74, 1.0) * corona * moon_halo * moon_energy * (1.0 - disc);
	}
	COLOR = col;
}
