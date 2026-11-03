shader_type canvas_item;
// The world going soft as you run out of stamina. Sits under the HUD, so the
// text stays readable. Reads the screen's mipmaps, with a ring of samples so
// strong blur stays smooth instead of turning blocky.

// 0 = sharp, 1 = about to pass out.
uniform float amount : hint_range(0.0, 1.0) = 0.0;
// Blur at full amount (mipmap level: each step doubles it).
uniform float max_blur = 4.5;
// How far the view drifts at full amount, as a share of the screen.
uniform float sway = 0.004;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec2 uv = SCREEN_UV;
	// It swims a little, slowly, as you're about to go.
	uv += vec2(sin(TIME * 1.3), cos(TIME * 0.9)) * sway * amount;
	float lod = amount * max_blur;
	vec2 pixel = SCREEN_PIXEL_SIZE * pow(2.0, lod);
	vec3 sum = textureLod(screen, uv, lod).rgb;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		sum += textureLod(screen, uv + vec2(cos(a), sin(a)) * pixel, lod).rgb;
	}
	COLOR = vec4(sum / 9.0, 1.0);
}
