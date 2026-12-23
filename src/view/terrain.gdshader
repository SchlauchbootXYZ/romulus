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

uniform sampler2D height_map : filter_linear, repeat_disable;   // Höhe je Feldecke in Schritten
uniform float rise = 8.0;                                       // Pixel je Schritt

varying vec2 world_pos;        // Lage auf dem flachen Raster, ohne Geländehöhe
varying vec2 incline;           // Anstieg in Blickrichtung x und y, Pixel je Feld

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

float height_at(vec2 w) {
	vec2 t = to_tile(w);
	vec2 c = clamp(t, vec2(0.0), vec2(map_size));
	float out_d = length(t - c);
	if (out_d < 0.01) {
		return textureLod(height_map, (c + 0.5) / (map_size + 1.0), 0.0).r * 255.0 * rise;
	}
	// Jenseits der Karte wird das Randprofil mit dem Abstand immer weicher und läuft flach aus.
	// Starr verlängert würfe es harte Licht- und Schattenkeile bis in den Dunst.
	float sum = 0.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 q = clamp(c + vec2(float(i), float(j)) * out_d * 0.45, vec2(0.0), vec2(map_size));
			sum += textureLod(height_map, (q + 0.5) / (map_size + 1.0), 0.0).r;
		}
	}
	return sum / 25.0 * 255.0 * rise * smoothstep(20.0, 0.0, out_d);
}

