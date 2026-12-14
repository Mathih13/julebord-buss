shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;
// PEOPLE module: flat effects that face the camera. shape 0 is a soft halo, 1 a ring, 2 a four-point star.
uniform vec3 colour : source_color = vec3(1.0, 0.8, 0.3);
uniform float alpha = 1.0;
uniform int shape = 0;
uniform float pulse = 0.0;  // Share of the brightness that breathes.

void vertex() {
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(scale.x, 0.0, 0.0, 0.0), vec4(0.0, scale.y, 0.0, 0.0), vec4(0.0, 0.0, scale.z, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = 0.0;
	if (shape == 0) {
		a = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	} else if (shape == 1) {
		a = smoothstep(0.62, 0.84, r) * (1.0 - smoothstep(0.86, 1.0, r));
	} else {
		float rays = 0.012 / (abs(p.x) * abs(p.y) + 0.012);
		a = clamp(rays * (1.0 - r), 0.0, 1.0) + pow(clamp(1.0 - r * 2.2, 0.0, 1.0), 2.0);
	}
	float breathe = 1.0 - pulse * (0.5 + 0.5 * sin(TIME * 4.0));
	ALBEDO = colour;
	ALPHA = clamp(a, 0.0, 1.0) * alpha * breathe;
}
