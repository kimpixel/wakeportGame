shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Rotes Kunststoffboot (FilmCrew.make_boat/finish): alles gerechnet, keine Bilder. Farbe je Eckpunkt aus MeshMerge, ihr Alpha sagt, was es
// ist (FilmCrew.KIND_*). Muster hängen am Boot (Modellkoordinaten in m, y = 0 Wasserlinie).
// Rumpf: durchgefärbtes Polyethylen aus der Form – leicht wellige, narbige Haut, von der Sonne ausgeblichen, Kratzer, Rand an der
// Wasserlinie; innen rutschfester Boden mit Sand und Schmutz in den Ecken.

global uniform float storm;                      // Gewitter: alles nass

uniform float welligkeit = 0.030;                // Neigung der großen Dellen (daran bricht sich die Spiegelung)
uniform float narbung = 0.10;                    // feine Haut
uniform float schmutz = 1.0;
uniform float kratzer = 1.0;

varying vec3 v_p;
varying vec3 v_n;

vec3 lin(vec3 c) {                               // wie StandardMaterial3D mit vertex_color_is_srgb
	if (OUTPUT_IS_SRGB) {
		return c;
	}
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float hash(vec3 p) {                             // ohne sin (sonst je Grafikkarte anders)
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float rausch(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float wolke(vec3 p) {
	return rausch(p) * 0.55 + rausch(p * 2.7 + 5.3) * 0.3 + rausch(p * 6.9 + 11.1) * 0.15;
}

vec3 steigung(vec3 p) {                          // Gefälle des Rauschens
	const float DE = 0.35;
	float a = rausch(p);
	return (vec3(rausch(p + vec3(DE, 0, 0)), rausch(p + vec3(0, DE, 0)), rausch(p + vec3(0, 0, DE))) - a) / DE;
}

// Rutschfester Boden: kurze Stege, abwechselnd längs und quer (Höhe 0..1)
float riffel(vec2 p) {
	vec2 q = p / 0.055;
	vec2 cell = floor(q);
	vec2 f = fract(q) - 0.5;
	if (mod(cell.x + cell.y, 2.0) > 0.5) {
		f = f.yx;
	}
	return smoothstep(0.17, 0.07, length(vec2(max(abs(f.x) - 0.26, 0.0), f.y)));
}

void vertex() {
	v_p = VERTEX;
	v_n = NORMAL;
}

void fragment() {
	vec3 p = v_p;
	vec3 n = normalize(v_n);
	float px = max(length(dFdx(p)), length(dFdy(p)));          // m je Bildpunkt: feine Muster laufen vorher weich aus
	float nah = 1.0 - smoothstep(0.0012, 0.004, px);
	float mittel = 1.0 - smoothstep(0.006, 0.02, px);
	vec3 c = lin(COLOR.rgb);
	float art = COLOR.a;
	float rau = 0.5;
	float ao = 1.0;
	vec3 kipp = vec3(0.0);
	float gross = wolke(p * 2.1);
	float fein = wolke(p * 17.0);

	if (art > 0.85) {
		// --- Polyethylen: außen (1.0), innen und Bänke (0.92)
		float innen = 1.0 - step(0.96, art);
		float oben = smoothstep(0.25, 0.95, n.y);
		c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))), 0.05);      // nicht knallig wie neu
		c *= mix(0.80, 1.10, gross) * mix(0.94, 1.05, fein);
		// Sonne bleicht aus, was nach oben zeigt, und die Bordkante
		float bord = smoothstep(0.17, 0.33, p.y) * (1.0 - innen * 0.4);
		float blass = clamp(oben * 0.75 + bord * 0.45, 0.0, 1.0) * mix(0.45, 1.0, gross);
		c = mix(c, lin(vec3(0.90, 0.42, 0.26)), blass * 0.38);
		rau = mix(0.36, 0.56, gross) + blass * 0.10;
		kipp += steigung(p * 4.3) * welligkeit + steigung(p * 13.0 + 3.7) * welligkeit * 0.45 * mittel;
		kipp += steigung(p * 330.0) * narbung * nah;

		// Kratzer: feine helle Riefen längs, an Bordkante und Kiel (außen) bzw. auf Boden und Bänken (innen) dichter
		float wo = mix(smoothstep(0.02, 0.24, p.y) * 0.7 + smoothstep(-0.03, -0.12, p.y) * 0.8, oben, innen);
		float feld = smoothstep(0.42, 0.72, rausch(p * vec3(5.0, 7.0, 1.7) + 8.0));
		vec3 rp = vec3(p.x + p.z * 0.10, p.y + p.z * 0.06, p.z);
		float strich = rausch(vec3(rp.xy * 210.0, rp.z * 5.0));
		vec3 rq = vec3(p.x * 6.0, p.y * 190.0 + p.z * 40.0, p.z * 9.0 + p.x * 160.0);
		strich = max(smoothstep(0.80, 0.93, strich), 0.7 * smoothstep(0.84, 0.95, rausch(rq + 40.0)));
		float ritz = strich * feld * wo * kratzer * (1.0 - smoothstep(0.002, 0.008, px));
		float matt = feld * wo * kratzer;                       // von weitem nur eine mattere Stelle
		c = mix(c, lin(vec3(0.96, 0.62, 0.52)), ritz * 0.55 + matt * 0.06);
		rau += ritz * 0.2 + matt * 0.10;

		if (innen > 0.5) {
			float boden = smoothstep(0.9, 0.98, n.y) * (1.0 - smoothstep(0.012, 0.03, p.y));
			if (boden > 0.0 && mittel > 0.0) {
				const float DE = 0.0025;
				float h = riffel(p.xz);
				vec2 g = vec2(riffel(p.xz + vec2(DE, 0.0)), riffel(p.xz + vec2(0.0, DE))) - h;
				kipp += vec3(g.x, 0.0, g.y) * 0.75 * boden * mittel;
				c *= mix(1.0, mix(0.80, 1.06, h), boden * mittel);
			}
			// Sand und Staub sammeln sich auf dem Boden, in den Ecken und unter den Bänken
			float tief = 1.0 - smoothstep(0.0, 0.16, p.y);
			float dreck = tief * smoothstep(0.30, 0.72, gross * 0.6 + fein * 0.4 + 0.10 * smoothstep(0.45, 0.65, abs(p.x)));
			dreck = max(dreck, oben * 0.25 * smoothstep(0.5, 0.75, fein)) * schmutz;
			float korn = mix(1.0, mix(0.65, 1.25, rausch(p * 480.0)), nah);
			c = mix(c, lin(vec3(0.50, 0.43, 0.34)) * korn, dreck * 0.55);
			rau = mix(rau, 0.85, dreck * 0.8);
			ao = mix(0.52, 1.0, smoothstep(-0.02, 0.30, p.y));
			ao *= mix(1.0, 0.82, tief * smoothstep(0.45, 0.70, abs(p.x)));
		} else {
			// Rand an der Wasserlinie: unten Algen, darüber ein heller Kalkstreifen, von dort laufen Schlieren
			float welle = (rausch(vec3(p.x * 3.0, 0.0, p.z * 5.0)) - 0.5) * 0.03 + (fein - 0.5) * 0.03;
			float y = p.y + welle;
			float algen = (1.0 - smoothstep(-0.03, 0.035, y)) * schmutz;
			float kalk = smoothstep(0.0, 0.03, y) * (1.0 - smoothstep(0.045, 0.085, y)) * schmutz;
			float lauf = smoothstep(0.55, 0.85, rausch(vec3(p.x * 14.0, p.y * 1.5, p.z * 22.0))) * smoothstep(0.32, 0.05, p.y) * schmutz;
			c = mix(c, lin(vec3(0.30, 0.27, 0.13)), algen * mix(0.45, 0.8, fein));
			c = mix(c, lin(vec3(0.86, 0.72, 0.62)), kalk * 0.30 * mix(0.4, 1.0, fein));
			c = mix(c, c * 0.72, lauf * 0.45);
			// gerade noch nass
			float nass = 1.0 - smoothstep(0.02, 0.07, y);
			c *= mix(1.0, 0.78, nass);
			rau = mix(rau + kalk * 0.15, 0.16, nass * 0.8);
		}
	} else if (art > 0.65) {
		// --- Gummi und schwarzer Kunststoff: matt, grau verwittert
		c = mix(c, lin(vec3(0.24, 0.24, 0.25)), 0.35 * gross + 0.25 * smoothstep(0.3, 0.9, n.y));
		rau = mix(0.62, 0.82, fein);
		kipp += steigung(p * 260.0) * narbung * 1.4 * nah;
	} else if (art > 0.4) {
		// --- lackierte Motorhaube: glatt, Staub obenauf, unten Spritzwasser-Flecken
		c *= mix(0.9, 1.1, gross);
		float staub = smoothstep(0.35, 0.95, n.y) * mix(0.3, 1.0, fein) * schmutz;
		float fleck = smoothstep(0.60, 0.72, rausch(p * 55.0)) * (1.0 - smoothstep(0.15, 0.55, p.y)) * mittel * schmutz;
		c = mix(c, lin(vec3(0.55, 0.53, 0.49)), staub * 0.22 + fleck * 0.10);
		rau = 0.24 + 0.10 * gross + staub * 0.25 + fleck * 0.2;
		kipp += steigung(p * 150.0) * 0.02 * nah;
	} else {
		// --- Kühlbox, Tank: glatter Kunststoff mit Griffspuren
		float griff = smoothstep(0.45, 0.8, wolke(p * 9.0 + 2.0)) * schmutz;
		c = mix(c, c * lin(vec3(0.80, 0.76, 0.68)), griff * 0.6);
		c *= mix(0.80, 1.0, smoothstep(0.0, 0.10, p.y));       // Schmutz vom Boden
		rau = mix(0.34, 0.55, griff);
		kipp += steigung(p * 6.0) * 0.012 + steigung(p * 280.0) * narbung * 0.6 * nah;
		ao = mix(0.65, 1.0, smoothstep(0.0, 0.16, p.y));
	}

	rau = mix(rau, 0.14, storm * 0.7);
	c *= mix(1.0, 0.8, storm);
	kipp -= n * dot(kipp, n);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(n - kipp), 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = clamp(rau, 0.08, 1.0);
	SPECULAR = 0.45;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
}
