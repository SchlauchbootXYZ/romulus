shader_type canvas_item;
// Alles vom gemeinsamen Bild der Landschaft (nature_atlas.gd): Felsen bleiben, wie sie sind, Kleinkram verhält sich wie
// in solid.gdshader. Bäume und Schilf wiegen sich: der Fuß steht fest, die Krone gibt der Böe nach. Die Böen wandern
// über das Land.

const float TALLEST = 4096.0;   // wie in nature_atlas.gd
uniform vec3 bands = vec3(0.25, 0.5, 0.75);   // Grenzen der Bänder: Fels | Kleinkram | Wind | Wind mit Laub
uniform vec3 leaf_color = vec3(1.0);
uniform float leaf_mix = 0.0;   // Anteil des verfärbten Laubs; bei immergrünen Arten 0
varying flat float own;
varying flat int kind;
uniform float painted = 1.0;   // Stärke des mitgemalten Schattens, siehe solid.gdshader
uniform float wet = 0.0;
uniform float strength = 1.6;   // Ausschlag der Spitze in Spielpixeln je 100 Pixel Höhe

void vertex() {
	kind = UV.y < bands.x ? 0 : (UV.y < bands.y ? 1 : (UV.y < bands.z ? 2 : 3));
	own = 0.0;
	if (kind >= 2) {
		// COLOR.a trägt die Bildhöhe; der Nullpunkt liegt nahe am Fuß, also ist die obere Kante die weit darüber
		float height = COLOR.a * TALLEST;
		COLOR.a = 1.0;
		vec2 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
		own = fract(sin(floor(at.x * 0.1) * 12.9 + floor(at.y * 0.1) * 78.2) * 437.6);
		float phase = at.x * 0.011 + at.y * 0.017;
		float gust = 0.55 + 0.45 * sin(TIME * 0.37 - at.x * 0.0031 + at.y * 0.0023);
		float sway = sin(TIME * 1.35 - phase) + 0.35 * sin(TIME * 2.9 - phase * 2.3);
		VERTEX.x += (sway + 0.6) * gust * strength * step(VERTEX.y, -0.4 * height) * height * 0.01;
	}
}

void fragment() {
	if (kind > 0) {
		float shadow = (1.0 - step(0.985, COLOR.a)) * (1.0 - smoothstep(0.03, 0.09, max(COLOR.r, max(COLOR.g, COLOR.b))));
		COLOR.a *= mix(1.0, painted, shadow);
	}
	if (kind == 1) {
		float l = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
		COLOR.rgb *= 1.0 - wet * (0.20 - 0.10 * smoothstep(0.55, 0.9, l));
	} else if (kind >= 2) {
		COLOR.rgb *= 1.0 - 0.14 * wet;
	}
	if (kind == 3 && leaf_mix > 0.0) {
		float leaf = smoothstep(-0.01, 0.05, COLOR.g - COLOR.r * 0.98);
		float light = dot(COLOR.rgb, vec3(0.35, 0.55, 0.10));
		// jeder Baum färbt sich etwas früher oder später und eher gelb oder eher rot
		vec3 tone = leaf_color * mix(vec3(0.95, 1.12, 1.0), vec3(1.06, 0.84, 0.9), own);
		COLOR.rgb = mix(COLOR.rgb, light * tone, leaf * clamp(leaf_mix * (0.65 + 0.7 * fract(own * 7.0)), 0.0, 1.0));
	}
}
