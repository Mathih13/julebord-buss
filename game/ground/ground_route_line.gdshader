shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// GROUND module. The gold line that shows the route. It must stay the clearest thing on the road, on wet
// asphalt and on snow: it does not take light or shadow, it has a dark rim, and slow arrows run along it
// in the driving direction. UV.x = 0..1 across the ribbon, UV.y = metres along the route.

uniform vec3 gold : source_color = vec3(1.0, 0.82, 0.25);
uniform vec3 rim : source_color = vec3(0.22, 0.12, 0.0);
uniform float energy = 1.25;  // Brightness of the line. Above 1 it blooms.
uniform float arrow_energy = 0.9;  // Extra brightness of the arrows.
uniform float arrow_spacing = 10.0;  // Metres.
uniform float arrow_speed = 5.0;  // Metres per second.

void vertex() {
	// Keep the ribbon above the interpolation error between road triangles on slopes.
	VERTEX.y += 0.085;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float soft = fwidth(UV.x) * 2.0;
	float core = 1.0 - smoothstep(0.74 - soft, 0.74 + soft, across);
	float phase = fract((UV.y + across * 0.5 - TIME * arrow_speed) / arrow_spacing);
	float arrow = smoothstep(0.0, 0.03, phase) * (1.0 - smoothstep(0.14, 0.2, phase));
	arrow *= 1.0 - smoothstep(0.04, 0.2, fwidth(UV.y) / arrow_spacing);
	ALBEDO = mix(rim, gold * (energy + arrow * arrow_energy), core);
}
