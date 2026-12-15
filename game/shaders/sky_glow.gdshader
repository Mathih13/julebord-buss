shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// SKY module. A soft dot of light that always faces the camera: lamp halos, garland bulbs, tunnel lights.
// Instance colour is the light colour (alpha scales the strength), instance scale is the radius in metres.
// Far away a dot keeps a minimum size on screen, so a row of lamps still traces the road.

uniform float energy = 1.0;
uniform float core = 0.22;  // Share of the radius that is the bright centre.
uniform float min_pixels = 3.0;  // Smallest radius on screen.
uniform float haze = 0.0011;  // Loss per metre in the air.
uniform float toward_camera = 0.5;  // Metres the dot moves to the camera, out of the lamp it sits in.
uniform float amount = 1.0;
uniform float twinkle = 0.0;  // Share of the light that comes and goes, each dot at its own pace.
varying vec3 light;

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float radius = length(MODEL_MATRIX[0].xyz);
	float dist = length(centre);
	float pixel = 2.0 * dist / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));  // Metres per pixel at this distance.
	float shown = max(radius, pixel * min_pixels);
	float keep = radius / shown;
	centre -= normalize(centre) * min(toward_camera, dist * 0.5);
	vec3 pos = centre + vec3(VERTEX.xy * 2.0 * shown, 0.0);
	POSITION = PROJECTION_MATRIX * vec4(pos, 1.0);
	float near = smoothstep(0.3, 2.0, dist);
	float phase = float(INSTANCE_ID) * 2.399;
	near *= 1.0 - twinkle * (0.5 + 0.5 * sin(TIME * (1.2 + fract(phase) * 2.5) + phase));
	light = COLOR.rgb * COLOR.a * energy * amount * mix(keep, 1.0, 0.35) * exp(-dist * haze) * near;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float halo = max(exp(-d * d * 5.0) - exp(-5.0), 0.0);
	float centre = smoothstep(core, core * 0.3, d);
	ALBEDO = light * (halo * 0.5 + centre * 1.5);
}
