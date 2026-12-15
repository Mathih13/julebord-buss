shader_type spatial;
// PEOPLE module: passengers and the nisse. Colour comes from the vertex colours of the model.
// `fill` is a little light of their own, so a face still reads on a dark stretch of road.
uniform float fill = 0.14;
uniform float roughness = 0.82;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness;
	EMISSION = COLOR.rgb * fill;
}
