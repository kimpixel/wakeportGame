// Features im Szenario „Weltraum“ (globaler Parameter weltall 0..1): Module einer Raumstation. Fahrfläche = helle Außenhaut aus genieteten
// Platten mit Leuchtstreifen an beiden Kanten, Wände = zerknitterte goldene Isolierfolie. Hell gegen den dunklen See (Nutzervorgabe:
// deutlicher Kontrast), die Streifen zeichnen die Form nach. Rails sind Leuchtröhren (feature_rail.gdshader).

uniform float station_licht = 1.0;     // Helligkeit der Leuchtstreifen (F4 „Weltraum“)

vec3 leuchtfarbe(float sd) {
	float r = fract(sd * 0.618 + 0.21) * 4.0;
	if (r < 1.0) { return vec3(0.05, 0.75, 1.0); }        // Cyan
	if (r < 2.0) { return vec3(1.0, 0.12, 0.62); }        // Magenta
	if (r < 3.0) { return vec3(0.35, 1.0, 0.16); }        // Giftgrün
	return vec3(1.0, 0.4, 0.04);                          // Orange
}

// Fuge alle b m: 1 in der Fuge, in der Ferne gemittelt
float fuge(float x, float b, float halb, float px) {
	float d = (0.5 - abs(fract(x / b) - 0.5)) * b;
	return (1.0 - smoothstep(halb, halb + px, d)) * clamp(halb * 2.0 / max(px, 0.0001), 0.0, 1.0);
}

// p = Teil-Koordinaten (m), n = Normale dort, rand = m bis zur Seitenkante, unter = m unter der Oberkante der Wand (< 0 = Oberseite),
// wy = Höhe über dem See, sd = Zufall je Teil, px = m je Bildpunkt
void station(vec3 p, vec3 n, float rand, float unter, float wy, float sd, float t, float px,
		out vec3 farbe, out vec3 nl, out float rau, out float metall, out vec3 licht) {
	float fein = 1.0 - smoothstep(0.008, 0.035, px);
	vec3 neon = leuchtfarbe(sd);
	nl = n;
	licht = vec3(0.0);
	if (unter >= 0.0 || n.y < 0.45) {
		bool laengs = abs(n.x) > abs(n.z);
		float a = laengs ? p.z : p.x;
		vec3 quer = laengs ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		// Isolierfolie: große und kleine Knicke, jede Facette steht anders
		vec3 k = vec3(a, p.y, sd);
		vec2 knick = vec2(noise(k * 6.0 + 2.0 * noise(k * 3.0)) - 0.5, noise(k * 6.0 + 40.0 + 2.0 * noise(k * 3.0 + 9.0)) - 0.5) * 0.9;
		knick += (vec2(noise(k * 21.0), noise(k * 21.0 + 17.0)) - 0.5) * 0.45;
		nl += (quer * knick.x + vec3(0.0, 1.0, 0.0) * knick.y) * (0.12 + 0.38 * fein);
		farbe = mix(vec3(0.86, 0.6, 0.24), vec3(1.0, 0.83, 0.47), smoothstep(-0.4, 0.4, knick.x + knick.y));
		licht += farbe * vec3(0.1, 0.09, 0.07);               // wirft das Licht von Himmel und See zurück, sonst im Schatten rostbraun
		rau = 0.3;
		metall = 0.25;
		// Klebebänder über den Stößen der Folie
		float stoss = fuge(a + sd, 1.3, 0.025, px);
		farbe = mix(farbe, vec3(0.5, 0.5, 0.52), stoss);
		if (unter >= 0.0) {
			// Rahmen oben, darin ein Leuchtstreifen
			float rahmen = 1.0 - smoothstep(0.1, 0.1 + px, unter);
			farbe = mix(farbe, vec3(0.09, 0.095, 0.11), rahmen);
			metall = mix(metall, 0.2, rahmen);
			rau = mix(rau, 0.5, rahmen);
			nl = mix(nl, n, rahmen);
			float band = (1.0 - smoothstep(0.012, 0.012 + px, abs(unter - 0.05))) * clamp(0.024 / max(px, 0.0001), 0.0, 1.0);
			licht += neon * (band * 1.5 + exp(-max(unter - 0.05, 0.0) * 9.0) * 0.07);
		}
	} else {
		// Außenhaut: versetzte Platten, Fugen und Nieten
		float reihe = floor(p.z / 0.9 + sd);
		float fz = fuge(p.z + sd * 0.9, 0.9, 0.005, px);
		float fx = fuge(p.x + 0.35 * fract(reihe * 0.5), 0.7, 0.004, px);
		float naht = max(fz, fx);
		vec2 platte = vec2(reihe, floor((p.x + 0.35 * fract(reihe * 0.5)) / 0.7));
		float z = h3(vec3(platte, floor(sd * 10.0)));
		farbe = vec3(0.6, 0.62, 0.66) * mix(0.9, 1.06, z);
		farbe = mix(farbe, vec3(0.3, 0.32, 0.36), step(0.86, z));                         // einzelne graue Platten
		farbe *= 0.94 + 0.1 * fbm(p * 3.0 + sd);
		vec2 q = vec2(abs(fract((p.z + sd * 0.9) / 0.9) - 0.5) * 0.9, fract(p.x / 0.1) * 0.1 - 0.05);
		float niete = length(vec2(0.45 - q.x - 0.035, q.y));
		farbe *= 1.0 - 0.45 * (1.0 - smoothstep(0.006, 0.009, niete)) * fein;
		nl += vec3(q.y, 0.0, 0.0) * 40.0 * (1.0 - smoothstep(0.005, 0.009, niete)) * fein;
		farbe = mix(farbe, vec3(0.06, 0.065, 0.08), naht * 0.85);
		rau = 0.38;
		metall = 0.1;
		// Leuchtstreifen an den Kanten, ein Lichtpuls läuft langsam in Fahrtrichtung
		float kante = 1.0 - smoothstep(0.075, 0.075 + px, rand);
		farbe = mix(farbe, vec3(0.07, 0.075, 0.09), kante);
		float band = (1.0 - smoothstep(0.016, 0.016 + px, abs(rand - 0.04))) * clamp(0.032 / max(px, 0.0001), 0.0, 1.0);
		float puls = 0.75 + 0.5 * pow(0.5 + 0.5 * sin(p.z * 1.1 + t * 1.5 + sd), 4.0);
		licht += neon * (band * 1.5 * puls + exp(-max(rand - 0.04, 0.0) * 14.0) * 0.06);
	}
	// unten spiegelt sich das Leuchten des Sees
	licht += vec3(0.1, 0.25, 0.6) * exp(-max(wy, 0.0) * 9.0) * 0.12;
	licht *= station_licht;
	nl = normalize(nl);
}
