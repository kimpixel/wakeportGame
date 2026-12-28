shader_type spatial;
render_mode cull_disabled;
// Stoff des Fahrers (Boardshorts, lange Hose, Neopren, T-Shirt, Hoodie) mit "Kleidungs-Physik" im Vertex-Shader:
// kein echtes Tuch, sondern eine Näherung, die nur nach außen auslenkt (nie in den Körper):
//  * Fahrtwind: die windabgewandte Seite bläht sich und flattert, die Luvseite liegt an
//  * Schwerkraft: kippt der Körper (Raley, kopfüber) oder ist man im freien Fall, rutscht bzw. hängt
//    loser Stoff in Richtung der wirksamen Schwerkraft (Ruheform gilt aufrecht im Stand)
// UV2.x = wie lose der Stoff ist (0 am Bund/an den Schultern, 1 am Saum; aus tools/character/build_character.py),
// Werte setzt RiderLook.update_cloth je Bild.

uniform vec3 albedo : source_color = vec3(0.9);
uniform float roughness = 0.85;
uniform float specular = 0.4;
uniform float flutter = 1.0;          // 0 = liegt an (Neopren)
uniform vec3 wind = vec3(0.0);        // Luftströmung relativ zum Fahrer, Welt (m/s)
uniform float phase = 0.0;            // Flattern, läuft bei mehr Wind schneller (RiderLook)
uniform vec3 gravity = vec3(0.0, -1.0, 0.0);   // wirksame Schwerkraft / g (Welt; freier Fall ≈ 0)
uniform vec3 body_up = vec3(0.0, 1.0, 0.0);    // Achse des Körperteils (Welt): Rumpf bzw. Hüfte über den Knien
uniform float sag = 0.05;             // m: so weit rutscht loser Stoff bei voller Abweichung von der Ruhe
uniform float wind_amp = 0.05;        // m: Aufblähen bei vollem Fahrtwind
// Eigener Fahrer: echte Stoffsimulation (ClothSim) statt der Näherung. CUSTOM0 = Schlauch + Winkel, 0 fest … 1 Saum, gehört zur Simulation
uniform bool sim = false;
uniform sampler2D weg : filter_nearest;
const int COLS = 10;
const int ROWS = 4;

vec3 punkt(int tube, int c, int r) {
	return texelFetch(weg, ivec2((c + COLS) % COLS, tube * ROWS + clamp(r, 0, ROWS - 1)), 0).xyz;
}

vec3 lage(int tube, float a, float y) {
	float ca = a * float(COLS);
	float ry = y * float(ROWS - 1);
	int c = int(floor(ca));
	int r = int(floor(ry));
	float u = smoothstep(0.0, 1.0, fract(ca));
	return mix(mix(punkt(tube, c, r), punkt(tube, c + 1, r), u), mix(punkt(tube, c, r + 1), punkt(tube, c + 1, r + 1), u), fract(ry));
}

