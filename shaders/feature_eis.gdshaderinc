// Features aus Eis (Szenario „Nikolaus-Session“, globaler Parameter eis 0..1): der Shader bleibt undurchsichtig, das Innere ist nur
// vorgetäuscht. Der Blickstrahl läuft ab der Oberfläche ein Stück in den Block hinein und sammelt dort weiße Schlieren, Bruchflächen und
// Luftblasen ein: sie verschieben sich beim Vorbeifahren wie in echtem Eis, das Feature bleibt aber gut zu sehen und überall lesbar.

uniform float eis_tief = 1.0;        // wie weit man hineinsieht (FeaturePart)
uniform float eis_schnee = 1.0;      // Schnee auf Rändern und Seiten

// gedreht, damit das Gitter des Rauschens nicht an den geraden Kanten der Features entlangläuft
const mat3 EIS_DREH = mat3(vec3(0.72, 0.43, -0.545), vec3(-0.31, 0.90, 0.30), vec3(0.62, -0.05, 0.783));

// p = Stelle auf der Oberfläche, r = Blickrichtung im Eis (beides in Teil-Koordinaten, m), sd = Zufall je Teil, px = m je Bildpunkt
vec3 eis_innen(vec3 p, vec3 r, float sd, float px) {
	vec3 col = vec3(0.0);
	vec3 licht = vec3(1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	const int LAGEN = 3;
#else
	const int LAGEN = 6;
#endif
	float fein = 1.0 - smoothstep(0.006, 0.03, px);      // Blasen und Risse gehen in der Ferne in der Fläche auf
	float vorher = 0.0;
	for (int i = 0; i < LAGEN; i++) {
		float a = (float(i) + 0.35) / float(LAGEN);
		float t = a * a * 0.75 * eis_tief;
		vec3 q = EIS_DREH * (p + r * t) + sd * 1.7;
		licht *= exp(-(t - vorher) * vec3(2.6, 0.85, 0.6));
		vorher = t;
		float wolke = noise(q * vec3(1.3, 0.8, 0.9));
		float milch = smoothstep(0.42, 0.85, wolke * 0.65 + noise(q * vec3(5.0, 2.2, 3.6)) * 0.35);
		// Luftblasen, beim Gefrieren nach oben lang gezogen
		float blase = smoothstep(0.77, 0.97, noise(q * vec3(58.0, 24.0, 58.0))) * smoothstep(0.45, 0.7, noise(q * 1.9 + 3.0)) * fein;
		float w = clamp((milch * 0.42 + blase * 0.8) * (1.0 - a * 0.35), 0.0, 1.0) * (6.0 / float(LAGEN) * 0.5 + 0.5);
		w = min(w, 0.95);
		col += licht * w * vec3(0.84, 0.94, 0.98);
		licht *= 1.0 - w;
	}
	col += licht * vec3(0.16, 0.36, 0.44);
	// Sprünge: ebene Bruchflächen im Inneren, der Blickstrahl wird mit der nächsten geschnitten. Jede ist nur stellenweise offen und dort
	// milchig, am Rand ausgefasert und am hellsten.
	for (int k = 0; k < 3; k++) {
		float f = float(k);
		vec3 d = normalize(vec3(sin(f * 2.4 + sd), 0.35 + 0.3 * f, cos(f * 2.4 + sd * 1.3)));
		float s = dot(p, d) / 0.85 + f * 0.37 + sd;
		float v = dot(r, d) / 0.85;
		float t = (v > 0.0 ? ceil(s) - s : s - floor(s)) / max(abs(v), 0.04);
		if (t < 1.0) {
			vec3 q = EIS_DREH * (p + r * t) + f * 7.0 + sd;
			float fl = noise(q * 2.3) * 0.7 + noise(q * 8.0) * 0.3;
			float saum = 1.0 - smoothstep(0.0, 0.035 + px * 1.5, abs(fl - 0.56));
			float strahl = 0.5 + 0.5 * noise(vec3(q.x * 30.0, q.y * 5.0, q.z * 30.0));
			float w = (smoothstep(0.54, 0.66, fl) * 0.28 * strahl + saum * 0.45 * strahl) * exp(-t * 2.6 / max(eis_tief, 0.1));
			col = mix(col, vec3(0.86, 0.95, 0.99), w * mix(0.35, 1.0, fein));
		}
	}
	return col;
}

// Schnee auf den Rändern der Oberseite und angeweht an den Seiten: 0..1. rand = m bis zur Seitenkante, unter = m unter der Oberkante
// der Wand (< 0 = keine Wand), wy = Höhe über dem Wasser
float eis_schnee_auf(vec3 p, float up, float rand, float breite, float unter, float wy, float sd) {
	vec3 q = EIS_DREH * p;
	float grob = noise(q * 1.9 + sd) * 0.7 + noise(q * 4.7 + sd) * 0.3;
	float fein = noise(q * 13.0 + sd) * 0.6 + noise(q * 31.0 + sd) * 0.4;
	float s = 0.0;
	if (up > 0.45) {
		float b = min(0.17, breite * 0.32) * (0.35 + 1.1 * grob);
		s = 1.0 - smoothstep(b * 0.55, b + 0.012, rand + (fein - 0.5) * 0.045);
	} else {
		if (unter >= 0.0) {
			s = 1.0 - smoothstep(0.0, 0.03, unter - 0.015 - 0.16 * grob * grob - 0.04 * fein);
		}
		s = max(s, smoothstep(0.55, 0.74, grob * 0.7 + fein * 0.3) * 0.85);                  // angeweht
		s = max(s, (1.0 - smoothstep(0.0, 0.07, wy - 0.02 - 0.16 * grob * grob - 0.05 * fein)) * 0.8);         // Reif über dem Wasser
	}
	return clamp(s * eis_schnee, 0.0, 1.0);
}
