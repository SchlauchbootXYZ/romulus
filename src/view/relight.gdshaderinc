// Gemeinsames für das Echtzeitlicht der Grafikstufe Ultra, siehe relight.gd.
// Alle Objekte und der Boden zeichnen sich zweimal: einmal als Form (Richtung und Höhe jeder Fläche) auf eine eigene
// Leinwand, einmal farbig. Die Formleinwand steht auf dem Kopf, daran erkennt der Shader den Durchgang.

const float LIGHT_RANGE = 6.0;      // hellster Wert der Lichtleinwand; sie speichert die Wurzel davon
const float EXPOSURE = 0.62;

// Licht, das in den älteren Bildern schon steckt (Vormittag, Sonne links oben, siehe tools/art/lib.py)
const vec3 BAKED = vec3(-0.49, 0.09, 0.867);
const vec3 BAKED_SUN = vec3(3.30, 2.85, 2.25);
const vec3 BAKED_SKY = vec3(0.60, 0.72, 0.95);

bool is_shape_pass(mat4 canvas) {
	return determinant(mat2(canvas[0].xy, canvas[1].xy)) < 0.0;
}

// n: Flächenrichtung im Bild (rechts, oben); h: Höhe über dem tiefsten Punkt der Karte in Spielpixeln.
// Richtung 7 + 6 Bit, Höhe 9 Bit, 2 Bit für die Art
const float K_SOLID = 0.0;
const float K_WATER = 1.0;
const float K_THIN = 2.0;       // Figuren und andere Bilder ohne Formbild
const float K_GROUND = 3.0;

vec4 pack_shape(vec2 n, float h, float what) {
	float y = clamp(floor(h + 0.5), 0.0, 511.0);
	vec2 q = floor(clamp(n * 0.5 + 0.5, 0.0, 1.0) * vec2(127.0, 63.0) + 0.5);
	return vec4((q.x * 2.0 + floor(y / 256.0)) / 255.0, (q.y * 4.0 + what) / 255.0, mod(y, 256.0) / 255.0, 1.0);
}

float shape_height(vec4 s) {
	vec3 b = floor(s.rgb * 255.0 + 0.5);
	return b.z + 256.0 * mod(b.x, 2.0);
}

float shape_kind(vec4 s) {
	return mod(floor(s.g * 255.0 + 0.5), 4.0);
}

// Flächenrichtung in der Welt: x = Bildschirm nach rechts, y = waagerecht zur Kamera hin, z = nach oben
vec3 shape_normal(vec4 s) {
	vec2 b = floor(s.rg * 255.0 + 0.5);
	vec2 v = vec2(floor(b.x / 2.0) / 127.0, floor(b.y / 4.0) / 63.0) * 2.0 - 1.0;
	float w = sqrt(max(1.0 - dot(v, v), 0.0));
	return normalize(vec3(v.x, w * 0.866 - v.y * 0.5, v.y * 0.866 + w * 0.5));
}

// Bildschirmlage auf der Karte (y nach unten) und Höhe -> Ort in derselben Welt; ein Feld ist 45 Einheiten breit
vec3 shape_place(vec2 at, float h) {
	return vec3(at.x, (at.y + h) * 2.0, h / 0.866);
}

// Geländehöhe unter einem Punkt, der auf dem Boden steht und dessen Bildschirmlage bekannt ist. Am Hang nähert sich die
// Rechnung nur langsam (wie Defs.screen_to_tile); mit einer guten Schätzung h genügen wenige Schritte.
float ground_under(sampler2D heights, vec2 at, float size, int turn, float rise, float h, int steps) {
	for (int i = 0; i < steps; i++) {
		vec2 q = vec2(at.x / 32.0, (at.y + h) / 16.0);
		vec2 v = vec2((q.x + q.y) * 0.5, (q.y - q.x) * 0.5);
		vec2 t = turn == 1 ? vec2(size - v.y, v.x) : (turn == 2 ? size - v : (turn == 3 ? vec2(v.y, size - v.x) : v));
		h = textureLod(heights, (clamp(t, vec2(0.0), vec2(size)) + 0.5) / (size + 1.0), 0.0).r * 255.0 * rise;
	}
	return h;
}

// Offener Himmel über einer Fläche, ohne Rücksicht auf Nachbarn
float dome(vec3 n) {
	return 0.62 + 0.38 * n.z;
}

vec3 to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 to_screen(vec3 c) {
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}

