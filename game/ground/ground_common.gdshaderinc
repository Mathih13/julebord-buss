// GROUND module. Shared by the terrain, road, building, edge and span shaders.
// Colours and strengths are uniforms. game/ground/ground.gd sets them from the constants at its top.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;  // R, G, A = clouds at three scales. B = grain.
uniform sampler2D snow_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 snow_colour : source_color = vec3(0.86, 0.90, 0.96);
uniform vec3 snow_shade : source_color = vec3(0.62, 0.72, 0.90);  // Snow in hollows and wind crust.
uniform float snow_tile = 2.6;  // Metres per repeat of the snow normal map.
uniform float snow_bump = 0.9;
uniform float snow_roughness = 0.78;
uniform float sparkle_density = 0.05;  // Share of the sparkle cells that hold an ice crystal.
uniform float sparkle_cell = 0.035;  // Metres. Smallest crystal cell.
uniform float sparkle_roughness = 0.2;  // Lower is a sharper, brighter glint.
uniform float sparkle_reach = 90.0;  // Metres from the camera where the sparkle is gone.

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

// Share of the span [x - w / 2, x + w / 2] that lies inside [lo, hi]. A box filter: edges stay smooth at any distance.
float cover(float x, float lo, float hi, float w) {
	w = max(w, 0.0001);
	return clamp((min(x + w * 0.5, hi) - max(x - w * 0.5, lo)) / w, 0.0, 1.0);
}

// Ice crystals. A few cells hold a small mirror with its own tilt. Godot's own specular light then makes it
// flash when a lamp, a headlight or the moon lines up. The cell grows with distance, so a crystal never gets
// smaller than a pixel. Returns the crystal normal (xyz, y up) and its strength (w).
vec4 sparkle(vec2 plane, float pixel, float distance_m) {
	float fade = 1.0 - smoothstep(sparkle_reach * 0.35, sparkle_reach, distance_m);
	if (fade <= 0.0) {
		return vec4(0.0, 1.0, 0.0, 0.0);
	}
	float level = max(log2(max(pixel * 1.6, sparkle_cell) / sparkle_cell), 0.0);
	float step_up = fract(level);
	vec4 best = vec4(0.0, 1.0, 0.0, 0.0);
	for (int i = 0; i < 2; i++) {
		float size = sparkle_cell * exp2(floor(level) + float(i));
		vec2 cell = plane / size;
		vec3 r = hash32(floor(cell) + float(i) * 37.0 + floor(level) * 11.0);
		vec2 centre = fract(cell) - 0.5 - (r.xy - 0.5) * 0.4;
		float dot_shape = 1.0 - smoothstep(0.1, 0.32, length(centre));
		float on = step(1.0 - sparkle_density, r.z) * dot_shape * (i == 0 ? 1.0 - step_up : step_up);
		if (on > best.w) {
			vec3 r2 = hash32(floor(cell) + 71.0);
			best = vec4(normalize(vec3((r2.x - 0.5) * 1.3, 1.0, (r2.y - 0.5) * 1.3)), on);
		}
	}
	best.w *= fade;
	return best;
}

// Snow lying on a surface that faces up. Gives the world normal with drifts and grain, and the surface values.
// plane = world xz. n = smooth world normal. variation = extra tint from the caller, 0..1.
void snow_surface(vec2 plane, vec3 n, float pixel, float distance_m, out vec3 albedo, out vec3 normal, out float roughness) {
	vec3 fine = texture(snow_nor, plane / snow_tile).xyz * 2.0 - 1.0;
	vec3 broad = texture(snow_nor, plane / (snow_tile * 9.3) + 0.37).xyz * 2.0 - 1.0;
	vec4 wide = texture(noise_tex, plane / 190.0);
	vec4 mid = texture(noise_tex, plane / 37.0 + 0.2);
	float near = 1.0 - smoothstep(25.0, 110.0, distance_m);
	vec2 tilt = fine.xy * snow_bump * near + broad.xy * snow_bump * 0.45;
	normal = normalize(n + vec3(tilt.x, 0.0, -tilt.y));
	// Wind crust: wide patches that are a little bluer and glossier.
	float crust = smoothstep(0.45, 0.75, wide.r * 0.65 + mid.g * 0.35);
	albedo = mix(snow_colour, snow_shade, crust * 0.3 + (mid.a - 0.5) * 0.12);
	albedo *= 0.94 + 0.1 * wide.g;
	roughness = snow_roughness - crust * 0.22;
	vec4 crystal = sparkle(plane, pixel, distance_m);
	if (crystal.w > 0.0) {
		normal = normalize(mix(normal, normalize(n + vec3(crystal.x, 0.0, crystal.z)), crystal.w));
		roughness = mix(roughness, sparkle_roughness, crystal.w);
	}
}
