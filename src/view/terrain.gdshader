shader_type canvas_item;
// Boden der Stadtkarte: Übergänge zwischen Geländetypen, animiertes Wasser, Straßen, Overlays.
// map_data: R = Geländetyp, G = Fruchtbarkeit, B = Belegung (1 Straße, 2 Platz, 3 Feldweg, 4 bebaut, 5 Grünanlage), A = Overlay (0 = keins)

uniform sampler2D map_data : filter_nearest, repeat_disable;
// Gerenderte Böden (tools/art/ground.py). Sie sind an den Bildschirm gebunden, nicht an die Karte: Halme stehen
// und Schatten fallen so in jeder Blickrichtung richtig. Alpha = Höhe, beim Pflaster ein Zufallswert je Stein.
uniform sampler2DArray ground : filter_linear_mipmap, repeat_enable;
uniform int view_turn = 0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Weich interpolierte Gewichtsfelder (4-fache Auflösung):
// mask_a: R Wasser, G Wassertiefe nach Uferabstand, B Sand, A Wald
// mask_c: offenes Wasser (Meer, See) im Gegensatz zu Flüssen
// mask_b: R Fels (alle), G trockene Erde, B Fruchtbarkeit, A Felsfärbung (0.5 neutral, <0.5 Erz, >0.5 Marmor)
uniform sampler2D mask_a : filter_linear, repeat_disable;
uniform sampler2D mask_b : filter_linear, repeat_disable;
uniform sampler2D mask_c : filter_linear, repeat_disable;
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

varying vec2 world_pos;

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

void vertex() {
	world_pos = VERTEX;
}

vec4 fetch(ivec2 c) {
	ivec2 cc = clamp(c, ivec2(0), ivec2(int(map_size) - 1));
	return texelFetch(map_data, cc, 0);
}

float ttype(vec4 d) {
	return floor(d.r * 255.0 + 0.5);
}

bool is_water(float t) {
	return t >= T_SHALLOW;
}

