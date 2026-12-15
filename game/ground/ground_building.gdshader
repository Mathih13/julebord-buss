shader_type spatial;
// GROUND module. Buildings. The mesh is plain boxes. ground_bake.gd gives every wall its place on the facade:
// UV = metres along the facade and above the ground line, UV2 = facade length and eave height. From that the
// shader lays out floors and window bays that fit the wall, so no window is cut at a corner or at the roof.
//
// Wall material by size and colour: small buildings are painted wood panel, large ones are brick, plaster or
// concrete. Windows sit back in the wall, have frames and sills, and show a room behind the glass (interior
// mapping: the view ray is followed to the walls of a box room). Some rooms are lit. Some have an advent
// candlestick or a paper star, as Norwegian windows do in December. Ground floors in the centre are shops.

#include "ground_common.gdshaderinc"

uniform sampler2DArray facade_ar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;  // 0 brick, 1 plaster, 2 wood, 3 concrete.
uniform sampler2DArray facade_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 wood_colours[7] : source_color;  // Paint by wall colour code of build_city.py.
uniform vec3 block_colours[7] : source_color;
uniform vec3 trim_colour : source_color = vec3(0.92, 0.92, 0.90);
uniform vec3 foundation_colour : source_color = vec3(0.34, 0.35, 0.37);
uniform vec3 glass_colour : source_color = vec3(0.02, 0.03, 0.05);
uniform vec3 lamp_warm : source_color = vec3(1.0, 0.72, 0.40);
uniform vec3 lamp_cool : source_color = vec3(1.0, 0.90, 0.74);
uniform vec3 star_colour : source_color = vec3(1.0, 0.45, 0.16);
uniform float window_energy = 1.1;  // Emission of a lit room.
uniform float shop_energy = 1.3;
uniform float advent_energy = 5.0;  // Emission of candlesticks and stars.
uniform float porch_energy = 2.5;
uniform float lit_homes = 0.55;  // Share of lit windows in homes.
uniform float lit_blocks = 0.38;
uniform float advent_share = 0.4;  // Share of windows with a candlestick or a star.
uniform float floor_height = 2.9;
uniform float house_perimeter = 78.0;  // Buildings with a shorter outline, out of the centre, are wooden houses.
uniform float house_eave = 8.6;
uniform float roof_slid = 0.3;  // Share of the pitched roofs where the snow has slid off the lower part.
uniform float detail_reach = 0.1;  // Pixel size in metres where frames and rooms fade to plain windows.

varying vec4 facade;  // u, v, length, eave height
varying vec4 extra;  // metres below the wall top, gable peak position, gable height, seed
// The random seeds must be bit-identical across an entire facade.
	// Tiny interpolation errors become black speckles after hashing.
varying flat vec3 dimensions;
varying flat int schedule;
varying flat vec4 flags;  // centre, perimeter, shared wall, colour code
varying vec3 world_pos;
varying vec3 world_normal;

const vec3 CODES[7] = {vec3(0.93, 0.91, 0.86), vec3(0.90, 0.87, 0.80), vec3(0.72, 0.36, 0.28), vec3(0.80, 0.68, 0.48),
	vec3(0.62, 0.66, 0.70), vec3(0.56, 0.27, 0.22), vec3(0.95, 0.94, 0.92)};

