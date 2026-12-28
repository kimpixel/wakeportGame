shader_type spatial;
// Lange Lichtstrahlen durch die Wolkenlücken als ein Bild-Durchgang (Weather._build_shafts, wie mist.gdshader): entlang des
// Blickstrahls wird an jeder Stelle geschaut, ob die Sonne durch die Wolkendecke dorthin kommt, und das Streulicht aufsummiert.
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/wolkendecke.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 sun_dir = vec3(0.0, 0.4, -0.9);
uniform vec3 licht : source_color = vec3(1.0, 0.9, 0.7);
uniform float kraft = 1.0;
uniform float dunst = 0.0011;     // 1/m: so viel Dunst liegt in der Luft
uniform int schritte = 32;

void vertex() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION = vec4(VERTEX.xy * 2.0, -0.999, 1.0);
#else
	POSITION = vec4(VERTEX.xy * 2.0, 0.999, 1.0);
#endif
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth * 2.0 - 1.0);
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 vp = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vp.xyz /= vp.w;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = (INV_VIEW_MATRIX * vec4(vp.xyz, 1.0)).xyz - cam;
	float len = min(length(dir), 2600.0);
	dir = normalize(dir);
	if (dir.y < -1e-4 && cam.y > 0.0) {
		len = min(len, -cam.y / dir.y);                  // Wasseroberfläche (steht nicht im Tiefenpuffer)
	}
	vec3 sd = normalize(sun_dir);
	vec2 schief = sd.xz / max(sd.y, 0.1);
	vec2 sonne = cam.xz + schief * (decke_h - cam.y);
	if (dir.y > 1e-4) {
		len = min(len, (decke_h - cam.y) / dir.y);       // darüber sind die Wolken
	}
	// Echtes Streulicht im Raum: jede Stelle zwischen Kamera und dem, was man sieht (Wald, Wasser, Wolke), liegt entweder im
	// Schatten einer Wolke oder in der Sonne. Schritte nach vorne enger, dort zählt der Dunst am meisten.
	float j = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));   // versetzt, sonst Stufen
	float sum = 0.0;
	float ganz = 0.0;
	float vor = 0.0;
	for (int i = 0; i < schritte; i++) {
		float u = (float(i) + j) / float(schritte);
		float s = len * u * (0.4 + 0.6 * u);
		vec3 p = cam + dir * s;
		float w = (s - vor) * exp(-s * dunst);
		vor = s;
		sum += w * smoothstep(0.015, -0.025, decke(p.xz + schief * (decke_h - p.y), 1.0, sonne, schief));
		ganz += w;
	}
	float offen = smoothstep(0.18, 0.8, sum / max(ganz, 1e-3));   // Anteil des Blickwegs in der Sonne, Kontrast angehoben
	float menge = 1.0 - exp(-len * dunst);
	float c = max(dot(dir, sd), 0.0);
	float phase = 0.06 * smoothstep(-0.2, 0.3, dot(dir, sd)) + 0.8 * pow(c, 3.0);   // vor allem zur Sonne hin, gegenüber (Regenbogen) nichts
	float hell = menge * phase * kraft;
	ALBEDO = licht * hell * offen * 2.0;
	ALPHA = clamp(hell * (1.0 - offen) * 0.6, 0.0, 0.5);           // dazwischen Wolkenschatten: dunkler
}
