shader_type canvas_item;
// Boden der Stadtkarte: Übergänge zwischen Geländetypen, animiertes Wasser, Straßen, Overlays.
// map_data: R = Geländetyp, G = Fruchtbarkeit, B = Belegung (1 Straße, 2 Platz, 3 Feldweg, 4 bebaut, 5 Grünanlage), A = Overlay (0 = keins)

uniform sampler2D map_data : filter_nearest, repeat_disable;
uniform sampler2DArray ground : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Weich interpolierte Gewichtsfelder (4-fache Auflösung):
// mask_a: R Wasser, G tiefes Wasser, B Sand, A Wald
// mask_b: R Fels (alle), G trockene Erde, B Fruchtbarkeit, A Felsfärbung (0.5 neutral, <0.5 Erz, >0.5 Marmor)
uniform sampler2D mask_a : filter_linear, repeat_disable;
uniform sampler2D mask_b : filter_linear, repeat_disable;
uniform float map_size = 128.0;
uniform bool show_grid = false;
uniform int overlay_mode = 0;
uniform float water_time_scale = 1.0;
uniform vec4 border_color : source_color = vec4(0.07, 0.055, 0.045, 1.0);

varying vec2 world_pos;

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

// Lehmfarbenes Steinpflaster (Voronoi) in Feldkoordinaten
// a = Zufallswert je Stein, damit am Straßenrand ganze Steine fehlen
vec4 cobbles(vec2 p) {
	vec2 sp = p * 5.0;
	vec2 cell = floor(sp);
	vec2 fr = fract(sp);
	float f1 = 8.0;
	float f2 = 8.0;
	vec2 id = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 h = hash22(cell + o);
			vec2 r = o + 0.15 + h * 0.7 - fr;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
				id = cell + o;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	float edge = sqrt(f2) - sqrt(f1);
	float h = hash12(id);
	vec3 stone = mix(vec3(0.59, 0.45, 0.31), vec3(0.77, 0.64, 0.47), h);
	stone *= 0.92 + 0.16 * hash12(id + 7.0);
	// leichte Wölbung der Steine
	stone *= 0.85 + 0.25 * smoothstep(0.0, 0.5, edge);
	vec3 mortar = vec3(0.49, 0.35, 0.23);
	return vec4(mix(mortar, stone, smoothstep(0.03, 0.12, edge)), hash12(id + 3.0));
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
	col *= mix(0.62, 1.0, smoothstep(0.0, 0.07, seam));
	col *= 0.84 + 0.30 * weather;
	return col;
}

