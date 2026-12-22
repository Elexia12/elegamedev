shader_type spatial;
// Black lake water: flat bands of colour, drifting glints, and foam where it meets things.
render_mode cull_disabled, unshaded;
uniform vec4 deep : source_color = vec4(0.03, 0.13, 0.18, 1.0);
uniform vec4 shallow : source_color = vec4(0.07, 0.32, 0.36, 1.0);
uniform vec4 foam : source_color = vec4(0.62, 0.85, 0.82, 1.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying vec3 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = max(-behind.z / behind.w + VERTEX.z, 0.0);
	float n = noise(at.xz * 0.9 + TIME * 0.25) * 0.6 + noise(at.xz * 2.3 - TIME * 0.35) * 0.4;
	vec3 c = mix(shallow.rgb, deep.rgb, floor(clamp(gap / 1.6, 0.0, 1.0) * 4.0) / 4.0);
	c = mix(c, foam.rgb, step(gap, 0.10 + n * 0.16) * 0.85);
	c = mix(c, shallow.rgb * 1.35, step(0.76, n) * 0.55);
	ALBEDO = c;
	ALPHA = FRONT_FACING ? clamp(0.7 + gap * 0.35, 0.0, 0.97) : 0.55;
}
