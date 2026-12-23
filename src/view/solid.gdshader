shader_type canvas_item;
// Gebäude und Kleinkram. Der mitgemalte weiche Schatten im Bild tritt zurück, solange die Sonne echte Schatten wirft;
// nach Regen glänzen Dächer und Wände dunkel.

uniform float painted = 1.0;   // Stärke des mitgemalten Schattens
uniform float wet = 0.0;
// Farbflächen (rot = Dach, grün = Putz) und die gewählten Farben; Alpha 0 = unverändert
uniform sampler2D mask : hint_default_black, filter_linear_mipmap;
uniform vec4 roof = vec4(0.0);
uniform vec4 wall = vec4(0.0);

// Farbton austauschen, Licht und Zeichnung des Bildes behalten
vec3 repaint(vec3 c, vec3 to, float mean) {
	float l = dot(c, vec3(0.3, 0.55, 0.15)) / mean;
	vec3 o = mix(to * l, vec3(l * dot(to, vec3(0.3, 0.55, 0.15))), 0.10 + smoothstep(1.0, 2.0, l) * 0.35);
	vec3 over = max(o - 0.62, 0.0);      // helle Stellen weich begrenzen, damit die Zeichnung bleibt
	return min(o, 0.62) + over / (1.0 + over * 2.2);
}

void fragment() {
	if (roof.a + wall.a > 0.0) {
		vec2 m = texture(mask, UV).rg;
		COLOR.rgb = mix(COLOR.rgb, repaint(COLOR.rgb, roof.rgb, 0.45), roof.a * m.r);
		COLOR.rgb = mix(COLOR.rgb, repaint(COLOR.rgb, wall.rgb, 0.64), wall.a * m.g);
	}
	float shadow = (1.0 - step(0.985, COLOR.a)) * (1.0 - smoothstep(0.03, 0.09, max(COLOR.r, max(COLOR.g, COLOR.b))));
	COLOR.a *= mix(1.0, painted, shadow);
	float l = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
	COLOR.rgb *= 1.0 - wet * (0.20 - 0.10 * smoothstep(0.55, 0.9, l));
}
