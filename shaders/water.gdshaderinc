// Gemeinsamer Wasser-Shader. Eingebunden von water.gdshader (undurchsichtig) und
// water_depth.gdshader (mit Szenentiefe: Durchsicht im Flachen).
// Die Höhenfunktion muss mit scripts/water.gd übereinstimmen (Physik = Grafik).
// Jeder Effekt hat einen Schalter (fx_*), gesetzt aus den Einstellungen (Reiter "Wasser").

#define WAKE_COUNT 96

#define BOAT_COUNT 32

uniform vec4 wake_points[WAKE_COUNT]; // x, z, Entstehungszeit, Stärke
uniform vec4 boat_points[BOAT_COUNT]; // Bootswelle (größer, siehe BOAT_* in water.gd)
uniform float sim_time = 0.0;
uniform vec3 deep_color : source_color = vec3(0.02, 0.15, 0.19);
uniform float klar = 0.0;          // 1 = Poolwasser, durchsichtig bis zum Boden (DemoLook)
uniform vec3 shallow_color : source_color = vec3(0.07, 0.33, 0.35);
uniform vec3 foam_color : source_color = vec3(0.93, 0.96, 0.97);
// Blitzeinschläge (nur Optik: Wellen wie strike_ring in water.gd, nicht in der Physik): x, z, Entstehungszeit, Stärke; strike_count = 0 kostet nichts
uniform int strike_count = 0;
uniform vec4 strikes[5];
uniform bool strike_waves = true;   // im Pool-Becken aus
uniform vec2 storm_wind = vec2(0.92, 0.39);   // Windrichtung (x, z)
// See je nach Wind (nur Optik, siehe wind_wave in water.gd): von spiegelglatt über gekräuselt bis "Acker"
uniform float swell = 1.0;       // Anteil der ruhigen Grundwelle, die man sieht (1 = wie in der Physik)
uniform float sea = 0.0;         // m Höhe der Windwellen
uniform float ripple_amt = 1.0;  // feine Kräuselung (Struktur)
uniform float patchy = 0.0;      // leichter Wind: Kräuselung nur in Feldern, dazwischen glatt
uniform float glass = 0.0;       // 1 = spiegelglatt
uniform float mirror = 0.0;      // Stärke der Spiegelbilder (nur mit Szenentiefe, Desktop)
uniform float whitecaps = 0.0;   // Schaum auf den Kämmen
uniform float rain_amt = 0.0;    // Regenringe
global uniform float storm;      // Gewitter: dunkles Petrol, rauere Fläche, Regenringe (nur Optik)
global uniform float lava;       // Szenario „Lava“: 1 = See aus Lava (nur Optik, siehe lava_see)
global uniform float eis;        // Nikolaus-Session: 1 = Treibeis (nur Optik, siehe eis.gdshaderinc)
global uniform float schoko;     // Schoko-See: 1 = flüssige Schokolade (nur Optik, siehe schoko.gdshaderinc)
global uniform float weltall;    // Szenario „Weltraum“: 1 = Spiegel der Sterne (nur Optik, siehe weltraum_see.gdshaderinc)
uniform vec4 lava_look = vec4(1.0, 1.0, 1.0, 1.0);   // Risse, glühende Spur, Blasen, Helligkeit (F4 „Lava“)
uniform float lava_tiefe = 0.5;                       // Tiefe der Spalten (Parallaxe und Schatten)
uniform sampler2D kruste_hoehe : filter_linear_mipmap, repeat_enable, hint_default_black;     // tools/lava/build_kruste.js
uniform sampler2D kruste_relief : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;   // Neigung x, z, Umgebungsschatten
uniform bool use_wake = true;
uniform vec2 hole_center;       // grobes Gitter: unter dem feinen Gitter absenken
uniform float hole_half = 0.0;

// Schalter (Einstellungen -> Wasser)
uniform bool fx_detail = true;  // Oberflächenstruktur aus zwei gleitenden Normal-Texturen
uniform bool fx_fresnel = true; // flach geschaut spiegelt das Wasser den Himmel, von oben sieht man hinein
uniform bool fx_glitter = true; // Sonnenglitzern
uniform bool fx_crest = true;   // Licht scheint durch die Wellenkämme
uniform bool fx_foam = true;    // Schaum mit Struktur (fleckig, reißt auf)
uniform bool fx_sharp = true;   // spitze Wellenkämme (gleiche Formel in water.gd)
uniform bool fx_ssr = true;     // Spiegelbilder von Wald, Himmel und Features (nur water_depth, Desktop)
uniform bool fx_clear = true;   // Durchsicht im Flachen (nur water_depth)

uniform sampler2D detail_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
// Spurkarte hinter den Brettern (scripts/wake_trail.gd, nur Optik): von oben gezeichnet, läuft mit dem Fahrer mit
uniform bool trail_on = false;
uniform sampler2D trail_foam : filter_linear, repeat_disable;    // r Schaum, g Luft im Wasser
uniform sampler2D trail_shape : filter_linear, repeat_disable;   // r Höhe (m), g Glätte, b Unruhe
uniform sampler2D foam_cells : filter_linear_mipmap, repeat_enable;   // hell auf den Zellgrenzen: Schaum reißt zum Netz auf
uniform vec4 trail_rect = vec4(0.0, 0.0, 1.0, 0.06);            // Ecke x, z; 1 / Kantenlänge; m je Bildpunkt
uniform vec4 trail_look = vec4(1.0, 1.0, 0.55, 1.0);            // Schaum, Netz, Luft im Wasser, Relief
uniform vec2 trail_calm = vec2(0.9, 0.8);                       // Glätten, Unruhe
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.3);      // zur Sonne (Welt)
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.92);
uniform float sun_energy = 1.0;
uniform vec3 sky_color : source_color = vec3(0.55, 0.7, 0.88);   // Himmel am Horizont (Spiegelung)

const float WAKE_SPEED = 2.6;
const float WAKE_WIDTH = 0.9;
const float WAKE_K = 3.0;
const float WAKE_AMP = 0.2;
const float WAKE_DECAY = 0.55;
const float WAKE_LIFE = 5.6;
const float BOAT_SPEED = 3.2;
const float BOAT_WIDTH = 2.5;
const float BOAT_K = 1.25;
const float BOAT_AMP = 0.32;
const float BOAT_DECAY = 0.25;
const float BOAT_LIFE = 8.0;
const float STRIKE_SPEED = 5.0;
const float STRIKE_WIDTH = 1.9;
const float STRIKE_K = 1.15;
const float STRIKE_DECAY = 0.3;
const float STRIKE_LIFE = 7.0;
const vec3 STRIKE_RINGS = vec3(0.5, 0.36, 0.24);
const float STRIKE_GAP = 1.0;

varying vec3 v_world_normal;
varying vec3 v_world_pos;
varying float v_foam;
varying float v_height;

// Grundwelle: Sinus oder spitz (exp(sin): spitze Kämme, flache Täler, Mittelwert 0)
float wave(float a) {
	if (fx_sharp) {
		return (exp(sin(a)) - 1.2661) * 0.69;
	}
	return sin(a);
}

float ambient(vec2 p, float t) {
	return 0.045 * wave(p.x * 0.31 + p.y * 0.17 + t * 1.15)
		+ 0.03 * wave(-p.x * 0.23 + p.y * 0.47 + t * 1.6)
		+ 0.018 * wave(p.x * 0.71 - p.y * 0.53 + t * 2.3);
}

// Windwellen: Richtung gegen den Wind (Bogenmaß), Länge (m), Höhenanteil, Phase. Die ersten SEA_GEO bewegen die Fläche
// (gleich in water.gd), die kürzeren stecken nur in der Neigung je Bildpunkt.
const int SEA_COUNT = 6;
const int SEA_GEO = 3;
const vec4 SEA[SEA_COUNT] = {vec4(0.1, 8.5, 0.36, 0.0), vec4(0.9, 5.7, 0.36, 1.7), vec4(-0.55, 4.1, 0.28, 4.1),
	vec4(1.15, 2.7, 0.16, 2.6), vec4(-0.25, 1.9, 0.11, 5.3), vec4(0.6, 1.25, 0.07, 0.9)};
