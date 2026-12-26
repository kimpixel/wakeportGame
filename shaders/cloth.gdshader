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

// ---------------------------------------------------------------- Logos (Oberteile)
// UV in m (tools/character/build_character.py _import_top): x = seitlich (+ = linke Körperseite), y = Höhe;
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
	vec2 c = vec2(0.095, 1.36);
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

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);         // glTF speichert V gespiegelt
	vec4 lg = (logo_chest > 0 || logo_back) ? logo_at(uv) : vec4(0.0);
	ALBEDO = mix(albedo, lg.rgb, lg.a);
	ROUGHNESS = mix(roughness, 0.6, lg.a);    // Druck etwas glatter
	SPECULAR = specular;
}
