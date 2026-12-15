shader_type spatial;
// Palette markers from tools/landmarks.py, in linear glTF vertex colour.
varying vec3 world;
varying flat int finish;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	finish = 0;
	if (distance(COLOR.rgb, vec3(0.08,0.17,0.23)) < 0.015) {
		finish = 1;
	} else if (distance(COLOR.rgb, vec3(1.0,0.78,0.46)) < 0.015) {
		finish = 2;
	} else if (distance(COLOR.rgb, vec3(0.56,0.22,0.13)) < 0.015) {
		finish = 3;
	}
}

void fragment() {
	vec3 paint = COLOR.rgb;
	vec3 light = vec3(0.0);
	float rough = 0.76;
	vec3 n = mat3(INV_VIEW_MATRIX) * NORMAL;
	vec2 uv = vec2(dot(world.xz, normalize(vec2(n.z, -n.x) + vec2(0.00001))), world.y);
	float pixel = max(fwidth(uv.x), fwidth(uv.y));
	if (finish == 1) {
		// Windows follow the plane of each wall, including the curved shopping centre.
		vec2 pane = uv / vec2(1.75, 4.0);
		vec2 id = floor(pane);
		float room = fract(sin(dot(id, vec2(28.7, 81.1))) * 1743.0);
		float x = abs(fract(pane.x) - 0.5);
		float frame = smoothstep(0.466 - pixel * 0.24, 0.492, x);
		frame = mix(frame, 0.055, smoothstep(0.14, 0.46, pixel));
		vec3 glass = mix(vec3(0.022,0.054,0.082), vec3(0.12,0.22,0.28), pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0));
		paint = mix(glass, vec3(0.19,0.21,0.23), frame);
		rough = mix(0.13, 0.54, frame);
		float warm = step(0.42, room);
		vec3 tint = mix(vec3(0.46,0.70,0.9), vec3(1.0,0.68,0.35), warm);
		float blinds = 0.93 + 0.07 * sin(uv.y * 35.0) * (1.0 - smoothstep(0.03,0.12,pixel));
		light = tint * (0.035 + step(0.30,room) * (0.14 + 0.54 * room)) * (1.0 - frame) * blinds;
	} else if (finish == 2) {
		light = vec3(1.5,0.89,0.36);
	} else if (finish == 3) {
		vec2 brick = uv / vec2(0.31,0.105);
		brick.x += 0.5 * mod(floor(brick.y), 2.0);
		float mortar = max(step(0.96,fract(brick.x)), step(0.9,fract(brick.y)));
		paint *= 0.75 + 0.25 * mortar * (1.0 - smoothstep(0.02,0.12,pixel));
	}
	ALBEDO = paint;
	ROUGHNESS = rough;
	EMISSION = light;
}