// Dieselben Wellen fertig ausgerechnet (cos, sin des Winkels, k = TAU / Länge, Frequenz = sqrt(9.81 k)): spart Winkel und Wurzeln je Bildpunkt
const vec4 SEA_RUN[SEA_COUNT] = {vec4(0.9950042, 0.0998334, 0.7391983, 2.6928674), vec4(0.62161, 0.7833269, 1.1023132, 3.2884179),
	vec4(0.8525245, -0.5226872, 1.5324842, 3.8773277), vec4(0.4084874, 0.9127639, 2.3271057, 4.7779605),
	vec4(0.9689124, -0.247404, 3.3069396, 5.695707), vec4(0.8253356, 0.5646425, 5.0265482, 7.0221392)};
const float SEA_NEAR = 58.0;     // m um die Mitte des feinen Gitters: dahinter nur noch Neigung, keine Höhe
const float SEA_FAR = 76.0;

vec2 sea_dir(vec2 c) {           // Windrichtung (Länge 1) um den Winkel mit cos, sin = c gedreht
	return vec2(storm_wind.x * c.x - storm_wind.y * c.y, storm_wind.y * c.x + storm_wind.x * c.y);
}

float sea_group(vec2 p, float t) {
	return 0.72 + 0.28 * sin(p.x * 0.047 - p.y * 0.071 + t * 0.21) * sin(p.x * 0.083 + p.y * 0.039 - t * 0.13);
}

float wind_wave(vec2 p, float t) {
	float h = 0.0;
	for (int i = 0; i < SEA_GEO; i++) {
		vec4 s = SEA[i];
		vec4 r = SEA_RUN[i];
		h += s.z * (exp(sin(r.z * dot(p, sea_dir(r.xy)) - r.w * t + s.w)) - 1.2661) * 0.69;
	}
	return h * sea * sea_group(p, t) * (1.0 - smoothstep(SEA_NEAR, SEA_FAR, distance(p, hole_center)));
}

// Wenige gerade Wellen ergeben von weit oben (Startseite) ein sichtbares Raster. Ab SEA_WILD m von der Kamera übernimmt darum ein
// Wellenbild aus vielen hundert Wellen (tools/wasser/build_wellen.js), in drei Größen gedreht übereinander, jede Lage läuft so
// schnell wie ihre Wellen. Nur Neigung (Optik): Höhe, Figur und Bojen richten sich weiter nach SEA.
uniform sampler2D sea_waves : filter_linear_mipmap, repeat_enable;
const vec2 SEA_WILD = vec2(16.0, 45.0);
const int FAR_COUNT = 3;
// Drehung gegen den Wind (cos, sin), 1 / Kachel (m), Tempo (m/s); Anteil an der Neigung, am Schaum (hängt an den kurzen Wellen)
const vec4 SEA_LAYERS[FAR_COUNT] = {vec4(0.946042, 0.324043, 0.0104, 3.4), vec4(0.913089, -0.40776, 0.0192, 2.4), vec4(0.98, 0.198997, 0.0476, 1.5)};
const vec2 SEA_SHARE[FAR_COUNT] = {vec2(0.68, 0.16), vec2(0.6, 0.35), vec2(0.42, 0.42)};

vec2 sea_far(vec2 p, float t, out float crest) {
	vec2 g = vec2(0.0);
	crest = 0.0;
	// Böen: raue und ruhigere Bahnen ziehen langsam über den See
	vec2 pw = p - storm_wind * t * 0.9;
	float gust = mix(0.65, 1.35, smoothstep(0.3, 0.7, texture(foam_noise, pw * 0.0055).r));
	for (int i = 0; i < FAR_COUNT; i++) {
		vec4 l = SEA_LAYERS[i];
		vec2 d = sea_dir(l.xy);
		vec2 q = vec2(dot(p, d) - l.w * t, dot(p, vec2(-d.y, d.x)));
		vec3 s = (texture(sea_waves, q * l.z + float(i) * 0.37).rgb - 0.5) * 8.0;
		g += (d * s.x + vec2(-d.y, d.x) * s.y) * SEA_SHARE[i].x;
		crest += s.z * SEA_SHARE[i].y;
	}
	crest *= 0.5 * gust;
	return g * 0.55 * gust * sea;
}

// Neigung der Windwellen, je Bildpunkt: scharf auch auf dem groben Gitter. Zu kurze Wellen laufen in der Ferne weich aus.
vec2 wind_slope(vec2 p, float t, float px, float dist, out float crest) {
	vec2 g = vec2(0.0);
	crest = 0.0;
	float wild = smoothstep(SEA_WILD.x, SEA_WILD.y, dist);
	if (wild < 1.0) {
		for (int i = 0; i < SEA_COUNT; i++) {
			vec4 s = SEA[i];
			float w = s.z * (1.0 - smoothstep(0.15, 0.45, px / s.y));
			if (w <= 0.0) {
				continue;
			}
			vec4 r = SEA_RUN[i];
			vec2 d = sea_dir(r.xy);
			float ph = r.z * dot(p, d) - r.w * t + s.w;
			float e = exp(sin(ph));
			g += d * (w * r.z * 0.69 * e * cos(ph));
			crest += w * (e - 1.2661) * 0.69;
		}
		float grp = sea_group(p, t);
		crest *= grp;
		g *= sea * grp;
	}
	if (wild > 0.0) {
		float far_crest;
		g = mix(g, sea_far(p, t, far_crest), wild);
		crest = mix(crest, far_crest, wild);
	}
	return g;
}

// wk (nur mit Spurkarte) = Summe der Kreiswellen der Fahrer und Einschläge. Sie zeichnen sich dann nicht in der Neigung
// ab (sonst sieht man hinter dem Brett Sprossen quer zur Spur; Wellenzug und Einschlag-Welle stehen fein aufgelöst in
// der Spurkarte) und lassen kein Licht durch die Kämme scheinen (sonst leuchtet hinter jedem Fahrer ein Keil).
// Die Höhe bleibt: sie ist die der Physik.
float surface(vec2 p, float t, out float foam, out float wk) {
	float h = ambient(p, t) * swell;
	foam = 0.0;
	wk = 0.0;
	if (!use_wake) {
		return h;
	}
	for (int i = 0; i < WAKE_COUNT; i++) {
		vec4 w = wake_points[i];
		float age = t - w.z;
		if (age < 0.0 || age > WAKE_LIFE) {
			continue;
		}
		float r = distance(p, w.xy);
		float front = WAKE_SPEED * age + 0.3;
		float d = r - front;
		float env = exp(-d * d / (WAKE_WIDTH * WAKE_WIDTH));
		float decay = (1.0 - exp(-age * 3.0)) * exp(-age * WAKE_DECAY) / sqrt(1.0 + 0.35 * front);
		float ring = w.w * WAKE_AMP * env * decay * cos(d * WAKE_K);
		h += ring;
		// ohne Spurkarte: Schaumspur hinter dem Brett + Schaum auf den Wellenkämmen
		if (!trail_on) {
			foam += w.w * 0.22 * exp(-age * 1.4) * exp(-r * r / (0.2 + age * 0.7));
			foam += max(ring - 0.06, 0.0) * 2.5;
		} else {
			wk += ring;
		}
	}
	for (int i = 0; i < BOAT_COUNT; i++) {
		vec4 w = boat_points[i];
		float age = t - w.z;
		if (age < 0.0 || age > BOAT_LIFE) {
			continue;
		}
		float r = distance(p, w.xy);
		float front = BOAT_SPEED * age + 0.5;
		float d = r - front;
		float env = exp(-d * d / (BOAT_WIDTH * BOAT_WIDTH));
		float decay = (1.0 - exp(-age * 2.0)) * exp(-age * BOAT_DECAY) / sqrt(1.0 + 0.15 * front);
		float ring = w.w * BOAT_AMP * env * decay * cos(d * BOAT_K);
		h += ring;
		// breite Schaumspur hinter dem Heck + Schaum auf den großen Kämmen
		foam += w.w * 0.3 * exp(-age * 0.9) * exp(-r * r / (0.6 + age * 1.6));
		foam += max(ring - 0.15, 0.0) * 1.5;
	}
	for (int i = 0; i < (strike_waves ? strike_count : 0); i++) {
		vec4 s = strikes[i];
		float age = t - s.z;
		if (s.w <= 0.0 || age < 0.0 || age > STRIKE_LIFE + 2.0 * STRIKE_GAP) {
			continue;
		}
		float r = distance(p, s.xy);
		for (int k = 0; k < 3; k++) {
			float a = age - float(k) * STRIKE_GAP;
			if (a < 0.0 || a > STRIKE_LIFE) {
				continue;
			}
			float front = STRIKE_SPEED * a;
			float d = r - front;
			float env = exp(-d * d / (STRIKE_WIDTH * STRIKE_WIDTH));
			float decay = (1.0 - exp(-a * 5.0)) * exp(-a * STRIKE_DECAY) / sqrt(1.0 + 0.12 * front)
				* (1.0 - smoothstep(STRIKE_LIFE - 2.0, STRIKE_LIFE, a));
			h += s.w * STRIKE_RINGS[k] * env * decay * cos(d * STRIKE_K);
		}
	}
	return h;
}

