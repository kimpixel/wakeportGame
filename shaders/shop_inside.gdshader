shader_type spatial;
// Shop von innen: ein Atlas-Bild (tools/strand/build_shop_innen.py), aber je Bereich eigener Glanz und eigenes Relief.
// Welcher Bereich, sagt die Zeile im Atlas (HOLZ, STOFFE, BILDER, Farbfelder PAL) – dort etwas verschoben heißt: hier nachziehen.
// Relief ohne eigene Bilder: Höhe aus Farbbild (Fugen, Maserung, Falten) plus feines Korn, das mit der Entfernung ausblendet.
// Werte setzt ShopInside._materials.

uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool boden = false;          // Vinyldielen (eigenes Bild) statt Atlas
uniform float relief = 1.0;          // 0 = aus (Grafik Niedrig)
// Eingebackenes Licht (tools/strand/bake_shop_licht.py): Gitter im Raum, je Punkt sechs Richtungen; RGB Lampen, Alpha Himmelslicht
uniform sampler3D licht : filter_linear, repeat_disable;
uniform bool gebacken = false;
uniform vec3 licht_von;              // u, Höhe, w
uniform float licht_zelle = 0.12;
uniform float dazu = 0.0;            // Global Illumination (DemoLook) ersetzt IRRADIANCE: so viel vom eingebackenen Licht kommt dann obendrauf
uniform float lampen = 1.0;
uniform float spiegel = 1.0;         // Helligkeit der Spiegelung, nur im Web gebraucht (ShopInside.REFLECT)
uniform vec3 tag = vec3(1.0);        // Farbe und Stärke des Himmels, setzt ShopInside nach Wetter und Uhrzeit

const vec2 ATLAS = vec2(1024.0, 2048.0);
// Zeilen im Atlas: Holz bis WAND_Y, Wand und Decke bis STOFF_Y, Stoffe bis BILD_Y, Bilder, unten die Farbfelder ab FELD_Y
const float WAND_Y = 714.0;
const float STOFF_Y = 778.0;
const float BILD_Y = 1418.0;
const float FELD_Y = 2032.0;
const float ZELLE = 128.0;
const float FELD = 11.0;

varying vec3 ort;
varying vec3 haus;                   // u, Höhe, w (das Netz liegt schon so, nur z gespiegelt)

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Bereich: 0 Holz, 1 Wand, 2 Stoff glatt, 3 Stoff mit Muster, 4 Neopren, 5 Weste, 6 Rest (glatt), 7 Boden, 8 Geflecht
int bereich(vec2 px) {
	if (boden) {
		return 7;
	}
	if (px.y < WAND_Y) {
		return 0;
	}
	if (px.y < STOFF_Y) {
		return 1;
	}
	if (px.y < BILD_Y) {
		int n = int(floor((px.y - STOFF_Y) / ZELLE)) * 8 + int(floor(px.x / ZELLE));
		if (n <= 16 || n == 37) {
			return 2;
		}
		if ((n >= 27 && n <= 29) || n == 36) {
			return 4;
		}
		if (n >= 30 && n <= 35) {
			return 5;
		}
		return n == 38 ? 8 : 3;
	}
	return 6;
}

float lum(vec2 uv) {
	return dot(texture(bild, uv).rgb, vec3(0.3, 0.6, 0.1));
}

// Höhe in m
float hoehe(int art, vec2 uv, vec3 o, float korn, float rillen) {
	vec2 px = uv * ATLAS;
	if (art == 0) {
		return sqrt(lum(uv)) * 0.008 + noise(px * vec2(0.025, 0.42)) * 0.0022 * rillen + noise(px * vec2(0.09, 1.7)) * 0.0006 * korn;
	}
	if (art == 7) {
		px = uv * 1024.0;
		return sqrt(lum(uv)) * 0.006 + noise(px * vec2(0.36, 0.02)) * 0.0011 * rillen + noise(px * vec2(1.3, 0.05)) * 0.0004 * korn;
	}
	if (art == 1) {
		vec2 w = vec2(o.x + o.z, o.y + o.z * 0.3);
		return (noise(w * 45.0) * 0.0007 + noise(w * 160.0) * 0.0002) * korn;
	}
	float faden = noise(px * vec2(2.2, 2.2)) * 0.0004 * korn;
	if (art == 2 || art == 5) {          // Falten bzw. Steppnähte stecken im Bild; Logarithmus: dunkle Stoffe genauso stark
		return log(lum(uv) + 0.002) * (art == 2 ? 0.02 : 0.014) + faden;
	}
	if (art == 8) {
		return log(lum(uv) + 0.01) * 0.004;
	}
	return art == 3 ? faden : 0.0;
}

void vertex() {
	ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	haus = vec3(VERTEX.xy, -VERTEX.z);
}

vec4 seite(vec3 g, vec3 groesse, float hoch, int richtung) {
	g.y = (clamp(g.y, 0.5, hoch - 0.5) + float(richtung) * hoch) / groesse.y;
	vec4 v = texture(licht, vec3(g.x / groesse.x, g.y, g.z / groesse.z));
	return v * v;
}

// Licht aus der Richtung n am Punkt p (Hauskoordinaten): Lampen + Himmel
vec3 gitter(vec3 p, vec3 n) {
	vec3 groesse = vec3(textureSize(licht, 0));
	vec3 g = (p - licht_von) / licht_zelle;
	vec3 q = n * n;
	float hoch = groesse.y / 6.0;
	vec4 v = seite(g, groesse, hoch, n.x > 0.0 ? 0 : 1) * q.x + seite(g, groesse, hoch, n.y > 0.0 ? 2 : 3) * q.y
		+ seite(g, groesse, hoch, n.z > 0.0 ? 4 : 5) * q.z;
	return v.rgb * 2.0 * lampen + v.a * tag;
}

