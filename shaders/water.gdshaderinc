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
uniform vec3 shallow_color : source_color = vec3(0.07, 0.33, 0.35);
uniform vec3 foam_color : source_color = vec3(0.93, 0.96, 0.97);
// Blitzeinschläge (nur Optik: Wellen wie strike_ring in water.gd, nicht in der Physik): x, z, Entstehungszeit, Stärke; strike_count = 0 kostet nichts
uniform int strike_count = 0;
uniform vec4 strikes[5];
uniform bool strike_waves = true;   // im Pool-Becken aus
uniform vec2 storm_wind = vec2(0.92, 0.39);   // Windrichtung (x, z)
global uniform float storm;      // Gewitter: dunkles Petrol, rauere Fläche, Regenringe (nur Optik)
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
uniform bool fx_clear = true;   // Durchsicht im Flachen (nur water_depth)

uniform sampler2D detail_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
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

float surface(vec2 p, float t, out float foam) {
	float h = ambient(p, t);
	foam = 0.0;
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
		// Schaumspur hinter dem Brett + Schaum auf den Wellenkämmen
		foam += w.w * 0.22 * exp(-age * 1.4) * exp(-r * r / (0.2 + age * 0.7));
		foam += max(ring - 0.06, 0.0) * 2.5;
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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float foam;
	float unused;
	const float EPS = 0.3;
	float h = surface(wp.xz, sim_time, foam);
	float hx = surface(wp.xz + vec2(EPS, 0.0), sim_time, unused);
	float hz = surface(wp.xz + vec2(0.0, EPS), sim_time, unused);
	VERTEX.y += h;
	if (hole_half > 0.0 && abs(wp.x - hole_center.x) < hole_half && abs(wp.z - hole_center.y) < hole_half) {
		VERTEX.y -= 1.5;
	}
	v_world_normal = normalize(vec3(h - hx, EPS, h - hz));
	v_world_pos = wp + vec3(0.0, h, 0.0);
	v_foam = foam;
	v_height = h;
}

// Normal-Map (Tangentenraum, Wasser liegt flach: x -> Welt x, y -> Welt z) als Welt-Verschiebung
vec2 detail_offset(sampler2D tex, vec2 uv) {
	vec3 t = texture(tex, uv).rgb * 2.0 - 1.0;
	return t.xy;
}

// Regentropfen auf dem Wasser: je Zelle ein Ring, der aufgeht und verschwindet (xy = Neigung, z = Helligkeit)
vec3 rain_rings(vec2 p, float t) {
	vec3 sum = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 g = p * (k == 0 ? 1.9 : 3.1) + float(k) * 13.7;
		vec2 c = floor(g);
		float r1 = fract(sin(dot(mod(c, 289.0), vec2(12.9898, 78.233))) * 43758.5453);
		float cyc = t * (1.5 + r1) + r1 * 9.0;
		float age = fract(cyc);
		float r2 = fract(r1 * 57.31 + floor(cyc) * 0.618);
		vec2 rel = fract(g) - vec2(0.3 + 0.4 * r2, 0.3 + 0.4 * fract(r2 * 7.7));
		float r = length(rel);
		float d = (r - age * 0.3) / 0.045;
		float ring = exp(-d * d) * (1.0 - age) * smoothstep(0.0, 0.1, age);
		sum.xy += rel / max(r, 0.02) * d * ring;
		sum.z += ring * 0.5 + exp(-r * r * 500.0) * smoothstep(0.12, 0.0, age);
	}
	return sum;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float t = sim_time;
	vec3 n = v_world_normal;
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	if (fx_detail) {
		// zwei Strukturen gleiten gegeneinander; in der Ferne schwächer (sonst flimmert es)
		vec2 da = detail_offset(detail_a, p * 0.11 + vec2(t * 0.021, t * 0.013));
		vec2 db = detail_offset(detail_b, p * 0.27 + vec2(-t * 0.017, t * 0.029));
		float fade = 1.0 - smoothstep(25.0, 140.0, dist);
		vec2 off = (da * 0.22 + db * 0.14) * (0.35 + 0.65 * fade) * (1.0 + 0.8 * storm);
		n = normalize(n + vec3(off.x, 0.0, off.y));
	} else {
		// alte feine Kräuselung (Sinus)
		vec2 ripple = vec2(
			sin(p.x * 2.3 + t * 2.1 + sin(p.y * 1.7)) + 0.5 * sin((p.x + p.y) * 5.1 + t * 3.3),
			cos(p.y * 2.9 - t * 1.8 + sin(p.x * 1.3)) + 0.5 * cos((p.x - p.y) * 4.7 - t * 2.9)
		) * 0.05;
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
	if (storm > 0.0 && fx_detail && dist < 26.0) {
		vec3 rr = rain_rings(p, t) * (1.0 - smoothstep(9.0, 26.0, dist)) * storm;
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
	foam = clamp(foam, 0.0, 0.85);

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
		col = mix(shallow_c * 1.15, col, smoothstep(0.0, 1.0, thick));
	}
	ALPHA = max(alpha, foam);
#endif

	// Flach geschaut spiegelt die (nie ganz glatte) Oberfläche weniger Himmel: Godot skaliert die
	// Spiegelung am Horizont mit SPECULAR (f0), deshalb dort klein -> Wasser wird nach hinten nicht weiß
	float graze = smoothstep(0.55, 0.98, 1.0 - facing);
	spec *= mix(1.0, 0.18, graze);
	rough = mix(rough, 0.18, graze);
	ALBEDO = mix(col, foam_color, foam) + vec3(0.10, 0.12, 0.13) * drop;
	ROUGHNESS = mix(rough, 0.7, foam);
	SPECULAR = mix(spec, 0.3, foam);
	METALLIC = 0.0;
	// im fast lichtlosen Gewitter bekommt der Schaum etwas Streulicht dazu, sonst wird er stumpf grau
	EMISSION = emit * (1.0 - foam) + strike_glow + foam_color * foam * storm * 0.09;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
