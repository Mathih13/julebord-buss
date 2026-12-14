shader_type spatial;
render_mode diffuse_lambert_wrap;
// GROUND module. The strip along every road edge (ground_bake.gd, bake_edges): ploughed snow. It starts as a
// ragged fringe on the asphalt, rises to a bank and drops to the terrain. Close to the road the snow is dirty.
// UV.x = metres out from the road edge (negative is on the road).

#include "ground_common.gdshaderinc"

uniform vec3 dirt_colour : source_color = vec3(0.30, 0.28, 0.27);
uniform float dirt_amount = 0.5;  // 0 = clean banks, 1 = brown slush.
uniform float clod_bump = 1.1;  // Lumps in the ploughed snow.

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 strip;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	strip = UV;
}

void fragment() {
	vec2 plane = world_pos.xz;
	vec4 lumps = texture(noise_tex, plane / 2.7);
	vec4 grit = texture(noise_tex, plane / 0.83);
	// The fringe ends in a ragged line on the asphalt.
	float reach = smoothstep(-1.3, -0.15, strip.x);
	if (reach * 1.35 + (lumps.r - 0.5) * 0.7 + (grit.a - 0.5) * 0.35 < 0.52) {
		discard;
	}
	vec3 n = normalize(world_normal);
	float distance_m = length(VERTEX);
	float pixel = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));
	vec3 albedo;
	vec3 normal;
	float roughness;
	snow_surface(plane, n, pixel, distance_m, albedo, normal, roughness);
	float near = 1.0 - smoothstep(20.0, 70.0, distance_m);
	normal = normalize(normal + vec3(lumps.g - 0.5, 0.0, lumps.a - 0.5) * clod_bump * near);
	// Road dirt: most at the foot of the bank, in speckles.
	float dirty = dirt_amount * (1.0 - smoothstep(-0.3, 1.0, strip.x)) * smoothstep(0.25, 0.75, lumps.b * 0.5 + grit.r * 0.6);
	albedo = mix(albedo, dirt_colour, dirty);
	albedo *= 0.9 + 0.2 * lumps.a;
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