void vertex() {
	float loose = UV2.x * flutter;
	if (sim && CUSTOM0.z > 0.5) {
		if (CUSTOM0.y > 0.001) {
			int tube = int(CUSTOM0.x);
			float a = (fract(CUSTOM0.x) - 0.01) / 0.98;
			vec3 o = lage(tube, a, CUSTOM0.y);
			vec3 da = lage(tube, a + 0.05, CUSTOM0.y) - lage(tube, a - 0.05, CUSTOM0.y);
			vec3 dy = o - lage(tube, a, max(CUSTOM0.y - 0.15, 0.0));
			vec3 side = cross(vec3(0.0, 1.0, 0.0), NORMAL);
			float sl = length(side);
			if (sl > 0.2) {          // Falten im Licht
				float um = tube == 0 ? 0.10 : 0.05;
				NORMAL = normalize(NORMAL - side / sl * clamp(dot(da, NORMAL) / um, -0.7, 0.7) + vec3(0.0, 1.0, 0.0) * clamp(dot(dy, NORMAL) / 0.06, -0.7, 0.7));
			}
			VERTEX += o;
		}
	} else if (loose > 0.001) {
		mat3 to_world = mat3(MODEL_MATRIX);
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 wn = normalize(to_world * NORMAL);
		vec3 d = vec3(0.0);
		// Fahrtwind
		float speed = length(wind);
		if (speed > 0.05) {
			vec3 wd = wind / speed;
			float s = clamp(speed / 10.0, 0.0, 1.0);
			float lee = clamp(dot(wn, wd) + 0.25, 0.0, 1.0);        // auch etwas an den Seiten
			float t = phase;     // Phase nur aus der Lage: Nachbarn bewegen sich gemeinsam
			float wave = 0.5 + 0.5 * sin(t - dot(wp, wd) * 14.0) * sin(t * 0.4 + dot(wp, vec3(5.3, 7.1, 3.7)));
			d += (wn * (0.25 + 0.75 * wave) + wd * 0.6) * lee * s * s * wind_amp * loose;
		}
		// Schwerkraft: Abweichung von der Ruhe (aufrecht, 1 g nach unten) = gravity + body_up
		vec3 g = gravity + normalize(body_up);
		vec3 gt = g - wn * dot(g, wn);                      // entlang des Stoffs rutschen ...
		d += (gt + wn * max(dot(g, wn), 0.0)) * sag * loose; // ... oder vom Körper weg hängen
		VERTEX += inverse(to_world) * d;
	}
}

// ---------------------------------------------------------------- Falten und Nähte (alle Teile)
// UV wie bei den Logos, Ärmel: x = 20 + Winkel um den Arm (0..1), y = Weg auf dem Arm in m; Hosen: x = 30 + Winkel um das
// Bein (0 außen, 1 innen), y = Höhe. UV2.y = 1 - Abstand zum Rand (m).
uniform float folds = 0.0;            // 0 aus, 1 = dünner Stoff, mehr = dicker (Hoodie)
uniform float seam = 0.02;            // m: Naht so weit vom Rand
uniform bool rib = false;             // Rand als geripptes Bündchen (Hoodie)
const float KNIE = 0.531;             // m, Höhe des Knies (gibt build_character.py aus)
const float OBERARM = 0.273;          // m, Schulter bis Ellbogen (gibt build_character.py aus)

float vh(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.y * 7.31); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(vh(i), vh(i + vec2(1.0, 0.0)), f.x), mix(vh(i + vec2(0.0, 1.0)), vh(i + vec2(1.0, 1.0)), f.x), f.y) - 0.5;
}

// schmale Stoffwülste statt Beulen
float ridge(float n) { return 1.0 - smoothstep(0.0, 0.32, abs(n)); }

// Eine Schar Falten: x = Höhe in m, y = weicher Schatten in der Mulde daneben (0..1). Laufen ungleich stark aus, sonst wirken
// sie gezeichnet; p quer zur Falte deutlich dichter als längs, sonst entstehen Schlangenlinien
vec2 crease(vec2 p, float amount) {
	float n = vnoise(p);
	float r = ridge(n);
	float fade = mix(0.35, 1.0, smoothstep(-0.25, 0.15, vnoise(p * 0.43 + 31.7)));
	return vec2(0.0056 * r, (1.0 - smoothstep(0.05, 0.5, abs(n))) * (1.0 - 0.8 * r)) * amount * fade;
}

