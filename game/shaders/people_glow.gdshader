shader_type spatial;
// PEOPLE module: lit parts (lamps, bulbs, adverts, power-ups). Colour comes from the vertex colours.
// The alpha of the vertex colour is a phase: with `chase` above zero the lights run one after the other.
uniform float strength = 2.5;
uniform float chase = 0.0;
uniform float chase_speed = 1.5;
uniform float roughness = 0.5;

void fragment() {
	float on = 1.0;
	if (chase > 0.0) {
		on = mix(1.0, 0.25 + 0.75 * step(0.5, fract(TIME * chase_speed - COLOR.a * 4.0)), chase);
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness;
	EMISSION = COLOR.rgb * strength * on;
}
