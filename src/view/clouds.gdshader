shader_type canvas_item;
// Wolkenschatten, die langsam über das Land ziehen

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float strength = 0.16;
varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	// die Karte liegt schräg: senkrecht doppelt so dicht
	vec2 p = world * vec2(1.0, 2.0) / 5200.0;
	float n = texture(noise, p + TIME * vec2(0.0042, 0.0016)).r;
	n = 0.72 * n + 0.28 * texture(noise, p * 2.7 + TIME * vec2(0.0075, 0.0010)).r;
	COLOR = vec4(0.03, 0.05, 0.13, strength * smoothstep(0.50, 0.68, n));
}
