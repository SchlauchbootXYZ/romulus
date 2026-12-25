shader_type canvas_item;
// Grafikstufen: TerrainLayer setzt hier „#define THRIFT 1“ (Mittel) oder „2“ (Niedrig) ein, ohne Angabe gilt Hoch.
#ifndef THRIFT
#define THRIFT 0
#endif
#ifdef RELIT
render_mode unshaded;
#include "res://src/view/relight.gdshaderinc"
uniform sampler2D light_map : filter_linear, repeat_disable;
varying flat float shape_pass;
// Form der Böden aus tools/art/ground.py --hd: Flächenrichtung im Bild (RG) und offener Himmel (B)
uniform sampler2DArray ground_form : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun = vec3(-0.49, 0.09, 0.87);
uniform vec3 sun_color = vec3(3.3, 2.85, 2.2);
uniform vec3 sky_color = vec3(0.58, 0.69, 0.92);
const vec3 EVEN = vec3(0.5, 0.933, 0.88);       // ebene Fläche unter freiem Himmel
#define FORM(w) form = mix(form, soil_form, w)
#define SMOOTH(w) form = mix(form, EVEN, w)
#else
#define FORM(w)
#define SMOOTH(w)
#endif
// Boden der Stadtkarte: Übergänge zwischen Geländetypen, animiertes Wasser, Straßen, Overlays.
// map_data: R = Geländetyp + 16 × Pflastermuster (Decor.PAVINGS, 8 = Stützmauer), G = Fruchtbarkeit,
// B = Belegung (1 Straße, 2 Platz, 3 Feldweg, 4 bebaut, 5 Grünanlage, 6 Wasserbecken, +8 = Kanal unter dem Weg), A = Overlay (0 = keins)

uniform sampler2D map_data : filter_nearest, repeat_disable;
// Gerenderte Böden (tools/art/ground.py). Sie sind an den Bildschirm gebunden, nicht an die Karte: Halme stehen
// und Schatten fallen so in jeder Blickrichtung richtig. Alpha = Höhe, beim Pflaster ein Zufallswert je Stein.
uniform sampler2DArray ground : filter_linear_mipmap, repeat_enable;
uniform int view_turn = 0;
// > 0, wo auf dem Feld oder ringsum ein Weg, ein Haus, ein Becken oder Pflaster liegt; anderswo entfällt der ganze Teil
uniform sampler2D near_map : filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Weich interpolierte Gewichtsfelder (4-fache Auflösung):
// mask_a: R Wasser, G Wassertiefe nach Uferabstand, B Sand, A Wald
// mask_c: offenes Wasser (Meer, See) im Gegensatz zu Flüssen
// mask_b: R Fels (alle), G trockene Erde, B Fruchtbarkeit, A Felsfärbung (0.5 neutral, <0.5 Erz, >0.5 Marmor)
uniform sampler2D mask_a : filter_linear, repeat_disable;
uniform sampler2D mask_b : filter_linear, repeat_disable;
uniform sampler2D mask_c : filter_linear, repeat_disable;
// Wellen, Schaum und Lichtnetze (tools/art/water.py); flow_map: RG Strömung (0,5 = still), B Tempo
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform sampler2D trail_map : filter_linear, repeat_disable;   // Trampelpfade quer über die Wiesen
uniform float wet = 0.0;       // nasse Wege und Pfützen nach Regen
uniform float rain = 0.0;      // fallende Tropfen
uniform float map_size = 128.0;
uniform bool show_grid = false;
uniform int overlay_mode = 0;
// Einzugsgebiet des ausgewählten Gebäudes: 0 aus, 1 Dienst, 2 verschönert, 3 stört
uniform sampler2D reach_map : filter_nearest, repeat_disable;
uniform int reach_mode = 0;
uniform vec3 season_tint = vec3(1.0);   // Farbton und Sättigung des Bewuchses je Jahreszeit
uniform float season_sat = 1.0;
uniform float water_time_scale = 1.0;
uniform vec4 border_color : source_color = vec4(0.07, 0.055, 0.045, 1.0);

uniform sampler2D height_map : filter_linear, repeat_disable;   // Höhe je Feldecke in Einheiten
uniform sampler2D soft_map : filter_linear, repeat_disable;     // dieselbe Höhe, geglättet für das Licht; ohne Faktor 1/255
uniform float rise = 2.75;                                      // Pixel je Einheit
const float UNIT = 4.0;                                         // Einheiten je Schritt, wie Relief.UNIT

varying vec2 world_pos;        // Lage auf dem flachen Raster, ohne Geländehöhe
varying vec2 incline;           // Anstieg in Blickrichtung x und y, Pixel je Feld
varying float hollow;          // > 0 in Mulden und am Hangfuß, < 0 auf Kuppen, in Schritten

const float L_GRASS = 0.0;
const float L_MEADOW = 1.0;
const float L_FOREST = 2.0;
const float L_ROCK = 3.0;
const float L_SAND = 4.0;
const float L_DRY = 5.0;
const float L_BED = 6.0;
const float L_EARTH = 7.0;
const float L_PAVING = 8.0;
const vec2 GROUND_PERIOD = vec2(512.0, 256.0);

const float T_GRASS = 0.0;
const float T_MEADOW = 1.0;
const float T_FOREST = 2.0;
const float T_ROCK = 3.0;
const float T_ORE = 4.0;
const float T_MARBLE = 5.0;
const float T_SAND = 6.0;
const float T_DRY = 7.0;
const float T_SHALLOW = 8.0;
const float T_DEEP = 9.0;

float reach_at(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size) || c.y >= int(map_size)) {
		return 0.0;
	}
	return texelFetch(reach_map, c, 0).r;
}

// flache Bildschirmlage -> Feldkoordinate
vec2 to_tile(vec2 w) {
	float a = w.x / 32.0;
	float b = w.y / 16.0;
	vec2 v = vec2((a + b) * 0.5, (b - a) * 0.5);
	if (view_turn == 1) {
		return vec2(map_size - v.y, v.x);
	} else if (view_turn == 2) {
		return map_size - v;
	} else if (view_turn == 3) {
		return vec2(v.y, map_size - v.x);
	}
	return v;
}

float height_at(sampler2D heights, float scale, vec2 w) {
	vec2 t = to_tile(w);
	vec2 c = clamp(t, vec2(0.0), vec2(map_size));
	float out_d = length(t - c);
	if (out_d < 0.01) {
		return textureLod(heights, (c + 0.5) / (map_size + 1.0), 0.0).r * scale;
	}
	// Jenseits der Karte wird das Randprofil mit dem Abstand immer weicher und läuft flach aus.
	// Starr verlängert würfe es harte Licht- und Schattenkeile bis in den Dunst.
	float sum = 0.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 q = clamp(c + vec2(float(i), float(j)) * out_d * 0.45, vec2(0.0), vec2(map_size));
			sum += textureLod(heights, (q + 0.5) / (map_size + 1.0), 0.0).r;
		}
	}
	return sum / 25.0 * scale * smoothstep(20.0, 0.0, out_d);
}

void vertex() {
#ifdef RELIT
	shape_pass = is_shape_pass(CANVAS_MATRIX) ? 1.0 : 0.0;
#endif
	world_pos = VERTEX;
	// Mittel über zwei Felder, damit Hangkanten weich ausleuchten
	const vec2 X = vec2(32.0, 16.0);
	const vec2 Y = vec2(-32.0, 16.0);
	float east = height_at(soft_map, rise, VERTEX + X);
	float west = height_at(soft_map, rise, VERTEX - X);
	float south = height_at(soft_map, rise, VERTEX + Y);
	float north = height_at(soft_map, rise, VERTEX - Y);
	incline = vec2(east - west, south - north) * 0.5;
	hollow = ((east + west + south + north) * 0.25 - height_at(soft_map, rise, VERTEX)) / (rise * UNIT);
	VERTEX.y -= height_at(height_map, 255.0 * rise, VERTEX);
}

vec4 fetch(ivec2 c) {
	ivec2 cc = clamp(c, ivec2(0), ivec2(int(map_size) - 1));
	return texelFetch(map_data, cc, 0);
}

float ttype(vec4 d) {
	return mod(floor(d.r * 255.0 + 0.5), 16.0);
}

float pattern(vec4 d) {
	return floor((d.r * 255.0 + 0.5) / 16.0);
}

bool is_water(float t) {
	return t >= T_SHALLOW;
}

float use_of(vec4 d) {
	float f = floor(d.b * 255.0 + 0.5);
	return f > 8.0 ? f - 8.0 : f;
}

float flag(ivec2 c) {
	return use_of(fetch(c));
}

bool is_pool(ivec2 c) {
	float f = floor(fetch(c).b * 255.0 + 0.5);
	return f == 6.0 || f > 8.0;
}

bool is_way(float f) {
	return f >= 1.0 && f <= 3.0;
}

// Wiese, Wald oder Garten: hierhin franst der Straßenrand aus
bool is_open(float f) {
	return f == 0.0 || f == 5.0;
}

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

// Abstand vom Punkt l (0..1 im Feld) zum Nachbarfeld mit Versatz o
float cell_dist(vec2 l, vec2 o) {
	return length(max(abs(l - 0.5 - o) - 0.5, 0.0));
}

// Wie weit das Wasser hier höchstens steigt (Maßstab von mask_a.r, Uferlinie bei 0,5). Vor Gebäuden, Gärten und Wegen am
// Wasser weicht es zurück und lässt einen unregelmäßigen Uferstreifen frei, statt an der Kante des Feldes zu enden.
// Was selbst im Wasser steht, Kais und Brücken, verdrängt nichts.
float shore_limit(vec2 p) {
	ivec2 cell = ivec2(floor(p));
	if (min(p.x, p.y) < 0.0 || max(p.x, p.y) >= map_size || texelFetch(near_map, cell, 0).r == 0.0) {
		return 2.0;
	}
	vec2 l = fract(p);
	float gap = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec4 c = fetch(cell + ivec2(i, j));
			float f = use_of(c);
			if (f > 0.0 && f != 6.0 && !is_water(ttype(c))) {
				gap = min(gap, cell_dist(l, vec2(float(i), float(j))));
			}
		}
	}
	float wander = (texture(noise_tex, p * 0.13).b - 0.5) * 0.42 + (texture(noise_tex, p * 0.41).g - 0.5) * 0.16;
	return gap >= 1.0 ? 2.0 : 0.5 + (gap - 0.25 - wander * (1.0 - gap)) * 1.15 + 2.0 * smoothstep(0.7, 1.0, gap);
}

