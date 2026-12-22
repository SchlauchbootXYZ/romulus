shader_type canvas_item;
// Morgennebel: Schwaden, die am Wasser und in den Niederungen am dichtesten stehen

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D damp : filter_linear, repeat_disable;     // Nähe zum Wasser je Feld
uniform float mist = 0.0;
uniform float map_size = 128.0;
uniform int view_turn = 0;
varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	float a = world.x / 32.0;
	float b = world.y / 16.0;
	vec2 v = vec2((a + b) * 0.5, (b - a) * 0.5);
	vec2 p = view_turn == 1 ? vec2(map_size - v.y, v.x) : (view_turn == 2 ? map_size - v : (view_turn == 3 ? vec2(v.y, map_size - v.x) : v));
	vec2 q = world * vec2(1.0, 2.0) / 2600.0;
	float n = texture(noise, q + TIME * vec2(0.0050, 0.0018)).r;
	n = 0.62 * n + 0.38 * texture(noise, q * 2.9 - TIME * vec2(0.0040, 0.0028)).r;
	float wet = texture(damp, p / map_size).r;
	float d = smoothstep(0.62 - 0.42 * wet, 0.98 - 0.30 * wet, n + 0.16);
	COLOR = vec4(0.90, 0.92, 0.95, mist * d * (0.42 + 0.38 * wet));
}
