shader_type canvas_item;
#ifdef RELIT
render_mode unshaded;
#endif
// Gebäude und Kleinkram. Der mitgemalte weiche Schatten im Bild tritt zurück, solange die Sonne echte Schatten wirft;
// nach Regen glänzen Dächer und Wände dunkel.

uniform float painted = 1.0;   // Stärke des mitgemalten Schattens
uniform float wet = 0.0;
// Farbflächen (rot = Dach, grün = Putz) und die gewählten Farben; Alpha 0 = unverändert
uniform sampler2D mask : hint_default_black, filter_linear_mipmap;
uniform vec4 roof = vec4(0.0);
uniform vec4 wall = vec4(0.0);

// Aquädukt: Das Wasser in der Rinne fließt. Alle Längen in Feldern, Richtungen wie im Bild: +x, +y, -x, -y.
uniform bool flowing = false;
instance uniform vec4 current = vec4(1.0);   // je Richtung -1: hier kommt das Wasser an, 1: hier läuft es ab
instance uniform float way = 0.0;            // Weg des Wassers bis zur Feldmitte; so läuft das Muster über Feldgrenzen weiter
varying vec2 channel_at;                     // Ort in der Rinne, von der Feldmitte aus
const float SORT = 17.0;                     // ObjectLayer.AQUEDUCT_SORT
const float WATER_Z = 46.8;                  // Höhe des Wasserspiegels in Pixeln (TOP in waterworks.py)

