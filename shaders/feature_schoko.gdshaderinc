// Features im Szenario „Schoko-See“ (globaler Parameter schoko 0..1): Wände aus goldbrauner Eiswaffel, obendrauf bunter Zuckerguss mit
// Streuseln, der in dicken Nasen über die Kante läuft; unten in Schokolade getaucht. Hell und bunt, damit sie sich vom dunklen See abheben.
#include "res://shaders/streusel.gdshaderinc"

uniform float guss_tropf = 1.0;      // wie weit der Guss über die Kante läuft (F4 „Schoko“)
uniform float guss_streusel = 1.0;   // Streusel auf der Fahrfläche

vec3 guss_farbe(float sd) {
	float r = fract(sd * 0.618 + 0.13) * 4.0;
	if (r < 1.0) { return vec3(0.86, 0.2, 0.36); }        // Erdbeere
	if (r < 2.0) { return vec3(0.9, 0.66, 0.3); }        // Vanille
	if (r < 3.0) { return vec3(0.2, 0.68, 0.45); }         // Pfefferminz
	return vec3(0.2, 0.46, 0.85);                         // Schlumpfeis
}

// p = Teil-Koordinaten (m), n = Normale dort, rand = m bis zur Seitenkante, unter = m unter der Oberkante der Wand (< 0 = Oberseite),
// wy = Höhe über dem See, sd = Zufall je Teil, px = m je Bildpunkt
void naschwerk(vec3 p, vec3 n, float rand, float unter, float wy, float sd, float px, out vec3 farbe, out vec3 nl, out float rau) {
	float fein = 1.0 - smoothstep(0.012, 0.05, px);
	vec3 guss = guss_farbe(sd);
	nl = n;
	float ist_guss = 1.0;
	if (unter >= 0.0 || n.y < 0.45) {
		bool laengs = abs(n.x) > abs(n.z);
		float a = laengs ? p.z : p.x;
		vec3 quer = laengs ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		// Waffel: Rauten mit erhabenen Stegen
		vec2 w = vec2(a + p.y * 0.9, a - p.y * 0.9) / 0.17;
		vec2 f = abs(fract(w) - 0.5);                                         // 0,5 = auf dem Steg
		float steg = max(smoothstep(0.3, 0.43, f.x), smoothstep(0.3, 0.43, f.y));
		float weit = smoothstep(0.02, 0.07, px);
		steg = mix(steg, 0.5, weit);
		float back = fbm(p * 3.0 + sd);
		vec3 waffel = mix(vec3(0.44, 0.19, 0.05), vec3(0.82, 0.47, 0.17), steg) * mix(0.75, 1.2, back) * mix(0.92, 1.06, noise(p * 60.0));
		vec2 hang = (smoothstep(0.28, 0.36, f) - smoothstep(0.36, 0.45, f)) * sign(fract(w) - 0.5) * (1.0 - weit);
		nl += (quer * (hang.x + hang.y) + vec3(0.0, 1.0, 0.0) * (hang.x - hang.y)) * -0.45;
		farbe = waffel;
		rau = 0.75;
		ist_guss = 0.0;
		if (unter >= 0.0) {
			// Guss läuft über die Kante: ein Wulst, daraus breite Nasen mit rundem Ende
			float s = a / 0.21 + sd * 3.0;
			float d = unter - 0.045 - 0.02 * noise(vec3(a * 5.0, sd, 1.0));
			for (int k = -1; k <= 1; k++) {
				float i = floor(s) + float(k);
				float lang = (0.05 + 0.3 * pow(naschi_hash(vec2(i, 3.0)), 2.0)) * guss_tropf;
				float halb = 0.045 + 0.035 * naschi_hash(vec2(i, 7.0));
				float x = (s - i - 0.5 - 0.3 * (naschi_hash(vec2(i, 11.0)) - 0.5)) * 0.21;
				float nase = length(vec2(x, max(unter - lang, 0.0))) - halb;
				float h = clamp(0.5 + 0.5 * (d - nase) / 0.05, 0.0, 1.0);          // weich verschmolzen
				d = mix(d, nase, h) - 0.05 * h * (1.0 - h);
			}
			ist_guss = 1.0 - smoothstep(-px * 0.6, px * 0.6, d);
			float dick = smoothstep(0.0, 0.03, -d);                                // zum Rand hin gewölbt
			farbe = mix(farbe * mix(0.6, 1.0, smoothstep(0.0, 0.05, d)), guss * mix(0.72, 1.0, dick), ist_guss);
			nl = mix(nl, n - vec3(0.0, 1.0, 0.0) * (1.0 - dick) * 0.5 * fein, ist_guss);
			rau = mix(rau, 0.2, ist_guss);
		}
	} else {
		// Fahrfläche: glatter Guss, leicht marmoriert; an den Seiten ein heller Wulst
		float zug = fbm(vec3(p.x * 1.3 + 2.0 * noise(p * 0.9 + sd), sd, p.z * 0.6));
		farbe = mix(guss, mix(guss, vec3(0.97, 0.93, 0.88), 0.55), smoothstep(0.42, 0.62, zug) * 0.6);
		vec4 st = streusel(p.xz + sd * 7.0, 0.13, 0.42 * guss_streusel, px);
		farbe = mix(farbe, st.rgb, st.a);
		float wulst = 1.0 - smoothstep(0.03, 0.06 + px, rand);
		farbe = mix(farbe, vec3(0.96, 0.9, 0.82), wulst * 0.8);
		nl += vec3(noise(p * 4.0) - 0.5, 0.0, noise(p * 4.0 + 31.0) - 0.5) * 0.08 * fein;
		rau = 0.2;
	}
	// unten in Schokolade getaucht
	float tunk = 1.0 - smoothstep(0.0, 0.02 + px, wy - 0.07 - 0.1 * noise(vec3(p.x * 2.6, sd, p.z * 2.6)));
	farbe = mix(farbe, vec3(0.085, 0.032, 0.013), tunk);
	rau = mix(rau, 0.16, tunk);
	nl = normalize(mix(nl, n, tunk));
}
