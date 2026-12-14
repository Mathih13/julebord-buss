shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// SKY module. A flat disc of lamp light on the ground. Real lights do this job close to the camera;
// this cheap copy takes over where they fade out, so the lamps still mark the road from far away
// and from the air.

uniform float energy = 0.6;
uniform float fade_from = 150.0;  // Starts where the real lights start to fade ...
uniform float fade_to = 260.0;  // ... and is at full strength where they are gone.
uniform float haze = 0.0011;
varying vec3 light;

void vertex() {
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	light = COLOR.rgb * energy * smoothstep(fade_from, fade_to, dist) * exp(-dist * haze);
	// Lift the disc towards the camera a little, so it does not flicker in the road.
	VERTEX.y += 0.25 + dist * 0.004;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float pool = max(exp(-d * d * 3.5) - exp(-3.5), 0.0);
	ALBEDO = light * pool;
}
