shader_type spatial;
// A limb or a cable: a unit cylinder bent along a curve from the origin to p2, by way of p1.
// p1, p2 and thick are set per mesh every frame (CrewLooks, Cable).
render_mode cull_disabled;
uniform vec4 albedo : source_color = vec4(0.3, 0.35, 0.5, 1.0);
uniform vec4 cuff : source_color = vec4(0.3, 0.35, 0.5, 1.0);
instance uniform vec3 p1 = vec3(0.0, -0.3, 0.0);
instance uniform vec3 p2 = vec3(0.0, -0.6, 0.0);
instance uniform float thick = 0.06;
varying float along;

void vertex() {
	float t = 0.5 - VERTEX.y;
	along = t;
	vec3 at = 2.0 * (1.0 - t) * t * p1 + t * t * p2;
	vec3 way = normalize(2.0 * (1.0 - t) * p1 + 2.0 * t * (p2 - p1) + vec3(0.0001, 0.0, 0.0));
	vec3 side = normalize(cross(way, vec3(0.17, 0.12, 0.98)));
	vec3 other = cross(way, side);
	vec3 out_dir = normalize(side * VERTEX.x + other * VERTEX.z + vec3(0.00001));
	VERTEX = at + out_dir * thick * length(VERTEX.xz);
	NORMAL = out_dir;
}

void fragment() {
	ALBEDO = along > 0.86 ? cuff.rgb : albedo.rgb;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}

void light() {
	float d = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float band = smoothstep(0.42, 0.50, d) * 0.55 + smoothstep(0.70, 0.76, d) * 0.45;
	DIFFUSE_LIGHT += band * ATTENUATION * LIGHT_COLOR / PI;
}