vec2 fold_at(vec2 uv) {
	if (uv.x > 28.0) {                // Hosenbein: schräg von Schritt und Hüfte weg, quer am Knie, gestaucht über dem Schuh
		float a = uv.x - 30.0;        // 0 außen, 1 innen
		float w = a * 0.27;           // halber Umfang in m
		float z = uv.y;
		float crotch = smoothstep(0.2, 1.0, a) * exp(-pow((z - 0.86) / 0.11, 2.0));
		float bend = exp(-pow((z - KNIE) / 0.10, 2.0));
		float ankle = 1.0 - smoothstep(0.12, 0.34, z);
		return crease(vec2(w * 24.0 - z * 6.0, z * 3.5 + w * 3.0), 0.85)      // lange, schräge Züge
			+ crease(vec2(w * 5.0 + 11.0, z * 24.0 - w * 12.0), crotch + 0.8 * bend)
			+ crease(vec2(w * 6.0 + 5.0, z * 30.0 + w * 6.0), ankle);
	}
	if (uv.x > 15.0) {                // Ärmel: quer um den Arm, am Ellbogen und vor dem Bündchen gestaucht
		float a = (uv.x - 20.0) * 0.15;
		float t = uv.y;
		float k = 0.4 + 0.6 * exp(-pow((t - OBERARM) / 0.07, 2.0)) + 0.45 * smoothstep(0.38, 0.47, t);
		k *= smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.50, 0.525, t));
		return crease(vec2(a * 9.0, t * 26.0 + a * 14.0), k) + vec2(0.0015 * vnoise(vec2(a * 22.0 + 7.0, t * 60.0)) * k, 0.0);
	}
	float sx = uv.x > 5.0 ? uv.x - 10.0 : uv.x;      // vorne und hinten gleich: keine Naht an der Seite
	float x = abs(sx);
	float side = sx > 0.0 ? 3.0 : 17.0;              // nur an den Achseln, in der Mitte ist arm = 0
	float arm = smoothstep(0.02, 0.08, x) * exp(-(pow((x - 0.17) / 0.10, 2.0) + pow((uv.y - 1.33) / 0.13, 2.0)));      // von der Achsel schräg nach unten
	float low = 1.0 - smoothstep(1.04, 1.30, uv.y);                                        // lose am Bauch
	return crease(vec2((uv.y - x * 1.1) * 7.0 + side, (uv.y + x * 0.9) * 24.0), arm * 0.8)
		+ crease(vec2(sx * 20.0 + uv.y * 6.0, uv.y * 4.0), low * 0.8)
		+ crease(vec2(sx * 5.0 + 9.0, uv.y * 19.0 + sx * 6.0), 0.55 * exp(-pow((uv.y - 1.12) / 0.07, 2.0)));      // quer in der Taille
}

// ---------------------------------------------------------------- Logos (Oberteile)
// UV in m (tools/character/build_character.py _make_shirt): x = seitlich (+ = linke Körperseite), y = Höhe;
// Rücken x + 10, Ärmel 20. Eigene Motive (keine echten Marken).
uniform int logo_chest = 0;           // 0 keins, 1 kleiner Druck, 2 aufgenähter Patch (links auf der Brust)
uniform bool logo_back = false;       // großer Druck auf dem Rücken
uniform vec3 logo_color : source_color = vec3(0.95);
uniform vec3 patch_color : source_color = vec3(0.1);

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// Block-"Schrift": Zeile aus Balken (u, v in 0..1 innerhalb der Zeile)
float letters(vec2 uv, float seed, float count) {
	float cell = floor(uv.x * count);
	float f = fract(uv.x * count);
	float on = step(0.16, f) * step(f, 0.84);
	float hole = step(0.42, uv.y) * step(uv.y, 0.58) * step(0.4, f) * step(f, 0.62) * step(0.5, h21(vec2(cell, seed)));
	return on * (1.0 - hole) * step(0.1, uv.y) * step(uv.y, 0.9) * step(0.12, h21(vec2(cell + 3.0, seed)));
}

// Wellen-Zeichen in einem Kreis (q in -1..1): Ring, zwei Wellen
float wave_mark(vec2 q, float ring) {
	float r = length(q);
	float m = smoothstep(ring + 0.04, ring, abs(r - 0.92));
	if (r < 0.8) {
		for (int i = 0; i < 2; i++) {
			float y0 = -0.15 - float(i) * 0.33;
			float y = y0 + 0.16 * sin(q.x * 4.0 + 1.0 + float(i));
			m = max(m, smoothstep(0.075, 0.05, abs(q.y - y)));
		}
		m = max(m, smoothstep(0.24, 0.21, length(q - vec2(0.18, 0.35))));    // Sonne
	}
	return m;
}

