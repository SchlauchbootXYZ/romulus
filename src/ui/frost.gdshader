shader_type canvas_item;
// Milchglas: das Bild dahinter weich gezeichnet und gleichmäßig eingefärbt, ohne Verlauf.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.06, 0.065, 0.075, 0.70);

void fragment() {
	vec3 c = vec3(0.0);
	float sum = 0.0;
	for (int i = 0; i < 16; i++) {
		float r = sqrt((float(i) + 0.5) / 16.0);
		float a = float(i) * 2.39996;
		float w = 1.0 - 0.6 * r;
		c += w * textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * r * 26.0 * SCREEN_PIXEL_SIZE, 2.5).rgb;
		sum += w;
	}
	COLOR.rgb = mix(c / sum, tint.rgb, tint.a);
}
