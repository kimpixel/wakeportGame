// Features im Szenario „Der Boden ist Lava“ (globaler Parameter lava 0..1): aus Basalt gebrochen. Wände = Säulen, zwischen denen es unten
// von der Schmelze her glüht, oben läuft Lava in Nasen über die Kante; Fahrfläche = schwarz verkohlt, in Schuppen gerissen wie Holzkohle, nur
// stellenweise glimmt es darin. Alles dunkel (Nutzervorgabe), damit die hell glühenden Rails (feature_rail.gdshader) sich abheben;
// die Kanten glimmen als dünne Linie, so bleibt die Form vor der Kruste lesbar.
#include "res://shaders/glut.gdshaderinc"

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define FELS_KANTE 0.6               // der Browser zeigt die Kruste fast schwarz: Kanten heller, sonst Schwarz auf Schwarz
#else
#define FELS_KANTE 0.46
#endif

uniform float fels_glut = 1.0;       // Helligkeit der Glut auf den Features (FeaturePart)
const float FELS_SAEULE = 0.34;      // m Breite einer Säule

float fels_h(float i) { return fract(sin(i * 127.1) * 43758.5453); }

// Abstand zur nächsten Bruchkante (in Zellen) und Zufall der Platte
vec2 fels_platten(vec2 p) {
	vec2 c = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 z = c + vec2(float(i), float(j));
			vec2 o = vec2(h3(vec3(z, 1.0)), h3(vec3(z, 2.0)));
			float d = distance(p, z + 0.15 + 0.7 * o);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = h3(vec3(z, 3.0));
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d2 - d1, id);
}

