shader_type canvas_item;
// siehe terrain.gdshader
#ifndef THRIFT
#define THRIFT 0
#endif
render_mode unshaded;
// Zeichnet die gesammelten Schlagschatten mit weichem Rand auf den Boden

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 tone = vec4(0.07, 0.09, 0.17, 0.5);
uniform float blur = 3.2;            // Weltpixel
varying float zoom;

void vertex() {
	zoom = length((CANVAS_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xy);
}

void fragment() {
	vec2 r = SCREEN_PIXEL_SIZE * blur * zoom;
#if THRIFT > 0
	float a = textureLod(screen, SCREEN_UV, 0.0).a * 0.28;
	for (int i = 0; i < 4; i++) {
		float w = float(i) * 1.5708 + 0.7854;
		a += textureLod(screen, SCREEN_UV + vec2(cos(w), sin(w) * 0.6) * r * 0.75, 0.0).a * 0.18;
	}
#else
	float a = textureLod(screen, SCREEN_UV, 0.0).a * 0.16;
	for (int i = 0; i < 6; i++) {
		float w = float(i) * 1.0472;
		a += textureLod(screen, SCREEN_UV + vec2(cos(w), sin(w) * 0.6) * r * 0.5, 0.0).a * 0.085;
		a += textureLod(screen, SCREEN_UV + vec2(cos(w + 0.5236), sin(w + 0.5236) * 0.6) * r, 0.0).a * 0.055;
	}
#endif
	COLOR = vec4(tone.rgb, a * tone.a);
}