// Im Rumpf des roten Boots kein Wasser (Water.Cut). Form = Mitte zwischen Außen- und Innenhaut, Maße wie FilmCrew._section
uniform bool boat_on = false;
uniform mat4 boat_inv;           // Welt -> Boot (Bug nach -z, y = 0 Wasserlinie)

bool in_boat(vec3 world) {
	vec3 q = (boat_inv * vec4(world, 1.0)).xyz;
	if (abs(q.x) > 0.78 || q.z > 1.895 || q.z < -2.1 || q.y > 1.0) {
		return false;
	}
	float l = clamp((1.9 - q.z) / 4.0, 0.0, 1.0);
	float u = (l - 0.42) / 0.58;
	float w = l < 0.42 ? mix(0.68, 0.78, smoothstep(0.0, 0.42, l)) : 0.78 * pow(max(1.0 - u * u, 0.0), 0.7);
	float rim = 0.3 + 0.2 * pow(l, 2.2);
	float keel = -0.17 + 0.62 * pow(max(l - 0.55, 0.0) / 0.45, 1.7);
	if (q.y < keel) {
		return false;
	}
	float c = 1.0 - (min(q.y, rim) - keel) / max(rim - keel, 0.001);
	return abs(q.x) < w * pow(max(1.0 - c * c, 0.0), 0.225) - 0.025;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float foam;
	float unused;
	float y0;
	float yx;
	float yz;
	const float EPS = 0.3;
	float h = surface(wp.xz, sim_time, foam, y0);
	float hx = surface(wp.xz + vec2(EPS, 0.0), sim_time, unused, yx) - yx + y0;
	float hz = surface(wp.xz + vec2(0.0, EPS), sim_time, unused, yz) - yz + y0;
	VERTEX.y += h;
	if (hole_half > 0.0 && abs(wp.x - hole_center.x) < hole_half && abs(wp.z - hole_center.y) < hole_half) {
		VERTEX.y -= 1.5;
	}
	v_world_normal = normalize(vec3(h - hx, EPS, h - hz));    // ohne Windwellen: deren Neigung rechnet fragment()
	if (sea > 0.0) {
		float ww = wind_wave(wp.xz, sim_time);
		VERTEX.y += ww;
		h += ww;
	}
	v_world_pos = wp + vec3(0.0, h, 0.0);
	v_foam = foam;
	v_height = h - y0;
}

// Normal-Map (Tangentenraum, Wasser liegt flach: x -> Welt x, y -> Welt z) als Welt-Verschiebung
vec2 detail_offset(sampler2D tex, vec2 uv) {
	vec3 t = texture(tex, uv).rgb * 2.0 - 1.0;
	return t.xy;
}

#include "res://shaders/rain_rings.gdshaderinc"


#ifdef MIRROR
// Spiegelbild im glatten See: Strahl vom Wasser in die Szene verfolgen, Farbe aus dem fertigen Bild (Wald, Masten, Features,
// Himmel). a = wie sicher (0 = nicht im Bild, dann gilt die Himmelsspiegelung)
float scene_z(vec2 uv, mat4 inv_p) {
	float raw = textureLod(depth_tex, uv, 0.0).r;
	if (raw <= 0.0) {
		return 1e6;
	}
	vec4 v = inv_p * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return -v.z / v.w;
}

// Stahlseile, Zugleinen und Carrier: im fertigen Bild trifft der Strahl sie fast nie (zu dünn). Der Ersatz „unendlich weit weg“
// klappte sie am Horizont um, also an die falsche Stelle. Darum werden sie aus dem Bild weggelassen und aus ihrer wirklichen Lage
// gerechnet (Water.set_cable, set_tow).
uniform vec3 seil_a[2];            // Mitte zwischen den beiden Strängen, Ufermast
uniform vec3 seil_b[2];            // Endmast
uniform vec4 leine_a[2];           // Griff
uniform vec4 leine_b[2];           // Aufhängung am Carrier; w = Durchhang
uniform vec3 leine_farbe = vec3(1.0, 0.69, 0.01);
uniform float seile_an = 0.0;
const float STRANG = 0.18;         // wie CableSystem.STRAND

// Kleinster Abstand des Strahls p + d * t zur Strecke a–b (ungefähr: an ihren Enden gekappt)
float strecke(vec3 p, vec3 d, vec3 a, vec3 b, out float t, out float k) {
	vec3 v = b - a;
	vec3 w = p - a;
	float dv = dot(d, v);
	k = clamp((dot(v, w) - dv * dot(d, w)) / max(dot(v, v) - dv * dv, 1e-4), 0.0, 1.0);
	t = max(dot(a + v * k - p, d), 0.0);
	return length(p + d * t - a - v * k);
}

vec3 leine_ort(int i, float k) {
	vec3 q = mix(leine_a[i].xyz, leine_b[i].xyz, k);
	q.y = max(q.y - 4.0 * leine_b[i].w * k * (1.0 - k), 0.05);
	return q;
}

// Abstand zur durchhängenden Leine: erst grob in vier Stücken, dann zweimal entlang der Tangente genauer.
// rand = ab hier ist es egal (spart fast überall die genaue Rechnung)
float leine_abstand(int i, vec3 p, vec3 d, float rand, out float t) {
	float k;
	float ab = strecke(p, d, leine_a[i].xyz, leine_b[i].xyz, t, k);
	if (ab > leine_b[i].w + rand) {
		return ab;
	}
	ab = 1e6;
	float beste = 0.5;
	for (int j = 0; j < 4; j++) {
		float h;
		float a = strecke(p, d, leine_ort(i, float(j) * 0.25), leine_ort(i, float(j + 1) * 0.25), t, h);
		if (a < ab) {
			ab = a;
			beste = (float(j) + h) * 0.25;
		}
	}
	k = beste;
	for (int j = 0; j < 2; j++) {
		vec3 v = leine_b[i].xyz - leine_a[i].xyz;
		v.y -= 4.0 * leine_b[i].w * (1.0 - 2.0 * k);
		vec3 w = p - leine_ort(i, k);
		float dv = dot(d, v);
		k = clamp(k + clamp((dot(v, w) - dv * dot(d, w)) / max(dot(v, v) - dv * dv, 1e-3), -0.15, 0.15), 0.0, 1.0);
	}
	vec3 q = leine_ort(i, k);
	t = max(dot(q - p, d), 0.0);
	return distance(p + d * t, q);
}

// Zeigt das Bild in Richtung v (von der Kamera aus) ein Seil? Dann knapp daneben schauen. px = Breite eines Bildpunkts in 1 m
vec3 am_seil_vorbei(vec3 cam, vec3 v, float px) {
	for (int i = 0; i < 2; i++) {
		float t;
		float k;
		float ab = strecke(cam, v, seil_a[i], seil_b[i], t, k);
		vec3 mitte = mix(seil_a[i], seil_b[i], k);
		float rand = STRANG + 0.05 + px * t * 3.0;
		for (int j = 0; j < 2 && ab < rand + 0.5; j++) {
			rand += 0.5 * (1.0 - smoothstep(0.7, 1.0, distance(mitte, leine_b[j].xyz + vec3(0.0, 0.45, 0.0))));      // Carrier
		}
		if (ab < rand) {
			vec3 q = normalize(cross(v, seil_b[i] - seil_a[i]));
			vec3 zu = cam + v * t - mitte;
			v = normalize(v * t + q * ((dot(zu, q) < 0.0 ? -rand : rand) - dot(zu, q)));
		}
		if (leine_b[i].y <= 0.0) {
			continue;
		}
		ab = leine_abstand(i, cam, v, 0.5, t);
		rand = 0.02 + px * t * 3.0;
		if (ab < rand) {
			vec3 q = normalize(cross(v, leine_b[i].xyz - leine_a[i].xyz));
			v = normalize(v * t + q * rand * 2.0);
		}
	}
	return v;
}

// Deckung einer Linie mit Halbmesser r im Bildpunkt (Breite b in ihrer Entfernung)
float linie(float ab, float r, float b) {
	return clamp((max(r, 0.5 * b) + 0.5 * b - ab) / b, 0.0, 1.0) * min(1.0, 2.0 * r / b);
}

