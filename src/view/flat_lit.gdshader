shader_type canvas_item;
render_mode unshaded;
// Bewuchs, der flach auf dem Boden liegt: Er nimmt in der Grafikstufe Ultra das Licht des Bodens an (relight.gd)
#include "res://src/view/relight.gdshaderinc"

uniform sampler2D light_map : filter_linear, repeat_disable;

void fragment() {
	COLOR.rgb = lit_ground(light_map, SCREEN_UV, COLOR.rgb);
}
