shader_type canvas_item;
// Regen vor der Stadtansicht: drei Lagen schräger Striche, die fernen feiner und langsamer, dazu ein grauer Schleier

uniform float rain = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float layer(vec2 px, float width, float length_px, float speed, float salt) {
	px.x += px.y * 0.16;
	float col = floor(px.x / width);
	float y = px.y - TIME * speed * (0.85 + 0.3 * hash(vec2(col, salt))) + hash(vec2(col, salt + 3.0)) * 4000.0;
	float row = floor(y / length_px);
	float on = step(1.0 - 0.42 * rain, hash(vec2(col, row + salt * 17.0)));
	float t = fract(y / length_px);
	float x = abs(fract(px.x / width) - 0.5) * width;
	return on * smoothstep(1.1, 0.2, x) * smoothstep(0.35, 0.95, t) * smoothstep(1.0, 0.97, t);
}

void fragment() {
	vec2 px = UV / fwidth(UV);
	float k = 0.30 * layer(px, 11.0, 150.0, 1900.0, 1.0) + 0.22 * layer(px, 7.0, 95.0, 1450.0, 5.0) + 0.15 * layer(px, 5.0, 60.0, 1100.0, 9.0);
	float veil = 0.10 * rain;
	COLOR = vec4(mix(vec3(0.55, 0.60, 0.68), vec3(0.86, 0.90, 0.96), k / (k + veil + 0.001)), k * smoothstep(0.0, 0.3, rain) + veil);
}
