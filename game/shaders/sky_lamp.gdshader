shader_type spatial;
// SKY module. Street lamps, tunnel fixtures and garland wires: vertex colour is the paint,
// UV.x marks the glowing parts (lens, lantern glass), UV.y is metal.
// With a MultiMesh that uses colours, the instance colour tints the whole instance.

uniform float glow_energy = 6.0;
varying float lit;
varying float metal;
varying vec3 paint;

void vertex() {
	lit = UV.x;
	metal = UV.y;
	paint = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	ALBEDO = paint * (1.0 - lit * 0.7);
	METALLIC = metal;
	ROUGHNESS = mix(0.75, 0.45, metal);
	EMISSION = paint * lit * glow_energy;
}