// x = Stahl (Seil, Carrier), y = Zugleine; nur was vor dem getroffenen Gegenstand liegt (bis)
vec2 seile(vec3 p, vec3 d, float weg, float px, float bis) {
	vec2 s = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		float t;
		float k;
		float b;
		float ab = strecke(p, d, seil_a[i], seil_b[i], t, k);
		if (ab < 0.8 && t < bis) {
			b = px * (weg + t);
			vec3 n = normalize(cross(d, seil_b[i] - seil_a[i]));
			ab = dot(p + d * t - mix(seil_a[i], seil_b[i], k), n);
			s.x = max(s.x, linie(abs(abs(ab) - STRANG * abs(n.y)), 0.03, b));       // zwei Stränge übereinander
			ab = strecke(p, d, leine_b[i].xyz, leine_b[i].xyz + vec3(0.0, 0.5, 0.0), t, k);
			s.x = max(s.x, linie(ab, 0.1, b));
			ab = strecke(p, d, leine_b[1 - i].xyz, leine_b[1 - i].xyz + vec3(0.0, 0.5, 0.0), t, k);
			s.x = max(s.x, linie(ab, 0.1, b));
		}
		if (leine_b[i].y <= 0.0) {
			continue;
		}
		ab = leine_abstand(i, p, d, 0.5, t);
		if (t < bis) {
			s.y = max(s.y, linie(ab, 0.35 * px * (weg + t), px * (weg + t)));
		}
	}
	return s;
}

// weg = Entfernung des getroffenen Gegenstands
vec4 mirror_image(vec3 vp, vec3 dir, mat4 proj, mat4 inv_p, mat4 inv_v, float px, float blur, out float weg) {
	weg = 1e6;
	float s = 0.25;
	float prev = 0.0;
	vec2 uv = vec2(0.5);
	vec4 hit = vec4(0.0);
	if (dir.z > -0.02) {
		return vec4(0.0);          // zur Kamera hin: nichts davon ist im Bild
	}
	for (int i = 0; i < 56; i++) {
		float d = prev + s;
		vec3 q = vp + dir * d;
		if (q.z > -0.1) {
			break;
		}
		vec4 c = proj * vec4(q, 1.0);
		uv = c.xy / c.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;                 // aus dem Bild: Farbe vom Bildrand, weich
		}
		float gap = -q.z - scene_z(uv, inv_p);
		if (gap > 0.0 && gap < s * 2.0 + 0.3) {
			float a = prev;
			float b = d;
			vec2 ub = uv;
			for (int j = 0; j < 6; j++) {
				float m = (a + b) * 0.5;
				vec3 qm = vp + dir * m;
				vec4 cm = proj * vec4(qm, 1.0);
				vec2 um = cm.xy / cm.w * 0.5 + 0.5;
				float gm = -qm.z - scene_z(um, inv_p);
				if (gm > 0.0) {
					b = m;
					ub = um;
					gap = gm;
				} else {
					a = m;
				}
			}
			if (gap < 0.25 + 0.03 * b || b > 40.0) {      // weit weg ist es Wald: dicht, auch wo der Strahl hinter die vorderen Blätter gerät
				vec2 e = smoothstep(vec2(0.0), vec2(0.1), ub) * smoothstep(vec2(0.0), vec2(0.1), 1.0 - ub);
				weg = b;
				uv = ub;
				hit.a = e.x * e.y;
				break;
			}
			// Strahl läuft hinter etwas Dünnem durch (Seil, Mast): weiter
		}
		prev = d;
		s *= 1.115;
	}
	// Himmel oder außerhalb des Bilds: Farbe am Rand, je weiter draußen, desto weicher
	vec3 fern = vp + dir * 2000.0;
	if (seile_an > 0.5) {
		vec3 cam = inv_v[3].xyz;
		if (hit.a > 0.0) {
			vec3 v = normalize((inv_v * vec4(vp + dir * weg, 1.0)).xyz - cam);
			if (distance(am_seil_vorbei(cam, v, px), v) > 1e-5) {
				hit.a = 0.0;            // getroffen ist ein Seil: das zeichnet seile()
				weg = 1e6;
			}
		}
		if (hit.a < 1.0) {
			fern = transpose(mat3(inv_v)) * am_seil_vorbei(cam, mat3(inv_v) * dir, px * (1.0 + blur)) * 2000.0;
		}
	}
	if (hit.a > 0.0) {
		hit.rgb = textureLod(screen_tex, uv, blur).rgb;
	}
	vec4 far = proj * vec4(fern, 1.0);
	uv = far.xy / far.w * 0.5 + 0.5;
	vec2 inside = clamp(uv, vec2(0.004), vec2(0.996));
	float out_by = length(uv - inside);
	float lod = clamp(log2(1.0 + out_by * 400.0), blur, 6.0);
	vec3 col = textureLod(screen_tex, inside, lod).rgb;
	float behind = -vp.z + (out_by > 0.0 ? 0.0 : 12.0);     // nur Nahes: der Wald am Ufer ist selbst Hintergrund
	if (scene_z(inside, inv_p) < behind) {
		// Davor steht etwas Nahes (der Fahrer, eine Boje): das ist nicht der Hintergrund, sonst spiegelt es sich ein zweites Mal
		// auf dem Wasser dahinter. Himmel bzw. Wald links und rechts daneben nehmen, das Nähere zählt mehr
		vec4 sum = vec4(0.0);
		for (int side = -1; side <= 1; side += 2) {
			for (int k = 1; k <= 10; k++) {
				float o = 0.004 * float(k * k);
				vec2 un = vec2(inside.x + float(side) * o, inside.y);
				if (un.x < 0.004 || un.x > 0.996) {
					break;
				}
				if (scene_z(un, inv_p) >= behind) {
					un.x = clamp(un.x + float(side) * 0.004, 0.004, 0.996);     // etwas Abstand vom Rand der Figur
					float w = 1.0 / (o * o);
					sum += vec4(textureLod(screen_tex, un, lod).rgb, 1.0) * w;
					break;
				}
			}
		}
		if (sum.a <= 0.0) {
			return hit;            // nichts frei: dort gilt die Himmelsspiegelung
		}
		col = sum.rgb / sum.a;
	}
	return vec4(min(mix(col, hit.rgb, hit.a), vec3(4.0)), smoothstep(0.02, 0.3, -dir.z));
}
#endif

#include "res://shaders/glut.gdshaderinc"

float lava_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

const float KRUSTE_M = 14.0;       // m je Kachel, gleich in tools/lava/build_kruste.js
const float KRUSTE_H = 0.45;       // m von der tiefsten Spalte bis zur höchsten Scholle

