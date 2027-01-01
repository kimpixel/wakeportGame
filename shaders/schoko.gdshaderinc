// Schoko-See (globaler Parameter schoko 0..1, nur Optik): dickflüssige Schokolade. Ruhige, glatte Oberfläche ohne Kräuselung, in der
// dunkle und helle Schokolade und Sahne marmoriert ineinanderlaufen, ganz langsam in Bewegung; am Rand einzelne Streusel.
#include "res://shaders/streusel.gdshaderinc"

uniform vec4 schoko_look = vec4(1.0, 1.0, 1.0, 1.0);      // Marmor, Sahne in der Spur, Streusel, Falten (F4 „Schoko“)

const vec3 SCHOKO_DUNKEL = vec3(0.04, 0.014, 0.006);
const vec3 SCHOKO_MILCH = vec3(0.135, 0.05, 0.016);
const vec3 SCHOKO_SAHNE = vec3(0.78, 0.6, 0.43);

// Höhe des Marmors an p (0..1): verbogenes Rauschen, zieht sehr langsam
float schoko_zug(vec2 p, float t) {
	vec2 w = vec2(texture(foam_noise, p * 0.007 + vec2(t * 0.0006, 0.0)).r, texture(foam_noise, p.yx * 0.008 - vec2(0.0, t * 0.0007)).r) - 0.5;
	vec2 w2 = vec2(texture(foam_noise, p * 0.021 + w * 0.5).r, texture(foam_noise, p.yx * 0.019 + w.yx * 0.6).r) - 0.5;
	return texture(foam_noise, p * 0.008 + w * 0.3 + w2 * 0.07).r;
}

// rinne = frische Spur (0..1), px = m je Bildpunkt
void schoko_see(vec2 p, float t, float dist, float rinne, float px, out vec3 farbe, out vec2 neigung) {
	float e = max(0.25, px);
	float m = schoko_zug(p, t);
	float mx = schoko_zug(p + vec2(e, 0.0), t);
	float mz = schoko_zug(p + vec2(0.0, e), t);
	vec2 g = vec2(mx - m, mz - m) / e;
	// Bänder: viele Lagen übereinander, wie mit dem Löffel gezogen
	float lagen = m * 7.0;
	float b = abs(fract(lagen) - 0.5) * 2.0;                                 // 0 … 1 … 0 je Lage
	float breit = max(length(g) * 14.0 * px, fwidth(lagen) * 2.0);
	float fern = smoothstep(0.25, 1.0, breit);                                // Lagen feiner als ein Bildpunkt: mitteln
	float milch = mix(smoothstep(0.05, 0.95, b), 0.5, fern);
	farbe = mix(SCHOKO_DUNKEL, SCHOKO_MILCH, mix(0.45, milch, 0.55 * schoko_look.x));
	// Sahnefäden: nur in manchen Gegenden, dünn
	float gegend = smoothstep(0.5, 0.68, texture(foam_noise, p * 0.006 + 0.37).r);
	float faden = smoothstep(0.8, 0.97, abs(fract(lagen * 0.5 + 0.25) - 0.5) * 2.0);
	faden = mix(faden, 0.12, fern);
	farbe = mix(farbe, SCHOKO_SAHNE * 0.8, faden * gegend * 0.75 * schoko_look.x * (1.0 - rinne));
	farbe = mix(farbe, SCHOKO_DUNKEL * 1.25, rinne * 0.75);                   // frisch aufgerissen: dunkel und blank
	neigung = g * sin(lagen * 6.283) * 0.5 * schoko_look.w * (1.0 - fern) * (1.0 - 0.7 * rinne) * (1.0 - smoothstep(10.0, 45.0, dist));      // weit weg zerfiele das Spiegelbild in Punkte
	if (dist < 30.0) {
		float menge = smoothstep(0.55, 0.75, texture(foam_noise, p * 0.019 + 0.11).r) * 0.5 * schoko_look.z * (1.0 - rinne);
		vec4 s = streusel(p + vec2(t * 0.008, 0.0), 0.19, menge, px);
		farbe = mix(farbe, s.rgb, s.a);
	}
}