// p = Teil-Koordinaten (m), n = Normale dort, rand = m bis zur Seitenkante, unter = m unter der Oberkante der Wand (< 0 = Oberseite),
// wy = Höhe über der Lava, sd = Zufall je Teil, t = Zeit, px = m je Bildpunkt
void fels(vec3 p, vec3 n, float rand, float unter, float wy, float sd, float t, float px,
		out vec3 stein, out float hitze, out vec3 nl, out float rau) {
	float fein = 1.0 - smoothstep(0.012, 0.06, px);
	float weit = mix(1.0, 0.62, smoothstep(0.015, 0.09, px));        // dünne Linien in der Ferne schwächer, sonst Drahtgitter
	float korn = noise(p * 38.0 + sd);
	float fleck = fbm(p * 1.9 + sd);
	float puls = 0.85 + 0.15 * sin(t * 0.7 + sd + fleck * 5.0);      // atmet langsam, kein Flackern
	nl = n;
	rau = 0.85;
	hitze = 0.0;
	if (unter >= 0.0 || n.y < 0.45) {
		// Basaltsäulen: Fugen mit ungleichem Abstand, jede Säule gewölbt, in verschiedenen Höhen quer gebrochen
		bool laengs = abs(n.x) > abs(n.z);
		float a = (laengs ? p.z : p.x) / FELS_SAEULE + sd + (noise(vec3(p.y * 2.1, (laengs ? p.z : p.x) * 1.4, sd)) - 0.5) * 0.7;
		float i = floor(a);
		float f = a - i;
		float l = 0.16 * (fels_h(i) - 0.5);
		float r = 1.0 + 0.16 * (fels_h(i + 1.0) - 0.5);
		if (f < l) { i -= 1.0; r = l + 1.0; f += 1.0; l = 0.16 * (fels_h(i) - 0.5); }
		else if (f > r) { i += 1.0; f -= 1.0; l = r - 1.0; r = 1.0 + 0.16 * (fels_h(i + 1.0) - 0.5); }
		float fuge = min(f - l, r - f) * FELS_SAEULE;
		float q = p.y * 1.7 + fels_h(i + 9.0) * 3.0;
		float quer = min(fract(q), 1.0 - fract(q)) / 1.7;
		float id = fels_h(i * 3.1 + floor(q + 0.5) * 7.7);
		float w = max(0.012, px);
		float spalt = 1.0 - smoothstep(0.0, w, fuge - 0.006);
		float bruch = (1.0 - smoothstep(0.0, w, quer - 0.003)) * 0.6;
		stein = mix(vec3(0.014, 0.013, 0.013), vec3(0.055, 0.05, 0.048), id * 0.6 + fleck * 0.4) * mix(0.75, 1.15, korn);
		stein *= mix(1.0, 0.35, max(spalt, bruch));
		float bogen = ((f - l) / max(r - l, 0.1) - 0.5) * 1.3 * fein;
		nl += (laengs ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)) * bogen;
		// von unten heiß: erst die Fugen, dicht über der Schmelze der Stein selbst
		float warm = 1.0 - smoothstep(0.05, 0.75, wy + (fleck - 0.5) * 0.7);
		// nicht jede Fuge ist offen: viele bleiben oben dunkel, sonst sieht die Wand wie ein Gitter aus
		float heiss = smoothstep(0.3, 0.75, noise(vec3((laengs ? p.z : p.x) * 1.7, p.y * 1.5, sd + 5.0)));
		if (unter < 0.0) {
			spalt *= 1.0 - smoothstep(0.1, 0.42, n.y);       // runde Teile (Pipe): läuft nach oben hin aus
			bruch *= 1.0 - smoothstep(0.1, 0.42, n.y);
		}
		hitze = max(spalt * max(0.5 * heiss * (0.4 + 0.6 * warm), 0.72 * warm * warm), bruch * warm * warm * 0.55) * puls * weit;
		hitze = max(hitze, 0.6 * (1.0 - smoothstep(0.0, 0.16, wy + (korn - 0.5) * 0.05)));
		// Nasen: Lava läuft über die Oberkante und erstarrt auf dem Weg nach unten
		if (unter >= 0.0) {
			float s = (laengs ? p.z : p.x) * 4.5 + sd * 3.0;
			float si = floor(s);
			float lang = pow(fels_h(si + 31.0), 2.6) * 0.6 * (0.9 + 0.1 * sin(t * 0.25 + si));
			float x = abs(fract(s) - 0.5) / 4.5;
			float dick = 0.022 + 0.03 * fels_h(si + 57.0);
			dick *= 0.65 + 0.5 * smoothstep(lang - 0.1, lang, unter);
			float nase = smoothstep(dick, dick * 0.55, length(vec2(x, max(unter - lang, 0.0)))) * step(0.03, lang);
			hitze = mix(hitze, (0.62 - 0.3 * smoothstep(0.0, 0.6, unter)) * puls, nase);
			hitze = max(hitze, FELS_KANTE * 0.92 * weit * (1.0 - smoothstep(0.0, 0.022, unter)));
			rau = mix(rau, 0.45, nase);
		}
	} else {
		// Fahrfläche: große Platten, darin feine Schuppen
		vec2 pl = fels_platten(p.xz * 0.95 + sd + (vec2(noise(p * 2.7), noise(p * 2.7 + 9.0)) - 0.5) * 0.35);
		float riss = 1.0 - smoothstep(0.0, 0.03 + px * 0.9, pl.x);
		float offen = smoothstep(0.35, 0.75, noise(vec3(p.x * 1.1, sd, p.z * 0.8) + 4.0));
		vec2 sch = fels_platten(p.xz * vec2(7.5, 4.5) + sd + (noise(p * 9.0) - 0.5) * 0.5);
		float fuge = (1.0 - smoothstep(0.02, 0.16, sch.x)) * fein;
		stein = mix(vec3(0.012, 0.011, 0.011), vec3(0.045, 0.042, 0.041), fleck * 0.5 + pl.y * 0.2 + sch.y * 0.3) * mix(0.75, 1.2, korn);
		stein += vec3(0.05, 0.048, 0.046) * smoothstep(0.55, 0.8, fbm(p * 3.1 + sd + 20.0)) * smoothstep(0.1, 0.4, sch.x);      // Hauch Asche auf den Schuppen
		stein *= mix(1.0, 0.3, max(riss, fuge));
		nl += vec3(noise(vec3(floor(sch.y * 97.0), 1.0, sd)) - 0.5, 0.0, noise(vec3(floor(sch.y * 97.0), 5.0, sd)) - 0.5) * 0.3 * fein;
		hitze = max(riss * 0.46, fuge * 0.24) * smoothstep(0.4, 1.0, offen) * puls * weit;
		hitze = max(hitze, FELS_KANTE * mix(1.0, weit, 0.6) * (1.0 - smoothstep(0.008, 0.03 + px, rand + (korn - 0.5) * 0.012)));       // glühende Kante
		hitze = max(hitze, 0.55 * (1.0 - smoothstep(0.0, 0.14, wy + (fleck - 0.5) * 0.12)));                // taucht aus der Schmelze auf
		rau = 0.62;
	}
	nl = normalize(nl + (vec3(noise(p * 17.0), noise(p * 17.0 + 31.0), noise(p * 17.0 + 67.0)) - 0.5) * 0.45 * fein);
}
