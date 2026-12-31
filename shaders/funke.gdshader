shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// Aufsteigende Glut (LavaFx): kleiner runder Funke, zur Kamera gedreht, kühlt im Flug ab (COLOR.a).
#include "res://shaders/glut.gdshaderinc"

void vertex() {
	float g = length(MODEL_MATRIX[0].xyz);
	vec3 m = MODEL_MATRIX[3].xyz;
	// fern nie kleiner als etwa ein Bildpunkt, sonst flimmert er
	g = max(g, distance(CAMERA_POSITION_WORLD, m) * 0.012);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = m + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * g;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, r);
	ALBEDO = glut(0.35 + 0.5 * COLOR.a) * a * a * COLOR.a;
}
