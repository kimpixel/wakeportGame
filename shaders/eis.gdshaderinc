// Treibeis auf dem See (Nikolaus-Session, globaler Parameter eis 0..1): dünne Schollen, teils verschneit, teils blankes graues Eis, dunkles
// Wasser in den Rissen. Nur Optik: gefahren wird darüber wie über Wasser. Karte: tools/eis/build_eis.js (R Abstand zum Rand der Scholle,
// G Eissplitter, B Nummer der Scholle). Eine Schwelle entscheidet, wie weit die Schollen reichen: hinter dem Brett steigt sie (Spurkarte), dort
// schrumpfen sie weg, Splitter treiben in der Rinne, und während die Spur altert, wächst das Eis von den Rändern wieder zu.

const float EIS_M = 22.0;          // m je Kachel, gleich in tools/eis/build_eis.js
const float EIS_RAND = 0.6;        // m Abstand zum Rand bei R = 1
const float EIS_HOCH = 0.055;      // m ragt das Eis aus dem Wasser

uniform vec4 eis_look = vec4(1.0);   // Bedeckung, Schnee, Rinne, Splitter (F4 „Eis“)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define eis_karte kruste_hoehe
#else
uniform sampler2D eis_karte : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
#endif

// v = Richtung zur Kamera (Welt), rinne = 1 frisch aufgebrochen … 0 zugefroren, ufer = 1 am Ufer
// Ergebnis: decke = so viel Eis liegt hier, farbe, neigung (x, z), rau, haut = dünne neue Eishaut auf dem offenen Wasser
void eis_see(vec2 p, vec3 v, float t, float dist, float rinne, float ufer,
		out float decke, out vec3 farbe, out vec2 neigung, out float rau, out float haut) {
	// die Schollen treiben langsam; leicht verbogen, sonst sieht man von oben die Kacheln
	vec2 w = vec2(texture(foam_noise, p * 0.0047).r, texture(foam_noise, p.yx * 0.0047 + 0.37).r) - 0.5;
	vec2 q = p + w * 3.5 + vec2(t * 0.03, t * 0.012);
	vec2 dx = dFdx(q / EIS_M);
	vec2 dy = dFdy(q / EIS_M);
	float px = max(length(dx), length(dy)) * EIS_M;
	// offene Stellen: im Großen ungleich verteilt
	float offen = smoothstep(0.47, 0.66, texture(foam_noise, p * 0.0071 + vec2(0.2, t * 0.0004)).r);
	float ausfransen = texture(foam_noise, p * 0.31).r - 0.5;
	float weg = clamp(rinne * 1.35 - 0.12 + ausfransen * 0.5 * smoothstep(0.02, 0.2, rinne), 0.0, 1.4) * eis_look.z;
	float schwelle = (0.085 + 0.3 * offen) * (2.0 - eis_look.x) - 0.06 * ufer + weg;
	float weich = max(0.012, px / EIS_RAND * 0.7);

	// Oberseite liegt EIS_HOCH über dem Wasser: dort trifft der Blick die Scholle etwas früher, darunter sieht man ihre Bruchkante
	vec2 vor = v.xz / max(v.y, 0.27) * EIS_HOCH / EIS_M * (1.0 - smoothstep(12.0, 40.0, dist));
	vec2 uv = q / EIS_M;
	vec3 oben = textureGrad(eis_karte, uv + vor, dx, dy).rgb;
	vec3 mitte = textureGrad(eis_karte, uv + vor * 0.5, dx, dy).rgb;
	float zwischen = max(textureGrad(eis_karte, uv + vor * 0.75, dx, dy).r, textureGrad(eis_karte, uv + vor * 0.25, dx, dy).r);
	vec3 unten = textureGrad(eis_karte, uv, dx, dy).rgb;
	float a_oben = smoothstep(schwelle - weich, schwelle + weich, oben.r);
	float a_wand = smoothstep(schwelle - weich, schwelle + weich, max(zwischen, max(mitte.r, unten.r)));
	// Splitter: nur im offenen Wasser, in der frischen Rinne dicht
	float sdichte = clamp(0.35 + 0.9 * smoothstep(0.05, 0.5, rinne) - 0.5 * smoothstep(0.85, 1.0, rinne), 0.0, 1.0) * eis_look.w;
	float s_grenze = 1.0 - 0.72 * sdichte;
	float a_split = smoothstep(s_grenze - 0.06, s_grenze + 0.12, mitte.g + ausfransen * 0.5) * (1.0 - smoothstep(0.05, 0.2, px));
	a_split = mix(a_split, sdichte * 0.3, smoothstep(0.04, 0.16, px));

	// Schnee: jede Scholle anders, zum Rand hin abgeschmolzen, im Wind zu Flecken geweht
	float korn = texture(foam_noise, q * 1.7).r;
	float fleck = texture(foam_noise, q * 0.23).r * 0.6 + texture(foam_noise, q * 0.7).r * 0.4;
	float innen = (oben.r - schwelle) * EIS_RAND;                 // m vom Rand
	float schnee = smoothstep(0.34, 0.62, fleck + (oben.b - 0.42) * 0.75 * eis_look.y) * smoothstep(0.015, 0.1, innen + (korn - 0.5) * 0.05);
	schnee = max(schnee, 0.7 * smoothstep(0.035, 0.0, abs(innen - 0.025)) * smoothstep(0.4, 0.65, fleck * 0.6 + korn * 0.4) * eis_look.y);      // stellenweise aufgeschobener Rand
	vec3 blank = mix(vec3(0.085, 0.155, 0.19), vec3(0.25, 0.37, 0.425), smoothstep(0.25, 0.75, fleck));
	// feine weiße Sprünge, nur stellenweise
	float adern = smoothstep(0.93, 1.0, texture(foam_cells, q * 0.11 + w * 3.0).r) * smoothstep(0.45, 0.62, texture(foam_noise, q * 0.13 + 0.4).r);
	blank = mix(blank, vec3(0.5, 0.62, 0.67), adern * 0.7);
	blank += (korn - 0.5) * 0.05;
	vec3 weiss = mix(vec3(0.52, 0.6, 0.69), vec3(0.68, 0.75, 0.82), korn) * mix(0.9, 1.0, oben.b);
	vec3 top = mix(blank, weiss, schnee);
	vec3 kante = mix(vec3(0.13, 0.27, 0.32), vec3(0.3, 0.46, 0.52), korn);
	vec3 split = mix(vec3(0.42, 0.56, 0.62), vec3(0.72, 0.78, 0.82), smoothstep(0.45, 0.8, mitte.g));
	float ohne = 1.0 - a_oben;
	farbe = mix(mix(split, kante, a_wand), top, a_oben);
	decke = max(a_oben, max(a_wand, a_split));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	farbe = min(farbe * 1.3, vec3(0.95));                 // der Browser beleuchtet schwächer
#endif

	// Relief: Rand der Scholle abgerundet, Schnee bucklig, Eis fast glatt
	vec2 e = vec2(0.03 / EIS_M, 0.0);
	float fern = 1.0 - smoothstep(0.02, 0.09, px);
	vec2 g = vec2(textureGrad(eis_karte, uv + vor + e.xy, dx, dy).r, textureGrad(eis_karte, uv + vor + e.yx, dx, dy).r) - oben.r;
	neigung = -g * EIS_RAND / 0.03 * (1.0 - smoothstep(0.0, 0.07, innen)) * 0.5 * a_oben * fern;
	neigung += detail_offset(detail_a, q * 0.35) * (0.1 + 0.35 * schnee) * a_oben * (1.0 - smoothstep(15.0, 90.0, dist));
	neigung += (vec2(texture(foam_noise, q * 3.1).r, texture(foam_noise, q.yx * 3.1).r) - 0.5) * 0.9 * a_split * ohne * fern;
	rau = mix(0.35, mix(0.16, 0.92, schnee), a_oben);
	// auf dem ruhigen Wasser dazwischen wächst schon wieder eine dünne, matte Haut
	haut = (1.0 - decke) * (1.0 - smoothstep(0.02, 0.35, rinne));
}
