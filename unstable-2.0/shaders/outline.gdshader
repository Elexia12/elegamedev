shader_type spatial;
// A dark rim: the mesh drawn again, a little bigger and inside out. For small rounded things
// (crew, cargo, tools), whose vertices all face away from their centre.
render_mode unshaded, cull_front, shadows_disabled;
uniform vec4 ink : source_color = vec4(0.07, 0.06, 0.1, 1.0);
uniform float width = 0.014;
void vertex() { VERTEX += normalize(VERTEX) * width; }
void fragment() { ALBEDO = ink.rgb; }
