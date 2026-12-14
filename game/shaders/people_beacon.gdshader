shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// PEOPLE module: the light column of a stop, and the small column under a power-up.
// It fades upward, rings climb through it, and it glows where it meets the ground.
uniform vec3 colour : source_color = vec3(1.0, 0.72, 0.1);
uniform float strength = 1.0;   // Set every tick: 1 for the next stop, less for the others, 0 inside the column.
uniform float base = 0.0;       // Height of the ground in the mesh, metres.
uniform float height = 20.0;    // Metres from the ground to where the light ends.
uniform float body = 0.3;       // Opacity of the wall at the ground.
uniform float rings = 0.35;     // Opacity of the climbing rings.
uniform float ring_gap = 3.0;   // Metres between rings.
uniform float ring_speed = 2.2; // Metres per second.
uniform float contact = 0.9;    // Opacity of the line on the ground.
uniform float contact_width = 0.8;
uniform float bright = 1.6;     // Above 1 feeds the glow.
uniform float soft_base = 0.0;  // Above zero: the light fades in over this many metres from the bottom.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

varying float metres_up;

void vertex() {
	metres_up = VERTEX.y - base;
}

void fragment() {
	float up = clamp(metres_up / height, 0.0, 1.0);
	float wall = pow(1.0 - up, 2.4) * body;
	float ring = smoothstep(0.7, 0.96, fract((metres_up - TIME * ring_speed) / ring_gap)) * pow(1.0 - up, 1.2) * rings;
	float depth = texture(depth_texture, SCREEN_UV).x;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = -behind.z / behind.w + VERTEX.z;  // Metres from this wall to the scene behind it.
	float line = (1.0 - smoothstep(0.0, contact_width, gap)) * step(0.0, gap) * contact;
	float below = soft_base > 0.0 ? smoothstep(0.0, soft_base, metres_up) : step(0.0, metres_up + 0.6);
	ALBEDO = colour * bright;
	ALPHA = clamp((wall + ring) * below + line, 0.0, 1.0) * strength;
}
