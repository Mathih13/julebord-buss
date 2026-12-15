shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
// SKY module. Falling snow. Every flake has a fixed place in a box of air that repeats in all
// directions, so the air is equally full at any speed and no flake is ever spawned or lost.
// Flakes are lit by the real lights: they flare up in the headlights and under the street lamps.
// At speed a flake draws as a short streak, like snow in headlights on a real road.

uniform vec3 box = vec3(56.0, 34.0, 56.0);  // Size of the repeating block of air, metres.
uniform vec3 fall = vec3(0.9, -2.3, 0.5);  // Wind and fall speed, m/s.
uniform vec3 camera_velocity = vec3(0.0);  // Set by sky.gd every frame.
uniform float amount = 1.0;  // 0 in tunnels.
uniform float size = 0.034;  // Radius of a middle-sized flake, metres.
uniform float min_pixels = 1.1;
uniform float shutter = 0.010;  // Seconds of streak.
uniform float max_streak = 0.55;  // Metres.
uniform float opacity = 1.0;
uniform float glow_floor = 0.32;  // Light a flake has in full darkness, so the air never looks empty.
uniform float catch_light = 0.55;  // How much lamp and headlight light a flake throws back.

varying float alpha;
varying float stretch;

void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xyz;  // Random 0..1.
	vec3 home = MODEL_MATRIX[3].xyz;
	float pace = 0.7 + 0.6 * seed.x;
	vec3 velocity = fall * pace;
	vec3 drift = vec3(sin(TIME * (0.6 + seed.y) + seed.z * 40.0), 0.0, cos(TIME * (0.5 + seed.z) + seed.x * 40.0)) * 0.45;
	vec3 place = home + velocity * TIME + drift;
	// The block of air in view sits ahead of the camera. Moving it only changes which copies show.
	vec3 look = CAMERA_DIRECTION_WORLD;
	vec3 middle = CAMERA_POSITION_WORLD + normalize(vec3(look.x, 0.0, look.z) + 0.0001) * box.z * 0.36;
	vec3 offset = mod(place - middle + box * 0.5, box) - box * 0.5;
	vec3 world = middle + offset;

	vec3 centre = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	float dist = length(centre);
	vec3 ray = centre / max(dist, 0.001);
	// Streak: the path of the flake past the camera during the shutter time, seen side-on.
	vec3 moved = (VIEW_MATRIX * vec4(velocity - camera_velocity, 0.0)).xyz * shutter;
	moved -= ray * dot(moved, ray);
	// No streak in still air: a slow flake is round.
	float length_moved = min(max(length(moved) - 0.05, 0.0), max_streak);
	vec3 along = length_moved > 0.0005 ? normalize(moved) : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(ray, along));

	float radius = size * (0.6 + 0.8 * seed.y * seed.y + 0.6 * step(0.95, seed.z));
	float pixel = 2.0 * dist / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float shown = max(radius, pixel * min_pixels);
	vec3 pos = centre + along * VERTEX.y * 2.0 * (shown + length_moved * 0.5) + side * VERTEX.x * 2.0 * shown;
	POSITION = PROJECTION_MATRIX * vec4(pos, 1.0);
	stretch = (shown + length_moved * 0.5) / shown;

	float edge = max(max(abs(offset.x) / box.x, abs(offset.y) / box.y), abs(offset.z) / box.z) * 2.0;
	float fade = smoothstep(1.0, 0.8, edge) * smoothstep(1.2, 4.5, dist);
	float shrunk = (radius / shown) * (radius / shown);
	// A streak spreads the same light over more pixels.
	alpha = opacity * amount * fade * mix(shrunk, 1.0, 0.5) * pow(stretch, -0.35);
	// Only a share of the flakes shows when the amount is low.
	alpha *= step(seed.x, amount + 0.001);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y *= stretch;
	// A capsule: round ends, straight middle.
	float d = length(vec2(p.x, max(abs(p.y) - (stretch - 1.0), 0.0)));
	float soft = smoothstep(1.0, 0.25, d);
	ALBEDO = vec3(0.92, 0.96, 1.0);
	EMISSION = vec3(0.75, 0.85, 1.0) * glow_floor;
	ALPHA = alpha * soft;
	ROUGHNESS = 1.0;
}

void light() {
	// A flake scatters light in every direction: no shading by angle.
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * catch_light / PI;
}
