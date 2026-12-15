shader_type spatial;
// GROUND module. The fjord: dark water that mirrors the sky and the lights, with slow small waves.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 water_colour : source_color = vec3(0.012, 0.03, 0.055);
uniform float water_roughness = 0.07;
uniform float wave_size = 19.0;  // Metres per repeat of the wave pattern.
uniform float wave_height = 0.22;  // Tilt of the waves. 0 = a flat mirror.
uniform float wave_speed = 0.35;  // Metres per second.
uniform float wave_reach = 420.0;  // Metres from the camera where the waves have faded to half.

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 plane = world_pos.xz;
	float drift = TIME * wave_speed;
	vec4 a = texture(noise_tex, (plane + vec2(drift, drift * 0.4)) / wave_size);
	vec4 b = texture(noise_tex, (plane.yx * 1.31 - vec2(drift * 0.7, -drift * 0.5)) / (wave_size * 0.37));
	vec4 c = texture(noise_tex, (plane - vec2(drift * 0.3, drift)) / (wave_size * 5.3));
	vec2 tilt = (a.rg - 0.5) * 0.9 + (b.ga - 0.5) * 0.6 + (c.gr - 0.5) * 0.7;
	float calm = 1.0 / (1.0 + length(VERTEX) / wave_reach);
	vec3 normal = normalize(vec3(tilt.x * wave_height * calm, 1.0, tilt.y * wave_height * calm));
	ALBEDO = water_colour * (0.7 + 0.6 * c.a);
	ROUGHNESS = water_roughness + 0.1 * (1.0 - calm);
	SPECULAR = 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
