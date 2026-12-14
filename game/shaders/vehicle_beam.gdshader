shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// VEHICLES module: the cone of light in the air in front of a headlamp. Vertex colour and alpha come
// from the model. The cone fades where the surface turns away from the eye, so it has no hard rim.

uniform float strength = 1.0;

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * strength * facing * facing;
}
