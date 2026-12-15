shader_type spatial;
// NATURE module: wood, needles and the snow on them. Colour comes from vertex colours.
// Vertex alpha is the snow amount. UV.x = 1 marks birch bark.
render_mode cull_back;

#include "res://shaders/nature_common.gdshaderinc"

uniform vec3 snow_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float snow_sparkle = 1.2;
uniform float snow_backlight = 0.25;
uniform float needle_gain = 1.0;
uniform vec3 bark_dark : source_color = vec3(0.05, 0.04, 0.04);
uniform float far_tiers = 6.0;
uniform float dark_bark = 0.0;  // 1 = street tree with dark bark instead of birch bark.

varying vec3 world_pos;
varying float shade;
varying float birch;
varying float street;
varying float local_y;

varying vec2 lod;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 camera = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	lod = lod_bands(origin, camera);
	if (!lod_visible(lod)) {
		VERTEX = vec3(0.0);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shade = 0.8 + 0.4 * INSTANCE_CUSTOM.x;
	street = max(dark_bark, INSTANCE_CUSTOM.y);
	birch = UV.x;
	local_y = UV.y;
}

void fragment() {
	if (lod_discard(lod, FRAGCOORD.xy)) {
		discard;
	}
	float snow = COLOR.a;
	vec3 colour = COLOR.rgb;
	if (birch > 1.5) {
		// Far spruce: the tiers are bands of snow and needles. They melt into one tone when they get small.
		float wave = fract(local_y * far_tiers + 0.2);
		float soft = clamp(fwidth(local_y * far_tiers) * 1.5, 0.02, 0.5);
		float band = smoothstep(0.42 - soft, 0.42 + soft, wave) * (1.0 - smoothstep(1.0 - soft, 1.0, wave));
		band = mix(band, 0.56, smoothstep(0.25, 0.5, soft));
		snow = band;
		colour = mix(colour, vec3(0.80, 0.86, 0.97), band);
	} else if (birch > 0.5) {
		// Birch bark: white with short dark marks. Street trees get dark bark.
		float mark = step(0.82, hash31(floor(vec3(world_pos.x * 3.0, world_pos.y * 9.0, world_pos.z * 3.0))));
		colour = mix(colour, bark_dark, max(mark * 0.85, street));
	}
	colour *= mix(shade * needle_gain, 1.0, snow);
	ALBEDO = mix(colour, colour * snow_tint, snow);
	ROUGHNESS = mix(0.92, 0.62, snow);
	SPECULAR = mix(0.15, 0.45, snow);
	BACKLIGHT = vec3(0.55, 0.7, 1.0) * snow * snow_backlight;
	float dist = length(VERTEX);
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float glint = snow_glint(world_pos, view_world, dist) * step(0.9, snow);
	EMISSION = vec3(0.8, 0.9, 1.0) * glint * snow_sparkle;
}
