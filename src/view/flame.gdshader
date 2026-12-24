shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Flammen über einem brennenden Gebäude: züngelndes Rauschen, innen gelb, zum Rand hin rot und durchsichtig.

uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float up = 1.0 - UV.y;
	float t = mod(TIME, 600.0) * 2.2 + seed * 17.0;
	vec2 q = vec2(UV.x * 4.0 + seed * 9.0, UV.y * 3.0 + t);
	float n = noise(q) * 0.55 + noise(q * 2.3 + vec2(3.1, t * 0.6)) * 0.30 + noise(q * 4.9 + vec2(7.7, t)) * 0.15;
	// Einzelne Zungen verschiedener Höhe, die nach oben schmaler werden und zur Seite ausschlagen
	float x = (UV.x - 0.5) * 2.0 + (n - 0.5) * 0.9 * up;
	float tongue = 0.55 + 0.45 * noise(vec2(UV.x * 5.0 + seed * 5.0, t * 0.45));
	float body = (1.0 - x * x * 1.25) * tongue - up * 1.02 + (n - 0.42) * 1.15;
	float heat = clamp(body * 1.7, 0.0, 1.0);
	vec3 c = mix(vec3(0.62, 0.07, 0.01), vec3(1.0, 0.38, 0.04), smoothstep(0.05, 0.40, heat));
	c = mix(c, vec3(1.0, 0.80, 0.30), smoothstep(0.40, 0.95, heat));
	// Unten verliert sich das Feuer im Gebäude statt an einer geraden Kante, oben löst es sich auf
	float foot = smoothstep(0.0, 0.22, up - 0.16 * x * x - 0.10 * (n - 0.3));
	float a = smoothstep(0.02, 0.42, heat) * foot * smoothstep(1.0, 0.86, up);
	COLOR = vec4(c * a, a * 0.80);
}
