shader_type canvas_item;
// HUD module: a tint that is weak in the middle of the screen and strong at the edges. The menus use
// it so the fly-over stays visible, and the brake warning uses it as a red frame.

uniform vec4 tint : source_color = vec4(0.03, 0.05, 0.11, 1.0);
uniform float middle = 0.25;  // Alpha in the middle.
uniform float rim = 0.8;  // Alpha at the edges.
uniform float start = 0.35;  // Distance from the middle where the tint starts to grow. 1 is the edge.
uniform float strength = 1.0;

void fragment() {
	vec2 from_middle = abs(UV - 0.5) * 2.0;
	float away = max(from_middle.x * 0.85, from_middle.y);
	away = max(away, length(from_middle) * 0.72);
	float amount = smoothstep(start, 1.0, away);
	COLOR = vec4(tint.rgb, mix(middle, rim, amount) * strength * tint.a);
}
