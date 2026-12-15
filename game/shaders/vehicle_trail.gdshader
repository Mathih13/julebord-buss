shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// UV.x across the wake, UV.y age in seconds. A white-hot core, coloured
// penumbra and two narrow filaments travelling along each ribbon.
void fragment() {
	float d = abs(UV.x + 0.05 * sin(UV.y * 90.0 - TIME * 23.0));
	float core = 1.0 - smoothstep(0.02, 0.17, d);
	float fringe = 1.0 - smoothstep(0.0, 0.07, abs(d - 0.56 - 0.09 * sin(TIME * 24.0 - UV.y * 68.0)));
	float glow = pow(max(0.0, 1.0 - d), 2.3);
	ALBEDO = COLOR.rgb * (glow * 3.4 + fringe) + vec3(core * 1.35);
	ALPHA = COLOR.a;
}