float box_sd(vec2 p, vec2 center, vec2 half_size) {
	vec2 d = abs(p - center) - half_size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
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
	vec2 p = vec2((a + b) * 0.5, (b - a) * 0.5);
	vec2 uv = p * 0.125;

	vec4 nz = texture(noise_tex, p * 0.05);
	vec4 nz_fine = texture(noise_tex, p * 0.37);

	vec2 muv = p / map_size;
	vec4 ma = texture(mask_a, muv);
	vec4 mb = texture(mask_b, muv);
	float n1 = nz_fine.r - 0.5;
	float n2 = nz_fine.g - 0.5;
	float n3 = nz.b - 0.5;

	// Grasland, je nach Fruchtbarkeit saftiger
	vec3 grass = texture(ground, vec3(uv, 0.0)).rgb;
	vec3 meadow = texture(ground, vec3(uv * 1.07 + 0.31, 1.0)).rgb;
	float fert = smoothstep(0.3, 0.8, mb.b + n3 * 0.35);
	vec3 col = mix(grass, meadow, fert);

	// trockene Erde (fruchtbare Stellen bleiben grünlich)
	float dry_w = smoothstep(0.35, 0.65, mb.g + n1 * 0.5);
	vec3 dry = texture(ground, vec3(uv, 5.0)).rgb;
	dry = mix(dry, mix(grass, meadow, 0.4), smoothstep(0.35, 0.95, mb.b + n3 * 0.3) * 0.85);
	col = mix(col, dry, dry_w);

	// Waldboden
	vec4 forest_s = texture(ground, vec3(uv, 2.0));
	float forest_w = smoothstep(0.35, 0.7, ma.a + n2 * 0.5 + (forest_s.a - 0.5) * 0.3);
	col = mix(col, forest_s.rgb, forest_w * 0.8);

	// Sand
	vec4 sand_s = texture(ground, vec3(uv, 4.0));
	float sand_w = smoothstep(0.38, 0.62, ma.b + n1 * 0.45 + (sand_s.a - 0.4) * 0.3);
	col = mix(col, sand_s.rgb, sand_w);

	// Fels
	vec4 rock_s = texture(ground, vec3(uv, 3.0));
	vec3 rock = rock_s.rgb;
	float tint = mb.a - 0.5;
	rock = mix(rock, rock * vec3(1.15, 0.78, 0.64), smoothstep(0.0, -0.3, tint));
	rock = mix(rock, mix(rock, vec3(0.88, 0.86, 0.82), 0.6), smoothstep(0.0, 0.3, tint));
	float rock_w = smoothstep(0.35, 0.6, mb.r + n2 * 0.4 + (rock_s.a - 0.6) * 0.4);
	col = mix(col, rock, rock_w);

	// Feine Struktur für die Nahansicht
	col *= 0.88 + 0.24 * texture(noise_tex, p * 0.83).g;

	// Großflächige Helligkeitsvariation
	col *= 0.9 + 0.2 * nz.a;

	// Wasser
	float ww = ma.r + n1 * 0.32 + n2 * 0.12;
	if (ww > 0.2) {
		float deep = smoothstep(0.25, 0.85, ma.g + n3 * 0.3);
		float tm = TIME * water_time_scale;
		vec2 wuv1 = p * 0.11 + vec2(tm * 0.012, tm * 0.007);
		vec2 wuv2 = p * 0.19 - vec2(tm * 0.009, -tm * 0.011);
		float w1 = texture(noise_tex, wuv1).g;
		float w2 = texture(noise_tex, wuv2).b;
		float waves = w1 * 0.6 + w2 * 0.4;
		vec3 shallow_col = vec3(0.27, 0.56, 0.56);
		vec3 deep_col = vec3(0.09, 0.27, 0.40);
		vec3 wc = mix(shallow_col, deep_col, deep);
		// Grund schimmert im flachen Wasser durch
		vec3 bed = mix(sand_s.rgb, texture(ground, vec3(uv, 6.0)).rgb, 0.5);
		wc = mix(bed * vec3(0.55, 0.78, 0.78), wc, 0.5 + 0.5 * deep);
		wc *= 0.88 + 0.28 * waves;
		float sparkle = smoothstep(0.72, 0.86, w1 * w2 * 1.9);
		wc += vec3(0.28, 0.30, 0.26) * sparkle * (0.4 + 0.6 * deep);
		float shore = smoothstep(0.47, 0.53, ww);
		// Gischt am Ufer
		float foam_band = smoothstep(0.47, 0.52, ww) * (1.0 - smoothstep(0.53, 0.66, ww));
		float foam = foam_band * smoothstep(0.3, 0.65, texture(noise_tex, p * 0.6 + vec2(tm * 0.03, 0.0)).g);
		wc = mix(wc, vec3(0.86, 0.90, 0.86), foam * 0.7);
		// nasser Uferstreifen
		col *= mix(1.0, 0.8, smoothstep(0.25, 0.47, ww));
		col = mix(col, wc, shore);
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
		float grain = texture(noise_tex, p * 1.7).r;
		vec3 earth = mix(vec3(0.53, 0.40, 0.26), vec3(0.72, 0.57, 0.39), clamp(nz_fine.a * 0.65 + grain * 0.45, 0.0, 1.0));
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
			vec3 soil = mix(vec3(0.50, 0.38, 0.24), vec3(0.71, 0.56, 0.38), clamp(nz_fine.a * 0.6 + fine * 0.5, 0.0, 1.0));
			float rut = smoothstep(0.065, 0.0, abs(line + wob * 0.6 - 0.135)) * (0.45 + 0.8 * nz_fine.b);
			soil *= 1.0 - 0.27 * rut;
			// Steinchen
			vec2 pc = floor(p * 22.0);
			float peb = step(0.94, hash12(pc)) * smoothstep(0.42, 0.25, length(fract(p * 22.0) - 0.5));
			soil = mix(soil, vec3(0.74, 0.66, 0.54), peb * 0.7);
			// Grasnarbe zwischen den Spuren
			float tuft = smoothstep(0.075, 0.02, line) * smoothstep(0.42, 0.62, fine + n2 * 0.5);
			vec3 way = mix(soil, col * 0.92, tuft * 0.85);
			col = mix(col, way, body);
		} else if (flags == 1.0 && !water_here) {
			// Straße: bis an die Häuser heran, zur Wiese hin lösen sich die Steine unregelmäßig auf
			float body = edge - 0.09 + fray * 0.75;
			vec4 stones = cobbles(p);
			vec3 clay = mix(vec3(0.59, 0.45, 0.30), vec3(0.74, 0.60, 0.42), nz_fine.a);
			vec3 road = mix(stones.rgb, clay, 0.25 + 0.6 * smoothstep(0.5, 0.75, nz_fine.r * 0.6 + nz.g * 0.5));
			road *= 0.9 + 0.2 * grain;
			// ausgefahrene Mitte etwas heller, Rand staubig
			road *= 0.93 + 0.09 * smoothstep(0.1, 0.45, min(edge, 0.5));
			col = mix(col, earth, smoothstep(-0.12, 0.02, body));
			col = mix(col, road, smoothstep(0.0, 0.05, body - stones.a * 0.16));
		} else if (flags > 0.0 && flags < 4.0) {
			float m = 0.16;
			float sd = box_sd(l, vec2(0.5), vec2(0.5 - m));
			float hw = 0.5 - m;
			if (way_e) sd = min(sd, box_sd(l, vec2(0.75, 0.5), vec2(0.25 + 0.01, hw)));
			if (way_w) sd = min(sd, box_sd(l, vec2(0.25, 0.5), vec2(0.25 + 0.01, hw)));
			if (way_s) sd = min(sd, box_sd(l, vec2(0.5, 0.75), vec2(hw, 0.25 + 0.01)));
			if (way_n) sd = min(sd, box_sd(l, vec2(0.5, 0.25), vec2(hw, 0.25 + 0.01)));
			// Holzbrücke: Bohlen quer zur Laufrichtung
			bool along_x = way_e || way_w;
			float coord = along_x ? l.x : l.y;
			float plank = fract(coord * 7.0);
			vec3 wood = mix(vec3(0.42, 0.30, 0.19), vec3(0.55, 0.40, 0.25), hash12(vec2(floor(coord * 7.0), float(cell.x + cell.y * 131))));
			wood *= mix(0.65, 1.0, smoothstep(0.0, 0.12, min(plank, 1.0 - plank)));
			float rail = smoothstep(-0.05, -0.015, sd);
			wood = mix(wood, vec3(0.30, 0.21, 0.13), rail);
			float shadow = smoothstep(0.08, 0.0, sd) * 0.45;
			col *= 1.0 - shadow;
			col = mix(col, wood, smoothstep(0.004, -0.004, sd));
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

	// Kartenrand
	float edge_d = min(min(p.x, p.y), min(map_size - p.x, map_size - p.y));
	col *= mix(0.75, 1.0, smoothstep(0.0, 2.5, edge_d));
	col = mix(col, border_color.rgb, smoothstep(0.0, -1.5, edge_d));

	COLOR = vec4(col, 1.0);
}
