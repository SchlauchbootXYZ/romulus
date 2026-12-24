shader_type canvas_item;
// Farbstimmung über der Stadtansicht: satte Farben, sonnige Lichter, kühle Schatten, Leuchten um helle Stellen.
// In der Grafikstufe Ultra spiegelt sich hier außerdem alles, was am Ufer steht, im Wasser.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float glare = 1.0;      // Stärke des Leuchtens; nachts mehr
uniform float punch = 1.0;      // Kontrast; nachts weniger, sonst versinkt alles im Schwarz

#ifdef RELIT
#include "res://src/view/relight.gdshaderinc"
uniform sampler2D shape : filter_nearest, repeat_disable;
uniform sampler2D waves : filter_linear_mipmap, repeat_enable;
uniform vec2 shape_size = vec2(1600.0, 900.0);
uniform float pad = 96.0;
uniform float zoom = 1.0;
uniform vec2 origin;             // Kartenlage der linken oberen Bildschirmecke

vec4 shape_at(vec2 at) {
	vec2 uv = (at + pad) / shape_size;
	return textureLod(shape, vec2(uv.x, 1.0 - uv.y), 0.0);
}

// Der gespiegelte Sehstrahl steigt in der Bildebene je Pixel Höhe um zwei Pixel nach oben
vec3 mirrored(vec2 at, vec3 c, vec2 size) {
	vec4 s = shape_at(at);
	if (shape_kind(s) != K_WATER) {
		return c;
	}
	float h = shape_height(s);
	vec2 place = origin + at / zoom;
	vec2 wave = textureLod(waves, place * vec2(0.0042, 0.0084) + TIME * vec2(0.010, 0.016), 1.0).rg
			+ textureLod(waves, place * vec2(0.0097, 0.0194) - TIME * vec2(0.013, 0.008), 1.0).rg - 1.0;
	for (int i = 0; i < 24; i++) {
		float t = (float(i) + 0.6) / 24.0;
		float up = 110.0 * t * (0.25 + 0.75 * t);
		vec2 q = at + vec2(wave.x * (1.5 + up * 0.10), wave.y * (1.0 + up * 0.10) - 2.0 * up) * zoom;
		if (q.y < 0.0) {
			break;
		}
		vec4 o = shape_at(q);
		float above = shape_height(o) - h - up;
		if (shape_kind(o) != K_WATER && above > -1.0 && above < (shape_kind(o) == K_THIN ? 6.0 : 34.0) && shape_height(o) - h > 3.0) {
			vec3 m = textureLod(screen, q / size, 0.6).rgb;
			return mix(c, m * vec3(0.72, 0.86, 0.92), 0.58 * (1.0 - smoothstep(35.0, 110.0, up)));
		}
	}
	return c;
}
#endif

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	// Kanten eine Spur schärfer
	vec3 near = textureLod(screen, SCREEN_UV + vec2(0.9, 0.0) * SCREEN_PIXEL_SIZE, 0.0).rgb + textureLod(screen, SCREEN_UV - vec2(0.9, 0.0) * SCREEN_PIXEL_SIZE, 0.0).rgb
			+ textureLod(screen, SCREEN_UV + vec2(0.0, 0.9) * SCREEN_PIXEL_SIZE, 0.0).rgb + textureLod(screen, SCREEN_UV - vec2(0.0, 0.9) * SCREEN_PIXEL_SIZE, 0.0).rgb;
	c = max(c + clamp((c - near * 0.25) * 0.30, -0.05, 0.05), 0.0);
#ifdef RELIT
	c = mirrored(SCREEN_UV * size, c, size);
#endif
	// Leuchten: helle Stellen strahlen in ihre Umgebung aus
	vec3 halo = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854 + 0.39;
		vec2 o = vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE;
		vec3 q = textureLod(screen, SCREEN_UV + o * 9.0, 3.0).rgb;
		vec3 w = textureLod(screen, SCREEN_UV + o * 26.0, 4.6).rgb;
		halo += max(q - 0.62, 0.0) * 0.6 + max(w - 0.56, 0.0) * 0.6;
	}
	halo = halo / 8.0 * vec3(1.0, 0.88, 0.70) * 0.55 * glare;
	c += halo * mix(vec3(1.0), 1.0 - min(c, 1.0), 0.75);      // was schon hell ist, brennt nicht aus

	float l = dot(c, vec3(0.30, 0.55, 0.15));
	// Blasse Farben gewinnen mehr als solche, die schon kräftig sind
	float top = max(c.r, max(c.g, c.b));
	float sat = (top - min(c.r, min(c.g, c.b))) / max(top, 0.001);
	c = max(mix(vec3(l), c, 1.0 + (0.12 + 0.30 * (1.0 - sat) * smoothstep(0.05, 0.3, sat))), 0.0);
	c *= mix(vec3(0.95, 0.99, 1.07), vec3(1.05, 1.01, 0.94), smoothstep(0.10, 0.70, l));
	c = min(c, 1.0);
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.20 * punch);
	vec2 q = SCREEN_UV - 0.5;
	c *= 1.0 - 0.16 * smoothstep(0.20, 0.70, dot(q, q) * 1.35);
	COLOR = vec4(c, 1.0);
}
