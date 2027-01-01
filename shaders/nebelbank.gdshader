shader_type spatial;
// Morgendampf auf dem See im Demo-Bild (DemoLook, Early Bird), nach einem Foto des Nutzers: eine flache Lage dicht über dem Wasser aus
// feinen, ausgefransten Fetzen, keine Wolkenballen. Von oben sieht man zwischen ihnen das Wasser, flach geschaut und in der Ferne wird
// eine geschlossene Decke daraus, gegen die Sonne golden. Je Bildpunkt geht der Blickstrahl in Schritten durch die Lage.
// Ersetzt dort mist.gdshader.
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler3D rauschen : repeat_enable, filter_linear;
uniform float dichte = 0.55;      // 1/m mitten in einem Fetzen
uniform float hoehe = 1.1;        // m: so hoch steigt er im Mittel
uniform float schwaden = 0.9;     // 0 = gleichmäßig, 1 = nur Fetzen mit freiem Wasser dazwischen
uniform vec3 sonne_farbe = vec3(1.0, 0.8, 0.55);
uniform vec3 himmel_farbe = vec3(0.6, 0.7, 0.82);
uniform vec3 zur_sonne = vec3(0.0, 0.4, -0.9);
uniform vec2 zug = vec2(0.0);     // m: Weg mit dem Wind
uniform float zeit = 0.0;
uniform int schritte = 72;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.999, 1.0);
}

float rausch(vec3 p) {
	return textureLod(rauschen, p, 0.0).r;
}

// Dampf an einer Stelle (h = Höhe über dem Wasser). Fern verschwimmen die feinen Formen zum Mittelwert, sonst flimmert es.
float dampf(vec3 p, float weite) {
	float h = max(p.y, 0.0);
	vec3 q = vec3(p.x - zug.x, p.y, p.z - zug.y);
	q.xz -= vec2(0.9, 0.35) * h * 0.55;                                 // oben bleibt er hinter dem Wind zurück: Fahnen statt Ballen
	float gross = rausch(q * vec3(0.0085, 0.0, 0.0125) + vec3(0.3, zeit * 0.004, 0.0));     // Felder von 30 – 60 m, dichter und dünner
	float kuppe = rausch(vec3(q.x * 0.03, zeit * 0.006, q.z * 0.042) + 0.6);                 // einzelne Schwaden steigen höher
	float steig = hoehe * (0.3 + 0.9 * smoothstep(0.38, 0.68, gross) + 1.3 * smoothstep(0.5, 0.75, kuppe));
	float y = h / steig;
	if (y > 3.0) {
		return 0.0;
	}
	// Verwirbeln, dann zwei Lagen Fetzen: quer zum Wind gezogen, nach oben ausgedünnt
	vec3 wirbel = vec3(rausch(q * 0.05 + vec3(0.0, -zeit * 0.01, 0.0)), 0.0, rausch(q * 0.05 + vec3(0.5, -zeit * 0.01, 0.37))) - vec3(0.5, 0.0, 0.5);
	vec3 r = q + wirbel * 5.0;
	r.y -= zeit * 0.16;
	float nah = 1.0 - smoothstep(25.0, 110.0, weite);
	float n = rausch(vec3(r.x * 0.045 + r.z * 0.02, r.y * 0.10, r.z * 0.085 - r.x * 0.012)) * 0.62;
	n += mix(0.5, rausch(vec3(r.x * 0.15 - r.z * 0.05, r.y * 0.33, r.z * 0.24 + r.x * 0.05)), max(nah, 0.25)) * 0.30;
	if (weite < 45.0) {
		n += (rausch(vec3(r.x * 0.42, r.y * 0.8, r.z * 0.66)) - 0.5) * 0.16 * (1.0 - smoothstep(18.0, 45.0, weite));
	}
	n += 0.04;
	float fetzen = smoothstep(0.40 + 0.09 * y, 0.72 + 0.05 * y, n + (gross - 0.5) * 0.25);
	return dichte * mix(0.22, 0.03 + fetzen, schwaden) * exp(-y * 1.1);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vp.xyz /= vp.w;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = (INV_VIEW_MATRIX * vec4(vp.xyz, 1.0)).xyz - cam;
	float len = min(length(dir), 900.0);
	dir = normalize(dir);
	if (dir.y < -1e-4 && cam.y > 0.0) {
		len = min(len, -cam.y / dir.y);          // Wasseroberfläche (steht nicht im Tiefenpuffer)
	}
	// nur durch die Schicht gehen, in der Nebel liegt
	float decke_y = hoehe * 5.0;
	float von = 0.0;
	if (cam.y > decke_y) {
		von = dir.y < -1e-4 ? (cam.y - decke_y) / -dir.y : 1e6;
	} else if (dir.y > 1e-4) {
		len = min(len, (decke_y - cam.y) / dir.y);
	}
	if (von >= len) {
		discard;
	}
	vec3 sd = normalize(zur_sonne);
	float toward = max(dot(dir, sd), 0.0);
	float schein = 0.2 + 1.0 * pow(toward, 2.5) + 1.8 * pow(toward, 14.0);     // Gegenlicht: breit golden, nah an der Sonne grell
	float wuerfel = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// Schritte nahe der Kamera klein; von oben gleichmäßig durch die Lage
	float krumm = cam.y > decke_y ? 0.7 : 0.06;
	float durch = 1.0;
	vec3 licht = vec3(0.0);
	float vor = 0.0;
	for (int i = 0; i < schritte; i++) {
		float u = (float(i) + wuerfel) / float(schritte);
		float s = (len - von) * u * (krumm + (1.0 - krumm) * u);
		float ds = s - vor;
		vor = s;
		vec3 p = cam + dir * (von + s);
		float d = dampf(p, von + s);
		if (d < 1e-4) {
			continue;
		}
		// Dampf ist dünn: kaum eigener Schatten, sonst sieht er aus wie Wolken
		vec3 l = sonne_farbe * schein * exp(-d * 0.8) + himmel_farbe * (1.0 - 0.45 * toward * toward);
		float weg = exp(-d * ds);
		licht += l * durch * (1.0 - weg);
		durch *= weg;
		if (durch < 0.02) {
			break;
		}
	}
	ALBEDO = licht;
	ALPHA = 1.0 - durch;
}
