shader_type spatial;
// Chunky toon surface: light falls in soft-edged bands, and the colour is broken up by big
// painterly patches so large flat walls don't look like plastic.
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_power = 0.0;
// How strong the patches are, and how big (m).
uniform float patches : hint_range(0.0, 0.5) = 0.1;
uniform float patch_size = 0.7;
// Hazard stripes of a second colour (0 = none).
uniform vec4 stripe : source_color = vec4(0.1, 0.1, 0.12, 1.0);
uniform float stripe_width = 0.0;
uniform float shine : hint_range(0.0, 1.0) = 0.0;
// World space for buildings (patches run across pieces), local for things that move.
uniform bool in_world = false;

varying vec3 at;
varying vec3 facing;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = in_world ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX;
	facing = NORMAL;
}

void fragment() {
	float n = noise(at / patch_size) * 0.65 + noise(at / patch_size * 3.1) * 0.35;
	n = mix(n, floor(n * 5.0) / 5.0, 0.6);
	vec3 c = albedo.rgb;
	if (stripe_width > 0.0) {
		c = mix(c, stripe.rgb, step(0.5, fract((at.x + at.y + at.z) / stripe_width)));
	}
	ALBEDO = c * (1.0 + (n - 0.5) * patches * 2.0);
	ROUGHNESS = 1.0;
	EMISSION = glow.rgb * glow_power;
}

void light() {
	float d = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float band = smoothstep(0.42, 0.50, d) * 0.55 + smoothstep(0.70, 0.76, d) * 0.45;
	DIFFUSE_LIGHT += band * ATTENUATION * LIGHT_COLOR / PI;
	float s = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 40.0);
	SPECULAR_LIGHT += smoothstep(0.4, 0.5, s) * shine * ATTENUATION * LIGHT_COLOR / PI;
}
