shader_type spatial;
render_mode diffuse_lambert_wrap;
// GROUND module. Terrain: snow with drifts, wind crust and ice crystals. Steep ground shows rock. The shore is ice.
// Normals are smooth (ground_bake.gd). All patterns come from the world position, so nothing tiles by the chunk.

#include "ground_common.gdshaderinc"

uniform sampler2D rock_ar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;  // Albedo, roughness in alpha.
uniform sampler2D rock_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 rock_colour : source_color = vec3(0.16, 0.17, 0.19);
uniform vec3 shore_colour : source_color = vec3(0.30, 0.38, 0.46);
uniform float rock_slope = 0.36;  // 1 - normal.y where rock starts to show. 0.36 is a slope of 50 degrees.
uniform float rock_tile = 7.0;  // Metres per repeat of the rock texture.
uniform float rock_tone = 0.3;  // 0 = grey rock, 1 = the warm colour of the texture.

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	// Tunnel width 18 m, roof 7 m above deck. Leave a small overlap in
	// the walls for the error between the 10 m path and 5 m deck samples.
	if (UV2.x > 0.999 && UV.y > 0.02 && UV.y < 7.25 && abs(UV.x) < 9.25) {
		discard;
	}
	vec3 n = normalize(world_normal);
	float distance_m = length(VERTEX);
	float pixel = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));
	vec3 albedo;
	vec3 normal;
	float roughness;
	snow_surface(world_pos.xz, n, pixel, distance_m, albedo, normal, roughness);

	// Rock faces where the ground is too steep to hold snow: road cuttings, tunnel mouths, cliffs.
	// The smooth normal hides a cliff between two flat fields, so the slope comes from the true face also.
	vec3 dx = dFdx(world_pos);
	vec3 dy = dFdy(world_pos);
	vec3 face = normalize(cross(dx, dy));
	face *= sign(dot(face, n) + 0.0001);
	// Streaks run level along the face. Two projections, so no face lies along the streak direction.
	vec2 side = face.xz * face.xz / max(dot(face.xz, face.xz), 0.0001);
	vec4 streak = texture(noise_tex, vec2(world_pos.z, world_pos.y * 3.0) / 23.0) * side.x
			+ texture(noise_tex, vec2(world_pos.x, world_pos.y * 3.0) / 23.0) * side.y;
	vec4 patch_noise = texture(noise_tex, world_pos.xz / 9.0);
	float steep = 1.0 - mix(n.y, face.y, 0.75);
	float rock = smoothstep(rock_slope, rock_slope + 0.14, steep + (patch_noise.r - 0.5) * 0.3);
	if (rock > 0.0) {
		// The rock texture, projected from the two sides. textureGrad: the lookups are inside a branch.
		vec2 uv_x = world_pos.zy / rock_tile;
		vec2 uv_z = world_pos.xy / rock_tile;
		vec4 stone = textureGrad(rock_ar, uv_x, dx.zy / rock_tile, dy.zy / rock_tile) * side.x
				+ textureGrad(rock_ar, uv_z, dx.xy / rock_tile, dy.xy / rock_tile) * side.y;
		vec3 bump_x = textureGrad(rock_nor, uv_x, dx.zy / rock_tile, dy.zy / rock_tile).xyz * 2.0 - 1.0;
		vec3 bump_z = textureGrad(rock_nor, uv_z, dx.xy / rock_tile, dy.xy / rock_tile).xyz * 2.0 - 1.0;
		vec3 grain = stone.rgb / vec3(0.25, 0.16, 0.10);
		vec3 rock_albedo = rock_colour * mix(vec3(dot(grain, vec3(0.333))), grain, rock_tone) * (0.75 + 0.5 * streak.r);
		vec3 rock_normal = normalize(face + (vec3(0.0, bump_x.y, bump_x.x) * side.x + vec3(bump_z.x, bump_z.y, 0.0) * side.y) * 0.9);
		// Snow stays on the ledges and in the hollows of the rock.
		float ledge = smoothstep(0.5, 0.68, streak.g * 0.7 + stone.a * 0.3 + rock_normal.y * 0.25) * (1.0 - smoothstep(0.45, 0.9, 1.0 - face.y));
		ledge = max(ledge, smoothstep(0.7, 0.84, streak.g) * 0.7);
		rock_albedo = mix(rock_albedo, snow_colour * 0.92, ledge);
		albedo = mix(albedo, rock_albedo, rock);
		normal = normalize(mix(normal, mix(rock_normal, n, ledge * 0.6), rock));
		roughness = mix(roughness, mix(stone.a, snow_roughness, ledge), rock);
	}

	// The shore: the mesh blends the vertex colour from snow to water over one 12 m cell.
	float sea = clamp((0.86 - COLOR.r) / 0.78, 0.0, 1.0);
	float shore = smoothstep(0.08, 0.55, sea + (patch_noise.a - 0.5) * 0.25) * (1.0 - rock * 0.9);  // A steep shore is rock.
	albedo = mix(albedo, shore_colour * (0.7 + 0.5 * patch_noise.g), shore);
	roughness = mix(roughness, 0.28, shore);

	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
