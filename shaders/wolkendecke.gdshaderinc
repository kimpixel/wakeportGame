// Wolkendecke mit Lücken (Szenario „Nach dem Schauer“): eine Ebene in decke_h m Höhe. Himmel (sky.gdshader) und Lichtstrahlen
// (lichtstrahlen.gdshader) lesen dieselbe Stelle – die Strahlen kommen also genau aus den Lücken, die man sieht.
uniform sampler2D decke_tex : repeat_enable, filter_linear_mipmap;   // Rauschen, 0..1 (Weather._build_shafts)
uniform float decke_h = 420.0;          // m
uniform float decke_weit = 5200.0;      // m je Kachel
uniform float decke_menge = 0.5;        // Schwelle: kleiner = mehr Wolken
uniform vec2 decke_zug = vec2(0.0);     // m, zieht langsam mit
uniform vec2 decke_ort = vec2(0.0);     // Kacheln: welcher Ausschnitt der Karte (Wolkenzug + eigener Platz je Szenario)
uniform float decke_riss = 1.0;         // aufgerissener Ring um die Sonne (nur Szenario mit beams)
uniform float decke_atem = 0.0;         // Wolken wachsen und schrumpfen: Stärke
uniform float decke_leben = 0.0;        // … und Fortschritt (läuft mit der Zeit)

// Dicke der Wolke über einer Stelle (Welt-xz): < 0 Lücke, > 0 Wolke. sonne = Stelle, hinter der man die Sonne sieht, schief =
// Neigung der Sonnenstrahlen (xz je m Höhe). Direkt vor der Sonne hängt immer eine Wolke, rundherum ist die Decke aufgerissen:
// dort bricht das Licht durch, zu jeder Zeit und auch nach unten (sonst hinge es vom Zufall ab, ob man Strahlen sieht)
float decke(vec2 xz, float lod, vec2 sonne, vec2 schief) {
	vec2 uv = xz / decke_weit + decke_ort;
	float n = textureLod(decke_tex, uv, lod).r * 0.72 + textureLod(decke_tex, uv.yx * 3.7 + 0.31, lod + 1.9).r * 0.28 - decke_menge;
	if (decke_atem > 0.0) {
		// zweites Muster, das in eine andere Richtung wandert: hier wird eine Wolke dicker, dort löst sich eine auf
		n += (textureLod(decke_tex, uv.yx * 1.7 + decke_leben * vec2(0.011, -0.008), lod + 0.8).r - 0.5) * decke_atem;
	}
	if (decke_riss <= 0.0) {
		return n;
	}
	vec2 q = xz - sonne;
	float steil = length(schief);
	vec2 a = schief / max(steil, 1e-3);
	// so gestaucht, wie man die Decke schräg von unten sieht: der Riss ist am Himmel rund
	vec2 r = vec2(dot(q, a) / sqrt(1.0 + steil * steil), dot(q, vec2(-a.y, a.x)));
	float d = length(r);
	float unten = smoothstep(-0.1, 0.7, r.x / max(d, 1.0));      // unterhalb der Sonne weiter offen
	float ring = exp(-pow((d - 125.0) / mix(75.0, 130.0, unten), 2.0));
	float riss = textureLod(decke_tex, r / 520.0 + decke_zug * 0.0006 + decke_leben * vec2(0.004, 0.006), max(lod, 1.0)).r - 0.5;
	n = mix(n, riss * 0.9 + 0.01 - 0.075 * unten, ring * 0.95 * decke_riss);
	return n + 0.24 * decke_riss * exp(-d * d / (36.0 * 36.0));
}
