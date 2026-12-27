shader_type spatial;
render_mode cull_disabled;
// Fenster des Partyzelts: klare Folie mit weißen Sprossen, bewegt sich mit der Plane (tarp.gdshaderinc)
#include "res://shaders/tarp.gdshaderinc"

void fragment() {
	vec4 c = texture(bild, UV);
	ALBEDO = c.rgb * (1.0 + v_shade);
	ALPHA = c.a;
	ROUGHNESS = mix(0.2, 0.65, smoothstep(0.6, 0.95, c.a));
}
