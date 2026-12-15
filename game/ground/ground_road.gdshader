shader_type spatial;
// GROUND module. Roads and bridge or tunnel decks: dark asphalt that is wet or icy in patches, frost between the
// wheel tracks, and packed snow. On the route the tracks follow the road (UV from ground_bake.gd: x = metres
// right of the route, y = metres along it). Other streets get the same surface without tracks.

#include "ground_common.gdshaderinc"

uniform sampler2D asphalt_ar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;  // Albedo, roughness in alpha.
uniform sampler2D asphalt_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D frost_ar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D frost_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 asphalt_tint : source_color = vec3(0.55, 0.57, 0.62);
uniform vec3 frost_tint : source_color = vec3(0.92, 0.96, 1.05);
uniform float asphalt_tile = 3.4;  // Metres per repeat.
uniform float frost_tile = 2.3;
uniform float wet_darken = 0.6;  // Albedo factor of wet asphalt.
uniform float wet_roughness = 0.16;
uniform float wet_amount = 0.6;  // 0 = dry road, 1 = wet everywhere.
uniform float frost_amount = 0.5;
uniform float packed_snow = 0.42;  // 0 = no packed snow on the road, 1 = mostly white.
uniform float ridge_middle = 0.35;  // 0..1. How much snow stays in the middle of a lane.
uniform float slush_tone = 0.5;  // Brightness of the slush at the rim of the snow patches. 1 = clean snow.
uniform float lane_width = 3.3;
uniform sampler2D stop_tex : filter_nearest, repeat_disable;  // Per 8 m of route: route metres of the nearest zebra crossing and route elevation.
uniform float route_length = 16614.0;
uniform vec3 paint_colour : source_color = vec3(0.82, 0.82, 0.78);
uniform float zebra_length = 3.2;  // Metres along the road.
uniform float zebra_half_width = 4.6;  // Metres either side of the route line.
uniform vec2 tunnels[4];  // Start and end of each tunnel, in route metres. Snow stops a little inside the mouth.
uniform float track_wander = 0.3;  // Metres. How much the wheel tracks wander from side to side.
uniform float ridge_reach = 110.0;  // Metres from the camera where the snow ridges have merged into a mean.

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 route_uv;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	route_uv = UV;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float distance_m = length(VERTEX);
	float pixel = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));
	vec2 plane = world_pos.xz;
	vec4 wide = texture(noise_tex, plane / 140.0);
	vec4 mid = texture(noise_tex, plane / 21.0 + 0.4);
	vec4 asphalt = texture(asphalt_ar, plane / asphalt_tile);
	vec3 asphalt_n = texture(asphalt_nor, plane / asphalt_tile).xyz * 2.0 - 1.0;
	vec4 frost = texture(frost_ar, plane / frost_tile);
	vec3 frost_n = texture(frost_nor, plane / frost_tile).xyz * 2.0 - 1.0;

	// Wheel tracks. Two lanes either side of the route line. Cars keep the wheel paths bare. Snow stays in a
	// thin ridge in the middle of each lane, in a wider ridge between the lanes, and on the shoulder.
	vec2 route_info = texture(stop_tex, vec2(route_uv.y / route_length, 0.5)).rg;
	float on_route = step(abs(route_uv.x), 900.0) * (1.0 - smoothstep(1.8, 3.4, abs(route_info.y - world_pos.y)));
	vec4 along = texture(noise_tex, vec2(route_uv.y / 160.0, route_uv.y / 23.0));
	float lane_x = abs(route_uv.x + (along.r - 0.5) * track_wander);
	float in_lane = abs(mod(lane_x, lane_width) - lane_width * 0.5);  // 0 in the middle of a lane.
	float ragged = (mid.b - 0.5) * 0.3 + (along.g - 0.5) * 0.25;
	float middle_ridge = 1.0 - smoothstep(0.1, 0.34, in_lane + ragged);
	float border_ridge = smoothstep(lane_width * 0.5 - 0.38, lane_width * 0.5 - 0.1, in_lane + ragged);
	float shoulder = smoothstep(lane_width * 2.0 - 0.4, lane_width * 2.0 + 0.3, lane_x + ragged);
	float ridge = on_route * max(max(middle_ridge * ridge_middle, border_ridge), shoulder);
	float track = on_route * (1.0 - max(max(middle_ridge, border_ridge), shoulder));
	// Far away the ridges are thinner than a pixel: fade them to their mean, or they shimmer.
	float merged = smoothstep(ridge_reach * 0.3, ridge_reach, distance_m);
	// Cars use the lane next to the route line most. Further out the tracks are faint.
	merged = max(merged, smoothstep(lane_width * 1.02, lane_width * 1.3, lane_x) * 0.75);
	ridge = mix(ridge, on_route * max(0.3, shoulder), merged);
	track = mix(track, on_route * 0.5 * (1.0 - shoulder), merged);
	float tunnel_dry = 0.0;
	for (int i = 0; i < 4; i++) {
		tunnel_dry = max(tunnel_dry, smoothstep(tunnels[i].x + 8.0, tunnels[i].x + 40.0, route_uv.y) * (1.0 - smoothstep(tunnels[i].y - 40.0, tunnels[i].y - 8.0, route_uv.y)));
	}
	tunnel_dry *= on_route;

	// Wet or icy sheen in wide patches, strongest in the tracks.
	float wet = smoothstep(0.5 - wet_amount * 0.5, 0.9 - wet_amount * 0.5, wide.r * 0.55 + mid.g * 0.45);
	wet = clamp(wet + track * 0.5, 0.0, 1.0);
	// Frost: a grey white crust on the ridges and in wide patches.
	float frosty = smoothstep(0.75 - frost_amount * 0.6, 1.05 - frost_amount * 0.6, wide.g * 0.5 + mid.a * 0.5 + ridge * 0.45 - track * 0.35);
	frosty *= 1.0 - tunnel_dry * 0.85;
	// Packed snow: broken strips on the ridges, and patches elsewhere.
	float broken = mid.r * 0.55 + frost.a * 0.2 + texture(noise_tex, plane / 4.3).a * 0.35;
	float snowy = smoothstep(1.0 - packed_snow * 0.75, 1.16 - packed_snow * 0.75, broken + ridge * 0.42 - track * 0.45);
	snowy *= 1.0 - tunnel_dry;

	vec3 albedo = asphalt.rgb * asphalt_tint * 2.2;
	float roughness = asphalt.a;
	vec3 tangent_n = asphalt_n;
	albedo *= mix(1.0, wet_darken, wet);
	roughness = mix(roughness, wet_roughness, wet * 0.92);
	tangent_n = mix(tangent_n, vec3(asphalt_n.xy * 0.35, 1.0), wet);
	albedo = mix(albedo, frost.rgb * frost_tint * 1.25, frosty * 0.85);
	roughness = mix(roughness, 0.55, frosty * 0.8);
	tangent_n = mix(tangent_n, frost_n, frosty * 0.8);
	vec3 normal = normalize(n + vec3(tangent_n.x, 0.0, -tangent_n.y) * 0.8);

	// Zebra crossing before each stop: bars of 0.5 m along the road. Tyres have worn the paint in the tracks.
	if (on_route > 0.5) {
		float zebra_at = route_info.x;
		float along_m = route_uv.y - zebra_at;
		if (abs(along_m) < zebra_length) {
			vec2 px = max(vec2(fwidth(route_uv.x), fwidth(route_uv.y)), vec2(0.001));
			float bars = cover(fract(route_uv.x) , 0.25, 0.75, px.x) * cover(along_m, -zebra_length * 0.5, zebra_length * 0.5, px.y);
			bars *= cover(route_uv.x, -zebra_half_width, zebra_half_width, px.x);
			float worn = smoothstep(0.25, 0.7, asphalt.a * 0.6 + mid.b * 0.5 - track * 0.22);
			float paint = bars * worn * (1.0 - smoothstep(0.5, 1.5, px.x));
			albedo = mix(albedo, paint_colour * (0.75 + 0.25 * frost.a), paint);
			roughness = mix(roughness, 0.45, paint);
		}
	}

	if (snowy > 0.0) {
		vec3 snow_albedo;
		vec3 snow_normal;
		float snow_rough;
		snow_surface(plane, n, pixel, distance_m, snow_albedo, snow_normal, snow_rough);
		// Grey slush at the rim of a patch, cleaner packed snow in its middle.
		// The snow between the wheel tracks is driven on: it never gets as white as the snow beside the road.
		float clean = mix(0.9, slush_tone + 0.22, on_route * (1.0 - shoulder));
		albedo = mix(albedo, snow_albedo * mix(slush_tone, clean, smoothstep(0.55, 1.0, snowy)), snowy);
		normal = normalize(mix(normal, snow_normal, snowy));
		roughness = mix(roughness, snow_rough - 0.15, snowy);
	}

	// Plough-worn white dashes flank the gold M1 line. Keep paint out of
	// the crossings and fade it into the slush on the outer shoulder.
	vec2 footprint = max(fwidth(route_uv), vec2(0.001));
	float x = abs(route_uv.x);
	float dash = cover(mod(route_uv.y, 9.0), 2.0, 5.8, footprint.y);
	float paint = cover(x, 3.18, 3.38, footprint.x) * dash;
	paint += cover(x, 5.87, 6.04, footprint.x) * 0.84;
	float crossing = route_info.x;
	paint *= on_route * smoothstep(1.75, 2.2, abs(route_uv.y - crossing));
	paint *= (1.0 - smoothstep(0.25, 0.9, footprint.x)) * (1.0 - smoothstep(65.0, 150.0, distance_m));
	paint *= (0.66 + 0.34 * mid.b) * (1.0 - 0.52 * snowy);
	albedo = mix(albedo, vec3(0.83, 0.88, 0.91), paint);
	roughness = mix(roughness, 0.5, paint);
	// A broken glint running down the damp wheel paths.
	float glint = smoothstep(0.14, 0.88, wet) * (1.0 - snowy) * (1.0 - frosty);
	glint *= smoothstep(0.25, 0.65, mid.g + asphalt_n.x * 0.35);
	vec3 sky = mix(vec3(0.035, 0.082, 0.18), vec3(0.13, 0.055, 0.022), tunnel_dry);
	EMISSION = sky * glint * 0.48 + paint * vec3(0.21, 0.24, 0.29);
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
