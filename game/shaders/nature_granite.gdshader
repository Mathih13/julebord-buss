shader_type spatial;
#include "res://shaders/nature_common.gdshaderinc"

uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec2 lod;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lod = lod_bands(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	if (!lod_visible(lod)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (lod_discard(lod, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float side = n.x * n.x / max(dot(n.xz, n.xz), 0.001);
	vec3 grain = mix(texture(stone, world.xy / 5.0).rgb, texture(stone, world.zy / 5.0).rgb, side);
	float ledge = smoothstep(0.62, 0.81, n.y + grain.r * 0.6);
	vec3 granite = COLOR.rgb * (0.45 + 4.2 * grain.r);
	ALBEDO = mix(granite, vec3(0.72, 0.81, 0.99), max(ledge, COLOR.a));
	ROUGHNESS = 0.84;
}
