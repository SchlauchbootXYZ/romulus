shader_type canvas_item;
render_mode unshaded, blend_add;
// Grafikstufe Ultra: Licht einer Laterne oder eines Feuers auf allem, was in Reichweite liegt. Gezeichnet auf die
// Lichtleinwand; COLOR: Farbe, Alpha = Höhe der Flamme über dem Boden / 128
#include "res://src/view/relight.gdshaderinc"

uniform sampler2D shape : filter_nearest, repeat_disable;
uniform vec2 shape_size = vec2(1600.0, 900.0);
uniform float pad = 96.0;
uniform float glow = 0.0;
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float map_size = 128.0;
uniform float rise = 11.0;
uniform int view_turn = 0;

varying flat vec3 source;
varying flat vec4 tone;
varying flat float radius;
varying flat float own;
varying vec2 at;

void vertex() {
	vec2 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float ground = ground_under(height_map, foot, map_size, view_turn, rise, 0.0, 14);
	tone = COLOR;
	source = shape_place(foot, ground) + vec3(0.0, 0.0, COLOR.a * 128.0 / 0.866);
	radius = length(MODEL_MATRIX[0].xy) * 64.0;      // das Bild misst 128 × 128
	own = fract(foot.x * 0.137);
}

void fragment() {
	vec2 uv = (SCREEN_UV / SCREEN_PIXEL_SIZE + pad) / shape_size;
	vec4 s = textureLod(shape, vec2(uv.x, 1.0 - uv.y), 0.0);
	vec3 v = source - shape_place(at, shape_height(s));
	float d = length(v);
	float fade = clamp(1.0 - d / radius, 0.0, 1.0);
	float face = clamp((dot(shape_normal(s), v / max(d, 0.1)) + 0.25) / 1.25, 0.0, 1.0);
	float flicker = 0.92 + 0.08 * sin(TIME * 6.0 + own * 60.0) * sin(TIME * 3.7 + own * 25.0);
	float on = smoothstep(own * 0.4, own * 0.4 + 0.4, glow);
	// über Alpha gedämpft, damit auch der Himmelsanteil der Leinwand nur im Lichtkreis wächst
	COLOR = vec4(tone.rgb * face * flicker, fade * fade * on);
}
