shader_type spatial;
// Körper im Szenario „Weltraum“ (WeltraumFx, TurnBuoys): art 0 = Kristall, 1 = schwebender Felsbrocken, 2 = Boje als roter Planet,
// 3 = Boje als Mond, 4 = Ring dazu, 5 = UFO. Farbe, Relief, Rauheit und Leuchten gerechnet, je Stück anders.
#include "res://shaders/feature_common.gdshaderinc"
#include "res://shaders/weltkraut.gdshaderinc"
uniform int art = 0;
uniform float radius = 1.0;
global uniform float feature_light;
varying vec3 lp;
varying vec3 ln;
varying flat float v_rnd;

float brocken(vec3 p, float r) {
	return 0.72 + 0.5 * noise(p * 1.3 + r * 20.0) + 0.16 * noise(p * 3.7 + r * 9.0);
}

void vertex() {
	v_rnd = fract(float(INSTANCE_ID) * 0.61803 + 0.17);
	lp = VERTEX;
	ln = NORMAL;
	if (art == 1) {
		// unrunder Brocken, dreht sich langsam und schwebt auf und ab
		vec3 d = normalize(VERTEX);
		vec3 a = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 b = cross(d, a);
		const float EPS = 0.08;
		vec3 v0 = d * brocken(d, v_rnd);
		vec3 da = normalize(d + a * EPS);
		vec3 db = normalize(d + b * EPS);
		vec3 m = normalize(cross(da * brocken(da, v_rnd) - v0, db * brocken(db, v_rnd) - v0));
		m *= sign(dot(m, d));
		lp = v0;
		ln = m;
		float w = TIME * (0.03 + 0.05 * v_rnd) * (v_rnd > 0.5 ? 1.0 : -1.0) + v_rnd * 30.0;
		mat3 dreh = mat3(vec3(cos(w), 0.0, sin(w)), vec3(0.0, 1.0, 0.0), vec3(-sin(w), 0.0, cos(w)));
		VERTEX = dreh * v0 + vec3(0.0, 0.22 * sin(TIME * 0.35 + v_rnd * 40.0), 0.0);
		NORMAL = dreh * m;
	}
}

void fragment() {
	float px = max(length(dFdx(lp)), length(dFdy(lp)));
	float nah = 1.0 - smoothstep(0.01, 0.05, px);
	vec3 c = vec3(0.5);
	vec3 rel = vec3(0.0);
	float rau = 0.8;
	float met = 0.0;
	vec3 licht = vec3(0.0);
	if (art == 0) {
		vec3 f = weltlicht(v_rnd);
		float h = clamp(lp.y / 1.6, 0.0, 1.0);
		float adern = noise(lp * vec3(9.0, 2.5, 9.0) + v_rnd * 20.0);
		float rand = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		c = f * 0.25 + 0.03;
		licht = f * (0.1 + 0.5 * h * h + 0.45 * rand + 0.35 * smoothstep(0.62, 0.8, adern)) * (0.85 + 0.15 * sin(TIME * 0.7 + v_rnd * 30.0));
		rel = (vec3(noise(lp * 14.0), noise(lp * 14.0 + 7.0), noise(lp * 14.0 + 19.0)) - 0.5) * 0.25 * nah;
		rau = 0.12;
	} else if (art == 1) {
		float g = fbm(lp * 2.3 + v_rnd * 11.0);
		c = mix(vec3(0.13, 0.12, 0.13), vec3(0.4, 0.36, 0.35), g) * (0.75 + 0.5 * noise(lp * 13.0));
		rel = (vec3(noise(lp * 8.0), noise(lp * 8.0 + 7.0), noise(lp * 8.0 + 19.0)) - 0.5) * 0.9 * (1.0 - smoothstep(0.03, 0.12, px));
		float ader = abs(noise(lp * 2.6 + v_rnd * 50.0) - 0.5);
		licht = weltlicht(v_rnd) * (1.0 - smoothstep(0.0, 0.022, ader)) * 0.8 * step(0.45, v_rnd);
	} else if (art == 2) {
		vec3 k = lp / radius;
		float lage = k.y + (fbm(k * vec3(3.0, 7.0, 3.0)) - 0.5) * 0.25;
		float band = noise(vec3(lage * 7.0, 2.0, 1.0));
		c = mix(vec3(0.62, 0.02, 0.02), vec3(1.0, 0.24, 0.07), smoothstep(0.3, 0.7, band));
		licht = c * 0.45;
		rau = 0.35;
	} else if (art == 3) {
		vec3 k = lp / radius;
		float g = fbm(k * 2.8);
		c = vec3(0.86, 0.86, 0.9) * mix(0.62, 1.05, smoothstep(0.3, 0.6, g));
		rel = (vec3(noise(k * 5.0), noise(k * 5.0 + 7.0), noise(k * 5.0 + 19.0)) - 0.5) * 0.8 * nah;
		licht = vec3(0.3, 0.38, 0.55) * 0.28;
	} else if (art == 4) {
		float r = length(lp.xz) / radius;
		c = mix(vec3(0.9, 0.6, 0.35), vec3(1.0, 0.9, 0.7), noise(vec3(r * 26.0, 1.0, 1.0)));
		licht = c * 0.3;
		rau = 0.5;
	} else {
		// UFO: Metallhaut mit Fugen, oben Glaskuppel, rundum laufen Lichter
		float r = length(lp.xz) / radius;
		float w = atan(lp.z, lp.x) / TAU;
		float fw = abs(fract(w * 24.0) - 0.5);
		float naht = smoothstep(0.47, 0.49, fw) + (1.0 - smoothstep(0.0, 0.02, abs(fract(r * 5.0) - 0.5) - 0.0));
		c = vec3(0.55, 0.57, 0.62) * (0.85 + 0.2 * noise(vec3(floor(w * 24.0), floor(r * 5.0), 1.0))) * (1.0 - 0.5 * clamp(naht, 0.0, 1.0));
		rau = 0.28;
		met = 0.6;
		if (r < 0.34 && lp.y > 0.0) {
			c = vec3(0.05, 0.16, 0.14);
			licht = vec3(0.1, 0.9, 0.6) * (0.25 + 0.6 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
			rau = 0.08;
			met = 0.0;
		}
		float lampe = length(vec2((fract(w * 16.0) - 0.5) * r * TAU / 16.0, lp.y / radius)) ;
		float lauf = 0.5 + 0.5 * cos((floor(w * 16.0) / 16.0 - TIME * 0.35) * TAU * 2.0);
		licht += mix(vec3(1.0, 0.25, 0.7), vec3(0.2, 0.8, 1.0), step(0.5, fract(floor(w * 16.0) * 0.5))) * (1.0 - smoothstep(0.03, 0.06, lampe)) * step(0.85, r) * (0.4 + 2.2 * lauf);
		if (lp.y < 0.0) {
			licht += vec3(0.25, 0.75, 1.0) * (1.0 - smoothstep(0.1, 0.34, r)) * 2.2;
		}
	}
	ALBEDO = c * feature_light;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(rel, 0.0)).xyz);
	ROUGHNESS = rau;
	METALLIC = met;
	SPECULAR = 0.5 * feature_light;
	EMISSION = licht;
}