void vertex() {
	world_pos = VERTEX;
	// Mittel über zwei Felder, damit Hangkanten weich ausleuchten
	const vec2 X = vec2(32.0, 16.0);
	const vec2 Y = vec2(-32.0, 16.0);
	incline = vec2(height_at(VERTEX + X) - height_at(VERTEX - X), height_at(VERTEX + Y) - height_at(VERTEX - Y)) * 0.5;
	VERTEX.y -= height_at(VERTEX);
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

// Neigung der Wasseroberfläche (RG), Schaumgewebe (B) und Lichtnetz (A), mitgeführt von der Strömung.
// Zwei versetzte Phasen blenden ineinander, damit das Bild trotz ständiger Verschiebung nicht zerfließt.
vec4 carried(vec2 p, vec2 flow, float tm, float scale, float pace) {
	float t = tm * pace;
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
		vec3 rock = mix(t.rgb, t.rgb * vec3(1.04, 0.84, 0.72), smoothstep(0.0, -0.3, tint));
		rock = mix(rock, mix(rock * 1.25, vec3(0.88, 0.86, 0.82), 0.45), smoothstep(0.0, 0.3, tint));
		col = mix(col, rock, over(rock_w, t.a));
	}

	// Hänge trocknen aus: helles, dürres Gras an den steilen Stellen
	float steep = length(incline) / rise;
	float worn = (steep * 0.50 + n1 * 0.75 + n3 * 0.45 - ma.a * 0.3) * (1.0 - mb.r) * smoothstep(0.1, 0.5, steep);
	if (worn > 0.05) {
		vec4 t = soil_at(mb.g > 0.5 ? L_SAND : L_DRY, uv, dx, dy, vary);
		col = mix(col, mix(t.rgb, vec3(0.50, 0.44, 0.26), 0.35), over(worn * 0.8, t.a) * 0.55);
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
		if (river > 0.01 && speed > 0.02) {
			vec2 along = flow / speed;
			float strand = 0.0;
			for (int i = -4; i <= 4; i++) {
				strand += streak(TILT * (p + along * float(i) * 0.15), TILT * flow, tm);
			}
			strand /= 9.0;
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
		foam += open * smoothstep(0.30, 0.8, d) * smoothstep(0.52, 0.80, lace + dot(swell, sun) * 1.4) * 0.35;
		wc = mix(wc, vec3(0.94, 0.95, 0.91) * (0.90 + 0.14 * clamp(lit, -0.5, 0.5)), clamp(foam, 0.0, 0.90));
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
		float fray = n1 * 0.26 + (texture(noise_tex, p * 0.21).b - 0.5) * 0.30 + (texture(noise_tex, p * 0.83).a - 0.5) * 0.16;
		// Festgetretene Erde: unter Gebäuden, am Straßenrand und um die Häuser
		vec4 earth_s = vec4(0.0);
		float trail = texture(trail_map, muv).r;
		if (flags > 0.0 || near_way < 0.6 || near_lot < 0.6 || trail > 0.02) {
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
		if (is_open(flags)) {
			// Trampelpfad: in der Mitte blanke Erde, zum Rand hin nur niedergetretenes Gras
			float worn = trail + n1 * 0.45 + (earth_s.a - 0.5) * 0.20 - 0.06;
			col *= 1.0 - 0.07 * smoothstep(0.12, 0.45, worn) * step(0.02, trail);
			earth_w = max(earth_w, 0.80 * smoothstep(0.38, 0.72, worn) * step(0.02, trail));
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
			// zur Wiese hin fehlen Platten, in den Fugen steht Gras
			float loose = edge + (hash12(floor(p * 3.0)) - 0.45) * 0.24 + fray * 0.55;
			vec3 gap = mix(earth, g.rgb, smoothstep(0.40, 0.62, nz_fine.b + n2 * 0.4));
			vec2 joint = min(fract(p * 3.0), 1.0 - fract(p * 3.0));
			float weed = smoothstep(0.09, 0.03, min(joint.x, joint.y)) * smoothstep(0.75, 0.15, edge) * smoothstep(0.44, 0.60, nz_fine.a + n1 * 0.3);
			slab = mix(slab, g.rgb * 0.92, 0.80 * weed);
			slab = mix(gap, slab, smoothstep(0.02, 0.09, loose));
			col = mix(col * 0.7, slab, smoothstep(0.0, 0.03, border + step(edge, 0.45) * 0.03));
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
			float body = edge - 0.09 + fray * 0.95;
			vec4 stones = textureGrad(ground, vec3(uv, L_PAVING), dx, dy) * vec4(0.98, 0.91, 0.82, 1.0);
			// stellenweise liegt Erde über den Steinen
			vec3 road = mix(stones.rgb, earth, 0.75 * smoothstep(0.56, 0.74, nz_fine.r * 0.55 + nz.g * 0.45 + (earth_s.a - 0.5) * 0.12));
			// ausgefahrene Mitte etwas heller, Rand staubig
			road *= 0.93 + 0.09 * smoothstep(0.1, 0.45, min(edge, 0.5));
			col = mix(col, earth, smoothstep(-0.12, 0.02, body));
			col = mix(col, road, smoothstep(0.0, 0.05, body - stones.a * 0.16));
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
		col = mix(col, heaven, puddle * 0.62);
		col += vec3(0.05, 0.055, 0.065) * wet * smoothstep(0.45, 0.75, nz_fine.g) * float(way_here);
		if (rain > 0.01) {
			col += vec3(0.20, 0.22, 0.24) * drops(p, 0.75 * rain) * max(puddle, on_water);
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

	// Licht von links: Hänge, die nach links abfallen, leuchten, die andere Seite liegt im Schatten
	// weich begrenzt, damit an steilen Stellen keine Kante entsteht
	float tilt = dot(incline / rise, vec2(0.19, -0.15));
	col *= 1.0 + (tilt > 0.0 ? 0.24 : 0.40) * tanh(tilt / (tilt > 0.0 ? 0.24 : 0.40));

	// Kartenrand
	float edge_d = min(min(p.x, p.y), min(map_size - p.x, map_size - p.y));
	// das Land läuft hinter der Grenze weiter und versinkt langsam im Dunst; ein feiner Strich zeigt die Grenze
	col *= mix(0.70, 1.0, smoothstep(-9.0, 0.0, edge_d));
	col = mix(col, vec3(0.93, 0.80, 0.52), 0.18 * smoothstep(0.07, 0.03, abs(edge_d)));
	col = mix(col, border_color.rgb, smoothstep(-1.0, -22.0, edge_d + 3.0 * n3));

	COLOR = vec4(col, 1.0);
}
