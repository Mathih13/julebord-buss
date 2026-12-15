// NATURE module: shared code for trees and roadside props.
// Level of detail: every tree picks its level from its own distance to the main camera, and one
// level dithers into the next. So nothing pops, also at 150 km/t.

uniform float lod_near = 0.0;   // Metres. Closer trees are drawn by the nearer level.
uniform float lod_far = 100000.0;  // Metres. Farther trees are drawn by the farther level, or not at all.
uniform float lod_fade = 14.0;  // Width of the dither band in metres.

// x: 0 to 1 across the near band. y: 0 to 1 across the far band. Store it in a varying.
vec2 lod_bands(vec3 instance_origin, vec3 camera) {
	float d = distance(instance_origin, camera);
	float band_in = lod_near <= 0.0 ? 1.0 : smoothstep(lod_near - lod_fade, lod_near, d);
	return vec2(band_in, smoothstep(lod_far - lod_fade, lod_far, d));
}

// False when the whole instance is out of its range and must collapse.
bool lod_visible(vec2 bands) {
	return bands.x > 0.0 && bands.y < 1.0;
}

float lod_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// True when this pixel belongs to the neighbour level.
bool lod_discard(vec2 bands, vec2 pixel) {
	float n = lod_noise(pixel);
	return n < bands.y || n >= bands.x;
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Tiny glints on snow, close to the camera only.
float snow_glint(vec3 world, vec3 view_dir, float dist) {
	vec3 cell = floor(world * 28.0);
	float seed = hash31(cell);
	float facet = fract(seed * 91.7 + dot(view_dir, vec3(3.1, 1.7, 2.3)) * 1.6);
	float glint = step(0.985, seed) * smoothstep(0.75, 1.0, facet);
	return glint * (1.0 - smoothstep(18.0, 45.0, dist));
}
