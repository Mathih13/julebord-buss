shader_type spatial;
// NATURE module: roadside props (Kenney holiday kit and a few built in code). Snow lies on every
// face that looks up. Lantern glass and marked parts glow. No real light.
render_mode cull_disabled;

#include "res://shaders/nature_common.gdshaderinc"

uniform sampler2D colormap : source_color, filter_nearest, hint_default_white;
uniform float snow_cover = 0.8;  // 0 = no snow on top, 1 = full.
uniform float lamp_glow = 0.0;   // Emission of the yellow lantern glass.
uniform float mark_glow = 1.0;   // Emission of parts with vertex alpha 0.
uniform float gain = 1.0;

varying vec2 lod;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 camera = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	lod = lod_bands(origin, camera);
	if (!lod_visible(lod)) {
		VERTEX = vec3(0.0);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (lod_discard(lod, FRAGCOORD.xy)) {
		discard;
	}
	vec3 base = texture(colormap, UV).rgb * COLOR.rgb * gain;
	vec3 normal = normalize(world_normal) * (FRONT_FACING ? 1.0 : -1.0);
	// A ragged edge, so the snow does not look painted on.
	float ragged = hash31(floor(world_pos * 9.0)) * 0.12;
	float snow = smoothstep(0.6, 0.82, normal.y + ragged) * snow_cover * COLOR.a;
	ALBEDO = mix(base, vec3(0.80, 0.86, 0.97), snow);
	ROUGHNESS = mix(0.7, 0.62, snow);
	SPECULAR = mix(0.3, 0.45, snow);
	float glass = step(0.9, base.r) * smoothstep(0.5, 0.6, base.g) * (1.0 - smoothstep(0.75, 0.85, base.g))
		* (1.0 - smoothstep(0.2, 0.3, base.b));
	EMISSION = base * glass * lamp_glow + COLOR.rgb * (1.0 - COLOR.a) * mark_glow;
	float dist = length(VERTEX);
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	EMISSION += vec3(0.8, 0.9, 1.0) * snow_glint(world_pos, view_world, dist) * step(0.8, snow);
}
