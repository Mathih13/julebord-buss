shader_type spatial;
// NATURE module: a soft pool of warm light on the snow under a lit Christmas tree. No real light.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 colour : source_color = vec3(1.0, 0.7, 0.36);
uniform float energy = 0.5;
uniform float hole = 0.25;  // The tree itself stands in the middle: no light under it.

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float pool = pow(clamp(1.0 - r, 0.0, 1.0), 1.8) * smoothstep(hole * 0.5, hole, r);
	ALBEDO = colour * energy * pool;
	ALPHA = 1.0;
}
