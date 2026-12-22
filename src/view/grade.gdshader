shader_type canvas_item;
// Farbstimmung über der Stadtansicht: sonnige Lichter, kühle Schatten, etwas Kontrast und dunkler Rand

uniform sampler2D screen : hint_screen_texture, filter_nearest;

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.30, 0.55, 0.15));
	c = mix(vec3(l), c, 1.08);
	c *= mix(vec3(0.96, 0.99, 1.06), vec3(1.045, 1.01, 0.945), smoothstep(0.10, 0.70, l));
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.08);
	vec2 q = SCREEN_UV - 0.5;
	c *= 1.0 - 0.14 * smoothstep(0.20, 0.70, dot(q, q) * 1.35);
	COLOR = vec4(c, 1.0);
}