bool is_plaza(ivec2 c) {
	return flag(c) == 2.0;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Bodentextur ohne sichtbare Wiederholung: zwei versetzte Ausschnitte, gewählt durch weiches Rauschen k
vec4 soil_at(float layer, vec2 uv, vec2 dx, vec2 dy, float k, inout vec3 soil_form) {
	float l = k * 9.0 + layer * 2.3;
	float i = floor(l);
	float f = l - i;
#if THRIFT > 0
	return textureGrad(ground, vec3(uv + sin(vec2(3.0, 7.0) * (f < 0.5 ? i : i + 1.0)) * 0.5, layer), dx, dy);
#else
	vec3 u = vec3(uv + sin(vec2(3.0, 7.0) * i) * 0.5, layer);
	vec3 w = vec3(uv + sin(vec2(3.0, 7.0) * (i + 1.0)) * 0.5, layer);
	vec4 a = f < 0.68 ? textureGrad(ground, u, dx, dy) : vec4(0.0);
	vec4 b = vec4(0.0);
	float t = 0.0;
	if (f > 0.32) {
		// nur im schmalen Übergang sind beide Ausschnitte nötig; der Boden ist der teuerste Teil des Bildes
		b = textureGrad(ground, w, dx, dy);
		t = f >= 0.68 ? 1.0 : smoothstep(0.41, 0.59, f + clamp((b.a - a.a) * 0.35, -0.09, 0.09));
	}
#ifdef RELIT
	soil_form = textureGrad(ground_form, t < 0.5 ? u : w, dx, dy).rgb;
#endif
	return mix(a, b, t);
#endif
}

// Überblenden nach Höhe: w = Gewicht der neuen Schicht, h = ihre Höhe. Unter FAINT bleibt nichts von ihr sichtbar.
const float FAINT = 0.105;
float over(float w, float h) {
	return smoothstep(0.38, 0.62, w + (h - 0.5) * 0.55);
}

// Platz: Travertinplatten mit Einlagen auf jeder zweiten Feldecke im Inneren; border = Abstand zum Platzrand
vec3 plaza_slabs(vec2 p, float border, float medal, float weather) {
	vec2 sp = p * 3.0;
	vec2 cell = floor(sp);
	vec2 fr = fract(sp);
	float h = hash12(cell);
	vec3 col = mix(vec3(0.74, 0.65, 0.51), vec3(0.87, 0.79, 0.65), h);
	float seam = min(min(fr.x, 1.0 - fr.x), min(fr.y, 1.0 - fr.y));
	// Einlage aus rotem Stein in hellem Rahmen (medal = Abstand zur Einlagenmitte)
	col = mix(col, vec3(0.90, 0.85, 0.75), smoothstep(0.345, 0.335, medal));
	col = mix(col, mix(vec3(0.62, 0.35, 0.25), vec3(0.70, 0.43, 0.31), h), smoothstep(0.255, 0.245, medal));
	col = mix(col, vec3(0.88, 0.81, 0.68), smoothstep(0.105, 0.095, medal));
	seam = mix(seam, 1.0, step(medal, 0.33));
	seam = min(seam, min(abs(medal - 0.34), min(abs(medal - 0.25), abs(medal - 0.10))) * 3.0);
	// umlaufendes Band am Platzrand
	float band = smoothstep(0.17, 0.16, border) * smoothstep(0.05, 0.06, border);
	col = mix(col, vec3(0.66, 0.42, 0.30) * (0.9 + 0.2 * h), band);
	seam = min(seam, min(abs(border - 0.165), abs(border - 0.055)) * 3.0);
	// Poren, Adern und feine Risse im Travertin; jede Platte zeigt einen anderen Ausschnitt
	vec2 q = p + hash22(cell) * 9.0;
	float grain = texture(noise_tex, q * vec2(2.6, 0.9)).r;
	float pores = texture(noise_tex, q * 4.3).g;
	float crack = abs(texture(noise_tex, q * 0.55).b - 0.5);
	col *= 0.86 + 0.26 * grain;
	col *= 1.0 - 0.28 * smoothstep(0.66, 0.78, pores);
	col *= 1.0 - 0.35 * smoothstep(0.008, 0.0, crack) * step(0.55, h);
	col *= mix(0.50, 1.0, smoothstep(0.0, 0.055, seam)) + 0.10 * smoothstep(0.05, 0.08, seam) * smoothstep(0.15, 0.08, seam);
	col *= 0.80 + 0.36 * weather;
	return col;
}

// Richtung in Blickkoordinaten -> Kartenkoordinaten
vec2 view_dir(vec2 d) {
	return view_turn == 1 ? vec2(-d.y, d.x) : (view_turn == 2 ? -d : (view_turn == 3 ? vec2(d.y, -d.x) : d));
}

// Höhe in Schritten an einer Feldkoordinate
float steps_at(vec2 p) {
	// selbst gemittelt: gefilterte 8-Bit-Texturen liefern manche Grafikkarten nur in ganzen Stufen
	vec2 q = clamp(p, vec2(0.0), vec2(map_size - 0.001));
	ivec2 c = ivec2(floor(q));
	vec2 f = q - floor(q);
	float a = mix(texelFetch(height_map, c, 0).r, texelFetch(height_map, c + ivec2(1, 0), 0).r, f.x);
	float b = mix(texelFetch(height_map, c + ivec2(0, 1), 0).r, texelFetch(height_map, c + ivec2(1, 1), 0).r, f.x);
	return mix(a, b, f.y) * 255.0 / UNIT;
}

float line_aa(float d, float w) {
	float a = fwidth(d) + 1e-5;
	return 1.0 - smoothstep(w - a, w + a, abs(d));
}

// Marmorplatten: heller und graugrüner Stein im Wechsel, runde Einlagen an jeder zweiten Feldecke
vec3 marble_slabs(vec2 p, float border, float weather) {
	vec2 q = p * 2.0;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float h = hash12(cell);
	bool dark = mod(cell.x + cell.y, 2.0) > 0.5;
	float vein = abs(texture(noise_tex, p * 0.42 + hash22(cell) * 5.0).b - 0.5);
	float cloud = texture(noise_tex, p * 0.9 + hash22(cell) * 3.0).r;
	vec3 col = dark ? mix(vec3(0.40, 0.46, 0.44), vec3(0.53, 0.58, 0.55), cloud) : mix(vec3(0.80, 0.78, 0.73), vec3(0.95, 0.93, 0.89), cloud);
	col = mix(col, dark ? vec3(0.76, 0.78, 0.74) : vec3(0.58, 0.57, 0.56), 0.55 * smoothstep(0.028, 0.0, vein));
	float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	vec2 k = floor(p + 0.5);
	if (mod(k.x + k.y, 2.0) < 0.5 && border > 0.40) {
		float r = length(p - k);
		float porphyry = 0.85 + 0.3 * texture(noise_tex, p * 3.1).g;
		col = mix(col, vec3(0.90, 0.87, 0.80), smoothstep(0.365, 0.355, r));
		col = mix(col, vec3(0.50, 0.24, 0.22) * porphyry, smoothstep(0.315, 0.305, r));
		col = mix(col, vec3(0.86, 0.75, 0.50), smoothstep(0.175, 0.165, r));
		col = mix(col, vec3(0.25, 0.38, 0.32) * porphyry, smoothstep(0.135, 0.125, r));
		seam = r < 0.36 ? min(abs(r - 0.31), min(abs(r - 0.17), abs(r - 0.36))) : seam;
	}
	float band = smoothstep(0.15, 0.14, border);
	col = mix(col, vec3(0.50, 0.24, 0.22) * (0.85 + 0.3 * cloud), band * smoothstep(0.05, 0.06, border));
	col = mix(col, vec3(0.88, 0.85, 0.78), smoothstep(0.05, 0.04, border));
	col *= mix(0.62, 1.0, smoothstep(0.0, 0.030, seam));
	return col * (0.88 + 0.20 * weather);
}

// Ziegel im Fischgrätverband (Opus spicatum)
vec3 brick_bond(vec2 p, float border, float weather) {
	vec2 q = p * 8.0;
	vec2 c = floor(q);
	vec2 f = fract(q);
	// je Viererzug liegen zwei Zellen quer und zwei längs; versetzt ergibt das die Gräten
	float m = mod(c.x + c.y, 4.0);
	float d = mod(c.x - c.y, 4.0);
	vec2 id = c;
	vec2 l = f;
	bool along = d < 2.0;
	if (along) {
		bool second = mod(d, 2.0) > 0.5;
		id = second ? c - vec2(1.0, 0.0) : c;
		l = vec2((second ? 1.0 : 0.0) + f.x, f.y);
	} else {
		bool second = mod(d, 2.0) < 0.5;
		id = second ? c - vec2(0.0, 1.0) : c;
		l = vec2((second ? 1.0 : 0.0) + f.y, f.x);
	}
	float seam = min(min(l.x, 2.0 - l.x), min(l.y, 1.0 - l.y));
	float h = hash12(id + (along ? 0.0 : 71.0));
	vec3 col = mix(vec3(0.56, 0.30, 0.20), vec3(0.78, 0.50, 0.34), h);
	col *= 0.84 + 0.32 * texture(noise_tex, p * 2.2 + h).r;
	col = mix(vec3(0.52, 0.45, 0.35), col, smoothstep(0.03, 0.14, seam));
	col *= 1.0 + 0.10 * smoothstep(0.25, 0.10, l.y) - 0.10 * smoothstep(0.75, 0.90, l.y);
	float curb = smoothstep(0.125, 0.115, border);
	col = mix(col, vec3(0.78, 0.70, 0.56) * (0.85 + 0.3 * texture(noise_tex, p * 1.7).r), curb);
	col *= 1.0 - 0.4 * line_aa(border - 0.12, 0.008);
	return col * (0.84 + 0.30 * weather);
}

// Mosaik: Steinchen in Reihen; Wellenband am Rand, Rosetten und Rauten in der Fläche
vec3 mosaic(vec2 p, float border, vec2 along, float weather) {
	const float N = 22.0;
	vec2 c = floor(p * N);
	vec2 f = fract(p * N);
	vec2 s = (c + 0.5) / N;          // Mitte des Steinchens bestimmt die Farbe
	float h = hash12(c);
	vec3 white = vec3(0.90, 0.86, 0.76);
	vec3 black = vec3(0.17, 0.17, 0.20);
	vec3 red = vec3(0.62, 0.26, 0.18);
	vec3 gold = vec3(0.80, 0.61, 0.28);
	vec3 blue = vec3(0.24, 0.41, 0.50);
	vec3 col = white;
	vec2 k = floor(s * 0.5) * 2.0 + 1.0;      // Rosette je 2 × 2 Felder
	vec2 v = s - k;
	float r = length(v);
	float a = atan(v.y, v.x);
	float petal = 0.44 * abs(cos(a * 4.0)) + 0.16;
	float diamond = abs(v.x) + abs(v.y);
	if (diamond > 1.42) col = mod(floor((diamond - 1.42) * 9.0), 2.0) < 0.5 ? blue : white;
	if (abs(diamond - 1.40) < 0.035 || abs(r - 0.80) < 0.028) col = black;
	if (r < 0.76 && r > 0.68) col = gold;
	if (r < petal) col = red;
	if (r < petal * 0.62) col = gold;
	if (r < 0.13) col = black;
	// laufender Hund: Wellen am Rand
	if (border < 0.30) {
		float u = fract(dot(s, along) * 3.0);
		float wave = 0.15 + 0.065 * sin(u * 6.2832) + 0.03 * sin(u * 12.566 + 1.0);
		col = border < 0.045 ? black : (border < 0.075 ? white : (border > 0.255 ? black : (border < wave ? black : white)));
	}
	col *= 0.84 + 0.30 * h;
	col *= mix(vec3(1.0), vec3(1.05, 0.99, 0.90), hash12(c + 9.0));
	float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float far = clamp(fwidth(p.x) * N, 0.0, 1.0);
	col = mix(mix(vec3(0.55, 0.50, 0.42), col, smoothstep(0.0, 0.14, seam)), col * 0.93, far);
	return col * (0.86 + 0.26 * weather);
}

vec3 gravel(vec2 p, float border, float weather) {
	float a = texture(noise_tex, p * 3.3).r;
	float b = texture(noise_tex, p * 5.9 + 0.3).g;
	float grit = hash12(floor(p * 46.0));
	vec3 col = mix(vec3(0.66, 0.59, 0.46), vec3(0.86, 0.80, 0.67), 0.5 * a + 0.5 * b);
	col *= 0.86 + 0.26 * grit;
	col *= 0.90 + 0.18 * weather;
	// geharkte Bahnen
	col *= 1.0 + 0.035 * sin((p.x + p.y + 0.4 * texture(noise_tex, p * 0.2).r) * 60.0);
	float edge = smoothstep(0.075, 0.065, border);
	vec3 curb = vec3(0.63, 0.57, 0.47) * (0.8 + 0.4 * hash12(floor(p * 5.0)));
	col = mix(col, curb, edge);
	return col * (1.0 - 0.35 * line_aa(border - 0.07, 0.008));
}

// Gartenplatten: unregelmäßige Steine, dazwischen und an den Rändern bleibt die Wiese stehen; a = Deckung
vec4 flagstones(vec2 p, float border, float weather) {
	vec2 q = p * 3.6;
	vec2 c = floor(q);
	float near = 9.0;
	float next = 9.0;
	vec2 id = c;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 k = c + vec2(float(i), float(j));
			float d = distance(q, k + 0.18 + 0.64 * hash22(k));
			if (d < near) {
				next = near;
				near = d;
				id = k;
			} else {
				next = min(next, d);
			}
		}
	}
	float h = hash12(id);
	float gap = next - near;
	vec3 col = mix(vec3(0.60, 0.55, 0.46), vec3(0.83, 0.77, 0.66), h);
	col *= 0.82 + 0.34 * texture(noise_tex, p * 2.1 + h * 5.0).r;
	col *= 1.0 - 0.22 * smoothstep(0.62, 0.78, texture(noise_tex, p * 4.0 + h).g);
	col *= mix(0.62, 1.0, smoothstep(0.10, 0.26, gap)) * (0.86 + 0.26 * weather);
	// ganze Steine fehlen am Rand, nie halbe
	float laid = step(h * 0.30, border + 0.10 - near * 0.12);
	return vec4(col, laid * smoothstep(0.085, 0.15, gap + (weather - 0.5) * 0.05));
}

