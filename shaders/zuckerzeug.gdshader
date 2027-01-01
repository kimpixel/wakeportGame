shader_type spatial;
// Süßes am Ufer im Szenario „Schoko-See“ (SchokoFx): art 0 = Lutscher (Scheibe und Stiel), 1 = Donut, 2 = Marshmallow.
// Farbe, Relief und Rauheit gerechnet, je Stück anders.
#include "res://shaders/feature_common.gdshaderinc"
#include "res://shaders/streusel.gdshaderinc"
uniform int art = 0;
global uniform float feature_light;
varying vec3 lp;
varying flat float v_rnd;

void vertex() {
	v_rnd = fract(float(INSTANCE_ID) * 0.61803 + 0.17);
	lp = VERTEX;
}

vec3 bonbon(float r) {
	r *= 5.0;
	if (r < 1.0) { return vec3(0.86, 0.06, 0.16); }
	if (r < 2.0) { return vec3(0.95, 0.42, 0.05); }
	if (r < 3.0) { return vec3(0.12, 0.62, 0.35); }
	if (r < 4.0) { return vec3(0.1, 0.42, 0.85); }
	return vec3(0.6, 0.2, 0.72);
}

void fragment() {
	vec3 c;
	vec3 n = NORMAL;
	float rau = 0.15;
	float px = max(length(dFdx(lp)), length(dFdy(lp)));
	float nah = 1.0 - smoothstep(0.01, 0.05, px);
	if (art == 0) {
		vec2 q = lp.xy - vec2(0.0, 3.0);
		float r = length(q);
		if (r < 0.95) {
			float s = atan(q.y, q.x) / TAU * 3.0 + pow(r, 0.8) * 2.6;
			float w = clamp(3.0 * px / (TAU * max(r, 0.05)) + 2.6 * px, 0.004, 0.45);
			float f = abs(fract(s) - 0.5);
			c = mix(vec3(0.95, 0.92, 0.88), bonbon(v_rnd), smoothstep(0.25 - w, 0.25 + w, f));
			c *= 0.92 + 0.12 * noise(lp * 9.0);
			// Wülste der gedrehten Zuckerstränge
			vec2 hin = q / max(r, 0.05);
			n = normalize(n + (VIEW_MATRIX * MODEL_MATRIX * vec4(hin.x, hin.y, 0.0, 0.0)).xyz * sin(s * TAU * 2.0) * 0.25 * nah);
		} else {
			c = vec3(0.9, 0.87, 0.82) * (0.9 + 0.15 * noise(vec3(lp.x * 60.0, lp.y * 2.0, lp.z * 60.0)));
			rau = 0.8;
		}
	} else if (art == 1) {
		float w = atan(lp.z, lp.x);
		float kante = 0.02 + 0.045 * (noise(vec3(cos(w) * 3.0, sin(w) * 3.0, v_rnd * 20.0)) - 0.5) * 2.0;
		float guss = smoothstep(kante - 0.008 - px, kante + 0.008 + px, lp.y);
		vec3 teig = vec3(0.68, 0.37, 0.13) * (0.75 + 0.45 * fbm(lp * 7.0));
		teig = mix(teig, vec3(0.88, 0.66, 0.36), smoothstep(0.05, 0.0, abs(lp.y + 0.05)) * 0.6);        // heller Ring in der Mitte
		vec3 g = v_rnd < 0.4 ? vec3(0.93, 0.36, 0.52) : (v_rnd < 0.7 ? vec3(0.95, 0.9, 0.84) : vec3(0.45, 0.72, 0.92));
		vec4 st = streusel(lp.xz + v_rnd * 9.0, 0.13, 0.75, px);
		g = mix(g, st.rgb, st.a);
		c = mix(teig, g, guss);
		rau = mix(0.7, 0.18, guss);
		n = normalize(n + (VIEW_MATRIX * vec4(noise(lp * 24.0) - 0.5, 0.0, noise(lp * 24.0 + 9.0) - 0.5, 0.0)).xyz * 0.3 * (1.0 - guss) * nah);
	} else {
		c = mix(vec3(0.96, 0.93, 0.9), vec3(0.95, 0.68, 0.75), step(0.5, v_rnd));
		c *= 0.93 + 0.1 * noise(lp * 40.0);
		rau = 0.95;
		n = normalize(n + (VIEW_MATRIX * vec4(noise(lp * 9.0) - 0.5, noise(lp * 9.0 + 5.0) - 0.5, noise(lp * 9.0 + 11.0) - 0.5, 0.0)).xyz * 0.35 * nah);
	}
	ALBEDO = c * 0.9 * feature_light;
	NORMAL = n;
	ROUGHNESS = rau;
	SPECULAR = 0.4 * feature_light;
}
