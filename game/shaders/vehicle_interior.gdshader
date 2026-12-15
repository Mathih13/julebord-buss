shader_type spatial;
// VEHICLES module: the cabin of a bus. The colour comes from the vertex colours. The cabin lights
// itself, so the bus reads as lit from outside at night without a real light for every seat.
// Vertex alpha 0 marks a ceiling lamp.

uniform float glow = 0.55;
uniform float lamp_glow = 4.0;
uniform vec3 tint : source_color = vec3(1.0, 0.89, 0.72);

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	EMISSION = COLOR.rgb * tint * mix(lamp_glow, glow, COLOR.a);
}
