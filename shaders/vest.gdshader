shader_type spatial;
render_mode cull_disabled;
// Impact-Weste (Außenseite, Material vest_print) in mehreren Designs (GameSettings.VEST_DESIGNS, gesetzt von
// RiderLook): Neopren mit feiner Stoffstruktur, gesteppte Kammern als Relief (Normal Map, mit Nähten und
// Steppstich), Schulterpasse, Seitenteile, zweifarbig geteilt, Rippen-Struktur, Rautensteppung, kleine eigene
// Logo-Patches (keine echten Marken). Wie typische Wakeboard-Westen. Zweite Verwendung: zip = Reißverschluss
// (Material vest_zip) mit Zähnen.
// Sticker-Design: "Sticker-Bomb"-Collage aus überlappenden, gedrehten Aufklebern (eigenes Design, keine echten
// Logos). Sorten: schwarzer Streifen mit gelber Block-Schrift, weißer Aufkleber mit schwarzer Schrift, roter Stern
// auf Streifen, runder cremefarbener Button mit Ring-Schrift, roter Schriftzug auf Weiß, "Foto" in
// Braun/Orange/Altrosa, weiße Fläche mit großer schwarzer Schrift, cremefarbener Zeitungsausschnitt.
// UV (tools/character/build_character.py): x = Bogenlänge um den Rumpf in m (0 vorne Mitte, + = linke Körperseite,
// ±0,5 hinten), y = Höhe über dem Westensaum in m. Kammern alle 7,5 cm wie die Wölbung im Modell.

uniform bool zip = false;           // Reißverschluss statt Westenstoff
uniform bool stickers = false;      // Sticker-Collage statt Grundfarbe
uniform float cells = 20.0;         // Aufkleber pro m
uniform vec3 body_color : source_color = vec3(1.0, 0.45, 0.05);
uniform vec3 yoke_color : source_color = vec3(0.08);     // Schulterpasse
uniform float yoke_from = 0.40;     // m über dem Saum (> 1: keine Passe)
uniform bool yoke_channels = false; // Passe mit senkrechten Kammern
uniform vec3 side_color : source_color = vec3(0.08);     // Seitenteile
uniform float side_w = 0.0;         // halbe Breite der Seitenteile (m), 0 = keine
uniform bool split = false;         // rechte Körperhälfte in split_color
uniform vec3 split_color : source_color = vec3(0.2);
uniform int pattern = 0;            // 0 waagerechte Kammern, 1 Rauten
uniform bool front_seams = true;    // senkrechte Nähte vorne (Kammern enden neben dem Reißverschluss)
uniform float ribs = 0.0;           // feine senkrechte Rippen (0..1)
uniform int logo = 0;               // 0 keins, 1 Patch, 2 kleiner Druck, 3 bunter Schriftzug
uniform vec3 logo_color : source_color = vec3(0.95);
uniform float relief = 1.0;         // Stärke der Normal Map

const float PITCH = 0.075;

vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 h22(vec2 p) { return vec2(h21(p), h21(p + vec2(17.3, 5.1))); }
vec2 rot(vec2 p, float a) { float c = cos(a); float s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

// Block-"Schrift": Zeile aus Balken mit Lücken (u, v in 0..1 innerhalb der Schriftzeile)
float letters(vec2 uv, float seed, float count) {
	float cell = floor(uv.x * count);
	float f = fract(uv.x * count);
	float on = step(0.18, f) * step(f, 0.86);
	// einige "Buchstaben" mit Querbalken-Loch
	float hole = step(0.42, uv.y) * step(uv.y, 0.58) * step(0.4, f) * step(f, 0.64) * step(0.5, h21(vec2(cell, seed)));
	return on * (1.0 - hole) * step(0.08, uv.y) * step(uv.y, 0.92);
}

// Farbe eines Aufklebers an Position q (Aufkleberkoordinaten -1..1), Sorte k
vec3 sticker(vec2 q, int k, float seed) {
	vec3 black = srgb(vec3(0.06, 0.06, 0.06));
	vec3 white = srgb(vec3(0.95, 0.93, 0.88));
	vec3 cream = srgb(vec3(0.86, 0.80, 0.68));
	vec3 yellow = srgb(vec3(0.97, 0.8, 0.12));
	vec3 red = srgb(vec3(0.85, 0.15, 0.12));
	vec2 u = q * 0.5 + 0.5;
	if (k == 0) {          // schwarz mit gelber Block-Schrift
		vec2 t = vec2((u.x - 0.08) / 0.84, (u.y - 0.25) / 0.5);
		bool in_t = t.x > 0.0 && t.x < 1.0 && t.y > 0.0 && t.y < 1.0;
		return (in_t && letters(t, seed, 6.0) > 0.5) ? yellow : black;
	} else if (k == 1) {   // weiß mit schwarzer Schrift in zwei Zeilen
		float line = floor(u.y * 3.0);
		vec2 t = vec2((u.x - 0.08) / 0.84, fract(u.y * 3.0));
		bool in_t = t.x > 0.0 && t.x < 1.0 && line > 0.0 && line < 3.0;
		return (in_t && letters(t, seed + line, 5.0 + line) > 0.5) ? black : white;
	} else if (k == 2) {   // Streifen schwarz/weiß mit rotem Stern
		vec3 c = fract(u.x * 7.0) < 0.5 ? black : white;
		vec2 s = q * 1.3;
		float a = atan(s.y, s.x);
		float r = length(s);
		float star = 0.55 + 0.35 * cos(5.0 * a + 1.57);
		return r < star ? red : c;
	} else if (k == 3) {   // runder Button: creme, Ring-Schrift, dunkle Mitte
		float r = length(q);
		if (r > 1.0) return vec3(-1.0);
		float ang = atan(q.y, q.x);
		float ring = step(0.62, r) * step(r, 0.88) * step(0.35, fract(ang * 4.0 + seed));
		vec3 c = r < 0.45 ? black : cream;
		return ring > 0.5 ? black : c;
	} else if (k == 4) {   // roter Schriftzug auf Weiß
		vec2 t = vec2((u.x - 0.06) / 0.88, (u.y - 0.3) / 0.4);
		bool in_t = t.x > 0.0 && t.x < 1.0 && t.y > 0.0 && t.y < 1.0;
		return (in_t && letters(t, seed, 9.0) > 0.5) ? red : white;
	} else if (k == 5) {   // "Foto": warme Töne (Orange, Braun, Altrosa) mit dunklen Flecken
		float n = h21(floor(u * 6.0) + seed);
		vec3 a = fract(seed) < 0.5 ? srgb(vec3(0.80, 0.42, 0.18)) : srgb(vec3(0.78, 0.55, 0.52));
		vec3 b = srgb(vec3(0.25, 0.13, 0.09));
		return mix(a, b, smoothstep(0.2, 0.9, u.y * 0.7 + n * 0.5));
	} else if (k == 6) {   // weiße Fläche mit großer schwarzer Schrift (Pinselschrift)
		vec2 t = vec2((u.x - 0.05) / 0.9, (u.y - 0.12) / 0.76);
		bool in_t = t.x > 0.0 && t.x < 1.0 && t.y > 0.0 && t.y < 1.0;
		return (in_t && letters(t, seed, 4.0) > 0.5) ? black : white;
	} else {               // cremefarbener Zeitungsausschnitt mit kleiner Schrift
		float line = floor(u.y * 9.0);
		vec2 t = vec2(fract(u.x * 2.0), fract(u.y * 9.0));
		return letters(t, seed + line, 11.0) > 0.5 && t.y > 0.25 ? srgb(vec3(0.2, 0.17, 0.14)) : cream;
	}
}

vec3 collage(vec2 uv) {
	vec2 p = uv * cells;
	vec2 cell = floor(p);
	vec3 col = srgb(vec3(0.07, 0.07, 0.07));
	float best = -1.0;
	// 3x3 Nachbarzellen: jeder Aufkleber kann in die Nachbarzellen ragen; der mit der
	// höchsten "Lage" (Zufallswert) liegt oben
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			for (int n = 0; n < 2; n++) {
				vec2 id = c + vec2(float(n) * 0.37, float(n) * 0.71);
				vec2 h = h22(id);
				vec2 center = c + 0.5 + (h - 0.5) * 0.8;
				float ang = (h21(id + 3.1) - 0.5) * 0.9;
				int kind = int(floor(h21(id + 7.7) * 8.0));
				vec2 size = kind == 3 ? vec2(0.55) : vec2(0.55 + 0.45 * h.x, 0.25 + 0.2 * h.y);
				if (kind == 2 || kind == 5 || kind == 7) size = vec2(0.5 + 0.3 * h.y, 0.45 + 0.3 * h.x);
				vec2 q = rot(p - center, -ang) / size;
				if (abs(q.x) <= 1.0 && abs(q.y) <= 1.0) {
					float layer = h21(id + 11.0);
					if (layer > best) {
						vec3 s = sticker(q, kind, h21(id + 5.0) * 10.0);
						if (s.x >= 0.0) {
							best = layer;
							col = s;
						}
					}
				}
			}
		}
	}
	return col;
}