// Schuppenpflaster: kleine Steine in versetzten Bögen, die obere Reihe deckt die untere
vec3 fans(vec2 p, float border, float weather) {
	vec2 q = p * 2.0;
	float row = floor(q.y * 2.0) + 1.0;
	vec2 foot = vec2(0.0);
	float r = 0.0;
	for (int k = 0; k < 3; k++) {
		float shift = mod(row, 2.0) * 0.5;
		foot = vec2(floor(q.x - shift + 0.5) + shift, row * 0.5);
		r = distance(q, foot);
		if (r <= 0.5) {
			break;
		}
		row -= 1.0;
	}
	float ring = floor(r * 11.0);
	float around = atan(q.x - foot.x, foot.y - q.y) * max(ring, 1.0) * 1.35;
	float h = hash12(foot * 7.0 + vec2(ring, floor(around)));
	float seam = min(min(fract(r * 11.0), 1.0 - fract(r * 11.0)), min(fract(around), 1.0 - fract(around)));
	float fine = clamp(fwidth(q.x) * 9.0, 0.0, 1.0);
	vec3 col = mix(vec3(0.50, 0.45, 0.39), vec3(0.76, 0.69, 0.58), h);
	// der Saum jeder Schuppe ist rötlich, von Schuppe zu Schuppe verschieden stark; manche Steine sind Basalt
	float patchy = texture(noise_tex, foot * 0.045).r;
	col = mix(col, vec3(0.46, 0.46, 0.48) * (0.8 + 0.5 * h), step(0.72, hash12(foot * 3.0 + vec2(floor(around), ring * 5.0))) * 0.7);
	col = mix(col, vec3(0.60, 0.43, 0.35) * (0.8 + 0.4 * h), step(4.0, ring) * (0.20 + 0.55 * smoothstep(0.40, 0.62, patchy)));
	col *= mix(mix(0.58, 1.0, smoothstep(0.02, 0.22, seam)), 0.90, fine);
	col *= 0.82 + 0.36 * texture(noise_tex, p * 0.23).b;
	col *= 0.86 + 0.26 * texture(noise_tex, p * 2.6).r;
	float curb = smoothstep(0.115, 0.105, border);
	col = mix(col, vec3(0.80, 0.73, 0.60) * (0.8 + 0.3 * hash12(floor(p * 4.0))), curb);
	col *= 1.0 - 0.4 * line_aa(border - 0.11, 0.008);
	return col * (0.84 + 0.30 * weather);
}

// Stufen folgen den Höhenlinien, darum passen sie sich jedem Hang und jeder Ecke an
vec3 stairs(vec2 p, vec2 lean, float border, float weather) {
	float s = steps_at(p) * 4.0;
	float w = clamp(fwidth(s), 0.001, 0.5);
	float f = fract(s);
	vec2 g = vec2(steps_at(p + vec2(0.05, 0.0)) - steps_at(p - vec2(0.05, 0.0)), steps_at(p + vec2(0.0, 0.05)) - steps_at(p - vec2(0.0, 0.05)));
	vec2 side = abs(g.x) > abs(g.y) ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	float row = floor(s);
	float u = dot(p, side) * 1.7 + row * 0.37;
	float h = hash12(vec2(floor(u), row));
	vec3 col = mix(vec3(0.72, 0.64, 0.51), vec3(0.88, 0.81, 0.68), h);
	col *= 0.88 + 0.24 * texture(noise_tex, p * 2.3 + h).r;
	float joint = min(fract(u), 1.0 - fract(u));
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.03, joint));
	// Setzstufe im Schatten, Trittkante im Licht
	float faces = clamp(0.62 + 0.55 * sign(lean.x + lean.y) * -0.5, 0.35, 1.0);
	float riser = smoothstep(0.0, w, f) * (1.0 - smoothstep(0.30, 0.30 + w, f));
	col *= 1.0 - 0.46 * riser * faces;
	col *= 1.0 + 0.20 * smoothstep(0.80 - w, 0.92, f);
	// Wangen aus hellem Stein
	float cheek = smoothstep(0.085, 0.075, border);
	col = mix(col, vec3(0.86, 0.79, 0.66) * (0.9 + 0.2 * texture(noise_tex, p * 1.4).g), cheek);
	col *= 1.0 - 0.4 * line_aa(border - 0.08, 0.008);
	return col * (0.88 + 0.22 * weather);
}