// Farbe und Deckkraft des Logos an Stelle uv
vec4 logo_at(vec2 uv) {
	if (uv.x > 15.0) return vec4(0.0);
	if (uv.x > 5.0) {
		if (!logo_back) return vec4(0.0);
		vec2 q = (uv - vec2(10.0, 1.31)) / 0.09;               // Kreis 18 cm
		float m = wave_mark(q, 0.06);
		vec2 l = vec2((uv.x - 10.0 + 0.11) / 0.22, (uv.y - 1.165) / 0.035);   // Schriftzug darunter
		if (l.x > 0.0 && l.x < 1.0 && l.y > 0.0 && l.y < 1.0) m = max(m, letters(l, 7.0, 8.0));
		return vec4(logo_color, m);
	}
	vec2 c = vec2(0.085, 1.36);
	uv = c + (uv - c) / 1.4;                // Brust-Logos: Maße unten mal 1,4
	if (logo_chest == 1) {             // kleiner Druck: Zeichen + zwei Zeilen
		float m = wave_mark((uv - c - vec2(-0.028, 0.0)) / 0.017, 0.12);
		vec2 l = vec2((uv.x - c.x + 0.006) / 0.045, (uv.y - c.y + 0.012) / 0.024);
		if (l.x > 0.0 && l.x < 1.0 && l.y > 0.0 && l.y < 1.0)
			m = max(m, letters(vec2(l.x, fract(l.y * 2.0)), floor(l.y * 2.0), l.y > 0.5 ? 6.0 : 8.0));
		return vec4(logo_color, m);
	} else if (logo_chest == 2) {      // aufgenähter Patch mit Rand und Zeichen
		vec2 d = abs(uv - c) - vec2(0.03, 0.02);
		float box = max(d.x, d.y);
		if (box > 0.0) return vec4(0.0);
		vec3 col = box > -0.003 ? logo_color * 0.8 : patch_color;
		float m = wave_mark((uv - c - vec2(-0.012, 0.0)) / 0.014, 0.12);
		col = mix(col, logo_color, m);
		vec2 l = vec2((uv.x - c.x - 0.004) / 0.022, (uv.y - c.y + 0.008) / 0.016);
		if (l.x > 0.0 && l.x < 1.0 && l.y > 0.0 && l.y < 1.0)
			col = mix(col, logo_color, letters(vec2(l.x, fract(l.y * 2.0)), floor(l.y * 2.0), 4.0));
		return vec4(col, 1.0);
	}
	return vec4(0.0);
}

// Webmuster (Badegäste am Strand): 1 Ringel, 2 breiter Brustblock, 3 Karo, 4 helle Tupfen; aus derselben UV, weiche Kanten
uniform int muster = 0;
uniform vec3 muster_farbe : source_color = vec3(0.9);

float band(float q, float breit) {        // 1 im Streifen (Anteil breit je Periode), geglättet
	float w = max(fwidth(q), 0.001);
	float d = abs(fract(q) - 0.5);
	return mix(smoothstep(breit * 0.5 + w, breit * 0.5 - w, d), breit, clamp(w * 2.0 - 0.6, 0.0, 1.0));
}

float muster_at(vec2 uv) {
	float quer = uv.x > 15.0 ? (uv.x - floor(uv.x)) * 0.16 : (uv.x > 5.0 ? uv.x - 10.0 : uv.x);
	if (muster == 1) return band(uv.y / 0.045, 0.45);
	if (muster == 2) return uv.x < 15.0 ? smoothstep(1.16, 1.163, uv.y) * (1.0 - smoothstep(1.30, 1.303, uv.y)) : 0.0;
	if (muster == 3) return 0.5 * band(uv.y / 0.06, 0.5) + 0.5 * band(quer / 0.06, 0.5);
	vec2 q = vec2(quer / 0.05, uv.y / 0.05);
	q.x += 0.5 * mod(floor(q.y), 2.0);
	float r = length(fract(q) - 0.5);
	float w = max(fwidth(q.y), 0.001);
	return smoothstep(0.2 + w, 0.2 - w, r) * (1.0 - smoothstep(0.4, 1.0, w));
}

// Oberfläche aus der Nähe (nur Strand-Modus, Fabric): Maschen bzw. Gewebe, Karte aus tools/strand/build_stoff.py; 0 = aus
uniform sampler2D stoff : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gewebe = 0.0;

