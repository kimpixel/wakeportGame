shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Flammen am Waldrand (LavaFx, Szenario „Lava“): je Stelle ein aufrechtes Blatt, dreht sich nur um die Senkrechte zur Kamera.
// Unten Feuer, darüber Rauch. UV.y = 1 unten; INSTANCE_CUSTOM: x Zufall, y Tempo.
#include "res://shaders/glut.gdshaderinc"

global uniform float lava;
uniform sampler2D rauschen : filter_linear_mipmap, repeat_enable;
uniform float staerke = 1.0;
uniform float masse = 1.0;

varying float v_rnd;
varying float v_tempo;
varying float v_nah;

void vertex() {
	v_rnd = INSTANCE_CUSTOM.x;
	v_tempo = INSTANCE_CUSTOM.y;
	vec3 fuss = MODEL_MATRIX[3].xyz;
	vec2 groesse = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	// wachsen in der zweiten Hälfte des Übergangs aus dem Boden
	groesse *= masse * smoothstep(0.5, 1.0, lava) * (0.88 + 0.12 * sin(TIME * 0.7 * v_tempo + v_rnd * 40.0));
	vec3 zu = CAMERA_POSITION_WORLD - fuss;
	float weit = length(zu.xz);
	vec3 quer = normalize(vec3(zu.z, 0.0, -zu.x) + vec3(1e-4, 0.0, 0.0));
	v_nah = smoothstep(2.0, 7.0, weit);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = fuss + quer * VERTEX.x * groesse.x + vec3(0.0, VERTEX.y * groesse.y, 0.0);
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;
	float t = TIME * v_tempo;
	vec2 r = vec2(v_rnd * 7.3, v_rnd * 3.1);
	float n1 = texture(rauschen, vec2(x * 0.22, y * 0.42 - t * 0.42) + r).r;
	float n2 = texture(rauschen, vec2(x * 0.5 + n1 * 0.12, y * 0.85 - t * 0.8) + r.yx).r;
	float n = n1 * 0.6 + n2 * 0.4;
	// Züngelnd: oben schwankt sie stärker und läuft spitz zu
	float xs = x + (n1 - 0.5) * 1.5 * y;
	float form = 1.0 - abs(xs) / max(0.82 * pow(max(1.0 - y * 1.05, 0.0), 0.65), 0.02);
	float hoehe = 1.0 - y / 0.72;
	float h = clamp(form * 0.75 + hoehe * 0.55 + (n - 0.5) * 2.3 - 0.35, 0.0, 1.0);
	h *= smoothstep(0.0, 0.25, form + 0.15);
	float feuer = smoothstep(0.12, 0.4, h);
	// Rauch darüber, breiter und langsam
	float rn = texture(rauschen, vec2(x * 0.16, y * 0.24 - t * 0.12) + r).r;
	float rauch = smoothstep(0.35, 0.7, rn + 0.2 * (1.0 - abs(x))) * smoothstep(1.0, 0.45, abs(x)) * smoothstep(0.25, 0.55, y) * smoothstep(1.0, 0.72, y);
	vec3 rauchfarbe = mix(vec3(0.16, 0.05, 0.02), vec3(0.035, 0.022, 0.02), smoothstep(0.3, 0.8, y));
	float a = max(feuer, rauch * 0.6);
	ALBEDO = mix(rauchfarbe, glut(0.4 + 0.6 * h) * staerke, feuer);
	ALPHA = a * v_nah * smoothstep(0.0, 0.05, y);
}