// Kruste der Lava mit echter Tiefe: geborstene Schollen aus einer Höhenkarte, die Schmelze steht als Pegel in den Spalten. Wo der Pegel
// steigt (Ströme, dünne Stellen, Spur hinter dem Brett), verschluckt er die Schollen, beim Abkühlen tauchen sie wieder auf.
// v = Richtung zur Kamera, s = zur Sonne (Welt), offen/duenn = Glut der Spur, heiss = Ufer
// Ergebnis: Hitze 0..1, Neigung (x, z), Höhe, Umgebungsschatten, Sonne 0..1, Schein der Glut auf den Bruchkanten, fl = 1 flüssig
void lava_see(vec2 p, vec3 v, vec3 s, float t, float dist, float offen, float duenn, float heiss,
		out float hitze, out vec2 neigung, out float h, out float ao, out float sonnig, out float schein, out float fl) {
	// zähes Fließen: die Schollen treiben langsam
	vec2 w = vec2(texture(foam_noise, p * 0.006 + vec2(t * 0.0006, 0.0)).r, texture(foam_noise, p.yx * 0.006 + vec2(0.37, t * 0.0007)).r) - 0.5;
	vec2 q = p + w * 3.5 + vec2(t * 0.045, t * 0.025);
	vec2 uv = q / KRUSTE_M;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	float feld = smoothstep(0.48, 0.74, texture(foam_noise, p * 0.0052 + vec2(t * 0.0006, 0.2)).r);      // wo die Kruste dünn ist
	float gross = texture(foam_cells, (p + w * 14.0 + vec2(t * 0.045, t * 0.025)) * 0.0155).r;             // große Ströme zwischen den Feldern
	float strom = smoothstep(0.9 - 0.1 * feld, 1.03, gross);
	float puls = texture(foam_noise, p * 0.019 + vec2(-t * 0.012, t * 0.009)).r;
	float pegel = 0.05 + 0.08 * puls + 0.2 * feld + 0.75 * strom;
	pegel = (pegel - 0.12) * lava_look.x + 0.12 + 0.35 * heiss;
	float auf = clamp(offen * 1.5, 0.0, 1.0) * lava_look.y;
	pegel = max(pegel + 0.3 * duenn * lava_look.y, auf * 1.25);
	pegel = min(pegel, 1.2);

	// Parallaxe: den Blickstrahl von der höchsten Scholle hinunter bis auf Stein oder Schmelze verfolgen
	float groesse = float(textureSize(kruste_hoehe, 0).x);
	float lod = max(0.5 * log2(max(dot(dx, dx), dot(dy, dy)) * groesse * groesse) - 1.0, 0.0);
	float tief = lava_tiefe * (1.0 - smoothstep(30.0, 70.0, dist));
	vec2 schub = -v.xz / max(v.y, 0.2) * (KRUSTE_H / KRUSTE_M) * tief;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	int schritte = int(mix(10.0, 4.0, smoothstep(5.0, 40.0, dist)));
#else
	int schritte = int(mix(30.0, 8.0, smoothstep(5.0, 50.0, dist)));
#endif
	float d = 1.0 / float(schritte);
	float lage = 1.0;
	vec2 o = uv;
	h = max(textureLod(kruste_hoehe, uv, lod).r, pegel);
	if (tief > 0.0) {
		for (int i = 0; i < schritte; i++) {
			if (h >= lage) {
				break;
			}
			lage -= d;
			o += schub * d;
			h = max(textureLod(kruste_hoehe, o, lod).r, pegel);
		}
		// Kante zwischen den letzten zwei Schritten einkreisen, sonst sieht man Stufen
		float a = 0.0;
		float b = 1.0;
		for (int i = 0; i < 4; i++) {
			float m = (a + b) * 0.5;
			if (max(textureLod(kruste_hoehe, o - schub * d * m, lod).r, pegel) >= lage + d * m) {
				a = m;
			} else {
				b = m;
			}
		}
		o -= schub * d * a;
	}
	float stein = textureLod(kruste_hoehe, o, lod).r;
	vec3 rel = textureGrad(kruste_relief, o, dx, dy).rgb;
	fl = smoothstep(pegel + 0.015, pegel - 0.045, stein);
	h = max(stein, pegel);
	vec2 nn = (rel.rg - 0.5) * 2.0;
	neigung = nn / sqrt(max(1.0 - dot(nn, nn), 0.12)) * (1.0 - fl) * mix(1.0, 0.45, smoothstep(20.0, 90.0, dist));
	float relief = min(0.3 + 0.7 * lava_tiefe, 1.4);        // Neigung und Schatten gehen mit der Tiefe mit
	neigung *= relief;
	ao = mix(1.0, rel.b, (1.0 - fl) * min(relief, 1.0));

	// Schlagschatten der Schollen: die Sonne steht tief
	sonnig = 1.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (dist < 45.0) {
		vec2 weg = s.xz / max(s.y, 0.16) * (KRUSTE_H / KRUSTE_M) * lava_tiefe;
		float zu = 0.0;
		for (int i = 1; i <= 8; i++) {
			float hh = mix(h, 1.0, float(i) * 0.11);
			zu = max(zu, (textureLod(kruste_hoehe, o + weg * (hh - h), lod).r - hh) * 7.0);
		}
		sonnig = 1.0 - clamp(zu, 0.0, 1.0) * (1.0 - smoothstep(30.0, 45.0, dist));
	}
#endif

	// Schmelze: gelbe Adern in einer rot abkühlenden Haut, in der frischen Spur überall gelbweiß
	vec2 fq = o * KRUSTE_M;
	float haut = texture(foam_noise, fq * 0.11 + vec2(t * 0.013, -t * 0.009)).r;
	float adern = texture(foam_cells, fq * 0.09 + (haut - 0.5) * 0.25 + vec2(t * 0.006, 0.0)).r;
	float glueh = 0.33 + 0.2 * haut + 0.34 * smoothstep(0.55, 0.98, adern) + 0.1 * puls;
	glueh *= mix(0.72, 1.0, smoothstep(0.0, 0.2, pegel - stein));       // am Rand kühlt der Stein sie ab
	glueh = max(glueh, auf * (0.62 + 0.4 * haut) + 0.25 * auf * auf);
	// je dichter über der Schmelze, desto heißer der Stein: rot glühender Saum und Widerschein auf den Bruchkanten
	float ueber = stein - pegel;
	float saum = 0.5 * exp(-max(ueber, 0.0) * 26.0);
	schein = exp(-max(ueber, 0.0) * 5.0) * (1.0 - fl);
	hitze = mix(saum, glueh, fl);
	hitze = max(hitze, 0.16 * smoothstep(0.55, 1.0, textureLod(foam_cells, (p + w * 14.0) * 0.0155, 3.5).r) * smoothstep(20.0, 80.0, dist));
	// Blasen: steigen in der Schmelze auf, platzen, die Stelle glüht als Ring nach
	if (dist < 70.0 && lava_look.z > 0.0 && fl > 0.0) {
		vec2 c = floor(fq / 1.7);
		float z = lava_hash(c + 7.0);
		float takt = t * (0.12 + 0.1 * z) + z * 17.0;
		float runde = floor(takt);
		float a = fract(takt);
		if (lava_hash(c + runde * 1.7) > 0.4) {
			vec2 m = (c + 0.25 + 0.5 * vec2(lava_hash(c + runde), lava_hash(c.yx + runde + 3.0))) * 1.7;
			float r = distance(fq, m);
			float gr = 0.1 + 0.2 * z;
			float wuchs = smoothstep(0.0, 0.5, a) * (1.0 - step(0.5, a));
			float ring = exp(-pow((r - gr * (1.0 + (a - 0.5) * 2.4)) / 0.06, 2.0)) * step(0.5, a) * exp(-(a - 0.5) * 9.0);
			float kuppe = smoothstep(gr * wuchs + 0.02, gr * wuchs * 0.4, r) * wuchs;
			hitze = max(hitze, max(kuppe * 0.8, ring) * lava_look.z * fl);
			neigung += (fq - m) / max(gr, 0.05) * kuppe * fl * 0.8;
		}
	}
}

#include "res://shaders/eis.gdshaderinc"
#include "res://shaders/schoko.gdshaderinc"
#include "res://shaders/weltraum_see.gdshaderinc"

