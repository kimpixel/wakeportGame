shader_type spatial;
render_mode cull_disabled;
// Zeltplane (Partyzelt), Bewegung im Wind: tarp.gdshaderinc
#include "res://shaders/tarp.gdshaderinc"

void fragment() {
	ALBEDO = texture(bild, UV).rgb * (1.0 + v_shade) * (FRONT_FACING ? 1.0 : 0.4);      // innen fehlt das Himmelslicht
	ROUGHNESS = 0.65;
}
