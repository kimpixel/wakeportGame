// Szenario „Weltraum“ (globaler Parameter weltall 0..1, nur Optik): Himmelskörper, Galaxie und Nebel für Himmel (sky.gdshader) und die
// Nebelkarte (nebelkarte.gdshader), aus der auch der See sein Spiegelbild liest. Alles gerechnet, keine Bilder. Namen beginnen mit all_.

float all_h(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float all_n(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(all_h(i), all_h(i + vec3(1, 0, 0)), f.x), mix(all_h(i + vec3(0, 1, 0)), all_h(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(all_h(i + vec3(0, 0, 1)), all_h(i + vec3(1, 0, 1)), f.x), mix(all_h(i + vec3(0, 1, 1)), all_h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

#ifndef ALL_STUFEN
#define ALL_STUFEN 5              // sky.gdshader setzt im Browser einen Uniform ein (Grund dort)
#endif
float all_fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < ALL_STUFEN; k++) {
		v += a * all_n(p);
		p = vec3(0.8 * p.x + 0.6 * p.z, p.y, -0.6 * p.x + 0.8 * p.z).zxy * 2.03 + vec3(1.7, 9.2, 4.3);
		a *= 0.5;
	}
	return v;
}

#include "res://shaders/weltall_uv.gdshaderinc"

// Blickrichtung d in der Ebene um c: x rechts, y oben (Tangens des Winkels), z = 1 wenn davor
vec3 all_feld(vec3 d, vec3 c, out vec3 rechts, out vec3 oben) {
	rechts = normalize(cross(c, vec3(0.0, 1.0, 0.0)));
	oben = cross(rechts, c);
	float vor = dot(d, c);
	return vec3(vec2(dot(d, rechts), dot(d, oben)) / max(vor, 0.05), step(0.2, vor));
}

vec3 all_hin(vec3 berg, float dreh, float hoch) {
	vec2 v = normalize(berg.xz);
	v = vec2(v.x * cos(dreh) - v.y * sin(dreh), v.x * sin(dreh) + v.y * cos(dreh));
	return vec3(v.x * cos(hoch), sin(hoch), v.y * cos(hoch));
}

const vec3 ALL_ACHSE = vec3(0.335, 0.878, 0.342);      // Achse des Ringplaneten von uns aus gesehen: gekippt, man schaut etwas von oben auf den Ring

float all_ring(float r) {
	if (r < 1.32 || r > 2.3) {
		return 0.0;
	}
	float fein = 0.55 + 0.45 * all_n(vec3(r * 34.0, 1.0, 2.0)) * (0.6 + 0.8 * all_n(vec3(r * 11.0, 5.0, 2.0)));
	float luecke = smoothstep(0.012, 0.03, abs(r - 1.93));
	return smoothstep(1.32, 1.5, r) * (1.0 - smoothstep(2.22, 2.3, r)) * mix(0.35, 1.0, smoothstep(1.48, 1.56, r)) * fein * luecke;
}

// Großer Gasplanet mit Ring. q = Ort in Planetenradien, l = zur Sonne (z = zu uns), px = Radien je Bildpunkt
vec3 all_ringplanet(vec2 q, vec3 l, float px, vec3 col) {
	float r = length(q);
	if (r > 2.5) {
		return col;
	}
	// Ring: Ebene senkrecht zur Achse
	vec3 rp = vec3(q, -dot(ALL_ACHSE.xy, q) / ALL_ACHSE.z);
	float rr = length(rp);
	float ring = all_ring(rr);
	float b = dot(rp, l);
	float schatten = 1.0 - (1.0 - smoothstep(0.97, 1.03, length(rp - l * b))) * step(b, 0.0);
	vec3 ringfarbe = mix(vec3(0.42, 0.28, 0.2), vec3(0.78, 0.6, 0.44), smoothstep(1.4, 2.1, rr)) * mix(0.02, 0.5, schatten);
	bool vorn = rp.z > 0.0;
	if (!vorn || r > 1.0) {
		col = mix(col, ringfarbe, ring * 0.9);
	}
	// Lufthülle
	col += vec3(0.32, 0.45, 0.9) * exp(-max(r - 1.0, 0.0) * 26.0) * smoothstep(-0.25, 0.7, dot(vec3(q / max(r, 0.01), 0.0), l)) * 0.35;
	float m = (1.0 - smoothstep(1.0 - px, 1.0 + px, r));
	if (m > 0.0) {
		vec3 n = vec3(q, sqrt(max(1.0 - r * r, 0.0)));
		float breite = dot(n, ALL_ACHSE);
		vec3 e1 = normalize(cross(ALL_ACHSE, vec3(0.0, 0.0, 1.0)));
		vec3 e2 = cross(ALL_ACHSE, e1);
		vec3 k = vec3(dot(n, e1), breite, dot(n, e2));
		// Wolkenbänder: in der Breite gestaffelt, an den Rändern verwirbelt
		float wirbel = all_fbm(k * vec3(5.0, 12.0, 5.0)) - 0.5;
		float lage = breite + wirbel * 0.07;
		float band = all_n(vec3(lage * 9.0, 3.0, 1.0)) * 0.65 + all_n(vec3(lage * 26.0, 8.0, 1.0)) * 0.35;
		vec3 f = mix(vec3(0.62, 0.27, 0.13), vec3(0.98, 0.78, 0.53), smoothstep(0.25, 0.75, band));
		f = mix(f, vec3(0.9, 0.5, 0.42), smoothstep(0.6, 0.85, all_n(vec3(lage * 5.0, 1.0, 9.0))) * 0.6);
		f = mix(f, vec3(0.42, 0.45, 0.68), smoothstep(0.62, 0.95, abs(breite)) * 0.75);        // Pole bläulich
		f *= 0.88 + 0.3 * all_fbm(k * vec3(9.0, 34.0, 9.0) + wirbel * 2.0);
		// der große Sturm
		vec3 fleck = normalize(vec3(0.25, -0.3, -0.8));
		vec2 fl = vec2(length((k - fleck).xz), (k.y - fleck.y) * 2.1);
		float sturm = length(fl);
		f = mix(f, mix(vec3(0.75, 0.2, 0.1), vec3(1.0, 0.72, 0.5), smoothstep(0.1, 0.17, sturm)), (1.0 - smoothstep(0.17, 0.23, sturm)) * step(k.z * fleck.z, 1.0));
		float licht = smoothstep(-0.08, 0.9, dot(n, l));
		// Schatten des Rings auf dem Planeten
		float weg = -dot(n, ALL_ACHSE) / (abs(dot(l, ALL_ACHSE)) < 0.02 ? 0.02 : dot(l, ALL_ACHSE));
		if (weg > 0.0) {
			licht *= 1.0 - 0.75 * all_ring(length(n + l * weg));
		}
		vec3 kugel = f * licht * 0.95 + vec3(0.3, 0.42, 0.9) * pow(1.0 - n.z, 3.0) * licht * 0.5 + f * 0.012;
		col = mix(col, kugel, m);
	}
	if (vorn && r <= 1.0) {
		col = mix(col, ringfarbe, ring * 0.9);
	}
	return col;
}

// Die Erde: Meere, Kontinente, Wolken, Lichter der Städte auf der Nachtseite
vec3 all_erde(vec2 q, vec3 l, float px, vec3 col) {
	float r = length(q);
	if (r > 1.6) {
		return col;
	}
	col += vec3(0.25, 0.55, 1.0) * exp(-max(r - 1.0, 0.0) * 14.0) * smoothstep(-0.3, 0.6, dot(vec3(q / max(r, 0.01), 0.0), l)) * 0.5;
	float m = (1.0 - smoothstep(1.0 - px, 1.0 + px, r));
	if (m <= 0.0) {
		return col;
	}
	vec3 n = vec3(q, sqrt(max(1.0 - r * r, 0.0)));
	vec3 k = n + vec3(3.1, 1.4, 7.7);
	float land = smoothstep(0.5, 0.53, all_fbm(k * 1.7) + 0.02);
	float hoch = all_fbm(k * 6.0);
	vec3 f = mix(vec3(0.01, 0.07, 0.25), mix(vec3(0.07, 0.2, 0.05), vec3(0.45, 0.34, 0.17), smoothstep(0.4, 0.62, hoch)), land);
	f = mix(f, vec3(0.9, 0.95, 1.0), smoothstep(0.78, 0.9, abs(n.y) + 0.12 * (hoch - 0.5)));
	float wolken = smoothstep(0.48, 0.7, all_fbm(k * vec3(2.6, 4.2, 2.6) + all_fbm(k * 3.0) * 1.2));
	f = mix(f, vec3(0.95), wolken * 0.9);
	float licht = smoothstep(-0.06, 0.75, dot(n, l));
	vec3 kugel = f * licht + vec3(0.2, 0.5, 1.0) * pow(1.0 - n.z, 2.5) * licht * 0.7;
	kugel += vec3(1.0, 0.62, 0.22) * land * (1.0 - wolken) * smoothstep(0.62, 0.8, all_n(k * 46.0)) * (1.0 - smoothstep(-0.06, 0.06, dot(n, l))) * 0.6;
	return mix(col, kugel, m);
}

vec3 all_mond(vec2 q, vec3 l, float px, vec3 col) {
	float r = length(q);
	float m = (1.0 - smoothstep(1.0 - px, 1.0 + px, r));
	if (m <= 0.0) {
		return col;
	}
	vec3 n = vec3(q, sqrt(max(1.0 - r * r, 0.0)));
	float g = all_fbm(n * 3.2 + 4.0);
	float g2 = all_fbm((n + l * 0.06) * 3.2 + 4.0);
	float korn = all_fbm(n * 11.0);
	vec3 f = vec3(0.62, 0.6, 0.64) * (0.55 + 0.55 * g + 0.3 * korn);
	float licht = clamp(dot(n, l) + (g - g2) * 2.2, 0.0, 1.0);
	return mix(col, f * licht, m);
}

// Alle Körper vor die Farbe des Himmels setzen. berg = waagrecht zum Ringplaneten, px = Bogenmaß je Bildpunkt
vec3 all_koerper(vec3 d, vec3 berg, vec3 s, float px, vec3 col) {
	vec3 re;
	vec3 ob;
	vec3 c = all_hin(berg, 0.3, 0.215);
	vec3 p = all_feld(d, c, re, ob);
	if (p.z > 0.0 && length(p.xy) < 0.45) {
		col = all_ringplanet(p.xy / 0.14, vec3(dot(s, re), dot(s, ob), -dot(s, c)), px / 0.14, col);
	}
	c = all_hin(berg, -0.2, 0.42);
	p = all_feld(d, c, re, ob);
	if (p.z > 0.0 && length(p.xy) < 0.04) {
		col = all_mond(p.xy / 0.032, vec3(dot(s, re), dot(s, ob), -dot(s, c)), px / 0.032, col);
	}
	c = all_hin(berg, 2.35, 0.42);
	p = all_feld(d, c, re, ob);
	if (p.z > 0.0 && length(p.xy) < 0.14) {
		col = all_erde(p.xy / 0.075, vec3(dot(s, re), dot(s, ob), -dot(s, c)), px / 0.075, col);
	}
	return col;
}

// Leuchtende Gasnebel, Staubbänder und eine ferne Spiralgalaxie (nur für die Karte, zu teuer je Bild)
vec3 all_nebel(vec3 d, vec3 berg) {
	vec3 w = vec3(all_fbm(d * 2.1), all_fbm(d * 2.1 + 5.2), all_fbm(d * 2.1 + 9.7)) - 0.5;
	vec3 q = d + w * 0.75;
	float b = dot(q, normalize(vec3(0.5, 0.66, 0.56)));
	float band = exp(-b * b * 9.0);
	float gas = smoothstep(0.42, 0.82, all_fbm(q * 2.6 + 2.0));
	float gas2 = smoothstep(0.43, 0.8, all_fbm(q * 2.2 + 31.0));
	float fein = all_fbm(q * 7.0 + w * 3.0);
	float staub = smoothstep(0.46, 0.66, all_fbm(q * 4.3 + 17.0)) * band;
	vec3 col = vec3(0.17, 0.07, 0.42) * gas * (0.15 + 0.9 * band);
	col += vec3(0.02, 0.2, 0.3) * gas2 * (0.2 + 0.75 * band);
	col += vec3(0.85, 0.2, 0.32) * gas * gas2 * smoothstep(0.4, 0.7, fein) * 0.9;
	col += vec3(0.95, 0.75, 0.6) * pow(band, 4.0) * smoothstep(0.35, 0.75, fein) * 0.14;
	col *= 0.45 + 1.1 * fein;
	col *= 1.0 - 0.82 * staub;
	// Spiralgalaxie, schräg von der Seite
	vec3 re;
	vec3 ob;
	vec3 p = all_feld(d, all_hin(berg, 1.1, 0.75), re, ob);
	if (p.z > 0.0) {
		vec2 g = vec2(p.x * 0.8 + p.y * 0.6, (p.y * 0.8 - p.x * 0.6) * 2.1) / 0.15;
		float r = length(g);
		if (r < 1.6) {
			float arm = pow(0.5 + 0.5 * cos(2.0 * atan(g.y, g.x) - 7.5 * log(r + 0.08) + w.x * 2.0), 1.6);
			float korn = all_fbm(vec3(g * 7.0, 3.0));
			col += (vec3(0.45, 0.62, 1.0) * arm * (0.35 + 1.1 * korn) + vec3(0.3, 0.3, 0.5) * 0.3) * exp(-r * 2.4) * (1.0 - smoothstep(0.7, 1.6, r)) * 1.3;
			col += vec3(1.0, 0.82, 0.58) * exp(-r * r * 26.0) * 1.1;
		}
	}
	return col;
}