void fragment() {
	if (boat_on && in_boat(v_world_pos)) {
		discard;
	}
	vec2 p = v_world_pos.xz;
	float t = sim_time;
	vec3 n = v_world_normal;
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float crest_w = 0.0;
	float lee = 0.0;              // Wellenflanke zum Betrachter: dort sieht man ins dunkle Wasser statt in den Himmel
	// Spurkarte: Schaum und Luft im Wasser, aufgeworfene Wellen (Neigung), Glätte und Unruhe hinter den Brettern
	vec2 tr_foam = vec2(0.0);
	vec2 tr_grad = vec2(0.0);
	float tr_calm = 0.0;
	float tr_turb = 0.0;
	if (trail_on) {
		vec2 tuv = (p - trail_rect.xy) * trail_rect.z;
		vec2 te = smoothstep(vec2(0.0), vec2(0.04), tuv) * smoothstep(vec2(0.0), vec2(0.04), 1.0 - tuv);
		float tin = te.x * te.y;
		if (tin > 0.0) {
			tr_foam = texture(trail_foam, tuv).rg * tin;
			vec3 ts = texture(trail_shape, tuv).rgb * tin;
			tr_calm = clamp(ts.g, 0.0, 1.0) * trail_calm.x;
			tr_turb = clamp(ts.b, 0.0, 1.5) * trail_calm.y;
			float du = trail_rect.w * trail_rect.z * 1.5;
			float hx = texture(trail_shape, tuv + vec2(du, 0.0)).r - texture(trail_shape, tuv - vec2(du, 0.0)).r;
			float hz = texture(trail_shape, tuv + vec2(0.0, du)).r - texture(trail_shape, tuv - vec2(0.0, du)).r;
			tr_grad = vec2(hx, hz) / (trail_rect.w * 3.0) * tin * trail_look.w * (1.0 - smoothstep(70.0, 180.0, dist));
			n = normalize(n / max(n.y, 0.2) - vec3(tr_grad.x, 0.0, tr_grad.y));
		}
	}
	if (sea > 0.0) {
		vec2 gw = wind_slope(p, t, max(length(dFdx(p)), length(dFdy(p))), dist, crest_w) * (1.0 - 0.45 * tr_calm);
		n = normalize(n / max(n.y, 0.2) - vec3(gw.x, 0.0, gw.y));
		vec2 view = normalize(CAMERA_POSITION_WORLD.xz - p);
		lee = clamp(-dot(gw, view) * 6.5, -1.0, 1.0) * smoothstep(0.0, 0.08, sea);
	}
	// Leichter Wind kräuselt nicht überall: Felder ziehen über den See, dazwischen bleibt er glatt
	float rip = ripple_amt;
	if (patchy > 0.0) {
		vec2 pw = p - storm_wind * t * 0.8;
		float field = texture(foam_noise, pw * 0.006).r * 0.65 + texture(foam_noise, pw.yx * 0.017).r * 0.35;
		rip *= mix(1.0, 0.12 + 1.7 * smoothstep(0.42, 0.62, field), patchy);
	}
	// in der Spur ist das Wasser erst aufgewühlt, danach lange glatt (der Streifen, den man über den See sieht)
	rip = rip * (1.0 - tr_calm) + tr_turb;
	if (fx_detail) {
		// zwei Strukturen gleiten gegeneinander; in der Ferne schwächer (sonst flimmert es)
		vec2 da = detail_offset(detail_a, p * 0.11 + vec2(t * 0.021, t * 0.013));
		vec2 db = detail_offset(detail_b, p * 0.27 + vec2(-t * 0.017, t * 0.029));
		float fade = 1.0 - smoothstep(25.0, 140.0, dist);
		vec2 off = (da * 0.22 + db * 0.14) * (0.35 + 0.65 * fade) * rip;
		n = normalize(n + vec3(off.x, 0.0, off.y));
	} else {
		// alte feine Kräuselung (Sinus)
		vec2 ripple = vec2(
			sin(p.x * 2.3 + t * 2.1 + sin(p.y * 1.7)) + 0.5 * sin((p.x + p.y) * 5.1 + t * 3.3),
			cos(p.y * 2.9 - t * 1.8 + sin(p.x * 1.3)) + 0.5 * cos((p.x - p.y) * 4.7 - t * 2.9)
		) * 0.05 * rip;
		n = normalize(n + vec3(ripple.x, 0.0, ripple.y));
	}
	// Gewitter-Petrol: der Desktop-Renderer beleuchtet viel heller als der im Browser, darum eigene Werte
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 deep_c = mix(deep_color, vec3(0.004, 0.115, 0.13), storm * 0.95);
	vec3 shallow_c = mix(shallow_color, vec3(0.02, 0.25, 0.265), storm * 0.95);
#else
	vec3 deep_c = mix(deep_color, vec3(0.004, 0.06, 0.072), storm);
	vec3 shallow_c = mix(shallow_color, vec3(0.015, 0.12, 0.135), storm);
#endif
	float drop = 0.0;
	float seicht = 0.0;           // 1 = am Ufer (nur mit Szenentiefe)
	float rings = max(storm, rain_amt);
	if (rings > 0.0 && fx_detail && dist < 26.0) {
		vec3 rr = rain_rings(p, t) * (1.0 - smoothstep(9.0, 26.0, dist)) * rings;
		n = normalize(n + vec3(rr.x, 0.0, rr.y) * 0.28);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		drop = rr.z;
#else
		drop = rr.z * 0.22;
#endif
	}
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float facing = clamp(dot(n, to_cam), 0.0, 1.0);

	// Schaum
	float foam = v_foam;
	if (fx_foam) {
		// fleckig und zerfasert: Rauschen zerreißt die Fläche, Ränder bleiben weich
		float nz = texture(foam_noise, p * 0.35 + vec2(t * 0.03, -t * 0.02)).r;
		float nz2 = texture(foam_noise, p * 1.1 - vec2(t * 0.05, t * 0.04)).r;
		float pattern = nz * 0.65 + nz2 * 0.35;
		foam = smoothstep(0.25, 0.75, foam * (0.45 + 1.1 * pattern));
	}
	// Blitzeinschlag: auf jeder der drei Wellen wandert ein Gischtring mit – vorne eine ausgefranste Kante, nach innen
	// reißt der Schaum in Streifen ab, die hinter der Welle zurückbleiben. Der Rand leuchtet kurz vom Blitz.
	vec3 strike_glow = vec3(0.0);
	for (int i = 0; i < strike_count; i++) {
		vec4 s = strikes[i];
		float age = t - s.z;
		vec2 rel = p - s.xy;
		float r = length(rel);
		if (s.w <= 0.0 || age < 0.0 || age > STRIKE_LIFE + 2.0 * STRIKE_GAP || r > STRIKE_SPEED * age + 3.0) {
			continue;
		}
		// Rauschen in Ringkoordinaten (Winkel ganzzahlig gekachelt, feste Stufe: keine Naht)
		float ang = atan(rel.y, rel.x) / TAU + s.z * 0.37;
		float lod = clamp(log2(dist * 0.08), 0.0, 4.0);
		float fray = textureLod(foam_noise, vec2(ang * 3.0, s.z * 0.13), lod).r - 0.5;
		float fine = textureLod(foam_noise, p * 0.9, lod).r;
		float clump = textureLod(foam_noise, p * 0.23 + fray * 0.2, lod).r;
		for (int k = 0; k < 3; k++) {
			float a = age - float(k) * STRIKE_GAP;
			if (a < 0.0 || a > STRIKE_LIFE) {
				continue;
			}
			float d = r - STRIKE_SPEED * a - 0.5 - fray * 1.6 - (clump - 0.5) * 1.6;      // > 0 vor der Welle, < 0 dahinter
			if (d > 1.0 || d < -8.0) {
				continue;
			}
			float power = s.w * (1.0 - 0.2 * float(k)) * (1.0 - smoothstep(2.0, STRIKE_LIFE, a));
			float band = smoothstep(0.9, -0.6, d) * exp(min(d, 0.0) * 0.36);
			// Streifen quer zur Welle, laufen langsamer als sie (reißen nach hinten ab)
			float streak = textureLod(foam_noise, vec2(ang * 7.0 + float(k) * 0.31, (r - a * 2.0) * 0.06), lod).r;
			float pattern = streak * 0.4 + clump * 0.22 + fine * 0.38;
			float cut = 0.6 - 0.42 * band * power;
			foam += smoothstep(cut, cut + 0.42, pattern) * min(band * 1.5, 1.0) * min(power * 1.4, 1.0) * 1.1;
			strike_glow += vec3(0.75, 0.86, 1.0) * band * exp(-age * 6.0) * 0.8;
		}
	}
	if (storm > 0.0 && fx_foam) {
		// Sturmwehen: Böen treiben Gischt in langen Streifen übers Wasser
		vec2 w = vec2(dot(p, storm_wind), dot(p, vec2(-storm_wind.y, storm_wind.x)));
		float gust = texture(foam_noise, vec2(w.x * 0.006 - t * 0.055, w.y * 0.016)).r;
		vec2 bend = (texture(detail_a, p * 0.03).rg - 0.5) * 0.5;
		float lines = texture(foam_noise, vec2(w.x * 0.07 - t * 0.35, w.y * 0.4) + bend).r;
		float torn = texture(foam_noise, vec2(w.x * 0.45 - t * 1.3, w.y * 1.3)).r;
		float speck = texture(foam_noise, p * 2.1).r;
		foam += smoothstep(0.5, 0.75, gust) * smoothstep(0.5, 0.85, lines) * smoothstep(0.35, 0.75, torn * 0.6 + speck * 0.4) * 0.6 * storm;
	}
	if (whitecaps > 0.0) {
		// Schaumköpfe: nur wo mehrere Kämme zusammenlaufen, vom Rauschen zerrissen
		float tear = texture(foam_noise, p * 0.7 - storm_wind * t * 0.25).r * 0.6 + texture(foam_noise, p * 1.9).r * 0.4;
		foam += smoothstep(0.42, 0.8, crest_w + (tear - 0.5) * 0.9) * whitecaps * (1.0 - smoothstep(60.0, 220.0, dist) * 0.6);
	}
	foam = clamp(foam, 0.0, 0.85);
	float foam_shade = 1.0;
	if (tr_foam.x > 0.003) {
		// Schaum der Spur: frisch geschlossen weiß, mit dem Alter reißt er entlang der Zellgrenzen zu einem Netz auf
		// und endet als einzelne Flocken
		float dens = tr_foam.x * trail_look.x;
		vec2 slide = vec2(t * 0.012, -t * 0.009);
		float lace = texture(foam_cells, p * 0.75 + slide).r * 0.62 + texture(foam_cells, p * 1.9 - slide).r * 0.38;
		float grain = texture(foam_noise, p * 2.4 + slide * 3.0).r;
		float pat = mix(grain, lace * 0.78 + grain * 0.22, trail_look.y);
		float cut = 1.0 - clamp(dens, 0.0, 1.0);
		float tf = smoothstep(cut * 0.92, cut * 0.92 + 0.26, pat) * smoothstep(0.0, 0.1, dens);
		tf = max(tf, smoothstep(0.85, 1.5, dens));
		// von weitem ist das Netz kleiner als ein Bildpunkt: dort zählt, wie viel Fläche der Schaum bedeckt
		float far = smoothstep(0.05, 0.22, max(length(dFdx(p)), length(dFdy(p))));
		tf = min(mix(tf, clamp(dens * 1.15, 0.0, 1.0), far), 0.95);
		// auch dichter Schaum ist nicht einfach weiß: Blasen und Mulden, dazwischen bläulicher Schatten
		foam_shade = mix(1.0, mix(0.7, 1.0, smoothstep(0.2, 0.75, pat)), tf * (1.0 - far));
		foam = max(foam, tf);
	}

	// Grundfarbe: von oben tief/türkis
	// Grundfarbe: von oben tiefer, flach geschaut nicht heller als die Mitte (Foto: bis hinten farbig)
	vec3 col = mix(mix(shallow_c, deep_c, 0.5), deep_c, facing);
	float spec = 0.5;
	float rough = 0.04;
	vec3 emit = vec3(0.0);

	if (fx_fresnel) {
		// Schlick: flach über den See spiegelt der Himmel, steil schaut man hinein
		float fres = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
		// Spiegelbild: Himmel, etwas tiefer/blauer als der Dunst am Horizont (sonst milchig)
		vec3 refl = sky_color * vec3(0.5, 0.62, 0.78);
		col = mix(mix(shallow_c, deep_c, 0.55), refl, clamp(fres * 1.0, 0.0, 0.3));
		spec = 0.5;            // Glanz am Horizont nicht erhöhen: Himmelsspiegelung macht sonst alles milchig
		rough = 0.03;
	}
	if (tr_foam.y > 0.003) {
		// Luft im Wasser: unter und nach dem Schaum ist es hell und milchig, am stärksten von oben gesehen
		float air = clamp(tr_foam.y, 0.0, 1.0) * trail_look.z;
		col = mix(col, shallow_c * 1.7 + vec3(0.05, 0.09, 0.085), air * (0.45 + 0.55 * facing));
		emit += shallow_c * air * sun_energy * 0.12;
	}
	if (trail_on) {
		// aufgeworfene Wellen der Spur: die Flanke zum Betrachter zeigt das dunkle Wasser, die abgewandte den Himmel
		float tl = clamp(-dot(tr_grad, normalize(CAMERA_POSITION_WORLD.xz - p)) * 5.5, -1.0, 1.0);
		col = mix(col, deep_c * 0.55, max(tl, 0.0) * 0.85);
		col = mix(col, shallow_c * 1.1 + sky_color * 0.08, max(-tl, 0.0) * 0.45);
		spec *= 1.0 - 0.7 * max(tl, 0.0);
	}
	if (sea > 0.0) {
		// Ackerfurchen: Flanken zum Betrachter dunkel, abgewandte hell vom Himmel
		col = mix(col, deep_c * 0.55, max(lee, 0.0) * 0.9);
		col = mix(col, shallow_c * 1.1 + sky_color * 0.05, max(-lee, 0.0) * 0.4);
		spec *= 1.0 - 0.8 * max(lee, 0.0);
	}
	if (fx_crest) {
		// dünne Wellenkämme lassen Licht durch: helleres, grünlicheres Türkis, vor allem gegen die Sonne
		float crest = smoothstep(0.02, 0.12, v_height);
		float back = 0.5 + 0.5 * clamp(dot(-to_cam, normalize(vec3(sun_dir.x, 0.0, sun_dir.z))), 0.0, 1.0);
		emit += shallow_c * 1.4 * crest * back * sun_energy * 0.35;   // Farbe folgt dem Wasser
	}
	if (fx_glitter) {
		// Sonnenglitzern: winzige Spiegel in der Struktur, die genau zur Sonne zeigen
		vec3 hv = normalize(normalize(sun_dir) + to_cam);
		float g = pow(clamp(dot(n, hv), 0.0, 1.0), 900.0);
		float sparkle = texture(foam_noise, p * 2.7 + vec2(t * 0.4, -t * 0.3)).r;
		g *= smoothstep(0.55, 0.8, sparkle);
		emit += sun_color * g * sun_energy * 6.0 * (1.0 - foam);
	}

	// Treibeis: schon hier, damit die Spiegelung auf den Schollen entfällt
	float eis_decke = 0.0;
	vec3 eis_farbe = vec3(0.0);
	vec2 eis_neigung = vec2(0.0);
	float eis_rau = 0.5;
	float eis_haut = 0.0;
	if (eis > 0.0) {
		// Spurkarte (Desktop), sonst die einfache Schaumspur der Kreiswellen
		float rinne = max(clamp(tr_calm * 1.15 + tr_foam.y * 0.5 + tr_foam.x * 0.35, 0.0, 1.0), smoothstep(0.02, 0.45, v_foam));
		eis_see(p, to_cam, t, dist, rinne, 0.0, eis_decke, eis_farbe, eis_neigung, eis_rau, eis_haut);
		eis_decke *= eis * (1.0 - 0.6 * foam);              // Gischt läuft über die Ränder
		eis_haut *= eis;
		n = normalize(mix(n, normalize(v_world_normal + vec3(0.0, 1.5, 0.0)), eis_haut * 0.75));
		col = mix(col * mix(1.0, 0.55, eis), vec3(0.13, 0.19, 0.22), eis_haut * 0.45);
		emit *= 1.0 - eis_haut * 0.6;
	}

	vec3 schaum = foam_color * mix(vec3(0.62, 0.72, 0.8), vec3(1.0), foam_shade);
	if (schoko > 0.0) {
		vec3 sf;
		vec2 sn;
		float rinne = max(clamp(tr_calm * 0.9 + tr_foam.y * 0.5, 0.0, 1.0), smoothstep(0.02, 0.45, v_foam) * 0.6);
		schoko_see(p, t, dist, rinne, max(length(dFdx(p)), length(dFdy(p))), sf, sn);
		// dickflüssig: nur die großen Wellen und die Spur, keine Kräuselung
		vec3 zn = normalize(v_world_normal / max(v_world_normal.y, 0.2) + vec3(sn.x - tr_grad.x * 1.2, 0.0, sn.y - tr_grad.y * 1.2));
		n = normalize(mix(n, zn, schoko));
		facing = mix(facing, clamp(dot(n, to_cam), 0.0, 1.0), schoko);
		float flanke = clamp(-dot(tr_grad, normalize(CAMERA_POSITION_WORLD.xz - p)) * 5.0, -1.0, 1.0);
		sf *= 1.0 - 0.45 * flanke;
		col = mix(col, sf, schoko);
		emit *= 1.0 - schoko;
		rough = mix(rough, 0.1, schoko);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		sf = min(sf * vec3(2.0, 2.3, 2.2), vec3(0.62, 0.48, 0.35));                        // der Browser beleuchtet schwächer und spiegelt den Himmel stärker
		col = mix(col, sf, schoko);
		spec = mix(spec, 0.2, schoko);
#else
		spec = mix(spec, 0.5, schoko);
#endif
		schaum = mix(schaum, SCHOKO_SAHNE * mix(0.62, 1.08, foam_shade * foam_shade), schoko);       // statt Schaum: Sahne
	}
	vec3 schaum_licht = vec3(0.0);
	if (weltall > 0.0) {
		vec3 wf;
		vec3 wl;
		float spur = max(clamp(tr_calm * 0.5 + tr_foam.y * 0.9, 0.0, 1.0), smoothstep(0.02, 0.45, v_foam) * 0.6);
		// in der Ferne mitteln sich die Neigungen, sonst zerfällt das Spiegelbild in Punkte
		vec3 wn = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.35 + 0.5 * smoothstep(8.0, 70.0, dist)));
		weltraum_see(p, to_cam, wn, clamp(dot(wn, to_cam), 0.0, 1.0), t, spur, max(length(dFdx(p)), length(dFdy(p))), wf, wl);
		float flanke = clamp(-dot(tr_grad, normalize(CAMERA_POSITION_WORLD.xz - p)) * 5.0, -1.0, 1.0);
		wl *= 1.0 - 0.5 * max(max(flanke, lee), 0.0);
		col = mix(col, wf, weltall);
		emit = mix(emit, wl, weltall);
		spec = mix(spec, 0.4, weltall);
		vec3 ton = mix(vec3(0.16, 0.66, 1.0), vec3(0.6, 0.3, 1.0), smoothstep(0.35, 0.65, texture(foam_noise, p * 0.023).r));
		schaum = mix(schaum, ton * mix(0.35, 0.8, foam_shade), weltall);
		schaum_licht = ton * mix(0.2, 0.55, foam_shade) * all_look.w * weltall;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		emit *= mix(1.0, 2.0, weltall);              // der Browser zeigt dunkle Töne dunkler und hat nur die einfache Schaumspur
		emit += ton * smoothstep(0.01, 0.3, v_foam) * 0.5 * all_look.w * weltall;
		schaum_licht *= 1.6;
