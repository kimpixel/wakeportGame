shader_type spatial;
render_mode cull_back, shadows_disabled;
// Durchsichtige Scheiben und Hauben der Strahler und Leuchten (Material "Lampe_Glas" aus tools/strand/build_lampen.py, gesetzt von BeachLamps).
// Im Dunkeln steht ein warmer Schein im Glas, Birne und Spiegel dahinter leuchten selbst.
#include "res://shaders/lampenglas.gdshaderinc"

uniform vec3 leuchten : source_color = vec3(1.0, 0.94, 0.83);
uniform float an = 0.0;

void fragment() {
	float rand = glas_rand(NORMAL, VIEW);
	ALBEDO = vec3(0.50, 0.54, 0.54);
	ALPHA = mix(0.13, 0.62, rand) + 0.12 * an;
	ROUGHNESS = 0.06;
	EMISSION = leuchten * an * (1.2 + 1.5 * rand);
}
