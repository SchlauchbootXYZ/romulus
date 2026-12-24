shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Grafikstufe Ultra: Schatten der Sonne und Verdunklung in Ecken, aus der Formleinwand berechnet.
// R = Sonne sichtbar, G = offener Himmel, B = Höhe (für das Weichzeichnen in light.gdshader)
#include "res://src/view/relight.gdshaderinc"

uniform sampler2D shape : filter_nearest, repeat_disable;
uniform vec2 shape_size = vec2(1600.0, 900.0);     // Bildpunkte
uniform float zoom = 1.0;                          // Bildpunkte je Spielpixel
uniform vec2 cast = vec2(0.5, 0.0);                // Schattenversatz je Pixel Höhe, siehe cast_shadows.gd
uniform float sun = 1.0;                           // 0: kein Schatten nötig

const int STEPS = 26;
const float REACH = 170.0;     // höchster Schattenwerfer in Spielpixeln

vec4 shape_at(vec2 uv) {
	return textureLod(shape, vec2(uv.x, 1.0 - uv.y), 0.0);
}

void fragment() {
	vec2 px = zoom / shape_size;            // Spielpixel -> UV
	vec4 s = shape_at(UV);
	float h = shape_height(s);
	vec3 n = shape_normal(s);
	// Rauschen im Raster 4 × 4: light.gdshader mittelt genau darüber
	ivec2 g = ivec2(FRAGCOORD.xy) & ivec2(3);
	int o4 = g.x ^ g.y;
	float noise = (float(((o4 & 1) << 3) | ((g.y & 1) << 2) | (o4 & 2) | ((g.y & 2) >> 1)) + 0.5) / 16.0;

	float seen = 1.0;
	float face = dot(n, normalize(vec3(-cast.x, -2.0 * cast.y, 1.155)));
	if (sun > 0.01 && face > 0.0) {         // abgewandte Flächen sind ohnehin dunkel
		float slack = 1.4 + 3.0 * (1.0 - min(face * 2.5, 1.0));      // streifendes Licht: Höhen sind auf ganze Pixel gerundet
		for (int i = 0; i < STEPS; i++) {
			float t = (float(i) + 0.35 + noise) / float(STEPS);
			float up = REACH * t * (0.16 + 0.84 * t);
			vec2 uv = UV + vec2(-cast.x * up, -cast.y * up - up) * px;
			if (uv.x < 0.0 || uv.y < 0.0) {
				break;
			}
			vec4 o = shape_at(uv);
			float kind = shape_kind(o);
			if (kind == K_WATER || kind == K_GROUND) {
				continue;              // Hänge sind flacher als der Sonnenstand
			}
			float above = shape_height(o) - h - up;
			// Was sichtbar davor liegt, wirft Schatten, solange der Strahl nicht weit dahinter vorbeizieht
			if (above > slack + 0.03 * up && above < (kind == K_THIN ? 7.0 : 46.0)) {
				seen = 0.30 * smoothstep(20.0, REACH, up);
				break;
			}
		}
	}

	float closed = 0.0;
	bool land = shape_kind(s) == K_GROUND || shape_kind(s) == K_WATER;
	for (int i = 0; i < 8; i++) {
		float a = (float(i) + noise) * 0.7854;
		for (int j = 0; j < 2; j++) {
			float r = j == 0 ? 5.0 : 17.0;
			vec2 o = vec2(cos(a), sin(a) * 0.75) * r * (0.6 + 0.6 * noise);
			vec4 near = shape_at(UV + o * px);
			if (land && (shape_kind(near) == K_GROUND || shape_kind(near) == K_WATER)) {
				continue;              // sonst zeichneten sich die Dreiecke des Geländes ab
			}
			float above = shape_height(near) - h;
			vec3 v = vec3(o.x, (o.y + above) * 2.0, above / 0.866);
			float d = length(v) + 0.01;
			closed += max(dot(n, v) / d - 0.12, 0.0) * smoothstep(r * 4.5, r, d);
		}
	}
	COLOR = vec4(seen, clamp(1.0 - closed / 16.0 * 2.1, 0.0, 1.0), h / 511.0, 1.0);
}
