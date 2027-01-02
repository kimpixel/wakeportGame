shader_type spatial;
render_mode cull_back, shadows_disabled;
// Birnen der Lichterketten am Strand: am Tag klares Glas mit Glühfaden (Nutzervorgabe), im Dunkeln leuchten sie. Schwingen mit ihrer Kette.
// Die Normalen zeigen von der Mitte der Birne weg (BeachProps._round), sonst sähe man die Kanten des groben Netzes.
#include "res://shaders/garland.gdshaderinc"
#include "res://shaders/lampenglas.gdshaderinc"

uniform vec3 leuchten : source_color = vec3(0.0);
uniform float kraft = 1.0;         // heller in der Dämmerung (Weather._apply_lamps)
uniform float an = 0.0;            // 0 am Tag … 1 im Dunkeln

void fragment() {
	vec3 n = normalize(NORMAL);
	float rand = glas_rand(n, VIEW);
	// Glühfaden: kurzes Stück in der Mitte der Birne, aus der Ferne löst er sich weich auf
	vec2 q = vec2(dot(n, normalize(cross(VIEW, vec3(0.0, 1.0, 0.0)))), n.y);
	float w = fwidth(q.x) + 0.02;
	float faden = (1.0 - smoothstep(0.07, 0.07 + w, abs(q.x))) * (1.0 - smoothstep(0.34, 0.34 + w, abs(q.y))) * min(1.0, 0.12 / w);
	ALBEDO = mix(vec3(0.34, 0.37, 0.37), vec3(0.16, 0.09, 0.04), faden);
	ALPHA = mix(max(mix(0.14, 0.62, rand), faden * 0.85), 1.0, an);
	EMISSION = leuchten * an * kraft * mix(vec3(1.0), vec3(1.0, 0.68, 0.34), clamp((kraft - 1.0) / 6.0, 0.0, 1.0));   // hell und trotzdem warm
	ROUGHNESS = 0.07;
}
