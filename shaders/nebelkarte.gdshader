shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Szenario „Weltraum“: rechnet Nebel, Galaxie und Planeten einmal in ein Bild der ganzen Himmelskugel (WeltraumFx.nebel_karte).
// Himmel und See lesen daraus; die Planeten zeichnet der Himmel darüber noch einmal scharf.
#include "res://shaders/weltall.gdshaderinc"
uniform vec3 sonne = vec3(0.0, 0.5, 0.8);
uniform vec3 berg = vec3(-0.7, 0.0, -0.7);

void fragment() {
	float a = (UV.x - 0.5) * 6.2831853;
	float h = UV.y * 3.1415927;
	vec3 d = vec3(sin(h) * cos(a), cos(h), sin(h) * sin(a));
	vec3 col = all_koerper(d, berg, normalize(sonne), 0.002, all_nebel(d, berg));
	COLOR = vec4(sqrt(max(col, vec3(0.0))), 1.0);
}
