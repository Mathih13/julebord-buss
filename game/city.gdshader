shader_type spatial;
// City colours come from vertex colours. Walls get a window grid, one row per 3.2 m floor.

#include "res://ground/tunnel_cut.gdshaderinc"

uniform bool windows = true;
uniform bool terrain = false;
varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (terrain && inside_tunnel(UV, UV2.x)) {
		discard;
	}
	// Face normal from screen derivatives: exact flat shading, whatever normals the import produced.
	vec3 world_normal = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
	if (dot(world_normal, CAMERA_POSITION_WORLD - world_pos) < 0.0) {
		world_normal = -world_normal;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.85;
	if (windows && abs(world_normal.y) < 0.35) {
		bool along_x = abs(world_normal.z) > abs(world_normal.x);
		float across = along_x ? world_pos.x : world_pos.z;
		float depth = along_x ? world_pos.z : world_pos.x;
		vec2 cell = vec2(across / 3.0, (world_pos.y - 0.9) / 3.2);
		vec2 id = floor(cell);
		vec2 f = fract(cell);
		if (id.y >= 0.0 && f.x > 0.24 && f.x < 0.76 && f.y > 0.22 && f.y < 0.74) {
			float seed = hash(id + floor(depth / 5.0));
			ALBEDO = vec3(0.03, 0.05, 0.09);
			ROUGHNESS = 0.2;
			if (seed > 0.42) {
				vec3 warm = mix(vec3(1.0, 0.68, 0.32), vec3(1.0, 0.84, 0.56), hash(id + 7.0));
				ALBEDO = warm * 0.2;
				EMISSION = warm * (0.25 + 0.3 * seed);
			}
		}
	}
}
