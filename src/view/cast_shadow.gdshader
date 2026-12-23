shader_type canvas_item;
render_mode unshaded;
// Wandernde Schlagschatten, siehe cast_shadows.gd.
// COLOR beim Zeichnen: B = 1 Quader mit Höhe R; B = 0 Bild, R = Fußzeile (0..1), G = Bildhöhe

uniform vec2 cast = vec2(0.6, 0.1);
const float TALLEST = 512.0;
varying flat float solid;
varying float reach;      // 1 am Fuß, blasser zur Schattenspitze

void vertex() {
	solid = COLOR.b;
	reach = COLOR.a;
	if (COLOR.b > 0.5) {
		VERTEX += cast * COLOR.r * TALLEST;
	} else {
		float h = (COLOR.r - UV.y) * COLOR.g * TALLEST;
		// das Bild klappt um seinen Fuß auf den Boden
		VERTEX.y += h;
		VERTEX += cast * h;
	}
}

void fragment() {
	float a = reach;
	if (solid < 0.5) {
		vec4 t = texture(TEXTURE, UV);
		// der mitgemalte weiche Schatten im Bild wirft selbst keinen
		a = smoothstep(0.5, 0.9, t.a) * 0.9;
	}
	COLOR = vec4(1.0, 1.0, 1.0, a);
}
