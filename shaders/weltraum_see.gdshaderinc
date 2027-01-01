// See im Szenario „Weltraum“ (globaler Parameter weltall 0..1, nur Optik): glatte, dunkle Fläche. Flach geschaut spiegelt sie Nebel und
// Planeten, steil schaut man durch sie hindurch in den Weltraum darunter; knapp unter der Oberfläche schwebt Sternenstaub. Die Spur leuchtet.
#include "res://shaders/weltall_uv.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define all_karte kruste_hoehe       // im Browser sind nur 16 Bilder je Shader erlaubt: derselbe Platz wie Lava und Eis (Water.set_weltall_look)
#else
uniform sampler2D all_karte : filter_linear, repeat_enable, hint_default_black;      // Nebelkarte (WeltraumFx.nebel_karte)
#endif
uniform vec4 all_look = vec4(1.0, 1.0, 1.0, 1.0);      // Spiegelung, Tiefe, Sternenstaub, Leuchten der Spur (F4 „Weltraum“)

float all_h2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 all_bild(vec3 d) {
	vec3 c = textureLod(all_karte, all_uv(d), 0.0).rgb;
	return c * c;
}

// Sternenstaub: je Zelle höchstens ein Korn, funkelt langsam; px = m je Bildpunkt
vec3 all_staub(vec2 q, float zelle, float menge, float t, float px) {
	float weit = (1.0 - smoothstep(zelle * 0.08, zelle * 0.35, px));
	if (weit <= 0.0) {
		return vec3(0.0);
	}
	vec2 c = floor(q / zelle);
	float r = all_h2(c);
	if (r > menge) {
		return vec3(0.0);
	}
	float r2 = all_h2(c + 17.0);
	float r3 = all_h2(c + 41.0);
	vec2 m = (c + 0.3 + 0.4 * vec2(r2, r3)) * zelle;
	float gross = zelle * (0.02 + 0.05 * r3 * r3);
	float breit = max(gross, px * 0.9);
	float d = length(q - m) / breit;
	float a = exp(-d * d * 1.5) * (gross / breit) * (0.65 + 0.35 * sin(t * (0.6 + r2) + r * 400.0));
	return mix(vec3(0.5, 0.75, 1.0), vec3(1.0, 0.75, 0.95), r2) * a * weit;
}

// n = Normale der Fläche, spur = frische Spur 0..1
void weltraum_see(vec2 p, vec3 to_cam, vec3 n, float facing, float t, float spur, float px, out vec3 farbe, out vec3 licht) {
	vec3 blick = -to_cam;
	farbe = vec3(0.012, 0.01, 0.035);
	// Spiegelbild, am Ufer steht der dunkle Wald davor
	vec3 r = reflect(blick, n);
	r.y = abs(r.y);
	float fr = 0.04 + 0.96 * pow(1.0 - facing, 4.0);
	vec3 himmel = all_bild(r) * smoothstep(0.08, 0.24, r.y) + vec3(0.012, 0.01, 0.03);
	// Blick in die Tiefe
	vec3 rd = refract(blick, n, 0.75);
	vec3 unten = all_bild(rd);
	float quer = 1.0 / max(-rd.y, 0.25);
	vec3 staub = all_staub(p + rd.xz * quer * 0.7, 0.55, 0.5, t, px) * 1.3;
	staub += all_staub(p + rd.xz * quer * 2.4 + 31.0, 1.1, 0.6, t, px) * 1.1;
	staub += all_staub(p + rd.xz * quer * 6.0 + 77.0, 2.3, 0.7, t, px);
	licht = himmel * fr * 1.1 * all_look.x + (unten * 0.5 * all_look.y + staub * all_look.z) * (1.0 - fr);
	// Spur: der Staub glüht auf
	vec3 glut_farbe = mix(vec3(0.08, 0.55, 1.0), vec3(0.62, 0.2, 1.0), smoothstep(0.35, 0.65, texture(foam_noise, p * 0.023).r));
	licht += glut_farbe * spur * all_look.w * (0.16 + 1.1 * all_staub(p, 0.16, 0.8, t * 2.0, px).g);
}
