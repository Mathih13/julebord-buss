shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_default, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// SKY module. Northern lights, low over the northern horizon. The mesh is a band of sky directions
// (unit vectors) that is drawn at the far plane. It is a mesh and not part of the sky shader because
// it moves: a moving sky shader makes the engine filter the sky light again every frame.
//
// The model: three curtains hang over wavy lines on a flat map far above the ground. A view ray
// crosses each line once. The height of that crossing gives the place in the curtain (sharp green
// foot, soft violet top) and the place along the line gives the rays.

uniform float energy = 0.26;
uniform float pace = 1.0;
uniform vec3 foot_color : source_color = vec3(0.16, 1.0, 0.42);
uniform vec3 top_color : source_color = vec3(0.50, 0.20, 0.95);
uniform vec2 north = vec2(0.0, -1.0);  // Map direction (x, z) of the middle of the display.
varying vec3 direction;

float hash11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash11(i), hash11(i + 1.0), f);
}

void vertex() {
	direction = VERTEX;
	vec3 view = (VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz;  // Turn with the camera, never move with it.
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	POSITION.z = POSITION.w * 0.000001;  // The far plane: behind everything but the sky.
}

// Distance north of curtain `band` at map position `east`.
float curtain_line(float east, float band, float time) {
	float base = 3.6 + band * 2.4;
	float wave = sin(east * (0.42 - band * 0.07) + band * 2.1 + time * 0.035) * 0.7;
	wave += sin(east * (1.13 + band * 0.21) - time * 0.05 + band * 5.0) * 0.2;
	return base + wave * (0.8 + band * 0.25);
}

void fragment() {
	vec3 d = normalize(direction);
	vec2 east_axis = vec2(-north.y, north.x);
	float ahead = dot(d.xz, north);  // Northward part of the view direction.
	float east = dot(d.xz, east_axis);
	float time = TIME * pace;
	vec3 sum = vec3(0.0);
	if (ahead > 0.05 && d.y > 0.01) {
		float slope = east / ahead;
		float rise = d.y / ahead;  // Height gained per unit of distance north.
		for (int i = 0; i < 3; i++) {
			float band = float(i);
			// Where the view ray crosses the line of this curtain: a few rounds of substitution.
			float far = 3.6 + band * 2.4;
			for (int k = 0; k < 3; k++) {
				far = curtain_line(far * slope, band, time);
			}
			float along = far * slope;
			float height = far * rise;
			// Every ray starts at its own height, so the foot of the curtain is ragged, not ruled.
			float ragged = noise1(along * 6.0 + band * 3.0 + time * 0.03) * 0.16;
			float u = (height - 1.0 - ragged) / 1.7;  // 0 at the foot of the curtain, 1 at the top.
			float body = smoothstep(0.0, 0.10, u) * exp(-u * 2.4) * (1.0 - smoothstep(0.6, 1.0, u));
			float rays = noise1(along * 8.0 + time * 0.10 + band * 31.0) * noise1(along * 21.0 - time * 0.17 + band * 7.0);
			rays = 0.45 + 1.9 * rays;
			float patches = 0.12 + 0.88 * smoothstep(0.15, 0.9, noise1(along * 0.33 + time * 0.012 + band * 13.0));
			float breath = 0.75 + 0.25 * sin(time * 0.11 + band * 2.0);
			vec3 colour = mix(foot_color, top_color, smoothstep(0.25, 0.95, u));
			colour = mix(colour, vec3(0.85, 1.0, 0.75), smoothstep(0.06, 0.0, u) * 0.35);  // The foot is the brightest, a touch yellow.
			sum += colour * body * rays * patches * breath * (1.0 - band * 0.22);
		}
		// The display fades to the east and west, and in the thick air of the horizon.
		float window = smoothstep(0.55, 0.88, ahead / length(d.xz)) * smoothstep(0.02, 0.10, d.y);
		sum *= window;
	}
	ALBEDO = sum * energy;
}
