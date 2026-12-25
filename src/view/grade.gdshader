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
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun = vec3(-0.49, 0.09, 0.87);
uniform vec3 sun_color = vec3(3.3, 2.85, 2.2);
uniform vec3 sky_color = vec3(0.58, 0.69, 0.92);
uniform float lowest = 0.0;      // Höhe des Wasserspiegels in Spielpixeln
uniform float mist = 0.0;        // Frühnebel
uniform float shafts = 0.0;      // Lichtbahnen bei tief stehender Sonne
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
			return mix(c, m * vec3(0.72, 0.86, 0.92), 0.46 * (1.0 - smoothstep(35.0, 110.0, up)));
		}
	}
	return c;
}

// Dunst: Nebelbänke liegen auf dem Wasser und in Senken, Dächer und Kronen ragen heraus. Lichtbahnen fallen schräg durch
// die Luft, sie hängen an der Karte und ziehen langsam.
vec3 aired(vec2 at, vec3 c) {
	if (mist + shafts < 0.01) {
		return c;
	}
	vec4 s = shape_at(at);
	float h = shape_height(s);
	vec2 place = origin + at / zoom + vec2(0.0, h);
	vec2 q = place * vec2(0.00042, 0.00084);
	float bank = textureLod(clouds, q + TIME * vec2(0.0011, 0.0004), 2.0).b * 0.65 + textureLod(clouds, q * 2.7 - TIME * vec2(0.0016, 0.0007), 2.0).b * 0.35;
	float low = shape_kind(s) == K_WATER ? 1.0 : exp(-max(h - lowest, 0.0) / 34.0);
	float dense = mist * low * smoothstep(0.34, 0.72, bank) * (shape_kind(s) == K_WATER ? 0.26 : 0.42);
	vec3 glow = to_screen(film((sky_color * 0.95 + sun_color * 0.16) * EXPOSURE));
	c = mix(c, glow, dense);
	if (shafts > 0.01) {
		vec2 way = normalize(vec2(-to_sun.x, -to_sun.y * 0.5 + to_sun.z * 0.55 + 0.001));
		float across = dot(origin + at / zoom, vec2(way.y, -way.x));
		float beam = textureLod(clouds, vec2(across * 0.0011 + TIME * 0.0008, 0.31), 2.0).b * 0.6 + textureLod(clouds, vec2(across * 0.0031 - TIME * 0.0007, 0.77), 1.0).b * 0.4;
		float ray = smoothstep(0.46, 0.74, beam) * shafts;
		vec3 tone = sun_color / max(max(sun_color.r, sun_color.g), 0.01);
		c += tone * ray * 0.11 * (1.0 - c * 0.6);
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
	c = aired(SCREEN_UV * size, c);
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
#ifdef RELIT
	c = max(mix(vec3(l), c, 1.02 + 0.12 * (1.0 - sat) * smoothstep(0.05, 0.3, sat)), 0.0);
#else
	c = max(mix(vec3(l), c, 1.0 + (0.12 + 0.30 * (1.0 - sat) * smoothstep(0.05, 0.3, sat))), 0.0);
#endif
	c *= mix(vec3(0.95, 0.99, 1.07), vec3(1.05, 1.01, 0.94), smoothstep(0.10, 0.70, l));
	c = min(c, 1.0);
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.20 * punch);
	vec2 q = SCREEN_UV - 0.5;
#ifdef RELIT
	c *= 1.0 - 0.06 * smoothstep(0.25, 0.75, dot(q, q) * 1.35);
#else
	c *= 1.0 - 0.16 * smoothstep(0.20, 0.70, dot(q, q) * 1.35);
#endif
	COLOR = vec4(c, 1.0);
}
