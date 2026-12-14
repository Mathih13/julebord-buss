shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;
// PEOPLE module: the steam over the coffee cup. The wisps are tubes in the model. They sway and fade upward.
uniform float base = 1.42;   // Height where the steam starts, in the model.
uniform float height = 1.0;
uniform float alpha = 0.42;

varying float up;

void vertex() {
	up = clamp((VERTEX.y - base) / height, 0.0, 1.0);
	VERTEX.x += sin(TIME * 2.3 + VERTEX.y * 5.0) * 0.1 * up;
	VERTEX.z += cos(TIME * 1.9 + VERTEX.y * 4.0) * 0.08 * up;
}

void fragment() {
	float soft = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.4);  // The rim of each wisp is thin.
	float puff = 0.65 + 0.35 * sin(up * 11.0 - TIME * 5.0);
	ALBEDO = vec3(1.0, 0.96, 0.9);
	ALPHA = alpha * soft * puff * (1.0 - up) * smoothstep(0.0, 0.12, up);
}
