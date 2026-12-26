shader_type spatial;
// Helmschale (assets/characters/helmet.glb, Ursprung = Kopf-Knochen; +X links vom Fahrer, +Y oben, +Z vorne).
// Designs ohne Textur aus der Lage am Helm gerechnet (Helmet.DESIGNS), darum keine Nähte und überall scharf.

uniform vec3 center = vec3(0.0, 0.055, 0.008);
uniform vec3 radii = vec3(0.108, 0.127, 0.138);
// 0 einfarbig, 1 geteilt links/rechts, 2 Rennstreifen, 3 geviertelt mit Motiv (motif), 4 Wellen, 5 Camouflage, 6 Farbkleckse, 7 Höhenlinien
uniform int pattern = 0;
uniform vec3 color_a : source_color = vec3(0.05);
uniform vec3 color_b : source_color = vec3(0.5);
uniform vec3 color_c : source_color = vec3(0.9);
uniform vec3 color_d : source_color = vec3(0.9);
uniform float metal = 0.0;
uniform sampler2D motif : source_color, filter_linear_mipmap_anisotropic, repeat_disable;     // helm_hecht.svg
uniform float gloss = 0.42;      // Rauheit

varying vec3 lp;

void vertex() {
	lp = VERTEX - center;
}

float hash(vec3 p) {             // ohne sin (am Handy sonst grob)
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float edge(float d) {            // 1 bei d > 0, Kante genau ein Bildpunkt weich
	float w = max(fwidth(d), 1e-5);
	return clamp(d / w + 0.5, 0.0, 1.0);
}

void fragment() {
	vec3 col = color_a;
	float h = lp.y / radii.y;    // Höhe: 0 Schläfe, 1 Scheitel
	if (pattern == 1) {
		// links/rechts, dazwischen eine dünne dunkle Linie
		col = mix(color_b, color_a, edge(lp.x));
		col = mix(color_c, col, edge(abs(lp.x) - 0.0025));
	} else if (pattern == 2) {
		// breiter Streifen neben der Mitte, schmaler daneben
		col = mix(col, color_b, edge(0.013 - abs(lp.x - 0.012)));
		col = mix(col, color_c, edge(0.0045 - abs(lp.x + 0.012)));
	} else if (pattern == 3) {
		// Viertel über Kreuz, auf beiden Seiten das Motiv (Kopf nach vorne), vorne und hinten der Schriftzug.
		// Bogenlängen statt gerader Projektion, damit nichts verzerrt.
		col = mix(color_b, color_a, edge(lp.x) * edge(lp.z) + edge(-lp.x) * edge(-lp.z));
		vec2 side = vec2(0.5 + lp.z / 0.215, 1.0 - atan(lp.y, abs(lp.x)) * 0.118 / 0.1075);
		float s = sign(lp.z);
		bool front = lp.z > 0.0;
		vec2 txt = vec2(0.5 + atan(lp.x * s, abs(lp.z)) * 0.125 / (front ? 0.150 : 0.180), 0.5 - (lp.y - (front ? 0.032 : -0.012)) / (front ? 0.0375 : 0.045));
		vec4 a = textureGrad(motif, side * vec2(1.0, 0.6667), dFdx(side) * vec2(1.0, 0.6667), dFdy(side) * vec2(1.0, 0.6667));
		vec4 b = textureGrad(motif, vec2(txt.x, (2.0 + txt.y) / 3.0), dFdx(txt) * vec2(1.0, 0.3333), dFdy(txt) * vec2(1.0, 0.3333));
		a.a *= step(0.0, side.x) * step(side.x, 1.0) * step(0.0, side.y) * step(side.y, 0.995);
		b.a *= step(0.0, txt.x) * step(txt.x, 1.0) * step(0.13, txt.y) * step(txt.y, 0.87);
		col = mix(col, a.rgb, a.a);
		col = mix(col, b.rgb, b.a);
		METALLIC = metal * (1.0 - max(a.a, b.a));
	} else if (pattern == 4) {
		// drei Wellen übereinander rund um den Helm
		float az = atan(lp.x, lp.z);
		col = mix(col, color_b, edge(0.52 + 0.09 * sin(az * 5.0 + 0.6) + 0.03 * sin(az * 11.0) - h));
		col = mix(col, color_c, edge(0.27 + 0.08 * sin(az * 6.0 + 2.2) + 0.03 * sin(az * 13.0 + 1.0) - h));
		col = mix(col, color_d, edge(0.03 + 0.07 * sin(az * 7.0 + 4.0) - h));
	} else if (pattern == 5) {
		vec3 q = lp * vec3(30.0, 42.0, 24.0);
		col = mix(col, color_b, edge(noise(q + 3.0) * 0.75 + noise(q * 2.3) * 0.25 - 0.53));
		col = mix(col, color_c, edge(noise(q + 19.0) * 0.75 + noise(q * 2.3 + 7.0) * 0.25 - 0.60));
		col = mix(col, color_d, edge(noise(q + 41.0) * 0.75 + noise(q * 2.3 + 13.0) * 0.25 - 0.66));
	} else if (pattern == 6) {
		// Farbkleckse: runde Tropfen in einem 3D-Raster, zwei Größen (Tropfen bleiben fast in ihrer Zelle, darum reichen 8 Nachbarn)
		float px = max(length(fwidth(lp)), 1e-5);
		float wob = 0.10 * noise(lp * 75.0);
		for (int k = 0; k < 2; k++) {
			float sc = k == 0 ? 17.0 : 42.0;
			vec3 q = lp * sc + (k == 0 ? 5.3 : 17.7);
			vec3 c = floor(q - 0.5);
			for (int i = 0; i < 8; i++) {
				vec3 g = c + vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2));
				float r = hash(g + 2.0);
				if (r < 0.45) {
					continue;
				}
				vec3 o = g + 0.3 + 0.4 * vec3(hash(g + 11.0), hash(g + 23.0), hash(g + 37.0));
				float s = 0.12 + (r - 0.45) * 0.45 + wob;
				vec3 ink = hash(g + 51.0) < 0.45 ? color_b : (hash(g + 67.0) < 0.6 ? color_c : color_d);
				col = mix(col, ink, clamp((s - distance(q, o)) / (px * sc) + 0.5, 0.0, 1.0));
			}
		}
	} else if (pattern == 7) {
		// Höhenlinien wie auf einer Karte, überall gleich dick (Meter), eine Höhe in der zweiten Farbe
		float v = (noise(lp * 20.0 + 9.0) * 0.8 + noise(lp * 41.0) * 0.2) * 9.0;
		float px = max(length(fwidth(lp)), 1e-5);
		float line = round(v);
		float d = abs(v - line) / max(length(vec2(dFdx(v), dFdy(v))), 1e-4);      // Bildpunkte bis zur Linie
		col = mix(col, line == 5.0 ? color_c : color_b, clamp(0.0009 / px - d + 0.5, 0.0, 1.0));
	}
	ALBEDO = col;
	ROUGHNESS = gloss;
}