#endif
	}

	float still = glass;
	if (patchy > 0.0) {
		still *= 1.0 - smoothstep(0.15, 0.8, rip) * 0.8;
	}
#ifdef MIRROR
	if (fx_ssr && mirror > 0.0 && foam < 0.8 && eis_decke < 0.85) {
		// Wellen verzerren das Bild; weit weg und bei Wind mitteln sich ihre Neigungen, sonst zerfällt es in Punkte
		vec3 nr = normalize(vec3(n.x, n.y / mix(0.3 / (1.0 + dist * 0.02), 1.0, still), n.z));
		vec3 vn = normalize((VIEW_MATRIX * vec4(nr, 0.0)).xyz);
		vec3 rd = reflect(normalize(VERTEX), vn);
		float up = (INV_VIEW_MATRIX * vec4(rd, 0.0)).y;
		if (up > 0.0) {
			float weg;
			float px = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);      // am Desktop ist y umgekehrt
			vec4 img = mirror_image(VERTEX, rd, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, px, (1.0 - still) * 2.5, weg);
			if (seile_an > 0.5 && img.a > 0.0) {
				vec2 se = seile(v_world_pos, (INV_VIEW_MATRIX * vec4(rd, 0.0)).xyz, dist, px, weg);
				img.rgb *= 1.0 - 0.55 * se.x;              // von unten: dunkel vor dem Himmel, passt so zu jedem Wetter
				img.rgb = mix(img.rgb, leine_farbe, se.y);
			}
			float look = clamp(dot(nr, to_cam), 0.0, 1.0);
			float fr = (0.03 + 0.97 * pow(1.0 - look, 4.0)) * mirror * (1.0 - 0.45 * schoko) * mix(0.55, 1.0, still) * (1.0 - 0.7 * max(lee, 0.0)) * (1.0 - foam) * img.a * MIRROR_MAX * smoothstep(0.0, 0.03, up);
			col *= 1.0 - fr;
			emit = emit * (1.0 - fr) + img.rgb * fr;
			spec *= 1.0 - mix(0.6, 1.0, still) * img.a * mirror;      // sonst spiegelt der Himmel doppelt
		}
	}