// ---------------------------------------------------------------- Designs

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Polster-Profil quer über eine Kammer (s 0..1): flach-rund, an den Nähten eingezogen
float pillow(float s) {
	return pow(sin(3.14159 * clamp(s, 0.0, 1.0)), 0.45);
}

// Abstand zur nächsten senkrechten Naht (Seiten, vorne neben dem Reißverschluss)
float vseam_dist(float u) {
	float au = abs(u);
	float d = abs(au - 0.25);
	if (front_seams) {
		d = min(d, abs(au - 0.11));
	}
	return min(d, abs(au - 0.012));
}

bool in_yoke(vec2 uv) {
	return uv.y > yoke_from;
}

// Höhe der Polsterung (0 = Naht, 1 = Kammermitte)
float pad_height(vec2 uv) {
	float h;
	if (in_yoke(uv)) {
		h = yoke_channels ? pillow(fract(uv.x / 0.035)) : 0.85;
	} else if (pattern == 1) {
		vec2 r = vec2(uv.x + uv.y, uv.y - uv.x) * 0.7071 / PITCH;
		h = sqrt(pillow(fract(r.x)) * pillow(fract(r.y)));
	} else {
		h = pillow(fract(uv.y / PITCH));
	}
	h *= sqrt(smoothstep(0.0, 0.012, vseam_dist(uv.x)));
	if (yoke_from < 1.0) {
		h *= sqrt(smoothstep(0.0, 0.01, abs(uv.y - yoke_from)));
	}
	return h;
}

vec3 design_color(vec2 uv) {
	vec3 c = body_color;
	if (split && uv.x < 0.0) {
		c = split_color;
	}
	if (side_w > 0.0 && abs(abs(uv.x) - 0.25) < side_w) {
		c = side_color;
	}
	if (in_yoke(uv)) {
		c = yoke_color;
	}
	return c;
}

// Logo links auf der Brust (eigene Motive)
vec4 logo_at(vec2 uv) {
	vec2 c = vec2(0.085, min(yoke_from, 0.42) - 0.055);
	vec2 q = uv - c;
	if (logo == 1) {             // aufgenähter Patch mit Rand, Dreieck und Schriftzeilen
		vec2 hs = vec2(0.024, 0.017);
		vec2 d = abs(q) - hs;
		if (max(d.x, d.y) > 0.0) return vec4(0.0);
		vec3 col = logo_color;
		if (max(d.x, d.y) > -0.0022) col *= 0.55;                      // Rand
		vec2 t = (q - vec2(-0.012, 0.004)) / 0.008;
		if (t.y > -0.6 && t.y < 0.6 && abs(t.x) < (0.6 - t.y) * 0.6) col = vec3(0.95);   // Dreieck
		vec2 l = vec2((q.x + 0.003) / 0.019, (q.y + 0.004) / 0.012);
		if (l.x > 0.0 && l.x < 1.0 && l.y > 0.0 && l.y < 1.0 && letters(vec2(l.x, fract(l.y * 2.0)), floor(l.y * 2.0), 5.0) > 0.5)
			col = mix(col, vec3(0.08), 0.8);
		return vec4(col, 1.0);
	} else if (logo == 2) {      // kleiner Druck: zwei Zeilen Block-Schrift
		vec2 l = vec2((q.x + 0.025) / 0.05, (q.y + 0.008) / 0.016);
		if (l.x < 0.0 || l.x > 1.0 || l.y < 0.0 || l.y > 1.0) return vec4(0.0);
		float row = floor(l.y * 2.0);
		float w = row > 0.5 ? 1.0 : 0.6;
		if (l.x > w) return vec4(0.0);
		return vec4(logo_color, letters(vec2(l.x / w, fract(l.y * 2.0)), row + 3.0, row > 0.5 ? 6.0 : 9.0));
	} else if (logo == 3) {      // bunter, geschwungener Schriftzug
		if (abs(q.x) > 0.032) return vec4(0.0);
		float y = 0.005 * sin(q.x * 190.0) + 0.002 * sin(q.x * 520.0);
		float a = smoothstep(0.0032, 0.0018, abs(q.y - y));
		vec3 col = mix(vec3(0.98, 0.82, 0.2), vec3(0.95, 0.35, 0.15), (q.x + 0.032) / 0.064);
		return vec4(col, a);
	}
	return vec4(0.0);
}

