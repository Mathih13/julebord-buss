shader_type spatial;
// NATURE module: Christmas light bulbs. Each bulb is a camera-facing quad that glows. No real light.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float energy = 3.0;
uniform float size = 0.11;       // Radius of the glow in metres.
uniform float min_pixels = 1.4;  // Bulbs never get smaller than this on screen, so far trees stay lit.
uniform float twinkle = 0.25;
uniform float far_fade_start = 600.0;
uniform float far_fade_end = 900.0;

varying float gain;

void vertex() {
	vec4 centre = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = max(-centre.z, 0.05);
	float pixels = size * abs(PROJECTION_MATRIX[1][1]) / dist * VIEWPORT_SIZE.y * 0.5;
	float grow = max(1.0, min_pixels / max(pixels, 0.0001));
	gain = energy * max(1.0 / (grow * grow), 0.12);
	gain *= 1.0 - smoothstep(far_fade_start, far_fade_end, dist);
	float phase = UV2.x * 6.2832 + float(INSTANCE_ID) * 1.7;
	gain *= 1.0 - twinkle * (0.5 + 0.5 * sin(TIME * (1.3 + UV2.x * 2.4) + phase));
	centre.xy += UV * size * grow;
	centre.z += min(0.35, dist * 0.02);  // Towards the camera, out of the branches.
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	float r = length(UV);
	float glow = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	float core = 1.0 - smoothstep(0.18, 0.42, r);
	ALBEDO = COLOR.rgb * gain * (glow * 0.6 + core * 1.4);
	ALPHA = 1.0;
}
