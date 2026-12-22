shader_type canvas_item;
render_mode blend_add, unshaded;
// Nachtlicht der Gebäude: Fenster, Laternen und Feuer. Unberührt von der nächtlichen Abdunklung.

uniform float glow = 0.0;

void fragment() {
	// COLOR.a trägt einen Zufallswert je Gebäude: nicht alle Lampen gehen zugleich an, und sie flackern verschieden
	float own = COLOR.a;
	vec3 c = texture(TEXTURE, UV).rgb;
	float on = smoothstep(own * 0.55, own * 0.55 + 0.45, glow);
	float flicker = 0.95 + 0.05 * sin(TIME * 7.0 + own * 80.0) * sin(TIME * 4.3 + own * 31.0);
	c = c * 0.92 / (1.0 + 0.28 * max(c.r, c.g));   // sehr helle Wände nicht ausbrennen lassen
	COLOR = vec4(c * on * flicker, 1.0);
}
