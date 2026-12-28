shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// Regentropfen und Schneeflocken (Weather): einfarbig, unter Dächern unsichtbar (Dachkarte, roof.gdshaderinc).
#include "res://shaders/roof.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform bool flake = false;      // dreht sich zur Kamera (Winkel aus dem Partikel)
uniform float near_fade = 0.0;   // m: ganz nahe Tropfen ausblenden (1 m weg bis hier voll da), 0 = nicht

varying vec3 v_w;

void vertex() {
	if (flake) {
		float a = INSTANCE_CUSTOM.x;
		mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		m = m * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
		v_w = (m * vec4(VERTEX, 1.0)).xyz;
	} else {
		v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

void fragment() {
	if (v_w.y < roof_y(v_w.xz) + 0.12) {
		discard;
	}
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (near_fade > 0.0 ? smoothstep(1.0, near_fade, length(VERTEX)) : 1.0);
}
