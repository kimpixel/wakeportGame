shader_type spatial;
// Dicke, aufgeschobene Eisschollen am Ufer (Wildlife._build_ice): Bruchkanten aus klarem, blaugrünem Eis, obenauf Schnee.
#include "res://shaders/feature_common.gdshaderinc"
#include "res://shaders/feature_eis.gdshaderinc"
global uniform float feature_light;
varying vec3 lp;
varying vec3 wn;
varying vec3 lv;
varying float v_rnd;

void vertex() {
	v_rnd = fract(float(INSTANCE_ID) * 0.61803) * 20.0;
	lp = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lv = (CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz) * mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
}

void fragment() {
	float px = max(length(dFdx(lp)), length(dFdy(lp)));
	vec3 n = normalize(cross(dFdy(lp), dFdx(lp)));
	vec3 blick = normalize(lv);
	n *= sign(dot(n, blick) + 1e-4);
	vec3 eis_f = eis_innen(lp, refract(-blick, n, 1.0 / 1.31), v_rnd, px);
	float grob = noise(lp * 2.6 + v_rnd);
	float schnee = smoothstep(0.62, 0.8, wn.y + (grob - 0.5) * 0.35);
	vec3 weiss = vec3(0.68, 0.75, 0.83) * mix(0.88, 1.0, noise(lp * 23.0));
	ALBEDO = mix(eis_f, weiss, schnee) * feature_light;
	ROUGHNESS = mix(0.12, 0.92, schnee);
	SPECULAR = mix(0.7, 0.25, schnee) * feature_light;
}