// Schöpfwerk, Quellfassung, Nymphäum: Becken kräuseln sich, Wasserstrahlen fallen
uniform bool pools = false;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float ripple(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 stream(vec3 c) {
	float water = smoothstep(0.06, 0.18, c.b - c.r);
	bool along_x = abs(channel_at.x) > abs(channel_at.y);
	float s = along_x ? channel_at.x : channel_at.y;
	float side = along_x ? channel_at.y : channel_at.x;
	float dir = along_x ? (s > 0.0 ? current.x : current.z) : (s > 0.0 ? current.y : current.w);
	float at = way + dir * abs(s) - mod(TIME, 900.0) * 0.8;
	float broad = ripple(vec2(at * 5.0, side * 16.0 + 40.0));
	float fine = ripple(vec2(at * 11.0, side * 34.0 + 80.0));
	float glint = smoothstep(0.60, 0.92, broad * 0.55 + fine * 0.5);
	return mix(c, c * (0.80 + 0.36 * broad) + vec3(0.30, 0.34, 0.34) * glint, water);
}

#ifdef RELIT
#include "res://src/view/relight.gdshaderinc"
uniform sampler2D light_map : filter_linear, repeat_disable;
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float map_size = 128.0;
uniform float rise = 11.0;
uniform int view_turn = 0;
uniform vec3 to_sun = vec3(-0.49, 0.09, 0.87);
varying flat float shape_pass;
varying flat float ground;
instance uniform float foot_at = 0.0;   // Fußpunkt unter der Sortierposition des Knotens, siehe object_layer.gd
uniform float grow = 1.0;               // Figuren sind kleiner gezeichnet, als sie gebaut wurden
varying float tilt;             // geneigte Leitung am Hang: so viel höher liegt der Boden hier als in der Feldmitte
varying float over_foot;        // Höhe über dem Fußpunkt, für Bilder ohne Formbild

// Gespiegelte Figuren (flip_h): Dann zeigt auch die Flächenrichtung zur anderen Seite.
vec4 mirrored(vec4 form, float step_x) {
	return step_x < 0.0 ? vec4(1.0 - form.r, form.gba) : form;
}

// Form statt Farbe; size: Vergrößerung gegenüber dem Bild. Ohne Formbild steht das Bild wie ein Schild auf dem Boden.
vec4 shape_of(vec3 g, float size) {
	bool none = g.b > 0.99 && abs(g.r - 0.5) + abs(g.g - 0.5) < 0.02;
	return none ? pack_shape(vec2(-0.05, 0.25), ground + tilt + max(over_foot, 0.0), K_THIN) : pack_shape(g.rg * 2.0 - 1.0, ground + tilt + g.b * 255.0 * size, K_SOLID);
}
#endif

// px: Ort auf dem Bild in Spielpixeln. Hellblaues ist fallendes Wasser (water_jet in lib.py), dunkleres Blau ein Becken.
vec3 basin(vec3 c, vec2 px) {
	float water = smoothstep(0.06, 0.18, c.b - c.r);
	float falling = smoothstep(0.62, 0.74, dot(c, vec3(0.3, 0.55, 0.15)));
	float t = mod(TIME, 900.0);
	vec2 p = vec2(px.y / 16.0 + px.x / 32.0, px.y / 16.0 - px.x / 32.0) * 0.5 + 60.0;
	float a = ripple(p * 9.0 + vec2(t * 1.1, t * 0.4));
	float b = ripple(p.yx * 13.0 + vec2(-t * 0.7, t * 1.3) + 31.0);
	float glint = smoothstep(0.56, 0.80, a * 0.55 + b * 0.45);
	vec3 still = c * (0.84 + 0.28 * a) + vec3(0.16, 0.19, 0.19) * glint;
	float drop = ripple(vec2(px.x * 0.9 + 200.0, px.y * 0.30 - t * 9.0 + 9000.0));
	vec3 fall = c * (0.72 + 0.46 * drop) + 0.12 * smoothstep(0.6, 0.9, drop);
	return mix(c, mix(still, fall, falling), water);
}

void vertex() {
	if (flowing) {
		// Bildpunkt auf Höhe des Wasserspiegels zurück in Feldkoordinaten rechnen
		vec2 p = VERTEX * MODEL_MATRIX[1].y + vec2(0.0, SORT + WATER_Z);
		channel_at = vec2(p.y / 16.0 + p.x / 32.0, p.y / 16.0 - p.x / 32.0) * 0.5 - 0.5;
	}
#ifdef RELIT
	shape_pass = is_shape_pass(CANVAS_MATRIX) ? 1.0 : 0.0;
	tilt = flowing ? -MODEL_MATRIX[0].y * VERTEX.x : 0.0;
	if (shape_pass > 0.5) {
		vec2 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy + vec2(0.0, foot_at);
		ground = ground_under(height_map, foot, map_size, view_turn, rise, 0.0, 14);
		over_foot = foot.y - (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
	}
#endif
}

// Farbton austauschen, Licht und Zeichnung des Bildes behalten
vec3 repaint(vec3 c, vec3 to, float mean) {
	float l = dot(c, vec3(0.3, 0.55, 0.15)) / mean;
	vec3 o = mix(to * l, vec3(l * dot(to, vec3(0.3, 0.55, 0.15))), 0.10 + smoothstep(1.0, 2.0, l) * 0.35);
	vec3 over = max(o - 0.62, 0.0);      // helle Stellen weich begrenzen, damit die Zeichnung bleibt
	return min(o, 0.62) + over / (1.0 + over * 2.2);
}

void fragment() {
#ifdef RELIT
	if (shape_pass > 0.5) {
		if (COLOR.a < 0.5 || max(COLOR.r, max(COLOR.g, COLOR.b)) < 0.03 && COLOR.a < 0.985) {
			discard;
		}
		COLOR = shape_of(mirrored(textureLod(NORMAL_TEXTURE, UV, 0.0), dFdx(UV.x)).rgb, grow);
	} else {
#endif
	if (flowing) {
		COLOR.rgb = stream(COLOR.rgb);
	}
	if (pools) {
		COLOR.rgb = basin(COLOR.rgb, UV / TEXTURE_PIXEL_SIZE / 3.0);
	}
	if (roof.a + wall.a > 0.0) {
		vec2 m = texture(mask, UV).rg;
		COLOR.rgb = mix(COLOR.rgb, repaint(COLOR.rgb, roof.rgb, 0.45), roof.a * m.r);
		COLOR.rgb = mix(COLOR.rgb, repaint(COLOR.rgb, wall.rgb, 0.64), wall.a * m.g);
	}
	float shadow = (1.0 - step(0.985, COLOR.a)) * (1.0 - smoothstep(0.03, 0.09, max(COLOR.r, max(COLOR.g, COLOR.b))));
	COLOR.a *= mix(1.0, painted, shadow);
	float l = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
	COLOR.rgb *= 1.0 - wet * (0.20 - 0.10 * smoothstep(0.55, 0.9, l));
#ifdef RELIT
		vec4 form = mirrored(texture(NORMAL_TEXTURE, UV), dFdx(UV.x));
		float metal = metal_at(COLOR.rgb, form.a, texture(NORMAL_TEXTURE, UV, 1.5).a);
		vec3 plain = lit(light_map, SCREEN_UV, COLOR.rgb, form);
		COLOR.rgb = metal > 0.01 ? mix(plain, lit_metal(light_map, SCREEN_UV, COLOR.rgb, form, to_sun), metal) : plain;
	}
#endif
}