void fragment() {
	vec3 flach = NORMAL;
	vec2 px = UV * ATLAS;
	int art = bereich(px);
	ALBEDO = texture(bild, UV).rgb;
	float l = sqrt(dot(ALBEDO, vec3(0.3, 0.6, 0.1)));
	SPECULAR = 0.5;
	METALLIC = 0.0;
	if (art == 0) {
		// Tresenplatte geölt, Kalkbretter und Rinde stumpf; dunkle Maserung ist offenporig, also matter
		bool platte = px.y > 480.0 && px.y < 630.0;
		ROUGHNESS = clamp((platte ? 0.5 : (px.y < 224.0 ? 0.88 : 0.74)) + (0.5 - l) * 0.25, 0.3, 1.0);
		SPECULAR = platte ? 0.5 : 0.35;
	} else if (art == 1) {
		ROUGHNESS = 0.95;
		SPECULAR = 0.25;
	} else if (art == 7) {
		ROUGHNESS = clamp(0.5 + (0.55 - l) * 0.5, 0.36, 0.8);
	} else if (art == 4) {
		ROUGHNESS = 0.7;
		SPECULAR = 0.35;
	} else if (art == 5) {
		ROUGHNESS = 0.62;
		SPECULAR = 0.35;
	} else if (art != 6) {
		// Baumwolle: kein Glanzlicht, etwas dunkler, sonst überstrahlen helle Sachen im Spot
		ROUGHNESS = 1.0;
		SPECULAR = 0.12;
		ALBEDO *= 0.82;
	} else {
		ROUGHNESS = 0.7;
		if (px.y >= FELD_Y) {
			int f = int(floor(px.x / FELD));
			if (f >= 20 && f <= 22) {               // Flaschen
				ROUGHNESS = 0.1;
			} else if (f == 6 || f == 34) {         // Spiegel, Edelstahl
				ROUGHNESS = f == 6 ? 0.08 : 0.34;
				METALLIC = 0.9;
			} else if (f == 1) {                    // Lack
				ROUGHNESS = 0.35;
			} else if (f == 24 || f == 30) {        // Blätter
				ROUGHNESS = 0.45;
			} else if (f == 2 || (f >= 7 && f <= 16) || f == 32) {      // Geräte und Kühlschränke schwarz, Dosen, Tüten, Plastik
				ROUGHNESS = f == 2 ? 0.42 : 0.38;
			}
		}
	}
	if (relief > 0.0 && art != 4 && art != 6) {
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec2 ux = dFdx(UV);
		vec2 uy = dFdy(UV);
		vec3 ox = dFdx(ort);
		vec3 oy = dFdy(ort);
		// Korn nur, solange es größer als ein Bildpunkt ist, sonst flimmert es
		float mm = max(length(ox), length(oy)) * 1000.0;
		float korn = 1.0 - smoothstep(art == 1 ? 3.0 : 0.8, art == 1 ? 9.0 : 2.6, mm);
		float rillen = 1.0 - smoothstep(2.5, 8.0, mm);
		float grob = 1.0 - smoothstep(6.0, 22.0, mm);
		if (grob > 0.0) {
			float h = hoehe(art, UV, ort, korn, rillen);
			float hx = hoehe(art, UV + ux, ort + ox, korn, rillen) - h;
			float hy = hoehe(art, UV + uy, ort + oy, korn, rillen) - h;
			vec3 r1 = cross(dy, NORMAL);
			vec3 r2 = cross(NORMAL, dx);
			float det = dot(dx, r1);
			vec3 g = sign(det) * (hx * r1 + hy * r2) * relief * grob;
			// Steigung begrenzen: harte Kanten im Bild (Etikett neben Holz) gäben sonst schwarze Punkte
			float s = length(g) / max(abs(det), 1e-12);
			g *= min(1.0, 0.7 / max(s, 1e-4));
			vec3 neu = NORMAL - g / max(abs(det), 1e-12);
			NORMAL = dot(neu, neu) < 100.0 ? normalize(neu) : NORMAL;      // auch bei NaN die alte
		}
	}
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		RADIANCE = vec4(0.0, 0.0, 0.0, 1.0 - spiegel);      // Web: Spiegelung dämpfen (Desktop: Util.probe_dim)
	}
	if (gebacken) {
		mat3 zu_haus = transpose(mat3(MODEL_MATRIX)) * mat3(INV_VIEW_MATRIX);
		vec3 n = zu_haus * NORMAL * vec3(1.0, 1.0, -1.0);
		vec3 f = zu_haus * flach * vec3(1.0, 1.0, -1.0);
		// Netz-Ecken ohne brauchbare Normale: ein NaN hier schwärzt über die Spiegelung den ganzen Raum
		f = dot(f, f) > 0.01 ? normalize(f) : vec3(0.0, 1.0, 0.0);
		n = dot(n, n) > 0.01 ? normalize(n) : f;
		// eine Zelle vor der Fläche ablesen, sonst mischt sich das Licht von der anderen Seite der Wand hinein
		vec3 hell = gitter(haus + f * licht_zelle, n);
		IRRADIANCE = vec4(hell, 1.0);
		EMISSION = hell * ALBEDO * (1.0 - METALLIC) * dazu;
	}
}