// Unregelmäßiges Korn ohne sichtbare Wiederholung
float blades(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Stützmauer am Rand einer Terrasse: Quaderlagen auf dem Hang, oben eine helle Abdeckung
vec3 retaining(vec2 p, float weather, vec3 grass) {
	ivec2 c = ivec2(floor(p));
	float top = max(max(texelFetch(height_map, c, 0).r, texelFetch(height_map, c + ivec2(1, 0), 0).r),
			max(texelFetch(height_map, c + ivec2(0, 1), 0).r, texelFetch(height_map, c + ivec2(1, 1), 0).r)) * 255.0 / UNIT;
	float s = steps_at(p) - top - 0.0005;    // die Oberkante des Feldes ist die Terrassenkante
	vec2 g = vec2(steps_at(p + vec2(0.05, 0.0)) - steps_at(p - vec2(0.05, 0.0)), steps_at(p + vec2(0.0, 0.05)) - steps_at(p - vec2(0.0, 0.05)));
	vec2 side = abs(g.x) > abs(g.y) ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	float up = fract(s);                 // 0 = Fuß des Hangs, 1 = Terrassenkante
	const float FOOT = 0.42;
	float v = (up - FOOT) / (0.90 - FOOT) * 3.0;
	float row = floor(v) + floor(s) * 3.0;
	float u = dot(p, side) * 3.4 + mod(row, 2.0) * 0.5;
	float h = hash12(vec2(floor(u), row));
	vec3 col = mix(vec3(0.50, 0.44, 0.35), vec3(0.74, 0.67, 0.54), h);
	col *= 0.80 + 0.36 * texture(noise_tex, p * 1.9 + h * 3.0).r;
	float seam = min(min(fract(u), 1.0 - fract(u)) / 3.4, min(fract(v), 1.0 - fract(v)) / 6.0);
	col *= mix(0.45, 1.0, smoothstep(0.0, 0.022, seam));
	col *= 0.66 + 0.40 * smoothstep(FOOT, 0.9, up);
	float moss = texture(noise_tex, p * 0.6).b;
	col = mix(col, grass * 0.7, 0.6 * smoothstep(0.62, 0.78, moss + 0.15 * (1.0 - up)));
	// Abdeckplatten
	float cu = fract(dot(p, side) * 1.7);
	vec3 cap = vec3(0.88, 0.81, 0.68) * (0.86 + 0.24 * texture(noise_tex, p * 1.5).g) * mix(0.72, 1.0, smoothstep(0.0, 0.03, min(cu, 1.0 - cu)));
	col = mix(col, cap, smoothstep(0.86, 0.88, up));
	col *= 1.0 - 0.45 * line_aa(up - 0.86, 0.012);
	// davor eine Böschung im Schatten der Mauer
	float foot = up + (texture(noise_tex, p * 1.1).r - 0.5) * 0.10;
	col = mix(grass * mix(1.0, 0.62, smoothstep(0.12, FOOT, up)), col, smoothstep(FOOT - 0.02, FOOT + 0.02, foot));
	return col * (0.86 + 0.22 * weather);
}

// Zierbecken: Mosaikgrund, Lichtnetz, Himmel; ringsum ein Rand aus Travertin
vec3 basin(vec2 p, float border, vec2 light, float weather) {
	const float RIM = 0.135;
	vec4 wave = texture(water_tex, p * 0.42 + TIME * vec2(0.013, 0.009));
	vec4 wave2 = texture(water_tex, p * 0.71 - TIME * vec2(0.010, 0.014));
	vec2 slope = (wave.rg + wave2.gr - 1.0);
	vec2 q = p + slope * 0.030;
	vec2 c = floor(q * 14.0);
	vec2 f = fract(q * 14.0);
	float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	vec3 bed = mix(vec3(0.20, 0.50, 0.54), vec3(0.34, 0.66, 0.66), hash12(c));
	float deco = mod(floor(q.x) + floor(q.y), 2.0) < 0.5 ? length(fract(q) - 0.5) : 1.0;
	bed = mix(bed, vec3(0.62, 0.74, 0.66), 0.55 * smoothstep(0.30, 0.28, deco) * smoothstep(0.22, 0.24, deco));
	bed *= mix(0.80, 1.0, smoothstep(0.0, 0.12, seam));
	float net = texture(water_tex, p * 0.55 + slope * 0.1 + TIME * 0.01).a;
	bed *= 0.86 + 0.75 * net * net;
	float deep = smoothstep(RIM, RIM + 0.55, border);
	vec3 col = mix(bed, vec3(0.08, 0.30, 0.38), 0.30 + 0.28 * deep);
	float face = dot(slope, view_dir(vec2(0.7071)));
	col = mix(col, mix(vec3(0.36, 0.58, 0.76), vec3(0.85, 0.91, 0.94), clamp(0.45 + face, 0.0, 1.0)), clamp(0.15 + face * 0.55, 0.03, 0.55));
	col += vec3(1.0, 0.95, 0.82) * 0.55 * smoothstep(0.52, 0.80, dot(slope, light) + 0.25);
	// Schatten der Randsteine auf dem Wasser
	col *= 1.0 - 0.45 * smoothstep(RIM + 0.10, RIM, border);
	float u = border < RIM ? hash12(floor(p * 2.5)) : 0.0;
	vec3 stone = mix(vec3(0.78, 0.71, 0.58), vec3(0.93, 0.88, 0.77), u) * (0.86 + 0.26 * texture(noise_tex, p * 2.0).r);
	stone *= 1.0 - 0.35 * line_aa(border - RIM * 0.5, 0.006);
	stone *= 1.0 + 0.10 * smoothstep(RIM * 0.6, RIM, border);
	vec2 j = min(fract(p * 2.5), 1.0 - fract(p * 2.5));
	stone *= mix(0.74, 1.0, smoothstep(0.0, 0.05, min(j.x, j.y)));
	return mix(stone * (0.9 + 0.18 * weather), col, smoothstep(RIM - 0.008, RIM + 0.008, border));
}

// Abstand zum Rand einer zusammenhängenden Fläche, einspringende Ecken eingeschlossen
float rim_distance(vec2 l, bool e, bool w, bool s, bool n, bool se, bool sw, bool ne, bool nw) {
	vec2 far = 1.0 - l;
	float d = 1.0;
	if (!e) d = min(d, far.x);
	if (!w) d = min(d, l.x);
	if (!s) d = min(d, far.y);
	if (!n) d = min(d, l.y);
	if (!se) d = min(d, max(far.x, far.y));
	if (!sw) d = min(d, max(l.x, far.y));
	if (!ne) d = min(d, max(far.x, l.y));
	if (!nw) d = min(d, max(l.x, l.y));
	return d;
}


// Sanfte Hügel, nur für die Schattierung
float hills(vec2 p) {
	return textureLod(noise_tex, p * 0.0075, 3.6).b + 0.22 * textureLod(noise_tex, p * 0.026, 3.4).g;
}

// Neigung der Wasseroberfläche (RG), Schaumgewebe (B) und Lichtnetz (A), mitgeführt von der Strömung.
// Zwei versetzte Phasen blenden ineinander, damit das Bild trotz ständiger Verschiebung nicht zerfließt.
vec4 carried(vec2 p, vec2 flow, float tm, float scale, float pace) {
	float t = tm * pace;
#if THRIFT > 1
	return texture(water_tex, (p - flow * tm) * scale);
#endif
	float a = fract(t);
	float b = fract(t + 0.5);
	vec4 u = texture(water_tex, (p - flow * (a - 0.5) / pace) * scale + 0.37 * floor(t));
	vec4 w = texture(water_tex, (p - flow * (b - 0.5) / pace) * scale + 0.37 * floor(t + 0.5) + 0.5);
	return mix(u, w, abs(1.0 - 2.0 * a));
}

// Weichgezeichnete Schaumlage für die Stromlinien
float streak(vec2 p, vec2 flow, float tm) {
	float t = tm * 0.30;
	float a = fract(t);
	float b = fract(t + 0.5);
	float u = textureLod(water_tex, (p - flow * (a - 0.5) / 0.30) * 0.23 + 0.37 * floor(t), 2.2).b;
	float w = textureLod(water_tex, (p - flow * (b - 0.5) / 0.30) * 0.23 + 0.37 * floor(t + 0.5) + 0.5, 2.2).b;
	return mix(u, w, abs(1.0 - 2.0 * a));
}

#ifdef RELIT
// Wasser unter dem Echtzeitlicht. slope: Neigung der Wellen in Kartenrichtung; bed: Farbe des Grunds; k: Weg vom Ufer,
// d: Tiefe weiter draußen, open: 0 Fluss .. 1 Meer, foam: Deckung des Schaums. Ergebnis ist die fertige Bildschirmfarbe.
vec3 sea(vec2 at, vec2 slope, vec3 bed, float k, float d, float open, float foam, float bank, float grain, float afar) {
	const vec3 TO_EYE = vec3(0.0, 0.866, 0.5);
	vec2 s = vec2(dot(slope, view_dir(vec2(0.7071, -0.7071))), dot(slope, view_dir(vec2(0.7071)))) * 0.62;
	vec3 n = normalize(vec3(-s, 1.0));
	vec4 l = textureLod(light_map, at, 0.0);
	vec3 light = l.rgb * l.rgb * LIGHT_RANGE;
	float seen = clamp((1.0 - l.a) * 1.25, 0.0, 1.0);          // steht die Sonne auf dieser Stelle?
	float height_of_sun = max(to_sun.z, 0.15);

	// Licht geht zweimal durchs Wasser; Rot ist zuerst weg, danach bleibt die Farbe der Schwebstoffe
	float thick = mix(0.22, 0.10, open) + mix(1.9, 0.62, open) * k * k + 5.5 * d;
	vec3 through = exp(-thick * mix(vec3(1.55, 0.80, 0.86), vec3(1.80, 0.80, 0.46), open));
	vec3 haze = mix(vec3(0.010, 0.036, 0.040), mix(vec3(0.008, 0.033, 0.058), vec3(0.006, 0.026, 0.056), smoothstep(0.0, 0.40, d)), open);
	bed = mix(vec3(dot(bed, vec3(0.3, 0.55, 0.15))), bed, 0.75);
	vec3 below = to_linear(min(bed, vec3(0.85))) * mix(0.60, mix(0.52, 0.80, smoothstep(0.0, 0.45, k)), open) * through + haze * (1.0 - through) * (1.0 + 0.9 * dot(n.xy, to_sun.xy) / height_of_sun * seen);
	below *= light;

	// Der Himmel spiegelt sich, steil gestellte Wellen zeigen mehr davon; am Horizont ist er heller
	float cosine = clamp(dot(n, TO_EYE), 0.0, 1.0);
	float mirror = 0.03 + 0.80 * pow(1.0 - cosine, 4.4);
	vec3 up = reflect(-TO_EYE, n);
	vec3 heaven = sky_color * mix(vec3(1.18, 1.14, 1.06), vec3(0.62, 0.78, 1.04), smoothstep(0.30, 0.95, up.z)) + sun_color * 0.05;
	heaven = mix(heaven, light * vec3(0.05, 0.065, 0.03), bank * 0.8);
	// Unter Regenwolken ist das Meer stumpf und grau: Der Himmel spiegelt sich matt, das Blau verliert sich
	heaven = mix(heaven, vec3(dot(heaven, vec3(0.3, 0.5, 0.2))) * vec3(0.25, 0.275, 0.30), rain);
	below = mix(below, vec3(dot(below, vec3(0.3, 0.5, 0.2))) * vec3(0.62, 0.78, 0.80), rain * 0.55);
	vec3 c = mix(below, heaven, mirror * (0.35 + 0.65 * k));

	// Glitzern: einzelne Wellen stehen genau so, dass sie die Sonne zeigen; je tiefer die Sonne, desto breiter die Bahn
	vec3 h = normalize(to_sun + TO_EYE);
	vec2 miss = -s - h.xy / h.z * 0.30;
	float narrow = exp(-dot(miss, miss) * 70.0);
	float wide = exp(-dot(miss, miss) * 16.0);
	c += sun_color * seen * k * (1.0 - bank) * (narrow * smoothstep(0.42, 0.95, grain) * 0.55 + wide * 0.016) * (1.0 - 0.88 * afar);      // aus der Ferne mitteln sich die Funken weg

	c = mix(c, light * vec3(0.80, 0.83, 0.82), foam);
	return to_screen(film(c * EXPOSURE));
}
#endif

// Gedrehtes Raster: zwei Lagen derselben Textur wiederholen sich so nie an derselben Stelle
const mat2 TILT = mat2(vec2(0.7986, 0.6018), vec2(-0.6018, 0.7986));

vec3 overlay_ramp(float v) {
	// 0 = schlecht (rot) .. 1 = gut (grün)
	vec3 bad = vec3(0.85, 0.20, 0.12);
	vec3 mid = vec3(0.95, 0.80, 0.25);
	vec3 good = vec3(0.30, 0.75, 0.30);
	return v < 0.5 ? mix(bad, mid, v * 2.0) : mix(mid, good, (v - 0.5) * 2.0);
}

// Ringe, die Regentropfen auf Pfützen und Wasser schlagen
float drops(vec2 p, float amount) {
	float sum = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (3.1 + float(i) * 1.7) + float(i) * 11.3;
		float beat = TIME * 1.25 + hash12(floor(q)) * 7.0;
		vec2 c = 0.5 + (hash22(floor(q) + floor(beat) * 1.7) - 0.5) * 0.5;
		float t = fract(beat);
		float d = length(fract(q) - c);
		sum += smoothstep(0.045, 0.0, abs(d - t * 0.26)) * (1.0 - t) * step(hash12(floor(q) + floor(beat)), amount);
	}
	return sum;
}

