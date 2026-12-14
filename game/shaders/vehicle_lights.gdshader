shader_type spatial;
// VEHICLES module: fairy lights and marker lamps. The colour comes from the vertex colours.
// Vertex alpha picks the twinkle group: 0 is a steady lamp, 0.25 to 1.0 are the four groups.

uniform float energy = 4.5;
uniform float speed = 2.4;

void fragment() {
	float group = round(COLOR.a * 4.0);
	float wave = sin(TIME * speed + group * 1.5708);
	float twinkle = group < 0.5 ? 1.0 : 0.3 + 0.7 * smoothstep(-0.3, 0.5, wave);
	ALBEDO = COLOR.rgb * 0.25;
	ROUGHNESS = 0.4;
	EMISSION = COLOR.rgb * energy * twinkle;
}