#endif
#ifdef WATER_DEPTH
	// Wassertiefe entlang des Blickstrahls bis zum Grund/Feature dahinter
	float raw = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, raw) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
#endif
	vec4 vpos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vpos.xyz /= vpos.w;
	float thick = max(-vpos.z - (-VERTEX.z), 0.0);
	float alpha = 1.0;
	if (fx_clear) {
		// im Flachen durchsichtig und heller, schnell trüber mit der Tiefe (Waldsee)
		alpha = mix(0.6, 1.0, smoothstep(0.0, 1.0, thick));   // trüber Waldsee: nur am Rand etwas durchsichtig
		col = mix(mix(shallow_c * 1.15, col, max(schoko, weltall)), col, smoothstep(0.0, 1.0, thick));      // Schokolade bleibt auch im Flachen braun, der Weltraum dunkel
	}
	if (klar > 0.0) {
		// Pool im Demo-Bild (DemoLook): klares Wasser, flach geschaut spiegelt es
		float schraeg = pow(1.0 - clamp(dot(n, to_cam), 0.0, 1.0), 4.0);
		alpha = mix(alpha, mix(0.22 + 0.16 * smoothstep(0.3, 2.5, thick), 0.95, schraeg), klar);
	}
	ALPHA = max(alpha, foam);
	ALPHA = mix(ALPHA, 1.0, max(max(max(lava, schoko), weltall), eis_decke));
	seicht = 1.0 - smoothstep(0.0, 1.6, thick);
#endif

	// Flach geschaut spiegelt die (nie ganz glatte) Oberfläche weniger Himmel: Godot skaliert die
	// Spiegelung am Horizont mit SPECULAR (f0), deshalb dort klein -> Wasser wird nach hinten nicht weiß
	float graze = smoothstep(0.55, 0.98, 1.0 - facing);
	spec *= mix(1.0, 0.18, graze);
	rough = mix(rough, mix(0.18, 0.05, still), graze);
	ALBEDO = mix(col, schaum, mix(foam, min(foam * schoko_look.y, 1.0), schoko)) + vec3(0.10, 0.12, 0.13) * drop;
	ROUGHNESS = mix(rough, 0.7, foam);
	SPECULAR = mix(spec, 0.3, foam);
	METALLIC = 0.0;
	// im fast lichtlosen Gewitter bekommt der Schaum etwas Streulicht dazu, sonst wird er stumpf grau
	EMISSION = emit * (1.0 - foam) + schaum_licht * foam + strike_glow + foam_color * foam * storm * 0.09;
	if (eis > 0.0) {
		ALBEDO = mix(ALBEDO, eis_farbe, eis_decke);
		ROUGHNESS = mix(ROUGHNESS, eis_rau, eis_decke);
		SPECULAR = mix(SPECULAR, mix(0.5, 0.25, eis_rau), eis_decke);
		EMISSION *= 1.0 - eis_decke;
		vec3 en = normalize(v_world_normal / max(v_world_normal.y, 0.2) + vec3(eis_neigung.x, 0.0, eis_neigung.y));
		n = normalize(mix(n, en, eis_decke));
	}
	if (lava > 0.0) {
		float hitze;
		vec2 neigung;
		float hoch;
		float schatten;
		float sonnig;
		float schein;
		float fl;
		// Spurkarte (Desktop), sonst die einfache Schaumspur der Kreiswellen
		float offen = max(tr_foam.x * 0.9, smoothstep(0.03, 0.6, v_foam));
		lava_see(p, normalize(CAMERA_POSITION_WORLD - v_world_pos), sun_dir, t, dist, offen, clamp(tr_foam.y * 0.8 + tr_calm * 0.35, 0.0, 1.0), seicht,
			hitze, neigung, hoch, schatten, sonnig, schein, fl);
		vec3 ln = normalize(v_world_normal / max(v_world_normal.y, 0.2) + vec3(neigung.x - tr_grad.x * fl, 0.0, neigung.y - tr_grad.y * fl));
		// Basalt: in den Spalten fast schwarz, oben grau von der Asche, je Stelle anders
		float fleck = texture(foam_noise, p * 0.07).r;
		vec3 stein = mix(vec3(0.02, 0.017, 0.017), mix(vec3(0.085, 0.074, 0.07), vec3(0.2, 0.18, 0.172), fleck), smoothstep(0.15, 0.95, hoch));
		stein *= mix(0.4, 1.0, schatten) * mix(0.35, 1.0, sonnig);
		ALBEDO = mix(ALBEDO, mix(stein, vec3(0.01), fl), lava);
		ROUGHNESS = mix(ROUGHNESS, mix(0.8, 0.5, fl), lava);
		SPECULAR = mix(SPECULAR, 0.3 * schatten, lava);
		AO = mix(1.0, schatten, lava);
		AO_LIGHT_AFFECT = 0.35;
		vec3 glanz = vec3(1.0, 0.24, 0.035) * schein * (0.25 + 0.75 * clamp(length(neigung), 0.0, 1.0)) * mix(0.5, 1.0, schatten) * 0.42;
		EMISSION = mix(EMISSION, (glut(hitze) + glanz) * lava_look.w, lava);
		n = normalize(mix(n, ln, lava));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
