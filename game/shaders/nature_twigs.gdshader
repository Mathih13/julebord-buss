shader_type spatial;
// NATURE module: cards of frosted twigs for the bare trees.
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/nature_common.gdshaderinc"

uniform sampler2D twigs : filter_linear_mipmap, repeat_disable;
uniform vec3 frost : source_color = vec3(0.86, 0.87, 0.9);
uniform vec3 wood : source_color = vec3(0.07, 0.05, 0.05);
uniform float frost_amount = 0.75;
uniform float cut_near = 0.34;  // Alpha cut close to the camera.
uniform float cut_far = 0.07;   // Lower far away, so the fine twigs do not vanish in the mipmaps.

varying float tone;

varying vec2 lod;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 camera = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	lod = lod_bands(origin, camera);
	if (!lod_visible(lod)) {
		VERTEX = vec3(0.0);
	}
	tone = 0.85 + 0.3 * INSTANCE_CUSTOM.x;
}

void fragment() {
	float alpha = texture(twigs, UV).a;
	float dist = length(VERTEX);
	float cut = mix(cut_near, cut_far, smoothstep(12.0, 90.0, dist));
	if (alpha < cut || lod_discard(lod, FRAGCOORD.xy)) {
		discard;
	}
	// Thick parts are wood. Thin parts and edges carry the frost.
	float core = smoothstep(0.55, 0.95, alpha) * (1.0 - smoothstep(30.0, 90.0, dist));
	ALBEDO = mix(frost * tone, wood, core * (1.0 - frost_amount * 0.6)) * mix(1.0, 0.8, 1.0 - frost_amount);
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.4, 0.5, 0.7) * 0.3;
}
