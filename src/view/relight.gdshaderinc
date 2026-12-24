// Gemeinsames für das Echtzeitlicht der Grafikstufe Ultra, siehe relight.gd.
// Alle Objekte und der Boden zeichnen sich zweimal: einmal als Form (Richtung und Höhe jeder Fläche) auf eine eigene
// Leinwand, einmal farbig. Die Formleinwand steht auf dem Kopf, daran erkennt der Shader den Durchgang.

const float LIGHT_RANGE = 3.2;      // hellster Wert der Lichtleinwand; sie speichert die Wurzel davon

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

// Farbe unter dem Licht der Lichtleinwand; helle Stellen laufen weich aus, damit Marmor seine Zeichnung behält
vec3 lit(sampler2D light_map, vec2 at, vec3 c) {
	vec3 l = textureLod(light_map, at, 0.0).rgb;
	c *= l * l * LIGHT_RANGE;
	vec3 over = max(c - 0.78, 0.0);
	return min(c, 0.78) + over / (1.0 + over * 2.6);
}
