shader_type canvas_item;
render_mode blend_add, unshaded;
// Lichtschein der Laternen: leuchtet auf, wenn es dunkel wird, und flackert leicht

uniform float glow = 0.0;
varying flat float own;

void vertex() {
	own = fract((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).x * 0.137);
}

void fragment() {
	float flicker = 0.93 + 0.07 * sin(TIME * 6.0 + own * 60.0) * sin(TIME * 3.7 + own * 25.0);
	float on = smoothstep(own * 0.4, own * 0.4 + 0.4, glow);
	COLOR = vec4(COLOR.rgb * COLOR.a * on * flicker, 1.0);
}