// Stelle auf dem Stoff in m
vec2 stoff_uv(vec2 uv) {
	if (uv.x > 28.0) return vec2((uv.x - 30.0) * 0.27, uv.y);
	if (uv.x > 15.0) return vec2((uv.x - 20.0) * 0.16, uv.y);
	return uv.x > 5.0 ? vec2(uv.x - 10.0, uv.y) : uv;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);         // glTF speichert V gespiegelt
	vec4 lg = (logo_chest > 0 || logo_back) ? logo_at(uv) : vec4(0.0);
	ALBEDO = mix(muster > 0 ? mix(albedo, muster_farbe, muster_at(uv)) : albedo, lg.rgb, lg.a);
	if (folds > 0.0) {
		float e = 1.0 - UV2.y;                // Abstand zum Rand: umgenähter Saum mit Naht
		float sm = seam;
		bool cuff = rib;
		if (e > 0.15) {                       // aufgesetzte Tasche: eigene schmale Naht
			e -= 0.2;
			sm = 0.012;
			cuff = false;
		}
		float line = 1.0 - smoothstep(0.0, 0.0012, abs(e - sm));
		vec2 fold = fold_at(uv) * smoothstep(sm - 0.008, sm + 0.015, e);
		float h = fold.x * folds + 0.0012 * (1.0 - smoothstep(sm - 0.001, sm + 0.001, e));
		float dark = clamp(fold.y * min(folds, 1.3) * 0.32, 0.0, 0.4) + 0.25 * line;       // Schatten in den Falten
		if (cuff && e < sm) {                // Rippen quer zum Rand
			float q = (uv.x > 15.0 ? (uv.x - 20.0) * 0.12 : (uv.x > 5.0 ? uv.x - 10.0 : uv.x)) / 0.007;
			float fine = 1.0 - smoothstep(0.25, 0.6, fwidth(q));
			h += 0.0008 * sin(q * 6.2832) * fine;
			dark += 0.12 * (0.5 - 0.5 * sin(q * 6.2832)) * fine;
		}
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		vec3 r1 = cross(py, NORMAL);
		vec3 r2 = cross(NORMAL, px);
		float det = dot(px, r1);
		vec2 dh = vec2(dFdx(h), dFdy(h));
		if (gewebe > 0.0) {
			vec2 q = stoff_uv(uv);
			vec3 s = texture(stoff, q / 0.2).rgb;
			float frei = (1.0 - 0.6 * lg.a) * gewebe;                // unter dem Druck glatter
			vec2 slope = (s.rg * 4.0 - 2.0) * frei;
			dh += vec2(dot(slope, dFdx(q)), dot(slope, dFdy(q)));
			dark += (0.62 - s.b) * 0.55 * frei;
			ALBEDO *= 1.0 + 0.16 * frei * (vnoise(q * 45.0) + 0.7 * vnoise(q * vec2(35.0, 260.0)));      // ungleich gefärbtes Garn
			ALBEDO *= 1.0 + 0.5 * frei * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);      // Flaum: flach gesehen heller (nicht RIM, das leuchtet auch im Schatten)
		}
		vec3 grad = sign(det) * (dh.x * r1 + dh.y * r2);
		vec3 tilt = grad / max(abs(det), 1e-9);
		NORMAL = normalize(NORMAL - tilt * min(1.0, 1.1 / max(length(tilt), 1e-5)));      // Steilheit begrenzt: sonst schwarze Splitter
		// Umgebungsschatten: je Punkt gerechnet (Achsel, Schritt, Tasche, Kapuze) und in den Falten
		float ao = mix(0.35, 1.0, smoothstep(0.3, 0.95, COLOR.r)) * (1.0 - dark);
		ALBEDO *= mix(0.6, 1.0, smoothstep(0.3, 0.9, COLOR.r)) * (1.0 - dark);
		AO = ao;
		AO_LIGHT_AFFECT = 0.35;
	}
	ROUGHNESS = mix(roughness, 0.6, lg.a);    // Druck etwas glatter
	SPECULAR = specular;
}