void vertex() {
	facade = vec4(UV, UV2);
	extra = CUSTOM0;
	dimensions = vec3(UV2, CUSTOM0.w);
	float code = 0.0;
	float best = 10.0;
	for (int i = 0; i < 7; i++) {
		float d = distance(COLOR.rgb, CODES[i]);
		if (d < best) {
			best = d;
			code = float(i);
		}
	}
	flags = vec4(CUSTOM1.xyz, code);
	schedule = int(CUSTOM1.w + 0.5);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// A room behind the glass. at = point on the glass (x from the bay centre, y from the floor), ray = view ray
// into the room (z < 0). Returns the colour of what the ray hits, before the lamp colour.
vec3 room(vec2 at, vec3 ray, float half_width, float ceiling, float depth, vec3 seeds, float shop) {
	vec3 inv = 1.0 / (abs(ray) + 0.0001);
	float tx = (ray.x > 0.0 ? half_width - at.x : at.x + half_width) * inv.x;
	float ty = (ray.y > 0.0 ? ceiling - at.y : at.y) * inv.y;
	float tz = depth * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 hit = vec3(at, 0.0) + ray * t;
	vec3 wall = mix(vec3(0.82, 0.74, 0.62), vec3(0.62, 0.70, 0.72), step(0.72, seeds.x));
	wall = mix(wall, vec3(0.78, 0.56, 0.44), step(0.9, seeds.x));
	vec3 colour;
	if (tz <= tx && tz <= ty) {
		colour = wall;
		// Things at the back wall: a door or a cupboard, a picture, and furniture along the floor.
		float door = step(abs(hit.x - (seeds.y - 0.5) * half_width * 1.2), 0.45) * step(hit.y, 2.05);
		colour = mix(colour, wall * 0.45, door);
		float picture = step(abs(hit.x + (seeds.y - 0.5) * half_width), 0.35) * step(abs(hit.y - 1.55), 0.25);
		colour = mix(colour, vec3(0.3, 0.25, 0.2) + seeds * 0.3, picture * (1.0 - door));
		colour = mix(colour, wall * 0.3, step(hit.y, 0.45 + 0.4 * step(0.5, seeds.z)) * step(hit.x * sign(seeds.y - 0.5), half_width * 0.3));
		if (shop > 0.5) {
			// Shelves with goods.
			vec2 shelf = vec2(hit.x / 0.28, hit.y / 0.42);
			vec3 goods = 0.35 + 0.65 * hash32(floor(shelf) + seeds.xy * 91.0);
			float board = step(0.14, fract(shelf.y)) * step(0.08, fract(shelf.x));
			colour = mix(vec3(0.35, 0.3, 0.26), goods, board * step(hit.y, ceiling - 0.5));
		}
	} else if (ty <= tx) {
		colour = ray.y > 0.0 ? vec3(0.9, 0.88, 0.84) : mix(vec3(0.36, 0.25, 0.17), vec3(0.5, 0.48, 0.46), shop);
	} else {
		colour = wall * 0.85;
	}
	// The ceiling lamp lights what is near it more.
	vec3 lamp = vec3(0.0, ceiling - 0.25, -depth * 0.45);
	float reach = length(hit - lamp);
	return colour * (0.22 + 1.0 / (1.0 + reach * reach * 0.3));
}

void fragment() {
	float pixel = max(length(dFdx(VERTEX)), length(dFdy(VERTEX)));
	float distance_m = length(VERTEX);
	vec3 n_world = normalize(world_normal);

	if (COLOR.a < 0.5) {
		// Roof: snow. A pitched roof shows its dark edge at the eave, where the snow has slid off.
		float above_eave = facade.y;
		float ridge = facade.z;
		vec3 albedo;
		vec3 normal;
		float roughness;
		snow_surface(world_pos.xz, n_world, pixel, distance_m, albedo, normal, roughness);
		albedo *= 0.87 + 0.16 * extra.w;  // Old snow and new snow: no two roofs are the same white.
		float pitched = step(0.4, ridge);
		// On some pitched roofs the snow has slid off the lower part and the roofing shows.
		vec3 r_roof = hash32(vec2(dimensions.z * 913.7, dimensions.z * 371.3 + 1.7));
		float ragged = texture(noise_tex, world_pos.xz / 5.0).g;
		float slid_to = 0.1 + 0.5 * r_roof.y + (ragged - 0.5) * 0.3;
		float bare = pitched * step(1.0 - roof_slid, r_roof.x) * (1.0 - smoothstep(-0.03, 0.03, above_eave / max(ridge, 0.01) - slid_to));
		vec3 roofing = mix(vec3(0.04, 0.04, 0.045), vec3(0.15, 0.055, 0.04), step(0.55, r_roof.z)) * (0.8 + 0.4 * ragged);
		albedo = mix(albedo, roofing, bare);
		normal = normalize(mix(normal, n_world, bare));
		roughness = mix(roughness, 0.55, bare);
		float edge = pitched * (1.0 - cover(above_eave, 0.14, 1000.0, fwidth(above_eave)));
		float lip = pitched * cover(above_eave, 0.14, 0.34, fwidth(above_eave));
		albedo = mix(albedo, vec3(0.05, 0.05, 0.06), edge);
		albedo = mix(albedo, snow_colour * 1.05, lip * 0.6);
		roughness = mix(roughness, 0.5, edge);
		ALBEDO = albedo;
		ROUGHNESS = roughness;
		NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	} else {
		float u = facade.x;
		float v = facade.y;
		float len = dimensions.x;
		float eave = dimensions.y;
		float below_top = extra.x;
		float seed = dimensions.z;
		int code = int(flags.w + 0.5);
		float centre = flags.x;
		int style = schedule % 16;
		bool house = style == 1 || (style == 0 && centre < 0.5 && flags.y < house_perimeter && eave < house_eave);
		bool ribbons = style == 4 || style == 5 || style == 11 || style == 13;
		bool hall = style == 7 || style == 8;
		bool shared = flags.z > 0.5;
		vec3 r_building = hash32(vec2(seed * 913.7, seed * 371.3 + 1.7));
		vec3 r_facade = hash32(vec2(seed * 517.3 + len * 3.1, len * 7.7 + 0.3));
		vec2 px = max(vec2(fwidth(u), fwidth(v)), vec2(0.0005));
		float detail = 1.0 - smoothstep(detail_reach * 0.4, detail_reach, pixel);
		float far = smoothstep(0.5, 1.6, pixel);
		// View ray in facade space: x right, y up, z out of the wall.
		vec3 view = normalize(vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL)));
		view.z = max(view.z, 0.06);

		// Wall material.
		float layer = house ? 2.0 : ((code == 2 || code == 5) ? 0.0 : (code == 4 ? 3.0 : 1.0));
		vec3 paint = house ? wood_colours[code] : block_colours[code];
		if (style != 0) {
			paint = COLOR.rgb;
			layer = house ? 2.0 : ((style == 2 || style == 11 || style == 14) ? 0.0 :
				((style == 3 || style == 9 || style == 12) ? 1.0 : 3.0));
		} else {
			paint *= 0.9 + 0.2 * r_building.z;
		}
		float tile = layer == 0.0 ? 1.0 : (layer == 1.0 ? 2.3 : (layer == 2.0 ? 2.9 : 3.1));
		bool lying = house && r_building.x < 0.3;  // Horizontal panel on some houses.
		vec2 wall_uv = (lying ? vec2(v, u) : vec2(u, -v)) / tile + r_building.xy;
		vec4 wall_ar = texture(facade_ar, vec3(wall_uv, layer));
		vec3 wall_n = texture(facade_nor, vec3(wall_uv, layer)).xyz * 2.0 - 1.0;
		if (lying) {
			wall_n.xy = vec2(wall_n.y, wall_n.x);
		}
		// The texture gives the grain. The paint gives the colour. Brick keeps its own colour play.
		vec3 mean_tone = layer == 0.0 ? vec3(0.150, 0.092, 0.075) : (layer == 1.0 ? vec3(0.41, 0.36, 0.35) : (layer == 2.0 ? vec3(0.45, 0.38, 0.34) : vec3(0.27, 0.24, 0.16)));
		vec3 albedo = paint * mix(vec3(1.0), wall_ar.rgb / mean_tone, layer == 0.0 ? 0.85 : 0.6);
		float roughness = wall_ar.a;
		vec3 normal_ts = wall_n;
		vec3 emission = vec3(0.0);
		float specular = 0.5;

		// Floors and bays that fit this facade.
		float storey = max(1.0, floor((eave + 0.6) / (centre > 0.5 ? floor_height + 0.35 : floor_height)));
		if (style != 0) {
			storey = float(schedule / 16);
		}
		float storey_h = eave / storey;
		float storey_i = clamp(floor(v / storey_h), 0.0, storey - 1.0);
		float y = v - storey_i * storey_h;  // Metres above the floor of this storey.
		float margin = house ? 0.55 : 0.7;
		float bay_target = house ? mix(2.7, 3.6, r_building.y) : mix(2.5, 3.3, r_building.y);
		if (ribbons) {
			bay_target = style == 5 ? 1.65 : (style == 11 ? 2.35 : 2.0);
			margin = style == 5 ? 0.17 : 0.42;
		} else if (hall) {
			bay_target = style == 8 ? 4.2 : 6.0;
		} else if (style == 12) {
			bay_target = 3.6;
		}
		float bays = floor((len - 2.0 * margin) / bay_target);
		float bay_w = max(0.1, (len - 2.0 * margin) / max(bays, 1.0));
		float bay_x = (u - margin) / bay_w;
		float bay_i = clamp(floor(bay_x), 0.0, max(bays, 1.0) - 1.0);
		float x = (bay_x - bay_i - 0.5) * bay_w;  // Metres from the middle of the bay.
		bool shop = (style == 9 || style == 8) && !shared && storey_i == 0.0 && len > 6.5 && storey_h > 3.0;
		vec3 r_window = hash32(vec2(bay_i + seed * 91.7 + len * 13.1, storey_i * 7.3 + seed * 57.3));
		vec3 r_room = hash32(vec2(bay_i * 3.7 + seed * 23.1, storey_i * 5.1 + len * 3.3 + 9.0));

		// The opening: half width, sill and head height above the storey floor, depth of the glass in the wall.
		float half_w = min(house ? mix(0.5, 0.65, r_building.x) : mix(0.55, 0.78, r_building.x), bay_w * 0.5 - 0.42);
		float sill = (house ? 0.95 : 0.9) + (storey_i == 0.0 ? 0.25 : 0.0);
		float head = sill + (house ? 1.25 : mix(1.3, 1.55, r_building.z));
		float recess = house ? 0.06 : 0.16;
		bool door = false;
		if (ribbons) {
			half_w = bay_w * 0.5 - (style == 11 ? 0.18 : 0.075);
			sill = style == 5 ? 0.2 : storey_h * 0.29;
			head = storey_h * (style == 5 ? 0.94 : 0.79);
			recess = 0.08;
			float spandrel = cover(y, sill - 0.08, head + 0.1, px.y);
			albedo = mix(albedo, vec3(0.055, 0.067, 0.086), spandrel * 0.72);
		} else if (hall) {
			float rib = 1.0 - smoothstep(0.01, 0.035 + px.x, abs(fract(u * 3.0) - 0.5));
			albedo *= 1.0 - 0.23 * rib * detail;
			sill = storey_h * 0.65;
			head = storey_h * 0.88;
			half_w = bay_w * 0.34;
		} else if (style == 12) {
			half_w = bay_w * 0.29;
			sill = 0.65;
			head = storey_h - 0.55;
		}
		if (shop) {
			half_w = bay_w * 0.5 - 0.28;
			sill = 0.5;
			head = min(storey_h - 0.85, 3.0);
			recess = 0.1;
			door = r_window.x < 0.3;
		} else if (storey_i == 0.0 && bays >= 2.0 && bay_i == floor(r_facade.x * bays) && r_facade.y < (house ? 0.45 : 0.7)) {
			door = true;
			half_w = 0.5;
			sill = house ? 0.3 : 0.05;
			head = sill + 2.1;
		}
		bool opening = style != 10 && bays >= 1.0 && !shared && storey_h > 2.4 && u > margin && u < len - margin && v > 0.0 && v < eave && head < storey_h - 0.2 && half_w > 0.3;
		// One small window in the gable, under the ridge.
		if (v >= eave && extra.y >= 0.0 && !shared) {
			float gable_half = max(min(extra.y, len - extra.y), 0.5);
			float room_up = extra.z * (1.0 - 0.5 / gable_half);  // Roof height above the eave at the window corner.
			x = u - extra.y;
			y = v - eave;
			half_w = 0.42;
			sill = 0.45;
			head = 1.45;
			bay_w = 2.0;
			storey_h = extra.z;
			storey_i = storey;
			door = false;
			opening = room_up > head + 0.4 && extra.z > 2.3;
			r_window = hash32(vec2(seed * 31.7 + len, 77.0));
			r_room = hash32(vec2(seed * 11.3, len + 5.0));
		}

		float in_x = cover(x, -half_w, half_w, px.x);
		float in_y = cover(y, sill, head, px.y);
		float hole = opening ? in_x * in_y : 0.0;
		// Far away one pixel covers several bays: use the share of the wall that is window.
		float bay_blend = smoothstep(0.35, 0.9, px.x / bay_w);
		if (opening) {
			hole = mix(hole, (2.0 * half_w / bay_w) * in_y, bay_blend);
		}

		// Wall dressing around the opening.
		if (house) {
			// Casing boards around windows and doors, corner boards, and a board under the eave.
			float casing = opening ? cover(x, -half_w - 0.12, half_w + 0.12, px.x) * cover(y, sill - 0.12, head + 0.14, px.y) : 0.0;
			float corner = 1.0 - cover(u, 0.13, len - 0.13, px.x);
			float trim = max(casing, corner) * (1.0 - far);
			albedo = mix(albedo, trim_colour, trim);
			roughness = mix(roughness, 0.5, trim);
			normal_ts = mix(normal_ts, vec3(0.0, 0.0, 1.0), trim);
		} else if (opening && !shop && !ribbons && !hall) {
			// Moulded surrounds, darker under the lintel.
			float casing = cover(x, -half_w - 0.13, half_w + 0.13, px.x) * cover(y, sill - 0.15, head + 0.16, px.y);
			albedo = mix(albedo, trim_colour * (0.56 + 0.27 * r_building.y), casing * (1.0 - far));
			albedo *= 1.0 - casing * 0.4 * cover(y, head, head + 0.065, px.y);
			// A stone sill with snow on it.
			float ledge = cover(x, -half_w - 0.07, half_w + 0.07, px.x) * cover(y, sill - 0.09, sill, px.y) * (1.0 - far);
			float snow_on = cover(x, -half_w - 0.07, half_w + 0.07, px.x) * cover(y, sill - 0.03, sill + 0.035, px.y) * (1.0 - far);
			albedo = mix(albedo, vec3(0.55, 0.55, 0.53), ledge);
			albedo = mix(albedo, snow_colour, snow_on);
		}
		if (layer == 3.0) {
			// Concrete panels: a joint at every floor and every bay.
			float joint = 1.0 - cover(y, 0.03, storey_h, px.y) * cover(abs(x), 0.0, bay_w * 0.5 - 0.015, px.x);
			albedo *= 1.0 - 0.45 * joint * (1.0 - far) * step(0.0, v) * step(v, eave);
		}
		if (shop) {
			// Sign band over the shop window, with a row of small lamps under it.
			vec3 r_shop = hash32(vec2(floor(bay_i * 0.5) + seed * 37.0, len));
			float band = cover(y, head + 0.12, head + 0.62, px.y) * cover(u, margin, len - margin, px.x);
			vec3 sign_colour = mix(vec3(0.12, 0.2, 0.32), vec3(0.42, 0.1, 0.1), step(0.5, r_shop.x));
			sign_colour = mix(sign_colour, vec3(0.1, 0.26, 0.18), step(0.8, r_shop.y));
			albedo = mix(albedo, sign_colour, band);
			float plate = band * cover(abs(x), 0.0, bay_w * 0.3, px.x) * cover(y, head + 0.22, head + 0.52, px.y) * step(r_window.y, 0.6);
			emission += lamp_cool * plate * 0.9 * shop_energy * (0.6 + 0.4 * r_shop.z);
			float bulbs = cover(y, head + 0.02, head + 0.1, px.y) * mix(smoothstep(0.55, 0.9, cos(u * 31.4)), 0.3, smoothstep(0.03, 0.1, px.x));
			emission += lamp_warm * bulbs * advent_energy * 0.6 * cover(u, margin, len - margin, px.x);
		}

		// Foundation, the snow that lies against it, and the edge of the roof.
		float foot = house ? 0.45 : 0.6;
		float foundation = 1.0 - cover(v, foot, 1000.0, px.y);
		albedo = mix(albedo, foundation_colour * (0.8 + 0.4 * wall_ar.g), foundation * (1.0 - hole));
		roughness = mix(roughness, 0.85, foundation);
		float drift = texture(noise_tex, vec2(u / 6.0 + seed, 0.37)).r;
		float skirt = 1.0 - cover(v, -0.2 + drift * 0.42, 1000.0, px.y + 0.03);
		albedo = mix(albedo, snow_colour, skirt * 0.95);
		float fascia = 1.0 - cover(below_top, 0.2, 1000.0, px.y);
		float lip = 1.0 - cover(below_top, 0.075, 1000.0, px.y);
		albedo = mix(albedo, house ? trim_colour : vec3(0.1, 0.1, 0.11), fascia * (1.0 - far));
		albedo = mix(albedo, snow_colour * 1.02, lip);
		albedo *= 1.0 - 0.25 * (1.0 - smoothstep(0.2, 0.75, below_top)) * (1.0 - lip);  // Shade under the eave.
		normal_ts = mix(normal_ts, vec3(0.0, 0.0, 1.0), max(max(foundation, skirt), fascia));

		// A lamp beside the door, and its light on the wall.
		if (door && !shop && opening) {
			vec2 lamp_at = vec2(x - (half_w + 0.3), y - (head - 0.15));
			float reach = length(lamp_at);
			emission += lamp_warm * porch_energy * (1.0 - smoothstep(0.03, 0.07 + px.x, reach));
			emission += albedo * lamp_warm * porch_energy * 0.35 / (1.0 + reach * reach * 9.0) * (1.0 - hole);
		}

		if (hole > 0.001) {
			// Inside the opening. Follow the view ray to the plane of the glass.
			vec2 glass_at = vec2(x, y) - view.xy / view.z * recess * detail;
			float gx = cover(glass_at.x, -half_w, half_w, px.x);
			float gy = cover(glass_at.y, sill, head, px.y);
			float on_glass = gx * gy;
			// The reveal: the cut side of the wall. Its bottom holds snow.
			vec3 reveal = albedo * 0.55;
			if (glass_at.y < sill) {
				reveal = snow_colour * 0.9;
			}
			float lit_share = shop ? 0.97 : (house ? lit_homes : lit_blocks * (0.3 + 1.4 * r_building.y));
			if (ribbons || hall) {
				lit_share = shop ? 0.92 : (hall ? 0.18 : 0.43);
			}
			float lit = step(r_window.z, lit_share);
			vec3 lamp = mix(lamp_warm, lamp_cool, shop ? 0.24 : r_room.y * 0.65);
			float energy = (shop ? shop_energy : window_energy) * (0.55 + 0.6 * r_room.z);

			vec3 pane = glass_colour;
			vec3 glow = vec3(0.0);
			float pane_rough = 0.08;
			float pane_spec = 0.7;
			if (detail > 0.0) {
				// Frame and mullions.
				float frame_w = door ? 0.09 : 0.065;
				float inner = cover(glass_at.x, -half_w + frame_w, half_w - frame_w, px.x) * cover(glass_at.y, sill + frame_w, head - frame_w, px.y);
				float post = 0.0;
				if (!door && !shop) {
					post = 1.0 - cover(abs(glass_at.x), 0.028, 10.0, px.x);  // Middle post.
					if (r_building.z < 0.5) {
						post = max(post, 1.0 - cover(abs(glass_at.y - mix(sill, head, 0.68)), 0.025, 10.0, px.y));  // Cross bar.
					}
				} else if (shop && !door) {
					post = (1.0 - cover(abs(abs(glass_at.x) - half_w * 0.5), 0.03, 10.0, px.x)) * step(1.9, half_w);
				}
				float frame = max(1.0 - inner, post);
				vec3 frame_colour = (house || r_building.x < 0.5) ? trim_colour : vec3(0.12, 0.13, 0.15);
				if (door && !shop) {
					// A solid door with a small window in it.
					float light = cover(abs(glass_at.x), 0.0, 0.22, px.x) * cover(glass_at.y, head - 0.75, head - 0.3, px.y);
					frame = max(frame, 1.0 - light);
					frame_colour = mix(vec3(0.16, 0.2, 0.26), vec3(0.3, 0.1, 0.08), step(0.5, r_facade.z));
				}
				// The room.
				vec3 ray = vec3(-view.xy, -view.z);
				float depth = shop ? 7.0 : mix(3.2, 5.0, r_room.x);
				vec3 inside = room(vec2(glass_at.x, glass_at.y), ray, bay_w * 0.5, storey_h - 0.3, depth, r_room, shop ? 1.0 : 0.0);
				// Curtains at the sides, or a blind from the top.
				float curtain = 0.0;
				vec3 cloth = mix(vec3(0.85, 0.82, 0.76), vec3(0.6, 0.3, 0.25), step(0.8, r_room.x));
				if (!shop && !door) {
					if (r_window.x < 0.55) {
						float side = half_w * mix(0.55, 0.8, r_window.y);
						curtain = 1.0 - cover(abs(glass_at.x), 0.0, side, px.x);
						cloth *= 0.75 + 0.25 * sin(glass_at.x * 70.0);
					} else if (r_window.x < 0.75) {
						float drop = mix(head, sill, 0.25 + 0.6 * r_window.y);
						curtain = cover(glass_at.y, drop, head, px.y);
						cloth = vec3(0.86, 0.85, 0.8) * (0.7 + 0.3 * step(0.5, fract(glass_at.y * 28.0)));
					}
				}
				if (shop && !door) {
					// A second plane behind the glass. The display moves against
					// the back wall as the bus passes the window.
					vec2 display = glass_at - 0.34 * view.xy / view.z;
					float tree = abs(display.x) + 0.47 * (display.y - sill);
					float pine = 1.0 - smoothstep(0.69, 0.73, tree - 0.11 * fract(display.y * 2.1));
					float lights = smoothstep(0.76, 0.98, cos(24.0 * display.x) * cos(16.0 * display.y));
					vec3 fir = vec3(0.018, 0.095, 0.075) + lights * vec3(3.0, 1.6, 0.9);
					inside = mix(inside, fir, pine * step(0.38, r_room.x));
					vec2 boxes = vec2(display.x * 2.3, display.y - sill);
					vec3 wrap = hash32(vec2(floor(boxes.x), r_room.x));
					float gift = step(boxes.y, 0.21 + 0.41 * wrap.g) * step(0.06, fract(boxes.x));
					inside = mix(inside, wrap * wrap + step(0.88, fract(boxes.x * 0.99 + 0.42)), gift);
				}
				inside = mix(inside, cloth * 0.55, curtain);
				glow = inside * lamp * energy * lit;
				pane = mix(glass_colour, inside * 0.012 + glass_colour, 1.0 - lit);
				// Frame over glass.
				pane = mix(pane, frame_colour, frame);
				glow *= 1.0 - frame;
				pane_rough = mix(0.08, 0.5, frame);
				pane_spec = mix(0.7, 0.5, frame);
			}
			// Further away: a plain lit or dark pane.
			vec3 plain_glow = lamp * energy * lit * 0.42;
			glow = mix(plain_glow, glow, detail);
			// December in the window: a candlestick with seven lights, or a paper star.
			if (!door && !shop && r_window.y < advent_share) {
				vec2 at = glass_at - vec2(0.0, sill);
				if (r_window.y < advent_share * 0.62) {
					float arch = 0.2 - abs(at.x) * 0.5;  // Height of the candle row.
					float row = 1.0 - smoothstep(0.012, 0.03 + px.y, abs(at.y - 0.1 - max(arch, 0.0)));
					float candles = mix(smoothstep(0.2, 0.9, cos(at.x * 73.9)), 0.45, smoothstep(0.01, 0.05, px.x));
					float stick = row * candles * step(abs(at.x), 0.3);
					float halo = exp(-dot(at - vec2(0.0, 0.16), at - vec2(0.0, 0.16)) * 28.0) * 0.25;
					glow += lamp_warm * advent_energy * (stick + halo) * on_glass;
				} else {
					vec2 s = glass_at - vec2(0.0, mix(sill, head, 0.6));
					float angle = atan(s.y, s.x);
					float radius = length(s);
					float star = 0.27 * (0.5 + 0.5 * pow(abs(cos(angle * 3.5 + 1.57)), 1.6));
					float shape = 1.0 - smoothstep(star - 0.02, star + 0.02 + px.x, radius);
					float halo = exp(-radius * radius * 14.0) * 0.3;
					glow += star_colour * advent_energy * (shape * (0.6 + 0.6 * exp(-radius * 9.0)) + halo) * on_glass;
				}
			}
			vec3 hole_albedo = mix(reveal, pane, on_glass);
			glow *= on_glass;
			// Blend the opening into the wall by its share of the pixel.
			albedo = mix(albedo, hole_albedo, hole);
			roughness = mix(roughness, mix(0.8, pane_rough, on_glass), hole);
			specular = mix(specular, mix(0.5, pane_spec, on_glass), hole);
			normal_ts = normalize(mix(normal_ts, vec3(0.0, 0.0, 1.0), hole));
			emission += glow * hole;
		}

		// On the horizon a lit window is less than a pixel: keep the glow of the block, drop the pattern.
		ALBEDO = albedo;
		ROUGHNESS = roughness;
		SPECULAR = specular;
		EMISSION = emission;
		NORMAL_MAP = normal_ts * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 1.0 - far;
	}
}