void fragment() {
	vec2 p = to_tile(world_pos);
	vec2 uv = world_pos / GROUND_PERIOD;
	vec2 dx = dFdx(uv) * 0.75;
	vec2 dy = dFdy(uv) * 0.75;

	vec4 nz = texture(noise_tex, p * 0.05);
	vec4 nz_fine = texture(noise_tex, p * 0.37);

	vec2 muv = p / map_size;
	vec4 ma = texture(mask_a, muv);
	float full = ma.r;               // Wasser ohne Rücksicht auf Gebäude, für die Böschung
	if (ma.r > 0.1) {
		ma.r = min(ma.r, max(shore_limit(p), 0.0));
	}
	vec4 mb = texture(mask_b, muv);
	// Jenseits der Karte laufen Wald, Fels und Sand bald aus. Starr verlängert
	// zögen sie ihren Schatten als dunkle Streifen mit harter Kante bis in den Dunst.
	float beyond = length(p - clamp(p, vec2(0.0), vec2(map_size)));
	if (beyond > 0.0) {
		float ebb = smoothstep(4.5, 0.0, beyond + (nz.b - 0.5) * 3.0 * min(beyond, 1.0));
		mb.g = min(mb.g + ma.b * (1.0 - ebb), 1.0);
		ma.ba *= ebb;
		mb.r *= ebb;
	}
	float n1 = nz_fine.r - 0.5;
	float n2 = nz_fine.g - 0.5;
	float n3 = nz.b - 0.5;
#ifdef RELIT
	if (shape_pass > 0.5) {
		// Nur die Form: Neigung des Hangs, Höhe und ob hier Wasser steht
		vec2 up = incline / 39.2 * 2.2;
		vec3 n = normalize(vec3(-(up.x - up.y) * 0.7071, -(up.x + up.y) * 0.7071, 1.0));
		COLOR = pack_shape(vec2(n.x, n.z * 0.866 - n.y * 0.5), height_at(height_map, 255.0 * rise, world_pos), ma.r + (n1 * 0.13 + n2 * 0.07) * smoothstep(0.1, 0.4, ma.r) > 0.52 ? K_WATER : K_GROUND);
	} else {
#endif

	float vary = texture(noise_tex, p * 0.031).r;

	// Fruchtbarkeit: karg unter 0,37 (dort trägt der Boden keinen Hof, siehe City.can_place), satt ab etwa 0,6.
	// Das Rauschen franst nur die Übergänge aus und darf die Aussage nicht verfälschen.
	float yield_here = mb.b + n3 * 0.10 + n1 * 0.08;
	float fert = smoothstep(0.42, 0.76, yield_here);
	float poor = smoothstep(0.43, 0.25, yield_here) * (1.0 - mb.g);
	vec3 soil_form = vec3(0.5, 0.933, 0.88);
#ifdef RELIT
	vec3 form = EVEN;
#endif
	vec4 g = soil_at(L_GRASS, uv, dx, dy, vary, soil_form);
	FORM(1.0);
	if (fert > FAINT) {
		vec4 md = soil_at(L_MEADOW, uv, dx, dy, vary, soil_form);
		g = mix(g, md, over(fert, md.a));
		FORM(over(fert, md.a));
	}
	// etwas beruhigt, damit Gebäude und Wege sich klar abheben
	vec3 col = mix(mix(vec3(0.440, 0.468, 0.222), vec3(0.392, 0.468, 0.200), fert), g.rgb, 0.80);

#ifdef RELIT
	// Halmspitzen fangen Licht, am Grund ist es dunkel; dazu Büschel und kleine Blüten, die nur von nah zu sehen sind
	float tuft = smoothstep(0.36, 0.64, texture(noise_tex, p * 0.47).g * 0.6 + texture(noise_tex, p * 1.7 + 0.3).r * 0.4);
	float step_wide = (abs(dFdx(p.x)) + abs(dFdy(p.x))) * 26.0;
	float close = 1.0 - smoothstep(0.25, 0.60, step_wide);
	// Aus der Ferne verschwimmen die Büschel zu Flecken: Dort wird die Wiese ebener und bekommt dafür feines Korn
	float afar = smoothstep(0.20, 0.55, step_wide);
	float grain = afar > 0.0 ? blades(p * 15.0) * 0.6 + blades(p.yx * 31.0 + 17.0) * 0.4 - 0.5 : 0.0;
	col *= mix(mix(0.70, 1.26, g.a), 1.04 + 0.16 * (g.a - 0.5) + 0.62 * grain * (1.0 - 0.6 * smoothstep(0.8, 2.0, step_wide)), afar) * mix(vec3(1.0), mix(vec3(0.88, 0.92, 0.94), vec3(1.07, 1.03, 0.94), tuft), 1.0 - 0.7 * afar);
	col = mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 0.90);
	form = mix(form, EVEN, afar * 0.6);
	if (close > 0.0) {
		vec2 fc = floor(p * 26.0);
		float pick = hash12(fc);
		float bloom = smoothstep(0.52, 0.70, texture(noise_tex, p * 0.13 + 0.6).b * 0.7 + 0.3 * tuft);
		vec2 off = fract(p * 26.0) - 0.5 - (vec2(hash12(fc + 7.3), hash12(fc + 2.9)) - 0.5) * 0.5;
		float dot_w = smoothstep(0.17, 0.10, length(off)) * step(pick, 0.05 + 0.13 * bloom) * close;
		col = mix(col, pick < 0.02 ? vec3(0.80, 0.68, 0.24) : (pick < 0.03 ? vec3(0.62, 0.45, 0.68) : vec3(0.86, 0.85, 0.76)), dot_w * 0.85);
	}
#endif

	// satter Boden trägt dichtes, dunkles Grün
	col *= mix(vec3(1.0), vec3(0.80, 0.93, 0.78), fert);
	// karger Boden: ausgeblichenes, schütteres Gras, dazwischen blanke Erde
	if (poor > FAINT) {
		vec4 t = soil_at(L_DRY, uv, dx, dy, vary, soil_form);
		col = mix(col, col * vec3(1.22, 1.06, 0.86), poor);
		col = mix(col, mix(t.rgb, vec3(0.55, 0.51, 0.32), 0.62), over(poor * 0.72 + n2 * 0.5, t.a) * 0.70 * poor);
		FORM(over(poor * 0.72 + n2 * 0.5, t.a) * 0.70 * poor);
	}

	// trockene Erde (fruchtbare Stellen bleiben grünlich)
	float dry_w = mb.g + n1 * 0.5;
	if (dry_w > FAINT) {
		vec4 t = soil_at(L_DRY, uv, dx, dy, vary, soil_form);
		col = mix(col, t.rgb, over(dry_w, t.a) * (1.0 - 0.85 * smoothstep(0.28, 0.72, yield_here)));
		FORM(over(dry_w, t.a) * (1.0 - 0.85 * smoothstep(0.28, 0.72, yield_here)));
	}
	// Waldboden
	float forest_w = ma.a + n2 * 0.5;
	if (forest_w > FAINT) {
		vec4 t = soil_at(L_FOREST, uv, dx, dy, vary, soil_form);
		col = mix(col, t.rgb, over(forest_w, t.a) * 0.9);
		FORM(over(forest_w, t.a) * 0.9);
	}
	// Sand
	float sand_w = ma.b + n1 * 0.45;
	if (sand_w > FAINT) {
		vec4 t = soil_at(L_SAND, uv, dx, dy, vary, soil_form);
		col = mix(col, t.rgb, over(sand_w, t.a));
		FORM(over(sand_w, t.a));
	}
	// Fels
	float rock_w = mb.r + n2 * 0.4;
	if (rock_w > FAINT) {
		vec4 t = soil_at(L_ROCK, uv, dx, dy, vary, soil_form);
		float tint = mb.a - 0.5;
		vec3 rock = mix(t.rgb, t.rgb * vec3(1.04, 0.84, 0.72), smoothstep(0.0, -0.3, tint));
		rock = mix(rock, mix(rock * 1.25, vec3(0.88, 0.86, 0.82), 0.45), smoothstep(0.0, 0.3, tint));
		col = mix(col, rock, over(rock_w, t.a));
		FORM(over(rock_w, t.a));
	}

	// Hänge trocknen aus: helles, dürres Gras an den steilen Stellen
	float steep = length(incline) / (rise * UNIT);
	float worn = (steep * 0.50 + n1 * 0.75 + n3 * 0.45 - ma.a * 0.3) * (1.0 - mb.r) * smoothstep(0.1, 0.5, steep);
	if (worn * 0.8 > FAINT) {
		vec4 t = soil_at(mb.g > 0.5 ? L_SAND : L_DRY, uv, dx, dy, vary, soil_form);
		col = mix(col, mix(t.rgb, vec3(0.50, 0.44, 0.26), 0.35), over(worn * 0.8, t.a) * 0.55);
		FORM(over(worn * 0.8, t.a) * 0.55);
	}

	// Unter Bäumen liegt Schatten, auch schon am Waldrand
	col *= 1.0 - 0.20 * smoothstep(0.15, 0.9, ma.a);

	// Jahreszeit: wirkt auf alles Grüne, nicht auf Sand und Fels
	float green = smoothstep(-0.02, 0.05, col.g - col.r + 0.06) * (1.0 - smoothstep(0.3, 0.7, mb.r));
	vec3 aged = mix(vec3(dot(col, vec3(0.38, 0.50, 0.12))) * vec3(1.06, 1.0, 0.78), col, season_sat) * season_tint;
	col = mix(col, aged, green);

	// Großflächig wechseln hellere und dunklere Stellen; auf Grasland nur schwach, sonst wirkt es wie Fruchtbarkeit
	float bleach = textureLod(noise_tex, p * 0.016 + 0.37, 3.0).a;
	col *= mix(vec3(0.95, 0.98, 0.95), vec3(1.07, 1.03, 0.95), mix(0.5, smoothstep(0.30, 0.70, bleach), 0.4 + 0.6 * mb.g));

	// Hügel: der Sonne zugewandte Hänge hell, abgewandte dunkler (die Sonne steht links)
	vec2 sun = view_dir(vec2(-1.0, 0.0));
#if THRIFT < 2
	float slope = hills(p) - hills(p + sun * 2.4);
	col *= 1.0 + clamp(slope * 1.3, -0.13, 0.13);
#endif

	// Wasser
	float flood = 0.0;
	float moist = 0.0;               // nasser Sand, auf dem sich der Himmel spiegelt
	vec3 water_lit = vec3(0.0);
	float ww = ma.r + (n1 * 0.13 + n2 * 0.07) * smoothstep(0.1, 0.4, ma.r);
	if (ww > 0.12) {
		float tm = TIME * water_time_scale;
		float open = texture(mask_c, muv).r;
		float beach = smoothstep(0.02, 0.25, ma.b);
		// Uferstreifen aus Kies und feuchter Erde; die Böschung fällt zum Wasser hin ab
		vec4 gravel = soil_at(L_BED, uv, dx, dy, vary, soil_form);
		col = mix(col, gravel.rgb * vec3(0.95, 0.90, 0.80), over(smoothstep(0.24, 0.46, ww) * (1.0 - beach), gravel.a) * 0.85);
		FORM(over(smoothstep(0.24, 0.46, ww) * (1.0 - beach), gravel.a) * 0.85);
		float bank = texture(mask_a, (p + sun * 0.45) / map_size).r - full;
		col *= 1.0 + clamp(bank * 0.6, -0.14, 0.12) * smoothstep(0.12, 0.3, ww);
		// Wellen schwappen an den Strand, der Sand dahinter bleibt nass
		float lap = open * 0.022 * sin(tm * 0.8 + nz.b * 14.0);
		float line = 0.5 + lap;
#ifdef RELIT
		// Jede Welle läuft als dünner Film den Strand hinauf und zieht sich langsamer zurück, überall zu anderer Zeit
		float beat = tm * 0.60 + (nz.b + nz.r) * 9.0;
		float surge = 0.5 + 0.5 * sin(beat + 0.7 * sin(beat));
		float ragged = (nz_fine.b - 0.5) * 0.035 * open;
		float reach = 0.5 - 0.075 * open + ragged;                  // so weit kommt die höchste Welle
		line = mix(0.5, mix(0.525, reach, surge), open) + ragged * (1.0 - open);
		moist = smoothstep(reach - mix(0.12, 0.17, open), reach + 0.02, ww);
		col *= mix(vec3(1.0), vec3(0.74, 0.70, 0.65), moist);
		SMOOTH(moist * 0.55);
		// Schaumreste, wo die letzte Welle umgekehrt ist
		float left = texture(water_tex, p * 0.80 + 0.21).b;
		float dregs = smoothstep(reach - 0.012, reach + 0.004, ww) * smoothstep(reach + 0.055, reach + 0.008, ww);
		col = mix(col, vec3(0.88, 0.87, 0.82), dregs * smoothstep(0.34, 0.62, left) * open * (0.65 - 0.45 * surge));
#else
		col *= mix(vec3(1.0), vec3(0.82, 0.78, 0.73), smoothstep(line - 0.20, line - 0.02, ww));
#endif

		// k: Weg vom Ufer (0..1 auf den ersten ein bis zwei Feldern), d: Tiefe weiter draußen
		float k = clamp((ww - line) / 0.46, 0.0, 1.0);
		float d = clamp(ma.g + n3 * 0.10 * open, 0.0, 1.0);
		// Strömung in Feldern je Sekunde: in der Mitte schnell, am Ufer gebremst
		vec4 fm = texture(flow_map, muv);
		float river = 1.0 - smoothstep(0.15, 0.6, open);
		vec2 flow = (fm.rg - 0.502) * 2.0 * river * (0.18 + 0.62 * k);
		float speed = length(flow);
		vec2 drift = flow + vec2(0.045, 0.028) * open;
		// Oberfläche: Dünung nur auf offenem Wasser, Kräusel überall
		vec4 rip = carried(p, drift, tm, 0.42, 0.42);
		vec4 broad = carried(TILT * p + 1.3, TILT * drift, tm, 0.113, 0.22);
		vec4 fine = carried(p * TILT + 3.7, drift * 1.15 * TILT, tm, 0.83, 0.6);
		vec2 slope_w = (broad.rg - 0.5) * TILT * 1.1 * river + (rip.rg - 0.5) * mix(1.05, 1.25, open) + TILT * (fine.rg - 0.5) * 0.85;
		vec2 swell = (texture(water_tex, p * 0.085 + tm * vec2(0.0075, 0.0050)).rg - 0.5) + (texture(water_tex, p * 0.13 + vec2(0.3) - tm * vec2(0.0060, -0.0085)).gr - 0.5);
		slope_w = slope_w * mix(0.55, 0.62, open) + (swell * 1.05 + (texture(water_tex, p * 0.031 + tm * 0.0022).rg - 0.5) * 0.8) * open;
		// auf schnellem Wasser stehen die Wellen quer zur Strömung
		slope_w += normalize(flow + 1e-4) * (rip.b - 0.35) * 0.55 * smoothstep(0.1, 0.5, speed);
		slope_w *= 0.35 + 0.65 * k;

		// Grund, von der Oberfläche gebrochen; Wasser verschluckt zuerst das Rot
		vec3 bed = textureGrad(ground, vec3(uv + slope_w * 0.022 * (0.3 + k), mix(L_BED, L_SAND, step(0.12, open))), dx, dy).rgb;
		float net = carried(p + slope_w * 0.12, drift * 0.35, tm, 0.36, 0.30).a;
		bed *= 0.80 + 0.85 * net * net * (1.0 - smoothstep(0.02, 0.30, d)) * (0.4 + 0.6 * k);
		float thick = 0.06 + mix(1.15, 0.62, open) * k + 3.2 * d;
		vec3 trans = exp(-thick * mix(vec3(1.75, 1.10, 1.45), vec3(2.4, 0.82, 0.70), open));
		vec3 body = mix(vec3(0.165, 0.235, 0.165), mix(vec3(0.110, 0.345, 0.365), vec3(0.055, 0.185, 0.275), smoothstep(0.02, 0.70, d)), open);
		vec3 wc = bed * trans + body * (1.0 - trans);

		// Himmel und Ufer spiegeln sich; zur Kamera geneigte Wellen zeigen den Grund, abgewandte den Himmel
		vec2 to_cam = view_dir(vec2(0.7071));
		float face = dot(slope_w, to_cam);
		float fres = clamp(mix(0.17, 0.11, open) + face * mix(0.62, 0.46, open), 0.02, 0.60) * (0.25 + 0.75 * k);
		vec3 sky = mix(vec3(0.27, 0.50, 0.72), vec3(0.80, 0.88, 0.92), clamp(0.45 + face * 1.1, 0.0, 1.0));
		vec2 mirror = muv - (to_cam * 0.62 - slope_w * 0.55) / map_size;
		float shore = 1.0 - smoothstep(0.30, 0.55, texture(mask_a, mirror).r);
		vec3 bank_c = mix(vec3(0.30, 0.31, 0.19), vec3(0.085, 0.120, 0.050), texture(mask_a, mirror).a);
		sky = mix(sky, bank_c, shore * 0.85);
		wc = mix(wc, sky, fres);
		// Sonne: breiter Schimmer und einzelne Funken auf den Kämmen
		float lit = dot(slope_w, sun) + 0.35 * dot(slope_w, -to_cam);
		wc *= 1.0 + clamp(lit * 0.42, -0.20, 0.24);
		float spark = smoothstep(mix(0.27, 0.56, open), mix(0.46, 0.92, open), lit + (fine.b - 0.3) * 0.25);
		wc += mix(vec3(0.92, 0.95, 1.0), vec3(1.0, 0.93, 0.76), open) * spark * mix(0.22, 0.34, open) * k * (1.0 - 0.6 * shore);

		// Fluss: Schaumfäden und Blasen ziehen mit der Strömung, am Ufer und in der Enge dichter
		if (THRIFT < 2 && river > 0.01 && speed > 0.02) {
			vec2 along = flow / speed;
			float strand = 0.0;
#if THRIFT > 0
			for (int i = -1; i <= 1; i++) {
				strand += streak(TILT * (p + along * float(i) * 0.40), TILT * flow, tm) / 3.0;
			}
#else
			for (int i = -4; i <= 4; i++) {
				strand += streak(TILT * (p + along * float(i) * 0.15), TILT * flow, tm) / 9.0;
			}
#endif
			float edge_f = smoothstep(0.42, 0.04, k);
			// Schaumfäden: schmale, in Fließrichtung gezogene Linien, am Ufer dichter
			float thread = 1.0 - smoothstep(0.0, 0.028 + 0.03 * edge_f, abs(strand - 0.30));
			float veil = thread * smoothstep(0.42 - 0.25 * edge_f, 0.72, nz.a + (nz_fine.a - 0.5) * 0.5);
			wc = mix(wc, vec3(0.86, 0.88, 0.82), veil * (0.17 + 0.30 * edge_f) * smoothstep(0.05, 0.35, speed) * river);
			// glatte, dunklere Zungen in der Hauptströmung
			wc *= 1.0 - 0.13 * smoothstep(0.27, 0.17, strand) * smoothstep(0.4, 0.9, k) * river;
		}

		// Brandung: Wellenkämme laufen auf den Strand zu, brechen und hinterlassen ein Schaumgewebe
		float lace = texture(water_tex, p * 0.62 + slope_w * 0.05 + vec2(tm * 0.012, 0.0)).b;
		float roll = fract(k * 1.35 + tm * 0.060 + nz.g * 0.9);
		float crest = smoothstep(0.10, 0.0, roll) * smoothstep(1.0, 0.45, k);
		float wash = smoothstep(0.62, 0.05, roll) * smoothstep(0.85, 0.15, k) * smoothstep(0.32, 0.66, lace);
		float rim = smoothstep(0.11, 0.0, k) * smoothstep(0.22, 0.50, lace);
		float foam = (crest * (0.45 + 0.55 * smoothstep(0.15, 0.45, lace)) + wash * 0.62) * open + rim * (0.22 + 0.68 * open);
		// Schaumkronen weit draußen
#ifdef RELIT
		// Drei Wellenzüge hintereinander: vorn die brechende Kante, dahinter ein Teppich aus Schaum, der löchrig wird
		float mesh = texture(water_tex, p * 0.37 + slope_w * 0.04 - vec2(0.0, tm * 0.010)).b;
		float bend = (nz.g - 0.5) * 1.5 + (nz_fine.g - 0.5) * 0.10;
		float train = fract(k * 2.3 + tm * 0.075 + bend);
		float power = smoothstep(0.98, 0.50, k) * smoothstep(0.0, 0.10, k) * smoothstep(0.12, 0.46, textureLod(noise_tex, p * 0.045 + tm * 0.004, 2.0).r);
		float lip = smoothstep(0.0, 0.018, train) * smoothstep(0.19, 0.03, train);
		float carpet = smoothstep(0.02, 0.06, train) * smoothstep(0.66, 0.08, train);
		float holes = max(lace, mesh);
		float surf = power * (lip * (0.60 + 0.40 * smoothstep(0.12, 0.40, holes)) + carpet * smoothstep(0.20 + 0.38 * train, 0.50 + 0.36 * train, holes) * 0.90);
		// Saum des auslaufenden Films
		float hem = smoothstep(0.050, 0.012, k) * smoothstep(0.0, 0.010, k) * (0.35 + 0.65 * smoothstep(0.20, 0.50, holes)) * (0.35 + 0.65 * surge);
		float film = smoothstep(0.20, 0.03, k) * smoothstep(0.40, 0.66, holes) * 0.60;
		foam = mix(foam * (0.55 + 0.45 * smoothstep(0.2, 0.7, lace)), clamp(surf + hem + film * smoothstep(0.0, 0.02, k), 0.0, 1.0), open);
		// Am Rand ist das Wasser so dünn, dass der nasse Sand durchscheint
		flood = max(smoothstep(line - 0.006, line + mix(0.050, 0.110, open), ww), foam * smoothstep(line - 0.004, line + 0.004, ww));
		float veil_f = 0.0;
		if (river > 0.01 && speed > 0.02) {
			// in Schwaden, sonst fällt aus der Ferne auf, dass sich das Schaumbild wiederholt
			float drifts = smoothstep(0.50, 0.72, nz.g * 0.6 + nz_fine.b * 0.4);
			float remote = smoothstep(0.008, 0.024, abs(dFdx(p.x)) + abs(dFdy(p.x)));
			veil_f = smoothstep(0.35, 0.8, lace) * smoothstep(0.15, 0.6, speed) * 0.35 * river * drifts * (1.0 - 0.8 * remote);
		}
		water_lit = sea(SCREEN_UV, slope_w, bed, k, d, open, clamp(foam + veil_f, 0.0, 0.92), shore, fine.b + rip.b * 0.6, smoothstep(0.010, 0.026, abs(dFdx(p.x)) + abs(dFdy(p.x))));
#endif
		foam += open * smoothstep(0.30, 0.8, d) * smoothstep(0.52, 0.80, lace + dot(swell, sun) * 1.4) * 0.35;
		wc = mix(wc, vec3(0.94, 0.95, 0.91) * (0.90 + 0.14 * clamp(lit, -0.5, 0.5)), clamp(foam, 0.0, 0.90));
		col = mix(col, wc, smoothstep(line - 0.012, line + 0.020, ww));
		SMOOTH(smoothstep(line - 0.012, line + 0.020, ww));
	}

	// Straßen und Plätze im aktuellen Feld
	ivec2 cell = ivec2(floor(p));
	vec2 l = fract(p);
	vec4 here = fetch(cell);
	float flags = use_of(here);
	float kind = pattern(here);
	bool inside = p.x >= 0.0 && p.y >= 0.0 && p.x < map_size && p.y < map_size;
	float trail = texture(trail_map, muv).r;
	if (inside && (trail > 0.0 || texelFetch(near_map, cell, 0).r > 0.0)) {
		bool water_here = is_water(ttype(here));
		// Umgebung: nächstes offenes Feld, nächste Straße, nächstes Gebäude
		float open_x = 9.0;
		float open_y = 9.0;
		float open_diag = 9.0;
		float near_way = 9.0;
		float near_lot = 9.0;
		// Weiche Deckung durch Straßen, Häuser und Feldwege (quadratischer B-Spline über 3 × 3 Felder): Ihre Höhenlinien
		// runden Ecken und machen aus Treppenstufen eine glatte Schräge, über Feldgrenzen hinweg ohne Bruch
		vec3 bx = vec3(0.5 * (1.0 - l.x) * (1.0 - l.x), 0.5 + l.x - l.x * l.x, 0.5 * l.x * l.x);
		vec3 by = vec3(0.5 * (1.0 - l.y) * (1.0 - l.y), 0.5 + l.y - l.y * l.y, 0.5 * l.y * l.y);
		float road_w = 0.0;
		float lot_w = 0.0;
		float path_w = 0.0;
		float plaza_w = 0.0;
		float pool_w = 0.0;
		float laid_w[10] = float[10](0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);      // Deckung je Pflastermuster
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				float f = flag(cell + ivec2(i, j));
				float bw = bx[i + 1] * by[j + 1];
				if (f == 1.0 || f == 2.0) {
					road_w += bw;
					if (f == 2.0) {
						plaza_w += bw;
						laid_w[clamp(int(pattern(fetch(cell + ivec2(i, j))) + 0.5), 0, 9)] += bw;
					}
				} else if (f == 4.0) {
					lot_w += bw;
				} else if (f == 6.0) {
					pool_w += bw;
				} else if (f == 3.0) {
					path_w += bw;
				}
				if (i == 0 && j == 0) {
					continue;
				}
				float d = cell_dist(l, vec2(float(i), float(j)));
				if (is_open(f)) {
					if (j == 0) {
						open_x = min(open_x, d);
					} else if (i == 0) {
						open_y = min(open_y, d);
					} else {
						open_diag = min(open_diag, d);
					}
				} else if (f == 1.0 || f == 2.0) {
					near_way = min(near_way, d);
				} else if (f == 4.0) {
					near_lot = min(near_lot, d);
				}
			}
		}
		// abgerundete Ecken statt rechter Winkel
		float edge = min(smin(open_x, open_y, 0.55), open_diag);
		// Abstand zum Straßenrand, innen positiv
		float cover = road_w + lot_w + pool_w;
		float kerb = cover > 0.75 ? 0.5 + (cover - 0.75) : 0.5 - sqrt(0.75 - cover);
		float fray = n1 * 0.26 + (texture(noise_tex, p * 0.21).b - 0.5) * 0.30 + (texture(noise_tex, p * 0.83).a - 0.5) * 0.16;
		// Festgetretene Erde: unter Gebäuden, am Straßenrand und um die Häuser
		vec4 earth_s = vec4(0.0);
		if (flags > 0.0 || near_way < 0.6 || near_lot < 0.6 || road_w + path_w > 0.0 || trail > 0.02) {
			earth_s = soil_at(L_EARTH, uv, dx, dy, vary, soil_form);
			fray += (earth_s.a - 0.5) * 0.10;
		}
		vec3 earth = earth_s.rgb;
		float earth_w = 0.0;
		if (flags == 4.0) {
			// auch das Grundstück selbst endet in der weichen Linie und nicht an der Raute
			earth_w = 0.97 * smoothstep(-0.26, 0.10, kerb + fray * 1.1);
		} else if (flags != 1.0 && flags != 2.0) {
			float reach = flags == 3.0 ? 0.42 : 0.24;
			float way_off = near_way < 9.0 ? max(near_way * 0.4, -kerb) : 9.0;
			earth_w = 0.75 * smoothstep(reach, 0.0, min(way_off + 0.03, max(near_lot * 0.4, -kerb)) + fray);
		}
		if (is_open(flags)) {
			// Trampelpfad: in der Mitte blanke Erde, zum Rand hin nur niedergetretenes Gras
			float worn = trail + n1 * 0.45 + (earth_s.a - 0.5) * 0.20 - 0.06;
			col *= 1.0 - 0.07 * smoothstep(0.12, 0.45, worn) * step(0.02, trail);
			earth_w = max(earth_w, 0.80 * smoothstep(0.38, 0.72, worn) * step(0.02, trail));
		}
		// auf Wasserfeldern nur, soweit das Ufer dort trocken liegt
		earth_w *= water_here ? smoothstep(0.44, 0.30, ww) : 1.0;
		col = mix(col, earth, earth_w);
		FORM(earth_w);
		// Straße: Die Steine reichen in die Nachbarfelder hinein und verlieren sich dort, zur Wiese hin in ausgefranster
		// Erde, vor den Häusern im festgetretenen Boden
		if (road_w > 0.02 && !water_here && flags != 6.0 && !(kind == 8.0 && flags != 4.0 && flags != 1.0)) {
			float body = kerb - 0.09 + fray * 0.80;
			vec4 stones = textureGrad(ground, vec3(uv, L_PAVING), dx, dy);
#ifndef RELIT
			stones.rgb *= vec3(0.98, 0.91, 0.82);
#endif
#ifdef RELIT
			vec3 stone_form = textureGrad(ground_form, vec3(uv, L_PAVING), dx, dy).rgb;
			// In Flecken ist mit kleineren Steinen nachgepflastert, so fällt die Wiederholung nicht auf
			float mended = texture(noise_tex, p * 0.093 + 0.41).g + (texture(noise_tex, p * 0.71).r - 0.5) * 0.22;
			mended = smoothstep(0.50, 0.53, mended);
			if (mended > 0.0) {
				const vec2 SMALL = vec2(-1.3, 1.3);
				vec3 at_small = vec3(uv * SMALL + 0.37, L_PAVING);
				stones = mix(stones, textureGrad(ground, at_small, dx * SMALL, dy * SMALL), mended);
				vec3 small_form = textureGrad(ground_form, at_small, dx * SMALL, dy * SMALL).rgb;
				stone_form = mix(stone_form, vec3(1.0 - small_form.r, small_form.gb), mended);      // gespiegelt verlegt
			}
			// Begangene Stellen sind hell getreten, stille Winkel dunkel, in deren Fugen wächst Gras
			float trodden = texture(noise_tex, p * 0.061 + 0.17).b * 0.6 + texture(noise_tex, p * 0.19).r * 0.4 + 0.22 * smoothstep(0.15, 0.55, kerb) - 0.08;
			stones.rgb = mix(vec3(dot(stones.rgb, vec3(0.3, 0.55, 0.15))), stones.rgb, 0.80) * vec3(1.03, 1.0, 0.955);
			stones.rgb *= mix(vec3(0.80, 0.78, 0.76), vec3(1.08, 1.05, 1.00), smoothstep(0.34, 0.66, trodden));
			stones.rgb = mix(stones.rgb, vec3(0.20, 0.25, 0.09) * (0.8 + 0.5 * nz_fine.g), smoothstep(0.42, 0.22, stones.a) * smoothstep(0.52, 0.40, trodden) * 0.75);
#endif
			// stellenweise liegt Erde über den Steinen
			float silt = 0.75 * smoothstep(0.56, 0.74, nz_fine.r * 0.55 + nz.g * 0.45 + (earth_s.a - 0.5) * 0.12);
			vec3 road = mix(stones.rgb, earth, silt);
			// ausgefahrene Mitte etwas heller, Rand staubig
			road *= 0.93 + 0.09 * smoothstep(0.1, 0.45, min(kerb, 0.5));
			float laid = smoothstep(0.0, 0.05, body - stones.a * 0.16) * smoothstep(0.24, 0.40, road_w + fray * 0.45 + (stones.a - 0.5) * 0.10);
			float bare = smoothstep(-0.12, 0.02, body) * smoothstep(0.02, 0.16, road_w);
			col = mix(col, earth, bare);
			FORM(bare);
			col = mix(col, road, laid);
#ifdef RELIT
			soil_form = mix(stone_form, soil_form, silt);
			FORM(laid);
#endif
		}
		if (plaza_w > 0.02 && !water_here && flags != 6.0 && !(kind == 8.0 && is_open(flags))) {
			// Der Rand folgt ebenfalls der weichen Deckung; Häuser zählen mit, damit die Platten bis an sie heranreichen
			float full = plaza_w + lot_w + pool_w;
			float border = full > 0.75 ? 0.5 + (full - 0.75) : 0.5 - sqrt(0.75 - full);
			// Das Muster mit der größten Deckung gilt; zum zweitgrößten hin verläuft die Grenze in derselben weichen Linie
			float slab_kind = 0.0;
			float most = 0.0;
			float rest = 0.0;
			for (int i = 0; i < 10; i++) {
				if (laid_w[i] > most) {
					rest = most;
					most = laid_w[i];
					slab_kind = float(i);
				} else {
					rest = max(rest, laid_w[i]);
				}
			}
			float d = min(border, 1.0 - sqrt(max(1.0 - (most - rest) / plaza_w, 0.0)));
			// Einlagen nur, wo alle vier Felder um die Ecke zum Platz gehören
			ivec2 k = ivec2(floor(p + 0.5));
			float medal = 1.0;
			if ((k.x + k.y) % 2 == 0 && is_plaza(k) && is_plaza(k - ivec2(1, 0)) && is_plaza(k - ivec2(0, 1)) && is_plaza(k - ivec2(1, 1))) {
				// und nicht so nah am Rand, dass das umlaufende Band sie anschnitte
				bool whole = true;
				for (int i = -1; i <= 0; i++) {
					whole = whole && is_plaza(k + ivec2(i, 1)) && is_plaza(k + ivec2(i, -2)) && is_plaza(k + ivec2(1, i)) && is_plaza(k + ivec2(-2, i));
				}
				vec2 q = abs(p - vec2(k));
				medal = whole ? max(q.x, q.y) : 1.0;
			}
			float weather = nz_fine.a * 0.6 + nz.g * 0.4;
			vec3 slab;
			if (slab_kind == 0.0) {
				slab = plaza_slabs(p, d, medal, weather);
			} else {
				float dx_edge = min(l.x, 1.0 - l.x);
				float dy_edge = min(l.y, 1.0 - l.y);
				if (slab_kind == 1.0) {
					slab = marble_slabs(p, d, weather);
				} else if (slab_kind == 2.0) {
					slab = textureGrad(ground, vec3(uv * 1.0, L_PAVING), dx, dy).rgb;
					slab = mix(vec3(dot(slab, vec3(0.4, 0.4, 0.2))), slab, 0.35) * vec3(0.66, 0.69, 0.76);
					slab = mix(slab, vec3(0.80, 0.73, 0.60) * (0.8 + 0.35 * hash12(floor(p * 3.0))) * (0.85 + 0.3 * nz_fine.r), smoothstep(0.125, 0.115, d));
					slab *= 1.0 - 0.45 * line_aa(d - 0.12, 0.008);
				} else if (slab_kind == 3.0) {
					slab = brick_bond(p, d, weather);
				} else if (slab_kind == 4.0) {
					slab = mosaic(p, d, dx_edge < dy_edge ? vec2(0.0, 1.0) : vec2(1.0, 0.0), weather);
				} else if (slab_kind == 5.0) {
					slab = gravel(p, d, weather);
				} else if (slab_kind == 7.0) {
					vec4 stones = flagstones(p, border, weather);
					slab = mix(mix(g.rgb * 0.90, earth, 0.35 * nz_fine.r), stones.rgb, stones.a);
				} else if (slab_kind == 9.0) {
					slab = fans(p, d, weather);
				} else {
					slab = stairs(p, incline, d, weather);
				}
			}
			// zum Rand hin fehlen Platten, in den Fugen steht Gras; Staub und Steine der Straße liegen auf den äußeren Platten
			vec2 joint = min(fract(p * 3.0), 1.0 - fract(p * 3.0));
			float weed = smoothstep(0.09, 0.03, min(joint.x, joint.y)) * smoothstep(0.75, 0.15, edge) * smoothstep(0.44, 0.60, nz_fine.a + n1 * 0.3);
			if (slab_kind == 0.0) {
				slab = mix(slab, g.rgb * 0.92, 0.80 * weed);
			}
			float worn_edge = border + 0.015 + fray * 0.30 + (hash12(floor(p * 3.0)) - 0.5) * 0.10 * step(edge, 0.6);
#ifdef RELIT
			// die Wärme bringt hier schon das Sonnenlicht mit
			slab = mix(vec3(dot(slab, vec3(0.3, 0.55, 0.15))), slab, 0.79) * vec3(1.01, 0.99, 0.985);
#endif
			float set = smoothstep(0.0, 0.10, worn_edge) * smoothstep(0.26, 0.38, plaza_w + fray * 0.35);
			col = mix(col, slab, set);
			SMOOTH(set);
		}
		if (flags == 6.0) {
			float d = rim_distance(l, is_pool(cell + ivec2(1, 0)), is_pool(cell - ivec2(1, 0)), is_pool(cell + ivec2(0, 1)), is_pool(cell - ivec2(0, 1)),
					is_pool(cell + ivec2(1, 1)), is_pool(cell + ivec2(-1, 1)), is_pool(cell + ivec2(1, -1)), is_pool(cell + ivec2(-1, -1)));
			col = basin(p, d, sun, nz_fine.a * 0.6 + nz.g * 0.4);
			SMOOTH(1.0);
		} else if (kind == 8.0 && flags != 4.0 && steep > 0.05) {
			col = mix(col, retaining(p, nz_fine.a * 0.6 + nz.g * 0.4, col), smoothstep(0.05, 0.20, steep));
		}
		if (path_w > 0.02 && flags != 1.0 && flags != 2.0 && flags != 4.0 && flags != 6.0 && !water_here) {
			// Feldweg: Karrenspuren folgen den Höhenlinien der Deckung, darum schwingt der Weg durch Kurven und Schrägen
			float f = path_w + road_w;
			float line = sqrt(max(0.75 - f, 0.0));
			float wob = n1 * 0.10 + (texture(noise_tex, p * 1.3).g - 0.5) * 0.07;
			float body = smoothstep(0.37, 0.25, line + wob);
			float fine = texture(noise_tex, p * 1.9).r;
			vec3 soil = earth * 1.04;
			float rut = smoothstep(0.065, 0.0, abs(line + wob * 0.6 - 0.135)) * (0.45 + 0.8 * nz_fine.b);
			soil *= 1.0 - 0.30 * rut;
			// aufgeworfener Rand neben den Spuren
			soil *= 1.0 + 0.10 * smoothstep(0.03, 0.0, abs(line + wob * 0.6 - 0.205));
			// Grasnarbe zwischen den Spuren
			float tuft = smoothstep(0.075, 0.02, line) * smoothstep(0.97, 0.84, f) * smoothstep(0.42, 0.62, fine + n2 * 0.5);
			vec3 way = mix(soil, col * 0.92, tuft * 0.85);
			col = mix(col, way, body);
		}
	}

	// Nasse Wege: dunkler Belag mit Pfützen, in denen sich der Himmel spiegelt
	if (wet > 0.0) {
		bool way_here = inside && is_way(flags) && !is_water(ttype(here));
		float level = texture(noise_tex, p * 0.17 + 0.4).b * 0.62 + texture(noise_tex, p * 0.71).g * 0.38;
		float puddle = way_here ? smoothstep(0.62, 0.68, level + 0.10 * wet) * wet : 0.0;
		float on_water = smoothstep(0.42, 0.55, ma.r);
		col *= 1.0 - wet * (1.0 - on_water) * (way_here ? 0.30 : 0.13);
		vec3 heaven = mix(vec3(0.36, 0.41, 0.47), vec3(0.62, 0.68, 0.74), nz.r);
#ifdef RELIT
		heaven *= vec3(0.86, 0.76, 0.62);      // das Himmelslicht färbt sie später noch blau
#endif
		col = mix(col, heaven, puddle * 0.62);
		col += vec3(0.05, 0.055, 0.065) * wet * smoothstep(0.45, 0.75, nz_fine.g) * float(way_here);
		if (rain > 0.01) {
			col += vec3(0.20, 0.22, 0.24) * drops(p, 0.75 * rain) * max(puddle, on_water);
		}
	}

	// Brüstungen, wo ein Weg über einen Kanal führt
	if (inside && flags != 6.0 && is_pool(cell)) {
		float d = 1.0;
		if (flag(cell + ivec2(1, 0)) == 6.0) d = min(d, 1.0 - l.x);
		if (flag(cell - ivec2(1, 0)) == 6.0) d = min(d, l.x);
		if (flag(cell + ivec2(0, 1)) == 6.0) d = min(d, 1.0 - l.y);
		if (flag(cell - ivec2(0, 1)) == 6.0) d = min(d, l.y);
		vec3 stone = vec3(0.88, 0.82, 0.70) * (0.84 + 0.3 * nz_fine.r);
		col = mix(col, stone, smoothstep(0.135, 0.125, d));
		col *= 1.0 - 0.45 * line_aa(d - 0.15, 0.022);
	}

	// Raster
	if (show_grid && inside) {
		float gl = min(min(l.x, 1.0 - l.x), min(l.y, 1.0 - l.y));
		col *= mix(0.82, 1.0, smoothstep(0.0, 0.025, gl));
	}