// Filmkurve: Lichter laufen weich aus, Schatten behalten Farbe; dazu die Umkehrung
vec3 film(vec3 x) {
	return clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

vec3 unfilm(vec3 y) {
	y = min(y, vec3(0.93));
	vec3 a = 2.51 - 2.43 * y;
	vec3 b = 0.03 - 0.59 * y;
	return (-b + sqrt(max(b * b + 4.0 * a * 0.14 * y, vec3(0.0)))) / (2.0 * a);
}

// Stoff ohne Licht aus einem Bild, in das der Vormittag schon eingemalt ist
vec3 unlit(vec3 c, vec3 n) {
	return unfilm(to_linear(c)) / (EXPOSURE * (BAKED_SKY * dome(n) + BAKED_SUN * max(dot(n, BAKED), 0.0)));
}

vec3 shine(sampler2D light_map, vec2 at, vec3 stuff, float open) {
	vec4 l = textureLod(light_map, at, 0.0);
	vec3 light = l.rgb * l.rgb * LIGHT_RANGE * mix(1.0, open, l.a);      // Alpha: Anteil des Himmelslichts
	return to_screen(film(stuff * light * EXPOSURE));
}

// Farbe unter dem Licht der Lichtleinwand. form: Formbild an dieser Stelle; Alpha = offener Himmel bei Bildern ohne
// eingemaltes Licht (tools/art/hd.py), 1 bei den älteren
vec3 lit(sampler2D light_map, vec2 at, vec3 c, vec4 form) {
	vec2 v = form.rg * 2.0 - 1.0;
	if (form.b > 0.99 && abs(v.x) + abs(v.y) < 0.04) {
		v = vec2(-0.05, 0.25);           // ohne Formbild, wie im Formdurchgang
	}
	float w = sqrt(max(1.0 - dot(v, v), 0.0));
	vec3 n = normalize(vec3(v.x, w * 0.866 - v.y * 0.5, v.y * 0.866 + w * 0.5));
	if (form.a < 0.992) {
		// in der Kette aus Filmkurve und Farbstimmung gewinnen Farben an Kraft, das wird hier vorweggenommen
		vec3 stuff = to_linear(c);
		return shine(light_map, at, mix(vec3(dot(stuff, vec3(0.25, 0.6, 0.15))), stuff, 0.80) * 0.84, form.a / dome(n));
	}
	return shine(light_map, at, unlit(c, n), 1.0);
}

// Blankes Metall (tools/art/hd.py schreibt dafür überall denselben Himmelsanteil 0,8 ins Formbild): Bronze und Gold spiegeln
// Himmel und Boden und blitzen in der Sonne. wide = Formbild aus einer gröberen Stufe, daran fallen einzelne Punkte auf,
// deren Umgebungslicht nur zufällig passt.
float metal_at(vec3 c, float open, float wide) {
	float even = (1.0 - smoothstep(0.004, 0.012, abs(open - 0.8))) * (1.0 - smoothstep(0.02, 0.07, abs(wide - 0.8)));
	float yellow = c.g / max(c.r, 0.02);
	return even * smoothstep(1.62, 1.95, c.r / max(c.b, 0.02)) * smoothstep(0.52, 0.62, yellow) * smoothstep(0.85, 0.80, yellow);
}

vec3 lit_metal(sampler2D light_map, vec2 at, vec3 c, vec4 form, vec3 to_sun) {
	vec2 v = form.rg * 2.0 - 1.0;
	float w = sqrt(max(1.0 - dot(v, v), 0.0));
	vec3 n = normalize(vec3(v.x, w * 0.866 - v.y * 0.5, v.y * 0.866 + w * 0.5));
	const vec3 EYE = vec3(0.0, 0.866, 0.5);
	vec4 l = textureLod(light_map, at, 0.0);
	vec3 light = l.rgb * l.rgb * LIGHT_RANGE;
	vec3 sky = light * l.a / dome(n);
	vec3 sun = light * (1.0 - l.a) / max(dot(n, to_sun), 0.22);
	vec3 r = reflect(-EYE, n);
	float shiny = max(dot(n, normalize(to_sun + EYE)), 0.0);
	vec3 around = mix(vec3(0.30, 0.24, 0.16), vec3(1.0), smoothstep(-0.35, 0.45, r.z)) * (sky + sun * 0.10) + sky * 0.9 * smoothstep(0.25, 0.0, abs(r.z - 0.12));
	vec3 stuff = to_linear(c);
	stuff = mix(vec3(dot(stuff, vec3(0.25, 0.6, 0.15))), stuff, 0.92);
	vec3 seen = stuff * light * 0.50 + stuff * around * 0.75 + mix(stuff, vec3(0.55, 0.45, 0.30), 0.35) * sun * (pow(shiny, 14.0) * 0.9 + pow(shiny, 70.0) * 3.2);
	return to_screen(film(seen * EXPOSURE));
}

// Flache Zeichnungen am Boden
vec3 lit_flat(sampler2D light_map, vec2 at, vec3 c) {
	return shine(light_map, at, unlit(c, vec3(0.0, 0.0, 1.0)), 1.0);
}

// Boden: form = feine Flächenrichtung im Bild (RG) und offener Himmel (B). Die Lichtleinwand kennt nur die große Form des
// Geländes, darum verteilt sich das Sonnenlicht hier auf die einzelnen Steine und Halme.
vec3 lit_ground(sampler2D light_map, vec2 at, vec3 c, vec3 form, vec3 to_sun) {
	vec2 v = form.rg * 2.0 - 1.0;
	float w = sqrt(max(1.0 - dot(v, v), 0.0));
	vec3 n = normalize(vec3(v.x, w * 0.866 - v.y * 0.5, v.y * 0.866 + w * 0.5));
	vec4 l = textureLod(light_map, at, 0.0);
	float sun = min(max(dot(n, to_sun), 0.0) / max(to_sun.z, 0.22), 1.9);
	float sky = form.b / 0.88;
	vec3 light = l.rgb * l.rgb * LIGHT_RANGE * mix(sun * mix(0.6, 1.0, sky), sky, l.a);
	return to_screen(film(unlit(c, vec3(0.0, 0.0, 1.0)) * light * EXPOSURE));
}
