shader_type canvas_item;
// Gebäude und Kleinkram. Der mitgemalte weiche Schatten im Bild tritt zurück, solange die Sonne echte Schatten wirft;
// nach Regen glänzen Dächer und Wände dunkel.

uniform float painted = 1.0;   // Stärke des mitgemalten Schattens
uniform float wet = 0.0;

void fragment() {
	float shadow = (1.0 - step(0.985, COLOR.a)) * (1.0 - smoothstep(0.03, 0.09, max(COLOR.r, max(COLOR.g, COLOR.b))));
	COLOR.a *= mix(1.0, painted, shadow);
	float l = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
	COLOR.rgb *= 1.0 - wet * (0.20 - 0.10 * smoothstep(0.55, 0.9, l));
}
