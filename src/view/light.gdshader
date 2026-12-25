shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Grafikstufe Ultra: Licht von Sonne, Mond und Himmel je Bildpunkt, als Wurzel gespeichert. Alpha = Anteil des Himmels,
// den Bilder mit eigener Umgebungsverdeckung danach noch dämpfen (lit() in relight.gdshaderinc).
#include "res://src/view/relight.gdshaderinc"

uniform sampler2D shape : filter_nearest, repeat_disable;
uniform sampler2D shade : filter_nearest, repeat_disable;
uniform vec2 screen_size = vec2(1600.0, 900.0);
uniform vec2 shape_size = vec2(1600.0, 900.0);
uniform float pad = 96.0;               // Rand der Formleinwand um den Bildschirm, in Bildpunkten
uniform vec3 to_sun = vec3(-0.49, 0.09, 0.87);
uniform vec3 sun_color = vec3(1.0);     // Farbe mal Stärke
uniform vec3 sky_color = vec3(1.0);

void fragment() {
	vec2 uv = (UV * screen_size + pad) / shape_size;
	vec4 s = textureLod(shape, vec2(uv.x, 1.0 - uv.y), 0.0);
	vec3 n = shape_normal(s);
	float h = shape_height(s);

	// Mittel über das Rauschmuster, ohne über Kanten hinweg zu mischen; die Randspalten zählen anteilig, damit
	// zwischen den halb so feinen Punkten der Schattenleinwand keine Stufen stehen bleiben
	ivec2 size = textureSize(shade, 0);
	vec2 at = uv * vec2(size) - 2.0;
	ivec2 c = ivec2(floor(at));
	vec2 f = fract(at);
	vec2 sum = vec2(0.0);
	float all = 0.0;
	for (int j = 0; j < 5; j++) {
		for (int i = 0; i < 5; i++) {
			vec3 q = texelFetch(shade, clamp(c + ivec2(i, j), ivec2(0), size - 1), 0).rgb;
			float w = 1.0 / (1.0 + pow(abs(q.b * 511.0 - h) * 0.16, 3.0));
			w *= (i == 0 ? 1.0 - f.x : (i == 4 ? f.x : 1.0)) * (j == 0 ? 1.0 - f.y : (j == 4 ? f.y : 1.0));
			sum += q.rg * w;
			all += w;
		}
	}
	vec2 v = sum / max(all, 0.001);
	bool water = shape_kind(s) == K_WATER;
	float seen = water ? mix(1.0, v.r, 0.45) : v.r;

	vec3 sky = sky_color * dome(n) * mix(0.42, 1.0, v.g);
	// Sonnenlicht, das von Boden und Wänden zurückkommt: hellt Schattenseiten warm auf
	sky += sun_color * vec3(1.0, 0.82, 0.60) * 0.075 * (1.0 - 0.6 * n.z) * v.g;
	vec3 sun = sun_color * max(dot(n, to_sun), 0.0) * seen;
	vec3 l = sky + sun;
	const vec3 LUM = vec3(0.25, 0.60, 0.15);
	COLOR = vec4(sqrt(min(l / LIGHT_RANGE, vec3(1.0))), dot(sky, LUM) / max(dot(l, LUM), 0.001));
}
