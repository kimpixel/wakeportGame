shader_type spatial;
// Sturmböen im Gewitter (Weather._apply_gusts, nur Desktop): der Wind reißt Gischt vom See und jagt sie in Fahnen übers Wasser. Räumlich
// gerechnet wie der Morgendampf (nebelbank.gdshader): je Bildpunkt geht der Blickstrahl in Schritten durch eine flache Lage über dem Wasser.
// Die Böen selbst sind dasselbe Muster wie die Schaumstreifen auf dem See (water.gdshaderinc „Sturmwehen“, sim_time): Gischt steht immer
// über dem Wasser, das gerade aufgerissen wird.
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler3D rauschen : repeat_enable, filter_linear;
uniform sampler2D boen_bild : repeat_enable, filter_linear_mipmap;      // foam_noise des Sees
uniform float dichte = 0.2;       // 1/m mitten in einer Fahne
uniform float hoehe = 1.0;        // m: so hoch steigt die Gischt
uniform float zeit = 0.0;         // sim_time des Sees
uniform float weg = 0.0;          // m: Weg der Fahnen mit dem Wind
uniform vec2 wind = vec2(0.92, 0.39);
uniform vec3 farbe = vec3(0.5, 0.56, 0.6);
uniform vec3 blitz = vec3(0.0);   // Licht des Blitzes
uniform vec3 blitz_dir = vec3(0.0, 1.0, 0.0);
uniform int schritte = 32;
const float WEIT = 260.0;         // m: dahinter übernimmt der Dunst
const float DECKE = 5.0;          // × hoehe: darüber ist keine Gischt mehr. Nicht senken: unter Augenhöhe endet sie am Horizont schnurgerade

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.999, 1.0);
}

float rausch(vec3 p) {
	return textureLod(rauschen, p, 0.0).r;
}

// Stärke der Böe an einer Stelle (a längs, c quer zum Wind)
float boe(vec2 w) {
	return smoothstep(0.46, 0.72, textureLod(boen_bild, vec2(w.x * 0.006 - zeit * 0.055, w.y * 0.016), 0.0).r);
}

// x = Dichte, y = Höhe in der Fahne 0..1 (oben heller)
vec2 gischt(vec3 p, float weite) {
	float h = max(p.y, 0.0);
	vec2 w = vec2(dot(p.xz, wind), dot(p.xz, vec2(-wind.y, wind.x)));
	w.x -= h * 1.6;                                   // oben ist der Wind schneller: die Fahnen kippen nach vorn
	float b = boe(w);
	if (b < 0.01) {
		return vec2(0.0);
	}
	float front = clamp((b - boe(w + vec2(7.0, 0.0))) * 1.6, 0.0, 1.0);      // vorderer Rand der Böe: dort türmt sie sich auf
	float steig = hoehe * (0.25 + 0.6 * b + 1.1 * front);
	float y = h / steig;
	if (y > 3.0) {
		return vec2(0.0);
	}
	float fern = smoothstep(50.0, 170.0, weite);      // dort zu fein für die Schritte (man sähe ihr Raster): nur noch der Mittelwert
	float faden = 0.3;
	if (fern < 1.0) {
		// Lange Strähnen längs zum Wind, jede Lage mit eigenem Tempo: dadurch reißen sie auf
		float a = w.x - weg;
		float schlag = (rausch(vec3(a * 0.02, 0.2, w.y * 0.03)) - 0.5) * 5.0;       // sie schlängeln sich
		float c = w.y + schlag;
		float n = rausch(vec3(a * 0.022, h * 0.30, c * 0.13)) * 0.6;
		float nah = 1.0 - smoothstep(30.0, 110.0, weite);
		n += (nah > 0.0 ? mix(0.5, rausch(vec3((a - weg * 0.25) * 0.07 + 0.4, h * 0.7, c * 0.37)), nah) : 0.5) * 0.32;
		if (weite < 40.0) {
			n += (rausch(vec3((a - weg * 0.4) * 0.21, h * 1.5 + 0.3, c * 0.95)) - 0.5) * 0.22 * (1.0 - smoothstep(15.0, 40.0, weite));
		}
		faden = smoothstep(0.42 + 0.06 * y, 0.66 + 0.05 * y, n + 0.06 * b + 0.05 * front);
		faden = mix(faden, 0.3, fern);
	}
	return vec2(dichte * b * (0.05 + faden * (1.0 + front)) * exp(-y * 1.2) * (1.0 - smoothstep(0.6, 1.0, h / (hoehe * DECKE))), min(y, 1.0));
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vp.xyz /= vp.w;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = (INV_VIEW_MATRIX * vec4(vp.xyz, 1.0)).xyz - cam;
	float len = min(length(dir), WEIT);
	dir = normalize(dir);
	if (cam.y < 0.0) {
		discard;                                 // unter Wasser
	}
	bool runter = dir.y < -1e-4;
	if (runter) {
		len = min(len, -cam.y / dir.y);          // Wasseroberfläche (steht nicht im Tiefenpuffer)
	}
	float decke_y = hoehe * DECKE;
	float von = 0.0;
	if (cam.y > decke_y) {
		von = dir.y < -1e-4 ? (cam.y - decke_y) / -dir.y : 1e6;
	} else if (dir.y > 1e-4) {
		len = min(len, (decke_y - cam.y) / dir.y);
	}
	if (von >= len) {
		discard;
	}
	float wuerfel = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float krumm = cam.y > decke_y ? 0.7 : 0.06;
	float durch = 1.0;
	vec3 licht = vec3(0.0);
	float vor = 0.0;
	vec3 hell = farbe + blitz * (0.35 + 1.4 * pow(max(dot(dir, normalize(blitz_dir)), 0.0), 3.0));
	for (int i = 0; i < schritte; i++) {
		float u = (float(i) + wuerfel) / float(schritte);
		// Zum Wasser hinunter auch am Ende des Strahls fein: dort liegt die Gischt, grobe Schritte zeigten in der Ferne ihr Raster
		float s = (len - von) * (runter ? mix(u, u * u * (3.0 - 2.0 * u), 0.9) : u * (krumm + (1.0 - krumm) * u));
		float ds = s - vor;
		vor = s;
		float weite = von + s;
		vec2 g = gischt(cam + dir * weite, weite);
		float d = g.x * smoothstep(0.8, 5.0, weite) * (1.0 - smoothstep(WEIT * 0.6, WEIT, weite));   // nie als Wand direkt vor der Kamera
		if (d < 1e-4) {
			continue;
		}
		float rest = exp(-d * ds);
		licht += hell * mix(0.72, 1.12, g.y) * durch * (1.0 - rest);
		durch *= rest;
		if (durch < 0.03) {
			break;
		}
	}
	ALBEDO = licht;
	ALPHA = 1.0 - durch;
}