vec3 print_color(vec2 uv) {
	return stickers ? collage(uv) : design_color(uv);
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);     // glTF speichert V gespiegelt
	if (zip) {
		// Reißverschluss: dunkles Band, Zähne quer, leicht metallisch
		float t = fract(uv.y / 0.0042);
		float tooth = smoothstep(0.15, 0.3, t) * smoothstep(0.85, 0.7, t) * step(abs(uv.x), 0.0045);
		ALBEDO = mix(vec3(0.025), vec3(0.11), tooth);
		METALLIC = 0.4 * tooth;
		ROUGHNESS = mix(0.8, 0.35, tooth);
		NORMAL_MAP = normalize(vec3(0.0, cos(t * 6.2832) * 0.6 * tooth, 1.0)) * 0.5 + 0.5;
	} else {
		// Relief der Kammern über eine Normal Map (Neigung aus der Polster-Höhe, Höhe 1 ≈ 8 mm)
		float e = 0.0012;
		float h = pad_height(uv);
		float hx = (pad_height(uv + vec2(e, 0.0)) - pad_height(uv - vec2(e, 0.0))) / (2.0 * e);
		float hy = (pad_height(uv + vec2(0.0, e)) - pad_height(uv - vec2(0.0, e))) / (2.0 * e);
		// feine Rippen (nur so fein, wie der Bildschirm sie auflösen kann)
		float rib_fade = clamp(1.0 - fwidth(uv.x) * 120.0, 0.0, 1.0) * ribs;
		float rib = sin(uv.x * 6.2832 / 0.0055);
		hx += cos(uv.x * 6.2832 / 0.0055) * 6.2832 / 0.0055 * 0.0008 / 0.008 * rib_fade;
		vec3 n = normalize(vec3(-hx * 0.008, -hy * 0.008, 1.0));
		NORMAL_MAP = n * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = relief;

		// vier Proben je Bildpunkt: die Muster haben harte Schwellen, die MSAA nicht glättet (im Browser zu teuer)
		vec3 col = vec3(0.0);
		if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
			col = print_color(uv);
		} else {
			vec2 dx = dFdx(uv);
			vec2 dy = dFdy(uv);
			col = 0.25 * (print_color(uv + dx * 0.125 + dy * 0.375) + print_color(uv - dx * 0.125 - dy * 0.375)
				+ print_color(uv + dx * 0.375 - dy * 0.125) + print_color(uv - dx * 0.375 + dy * 0.125));
		}
		// Neopren: feine Körnung und leichte Wolken
		col *= 0.93 + 0.09 * vnoise(uv * 900.0);
		col *= 0.97 + 0.06 * vnoise(uv * 22.0);
		col *= 1.0 - 0.06 * rib_fade * (0.5 - 0.5 * rib);
		// Nähte dunkler (Schatten in der Einziehung)
		col *= mix(0.55, 1.0, smoothstep(0.0, 0.45, h));
		// Steppstich neben den waagerechten Nähten (gestrichelte helle Linie)
		if (pattern == 0 && !in_yoke(uv) && !stickers) {
			float dist = abs(fract(uv.y / PITCH + 0.5) - 0.5) * PITCH;
			float st = smoothstep(0.0011, 0.0004, abs(dist - 0.0045)) * step(0.45, fract(uv.x / 0.006));
			st *= smoothstep(0.012, 0.02, vseam_dist(uv.x));
			col = mix(col, col * 1.25 + vec3(0.04), st * 0.6);
		}
		vec4 lg = logo_at(uv);
		col = mix(col, lg.rgb, lg.a);
		ALBEDO = col;
		ROUGHNESS = mix(0.68, 0.8, lg.a);
		SPECULAR = 0.35;
	}
}