float flag(ivec2 c) {
	return floor(fetch(c).b * 255.0 + 0.5);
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

bool is_plaza(ivec2 c) {
	return floor(fetch(c).b * 255.0 + 0.5) == 2.0;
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
vec4 soil_at(float layer, vec2 uv, vec2 dx, vec2 dy, float k) {
	float l = k * 9.0 + layer * 2.3;
	float i = floor(l);
	vec4 a = textureGrad(ground, vec3(uv + sin(vec2(3.0, 7.0) * i) * 0.5, layer), dx, dy);
	vec4 b = textureGrad(ground, vec3(uv + sin(vec2(3.0, 7.0) * (i + 1.0)) * 0.5, layer), dx, dy);
	return mix(a, b, smoothstep(0.3, 0.7, l - i + (b.a - a.a) * 0.35));
}

// Überblenden nach Höhe: w = Gewicht der neuen Schicht, h = ihre Höhe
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

// Sanfte Hügel, nur für die Schattierung
float hills(vec2 p) {
	return textureLod(noise_tex, p * 0.0075, 3.6).b + 0.22 * textureLod(noise_tex, p * 0.026, 3.4).g;
}

// Wellenhöhe aus drei wandernden Rauschfeldern
float waves(vec2 p, float tm) {
	float w = texture(noise_tex, p * 0.085 + tm * vec2(0.0065, 0.0040)).g;
	w += 0.55 * texture(noise_tex, p * 0.19 + tm * vec2(-0.0085, 0.0070)).b;
	return w + 0.22 * texture(noise_tex, p * 0.52 + tm * vec2(0.014, -0.012)).r;
}

vec3 overlay_ramp(float v) {
	// 0 = schlecht (rot) .. 1 = gut (grün)
	vec3 bad = vec3(0.85, 0.20, 0.12);
	vec3 mid = vec3(0.95, 0.80, 0.25);
	vec3 good = vec3(0.30, 0.75, 0.30);
	return v < 0.5 ? mix(bad, mid, v * 2.0) : mix(mid, good, (v - 0.5) * 2.0);
}

void fragment() {
	// Weltposition -> Feldkoordinaten
	float a = world_pos.x / 32.0;
	float b = world_pos.y / 16.0;
	vec2 v = vec2((a + b) * 0.5, (b - a) * 0.5);
	vec2 p = v;
	if (view_turn == 1) {
		p = vec2(map_size - v.y, v.x);
	} else if (view_turn == 2) {
		p = map_size - v;
	} else if (view_turn == 3) {
		p = vec2(v.y, map_size - v.x);
	}
	vec2 uv = world_pos / GROUND_PERIOD;
	vec2 dx = dFdx(uv) * 0.75;
	vec2 dy = dFdy(uv) * 0.75;

	vec4 nz = texture(noise_tex, p * 0.05);
	vec4 nz_fine = texture(noise_tex, p * 0.37);

	vec2 muv = p / map_size;
	vec4 ma = texture(mask_a, muv);
	vec4 mb = texture(mask_b, muv);
	float n1 = nz_fine.r - 0.5;
	float n2 = nz_fine.g - 0.5;
	float n3 = nz.b - 0.5;

	float vary = texture(noise_tex, p * 0.031).r;

	// Grasland, je nach Fruchtbarkeit saftiger
	float fert = smoothstep(0.3, 0.8, mb.b + n3 * 0.35);
	vec4 g = soil_at(L_GRASS, uv, dx, dy, vary);
	if (fert > 0.01) {
		vec4 md = soil_at(L_MEADOW, uv, dx, dy, vary);
		g = mix(g, md, over(fert, md.a));
	}
	// etwas beruhigt, damit Gebäude und Wege sich klar abheben
	vec3 col = mix(mix(vec3(0.440, 0.468, 0.222), vec3(0.392, 0.468, 0.200), fert), g.rgb, 0.80);

	// trockene Erde (fruchtbare Stellen bleiben grünlich)
	float dry_w = mb.g + n1 * 0.5;
	if (dry_w > 0.05) {
		vec4 t = soil_at(L_DRY, uv, dx, dy, vary);
		col = mix(col, t.rgb, over(dry_w, t.a) * (1.0 - 0.8 * smoothstep(0.35, 0.95, mb.b + n3 * 0.3)));
	}
	// Waldboden
	float forest_w = ma.a + n2 * 0.5;
	if (forest_w > 0.05) {
		vec4 t = soil_at(L_FOREST, uv, dx, dy, vary);
		col = mix(col, t.rgb, over(forest_w, t.a) * 0.9);
	}
	// Sand
	float sand_w = ma.b + n1 * 0.45;
	if (sand_w > 0.05) {
		vec4 t = soil_at(L_SAND, uv, dx, dy, vary);
		col = mix(col, t.rgb, over(sand_w, t.a));
	}
	// Fels
	float rock_w = mb.r + n2 * 0.4;
	if (rock_w > 0.05) {
		vec4 t = soil_at(L_ROCK, uv, dx, dy, vary);
		float tint = mb.a - 0.5;
		vec3 rock = mix(t.rgb, t.rgb * vec3(1.15, 0.78, 0.64), smoothstep(0.0, -0.3, tint));
		rock = mix(rock, mix(rock * 1.25, vec3(0.88, 0.86, 0.82), 0.45), smoothstep(0.0, 0.3, tint));
		col = mix(col, rock, over(rock_w, t.a));
	}

	// Unter Bäumen liegt Schatten, auch schon am Waldrand
	col *= 1.0 - 0.20 * smoothstep(0.15, 0.9, ma.a);

	// Jahreszeit: wirkt auf alles Grüne, nicht auf Sand und Fels
	float green = smoothstep(-0.02, 0.05, col.g - col.r + 0.06) * (1.0 - smoothstep(0.3, 0.7, mb.r));
	vec3 aged = mix(vec3(dot(col, vec3(0.38, 0.50, 0.12))) * vec3(1.06, 1.0, 0.78), col, season_sat) * season_tint;
	col = mix(col, aged, green);

	// Großflächig wechseln saftige und sonnengebleichte Stellen
	float bleach = textureLod(noise_tex, p * 0.016 + 0.37, 3.0).a;
	col *= mix(vec3(0.95, 0.98, 0.95), vec3(1.07, 1.03, 0.95), smoothstep(0.30, 0.70, bleach));

	// Hügel: der Sonne zugewandte Hänge hell, abgewandte dunkler (die Sonne steht links)
	vec2 sun = view_dir(vec2(-1.0, 0.0));
	float slope = hills(p) - hills(p + sun * 2.4);
	col *= 1.0 + clamp(slope * 1.3, -0.13, 0.13);

	// Wasser
	float ww = ma.r + (n1 * 0.13 + n2 * 0.07) * smoothstep(0.1, 0.4, ma.r);
	if (ww > 0.12) {
		float tm = TIME * water_time_scale;
		float open = texture(mask_c, muv).r;
		float beach = smoothstep(0.02, 0.25, ma.b);
		// Uferstreifen aus Kies und feuchter Erde; die Böschung fällt zum Wasser hin ab
		vec4 gravel = soil_at(L_BED, uv, dx, dy, vary);
		col = mix(col, gravel.rgb * vec3(0.95, 0.90, 0.80), over(smoothstep(0.24, 0.46, ww) * (1.0 - beach), gravel.a) * 0.85);
		float bank = texture(mask_a, (p + sun * 0.45) / map_size).r - ma.r;
		col *= 1.0 + clamp(bank * 0.6, -0.14, 0.12) * smoothstep(0.12, 0.3, ww);
		// Wellen schwappen an den Strand, der Sand dahinter bleibt nass
		float lap = open * 0.022 * sin(tm * 0.8 + nz.b * 14.0);
		float line = 0.5 + lap;
		col *= mix(vec3(1.0), vec3(0.82, 0.78, 0.73), smoothstep(line - 0.20, line - 0.02, ww));

		// k: Weg vom Ufer (0..1 auf den ersten ein bis zwei Feldern), d: Tiefe weiter draußen
		float k = clamp((ww - line) / 0.46, 0.0, 1.0);
		float d = clamp(ma.g + n3 * 0.10 * open, 0.0, 1.0);
		float w0 = waves(p, tm);
		float tilt = (w0 - waves(p + sun * 0.22, tm)) * 0.42;
		// Grund, durch die Wellen verzerrt; Wasser verschluckt zuerst das Rot
		vec2 wob = vec2(tilt, w0 - 0.9) * 0.03;
		vec3 bed = textureGrad(ground, vec3(uv + wob, mix(L_BED, L_SAND, step(0.12, open))), dx, dy).rgb;
		float thick = 0.10 + 0.75 * k + 3.4 * d;
		vec3 trans = exp(-thick * vec3(2.3, 0.85, 0.80));
		vec3 body = mix(vec3(0.20, 0.45, 0.42), vec3(0.055, 0.215, 0.315), smoothstep(0.02, 0.75, d));
		body = mix(vec3(0.17, 0.33, 0.29), body, max(open, smoothstep(0.1, 0.3, d)));
		// Lichtnetze am Grund
		float net = 1.0 - abs(texture(noise_tex, p * 0.33 + tm * vec2(0.012, 0.008)).g + texture(noise_tex, p * 0.41 - tm * vec2(0.010, 0.011)).b - 1.0) * 5.0;
		bed *= 0.92 + 0.35 * max(net, 0.0) * (1.0 - smoothstep(0.0, 0.25, d));
		vec3 wc = bed * trans + body * (1.0 - trans);
		// Himmel spiegelt sich auf den Wellenrücken, die Sonne blitzt auf den Kämmen
		wc *= 1.0 + clamp(tilt * 1.6, -0.12, 0.14) * (0.35 + 0.65 * k);
		wc = mix(wc, vec3(0.62, 0.76, 0.82), clamp(0.06 + tilt * 0.8, 0.0, 0.18) * k);
		float glint = smoothstep(0.17, 0.27, tilt + 0.30 * (texture(noise_tex, p * 1.7 + tm * vec2(0.04, -0.03)).r - 0.5));
		wc += vec3(0.34, 0.32, 0.25) * glint * k;
		// Brandung: Schaumlinien laufen auf den Strand zu und lösen sich in Flecken auf
		float lace = texture(noise_tex, p * 0.85 + vec2(tm * 0.02, 0.0)).g;
		float roll = fract(k * 1.5 + tm * 0.055 + nz.g * 0.9);
		float crest = smoothstep(0.13, 0.0, roll) * smoothstep(1.0, 0.45, k) * smoothstep(0.40, 0.62, lace) * open;
		float rim = smoothstep(0.10, 0.0, k) * smoothstep(0.34, 0.58, lace) * (0.30 + 0.60 * open);
		wc = mix(wc, vec3(0.93, 0.95, 0.91), clamp(crest * 0.75 + rim, 0.0, 0.85));
		col = mix(col, wc, smoothstep(line - 0.012, line + 0.020, ww));
	}

	// Straßen und Plätze im aktuellen Feld
	ivec2 cell = ivec2(floor(p));
	vec2 l = fract(p);
	vec4 here = fetch(cell);
	float flags = floor(here.b * 255.0 + 0.5);
	bool inside = p.x >= 0.0 && p.y >= 0.0 && p.x < map_size && p.y < map_size;
	if (inside) {
		bool water_here = is_water(ttype(here));
		// Umgebung: nächstes offenes Feld, nächste Straße, nächstes Gebäude
		float open_x = 9.0;
		float open_y = 9.0;
		float open_diag = 9.0;
		float near_way = 9.0;
		float near_lot = 9.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				if (i == 0 && j == 0) {
					continue;
				}
				float f = flag(cell + ivec2(i, j));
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
		float fray = n1 * 0.22 + (texture(noise_tex, p * 0.21).b - 0.5) * 0.24;
		// Festgetretene Erde: unter Gebäuden, am Straßenrand und um die Häuser
		vec4 earth_s = vec4(0.0);
		if (flags > 0.0 || near_way < 0.6 || near_lot < 0.6) {
			earth_s = soil_at(L_EARTH, uv, dx, dy, vary);
			fray += (earth_s.a - 0.5) * 0.10;
		}
		vec3 earth = earth_s.rgb;
		float earth_w = 0.0;
		if (flags == 4.0) {
			earth_w = mix(0.72, 0.97, smoothstep(0.0, 0.3, edge + fray));
		} else if (flags != 1.0 && flags != 2.0) {
			float reach = flags == 3.0 ? 0.42 : 0.24;
			earth_w = 0.75 * smoothstep(reach, 0.0, min(near_way + 0.03, near_lot) + fray);
		}
		if (!water_here) {
			col = mix(col, earth, earth_w);
		}
		float e = flag(cell + ivec2(1, 0));
		float w = flag(cell + ivec2(-1, 0));
		float s = flag(cell + ivec2(0, 1));
		float n = flag(cell + ivec2(0, -1));
		bool way_e = is_way(e);
		bool way_w = is_way(w);
		bool way_s = is_way(s);
		bool way_n = is_way(n);
		if (flags == 2.0 && !water_here) {
			float border = 1.0;
			if (e != 2.0) border = min(border, 1.0 - l.x);
			if (w != 2.0) border = min(border, l.x);
			if (s != 2.0) border = min(border, 1.0 - l.y);
			if (n != 2.0) border = min(border, l.y);
			// einspringende Ecken
			vec2 far = 1.0 - l;
			if (!is_plaza(cell + ivec2(1, 1))) border = min(border, max(far.x, far.y));
			if (!is_plaza(cell + ivec2(-1, 1))) border = min(border, max(l.x, far.y));
			if (!is_plaza(cell + ivec2(1, -1))) border = min(border, max(far.x, l.y));
			if (!is_plaza(cell + ivec2(-1, -1))) border = min(border, max(l.x, l.y));
			// Einlagen nur, wo alle vier Felder um die Ecke zum Platz gehören
			ivec2 k = ivec2(floor(p + 0.5));
			float medal = 1.0;
			if ((k.x + k.y) % 2 == 0 && is_plaza(k) && is_plaza(k - ivec2(1, 0)) && is_plaza(k - ivec2(0, 1)) && is_plaza(k - ivec2(1, 1))) {
				vec2 q = abs(p - vec2(k));
				medal = max(q.x, q.y);
			}
			vec3 slab = plaza_slabs(p, border, medal, nz_fine.a * 0.6 + nz.g * 0.4);
			col = mix(col * 0.7, slab, smoothstep(0.0, 0.03, border));
		} else if (flags == 3.0 && !water_here) {
			// Feldweg: Karrenspuren entlang der Mittellinien zu den Nachbarfeldern
			vec2 c = l - 0.5;
			float line = (way_e || way_w || way_s || way_n) ? 9.0 : length(c);
			if (way_e) line = min(line, length(vec2(c.x - clamp(c.x, 0.0, 0.5), c.y)));
			if (way_w) line = min(line, length(vec2(c.x - clamp(c.x, -0.5, 0.0), c.y)));
			if (way_s) line = min(line, length(vec2(c.x, c.y - clamp(c.y, 0.0, 0.5))));
			if (way_n) line = min(line, length(vec2(c.x, c.y - clamp(c.y, -0.5, 0.0))));
			float wob = n1 * 0.10 + (texture(noise_tex, p * 1.3).g - 0.5) * 0.07;
			float body = smoothstep(0.37, 0.25, line + wob);
			float fine = texture(noise_tex, p * 1.9).r;
			vec3 soil = earth * 1.04;
			float rut = smoothstep(0.065, 0.0, abs(line + wob * 0.6 - 0.135)) * (0.45 + 0.8 * nz_fine.b);
			soil *= 1.0 - 0.30 * rut;
			// aufgeworfener Rand neben den Spuren
			soil *= 1.0 + 0.10 * smoothstep(0.03, 0.0, abs(line + wob * 0.6 - 0.205));
			// Grasnarbe zwischen den Spuren
			float tuft = smoothstep(0.075, 0.02, line) * smoothstep(0.42, 0.62, fine + n2 * 0.5);
			vec3 way = mix(soil, col * 0.92, tuft * 0.85);
			col = mix(col, way, body);
		} else if (flags == 1.0 && !water_here) {
			// Straße: bis an die Häuser heran, zur Wiese hin lösen sich die Steine unregelmäßig auf
			float body = edge - 0.09 + fray * 0.75;
			vec4 stones = textureGrad(ground, vec3(uv, L_PAVING), dx, dy) * vec4(0.98, 0.91, 0.82, 1.0);
			// stellenweise liegt Erde über den Steinen
			vec3 road = mix(stones.rgb, earth, 0.75 * smoothstep(0.56, 0.74, nz_fine.r * 0.55 + nz.g * 0.45 + (earth_s.a - 0.5) * 0.12));
			// ausgefahrene Mitte etwas heller, Rand staubig
			road *= 0.93 + 0.09 * smoothstep(0.1, 0.45, min(edge, 0.5));
			col = mix(col, earth, smoothstep(-0.12, 0.02, body));
			col = mix(col, road, smoothstep(0.0, 0.05, body - stones.a * 0.16));
		}
	}

	// Raster
	if (show_grid && inside) {
		float gl = min(min(l.x, 1.0 - l.x), min(l.y, 1.0 - l.y));
		col *= mix(0.82, 1.0, smoothstep(0.0, 0.025, gl));
	}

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

	// Kartenrand
	float edge_d = min(min(p.x, p.y), min(map_size - p.x, map_size - p.y));
	// das Land läuft hinter der Grenze weiter und versinkt langsam im Dunst; ein feiner Strich zeigt die Grenze
	col *= mix(0.62, 1.0, smoothstep(-1.2, 0.0, edge_d));
	col = mix(col, vec3(0.93, 0.80, 0.52), 0.18 * smoothstep(0.07, 0.03, abs(edge_d)));
	col = mix(col, border_color.rgb, smoothstep(-1.0, -22.0, edge_d + 3.0 * n3));

	COLOR = vec4(col, 1.0);
}