#ifdef RELIT
	col = lit_ground(light_map, SCREEN_UV, clamp(col, 0.0, 0.93), form, to_sun);
	col += sky_color * 0.045 * moist * (1.0 - flood);
	if (flood > 0.0) {
		if (rain > 0.01) {
			water_lit += sky_color * 0.16 * drops(p, 0.75 * rain);
		}
		col = mix(col, water_lit, flood);
	}
#endif

	// Overlay
	if (overlay_mode > 0 && inside) {
		float ov = here.a;
		if (ov > 0.0) {
			float v = (ov * 255.0 - 1.0) / 254.0;
			col = mix(col, overlay_ramp(v), 0.45);
		} else {
			col = mix(col, vec3(dot(col, vec3(0.3, 0.5, 0.2))), 0.5) * 0.85;
		}
	}

	// Einzugsgebiet
	if (reach_mode > 0 && inside) {
		vec3 tone = reach_mode == 1 ? vec3(0.25, 0.62, 0.95) : (reach_mode == 2 ? vec3(0.35, 0.85, 0.30) : vec3(0.95, 0.25, 0.12));
		float r = reach_at(cell);
		if (r > 0.0) {
			col = mix(col, tone * (0.45 + 0.75 * dot(col, vec3(0.3, 0.5, 0.2))), reach_mode == 1 ? 0.26 + 0.24 * step(0.9, r) : 0.18 + 0.42 * r);
			float d = 1.0;
			if (reach_at(cell + ivec2(1, 0)) == 0.0) d = min(d, 1.0 - l.x);
			if (reach_at(cell - ivec2(1, 0)) == 0.0) d = min(d, l.x);
			if (reach_at(cell + ivec2(0, 1)) == 0.0) d = min(d, 1.0 - l.y);
			if (reach_at(cell - ivec2(0, 1)) == 0.0) d = min(d, l.y);
			col = mix(col, tone * 0.55 + 0.45, smoothstep(0.11, 0.07, d));
		} else {
			col *= 0.72;
		}
	}

	// Licht von links: Hänge, die nach links abfallen, leuchten, die andere Seite liegt im Schatten
	// weich begrenzt, damit an steilen Stellen keine Kante entsteht
#ifndef RELIT
	float tilt = dot(incline / (rise * UNIT), vec2(0.42, -0.33));
	col *= 1.0 + (tilt > 0.0 ? 0.24 : 0.40) * tanh(tilt / (tilt > 0.0 ? 0.24 : 0.40));
#endif

	// Kuppen liegen im offenen Licht, Mulden und Hangfüße dunkler
	col *= 1.0 - clamp(hollow * 1.4, -0.12, 0.16);

	// Kartenrand
	float edge_d = min(min(p.x, p.y), min(map_size - p.x, map_size - p.y));
	// das Land läuft hinter der Grenze weiter und versinkt langsam im Dunst; ein feiner Strich zeigt die Grenze
	col *= mix(0.70, 1.0, smoothstep(-9.0, 0.0, edge_d));
	col = mix(col, vec3(0.93, 0.80, 0.52), 0.18 * smoothstep(0.07, 0.03, abs(edge_d)));
	col = mix(col, border_color.rgb, smoothstep(-1.0, -22.0, edge_d + 3.0 * n3));

	COLOR = vec4(col, 1.0);
#ifdef RELIT
	}
#endif
}
