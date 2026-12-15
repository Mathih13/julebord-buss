shader_type spatial;
render_mode cull_disabled;
// GROUND module. Tunnel tubes, bridge rails and pillars: concrete. The mesh tells them apart by vertex colour
// (tools/build_city.py: CONCRETE, TUBE, LIGHT). UV = metres along the wall and above its foot, UV2.x = metres
// below its top (ground_bake.gd).

#include "ground_common.gdshaderinc"

uniform sampler2D concrete_ar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 concrete_tint : source_color = vec3(0.62, 0.63, 0.65);
uniform vec3 tube_tint : source_color = vec3(0.2, 0.21, 0.23);  // Sprayed concrete of the tunnel roof.
uniform vec3 panel_colour : source_color = vec3(0.72, 0.74, 0.74);  // Wall panels in the tunnel.
uniform vec3 light_colour : source_color = vec3(1.0, 0.84, 0.58);
uniform float light_energy = 7.0;  // Emission of the tunnel strip lights.
uniform float concrete_tile = 3.1;
uniform float panel_top = 4.4;  // Metres above the wall foot. The road is 1 m above the foot.

uniform vec4 bores[4]; // Midpoint and axis in map coordinates.
uniform int bore_count;
varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 wall;  // along, above the foot, below the top

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wall = vec3(UV, UV2.x);
}

void fragment() {
	vec3 n = normalize(world_normal);
	// The mesh has the inside of the tunnel tube only. Seen from outside, at the mouth, it is a concrete box.
	bool outside = !FRONT_FACING;
	if (outside) {
		n = -n;
	}
	bool upright = abs(n.y) < 0.3;
	bool light = COLOR.r > 0.9 && COLOR.b < 0.75 && !outside;
	bool tube = COLOR.r < 0.45 && !outside;
	vec2 uv = (upright ? vec2(wall.x, -wall.y) : world_pos.xz) / concrete_tile;
	vec4 concrete = texture(concrete_ar, uv);
	vec3 bump = texture(concrete_nor, uv).xyz * 2.0 - 1.0;
	vec4 stain = texture(noise_tex, vec2(wall.x / 14.0, wall.y / 40.0));
	vec3 grain = concrete.rgb / vec3(0.27, 0.24, 0.16);
	vec3 albedo = concrete_tint * grain;
	float roughness = concrete.a;
	vec3 emission = vec3(0.0);
	vec2 px = max(vec2(fwidth(wall.x), fwidth(wall.y)), vec2(0.0005));
	if (light) {
		albedo = light_colour;
		emission = light_colour * light_energy;
		bump = vec3(0.0, 0.0, 1.0);
	} else if (tube) {
		albedo = tube_tint * grain * (0.7 + 0.6 * stain.r);
		roughness = 0.9;
		if (upright) {
			// Light wall panels up to head height, with joints, over a dark kick band at the road.
			float panel = cover(wall.y, 1.45, panel_top, px.y);
			float joint = 1.0 - cover(abs(fract(wall.x / 2.4) - 0.5) * 2.4, 0.02, 10.0, px.x);
			joint = max(joint, 1.0 - cover(abs(wall.y - 2.95), 0.015, 10.0, px.y));
			vec3 panels = panel_colour * (0.85 + 0.25 * stain.g) * mix(grain, vec3(1.0), 0.6);
			panels *= 1.0 - 0.5 * joint * (1.0 - smoothstep(0.03, 0.15, px.x));
			panels *= 0.6 + 0.4 * smoothstep(1.45, 2.3, wall.y);  // Road dirt low on the wall.
			// A continuous backlit mountain frieze. Use map coordinates along
			// the tunnel so the skyline survives bends and panel boundaries.
			int bore = 0;
			float nearest = 1e12;
			for (int i = 0; i < bore_count; i++) {
				vec2 d = world_pos.xz - bores[i].xy;
				if (dot(d, d) < nearest) {
					bore = i;
					nearest = dot(d, d);
				}
			}
			float s = dot(world_pos.xz, bores[bore].zw);
			vec3 ink = bore == 0 ? vec3(1.0, 0.092, 0.035)
				: (bore == 1 ? vec3(0.04, 0.57, 1.0) : vec3(0.03, 0.95, 0.5));
			float ridge = abs(fract(s * 0.062) - 0.5) * 3.0 + abs(fract(s * 0.18) - 0.5) * 0.9;
			float sky = smoothstep(2.4, 2.45, wall.y - ridge);
			float peak = smoothstep(2.05, 2.1, wall.y - ridge);
			float near = smoothstep(1.8, 1.84, wall.y - abs(fract(s * 0.108) - 0.5) * 2.4);
			float mural = cover(wall.y, 1.55, 4.92, px.y);
			vec3 print_colour = mix(vec3(0.026, 0.046, 0.085), vec3(0.10, 0.19, 0.31), near);
			print_colour = mix(print_colour, vec3(0.78, 0.84, 1.0), peak);
			print_colour = mix(print_colour, ink * 0.52, sky);
			panels *= print_colour;
			albedo = mix(albedo, panels, mural);
			emission = mural * (ink * (0.13 + 0.25 * (4.92 - wall.y)) * sky + print_colour * 0.18);
			// Reflective markers along the concrete kerb.
			emission += vec3(1.0, 0.68, 0.28) * cover(wall.y, 1.12, 1.29, px.y) * step(0.84, fract(s / 4.0));
			roughness = mix(roughness, 0.42, panel);
			bump = mix(bump, vec3(0.0, 0.0, 1.0), panel * 0.8);
		}
	} else {
		// Bridge rails and pillars: stained concrete. Snow lies on top of the rail.
		albedo *= 0.8 + 0.3 * stain.r;
		albedo *= 0.75 + 0.25 * smoothstep(0.0, 1.2, wall.z + stain.a);  // Run-off stains from the top.
		if (upright) {
			float cap = 1.0 - cover(wall.z, 0.07 + 0.05 * stain.g, 1000.0, px.y);
			albedo = mix(albedo, snow_colour, cap);
			roughness = mix(roughness, snow_roughness, cap);
		}
	}
	if (outside && n.y > 0.5) {
		// The roof of the tube from above: snow.
		vec3 snow_normal;
		snow_surface(world_pos.xz, n, max(length(dFdx(VERTEX)), length(dFdy(VERTEX))), length(VERTEX), albedo, snow_normal, roughness);
		bump = vec3(0.0, 0.0, 1.0);
	}
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	EMISSION = emission;
	// Walls have no tangents in the mesh: tilt the normal in world space, along the wall and up.
	vec3 along = upright ? normalize(cross(vec3(0.0, 1.0, 0.0), n)) : vec3(1.0, 0.0, 0.0);
	vec3 up = upright ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, -1.0);
	vec3 normal = normalize(n + (along * bump.x + up * bump.y) * 0.7);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
