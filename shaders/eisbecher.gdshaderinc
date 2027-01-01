// Szenario „Schoko-See“: statt des Vogelsbergs steht ein riesiger Eisbecher hinter dem Wald (sky.gdshader): drei Kugeln Eis mit
// Schokosoße und Streuseln, Sahnehaube, Kirsche und Waffelröllchen. Gerechnet in Winkeln (Bogenmaß), Licht von der echten Sonne.
#include "res://shaders/streusel.gdshaderinc"

// c = Mitte, r = Radius, sosse = ab dieser Höhe der Kugel (-1..1) Schokolade (2 = keine), rau = Körnung der Oberfläche
void eiskugel(vec2 p, vec2 c, float r, vec3 farbe, float sosse, float rau, float nr, vec3 licht, inout vec3 col, inout float deckt) {
	vec2 q = (p - c) / r;
	float rr = length(q);
	float rand = 1.0 + rau * 0.22 * (n2(q * 3.5 + nr * 7.0) - 0.5);
	float m = smoothstep(0.0, 0.0022 / r, rand - rr);
	if (m <= 0.0) {
		return;
	}
	vec3 n = vec3(q / rand, sqrt(max(1.0 - rr * rr / (rand * rand), 0.0)));
	vec2 uv = q * (1.0 + 0.4 * (1.0 - n.z));                     // am Rand dichter: wirkt rund
	float korn = fbm(uv * 6.0 + nr * 3.0) - 0.5;
	float korn2 = fbm(uv * 6.0 + nr * 3.0 + vec2(0.12, 0.12)) - 0.5;
	float nass = 0.15;
	vec3 f = farbe * (1.0 + 0.5 * korn * rau);
	float kante = sosse + 0.5 * (n2(vec2(uv.x * 3.6, nr)) - 0.5) + 0.25 * (n2(vec2(uv.x * 9.0, nr + 5.0)) - 0.5);
	float s = smoothstep(kante - 0.025, kante + 0.025, q.y + 0.25 * n.z);
	f = mix(f * mix(1.0, 0.7, smoothstep(0.12, 0.0, kante - q.y - 0.25 * n.z)), vec3(0.12, 0.045, 0.018), s);
	nass = mix(nass, 1.0, s);
	n = normalize(n + vec3(1.0, 1.0, 0.0) * (korn - korn2) * 2.2 * rau * (1.0 - s));
	if (s > 0.5) {
		vec4 st = streusel(uv * 0.5, 0.06, 0.45, 0.0006 / r);
		f = mix(f, st.rgb, st.a);
	}
	float l = dot(n, licht);
	float hell = 0.5 + 0.18 * n.y + 0.62 * smoothstep(-0.25, 1.0, l);
	float glanz = pow(max(dot(normalize(licht + vec3(0.0, 0.0, 1.0)), n), 0.0), 60.0) * nass;
	col = mix(col, f * hell + vec3(1.0, 0.93, 0.85) * glanz * 0.55, m);
	deckt = max(deckt, m);
}

void waffelrolle(vec2 p, vec2 a, vec2 b, float r, vec3 licht, inout vec3 col, inout float deckt) {
	vec2 ab = b - a;
	float weg = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	vec2 q = p - a - ab * weg;
	float x = dot(q, normalize(vec2(ab.y, -ab.x))) / r;
	float m = smoothstep(0.0, 0.0022 / r, 1.0 - length(q) / r) * step(weg, 0.999);
	float streif = smoothstep(0.3, 0.45, abs(fract(weg * 7.0 + x * 0.35) - 0.5));
	vec3 f = mix(vec3(0.8, 0.5, 0.22), vec3(0.4, 0.17, 0.055), streif);
	float hell = 0.5 + 0.6 * smoothstep(-0.4, 1.0, dot(vec3(x, 0.0, sqrt(max(1.0 - x * x, 0.0))), licht));
	col = mix(col, f * hell, m);
	deckt = max(deckt, m);
}

vec3 eisbecher(vec3 d, vec3 col, vec3 hor, vec3 sonne, vec2 v) {
	vec2 e = normalize(d.xz + vec2(1e-4));
	vec2 p = vec2(atan(e.x * v.y - e.y * v.x, dot(e, v)), asin(clamp(d.y, -1.0, 1.0)));
	if (abs(p.x) > 0.5 || p.y > 0.62) {
		return col;
	}
	vec3 licht = normalize(vec3(dot(sonne.xz, vec2(v.y, -v.x)), sonne.y, -dot(sonne.xz, v)));
	vec3 b = col;
	float deckt = 0.0;
	waffelrolle(p, vec2(0.05, 0.2), vec2(0.215, 0.5), 0.02, licht, b, deckt);
	waffelrolle(p, vec2(0.08, 0.18), vec2(0.285, 0.445), 0.02, licht, b, deckt);
	eiskugel(p, vec2(-0.185, 0.085), 0.165, vec3(0.95, 0.42, 0.52), 0.62, 1.0, 1.0, licht, b, deckt);        // Erdbeere
	eiskugel(p, vec2(0.19, 0.08), 0.165, vec3(0.5, 0.86, 0.68), 0.66, 1.0, 2.0, licht, b, deckt);            // Pfefferminz
	eiskugel(p, vec2(0.0, 0.185), 0.168, vec3(1.0, 0.87, 0.6), 0.3, 1.0, 3.0, licht, b, deckt);              // Vanille
	vec3 sahne = vec3(1.0, 0.95, 0.89);
	eiskugel(p, vec2(-0.03, 0.345), 0.05, sahne, 2.0, 0.35, 4.0, licht, b, deckt);
	eiskugel(p, vec2(0.035, 0.35), 0.052, sahne, 2.0, 0.35, 5.0, licht, b, deckt);
	eiskugel(p, vec2(0.0, 0.385), 0.043, sahne, 2.0, 0.35, 6.0, licht, b, deckt);
	eiskugel(p, vec2(0.004, 0.418), 0.028, sahne, 2.0, 0.35, 7.0, licht, b, deckt);
	float stiel = abs(p.x - 0.008 - (p.y - 0.46) * (p.y - 0.46) * 9.0);
	b = mix(b, vec3(0.2, 0.32, 0.08), smoothstep(0.0035, 0.0015, stiel) * step(0.45, p.y) * step(p.y, 0.53));
	eiskugel(p, vec2(0.006, 0.45), 0.027, vec3(0.8, 0.02, 0.05), 2.0, 0.0, 8.0, licht, b, deckt);            // Kirsche
	vec3 hl = normalize(licht + vec3(0.0, 0.0, 1.0));
	vec2 q = (p - vec2(0.006, 0.45)) / 0.027;
	b += vec3(1.0) * smoothstep(0.3, 0.1, length(q - hl.xy)) * 0.6;
	return mix(b, hor, mix(0.24, 0.06, smoothstep(0.0, 0.3, p.y)) * deckt);                       // etwas Dunst: er steht weit weg
}
