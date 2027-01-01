// Bunte Zuckerstreusel (Szenario „Schoko-See“): kleine Stäbchen, je Zelle höchstens eines, beliebig gedreht.

float naschi_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 naschi_farbe(float r) {
	r *= 6.0;
	if (r < 1.0) { return vec3(0.85, 0.045, 0.1); }
	if (r < 2.0) { return vec3(0.95, 0.5, 0.03); }
	if (r < 3.0) { return vec3(0.1, 0.55, 0.16); }
	if (r < 4.0) { return vec3(0.06, 0.32, 0.8); }
	if (r < 5.0) { return vec3(0.88, 0.2, 0.52); }
	return vec3(0.95, 0.93, 0.88);
}

// p in m, zelle = Abstand (m), menge = Anteil belegter Zellen, px = m je Bildpunkt; rgb = Farbe, a = Deckung
vec4 streusel(vec2 p, float zelle, float menge, float px) {
	vec2 c = floor(p / zelle);
	float r = naschi_hash(c);
	if (r > menge || px > zelle * 0.2) {
		return vec4(0.0);
	}
	float w = naschi_hash(c + 17.0) * 6.283;
	vec2 m = (c + 0.36 + 0.28 * vec2(naschi_hash(c + 31.0), naschi_hash(c + 47.0))) * zelle;
	vec2 q = p - m;
	q = vec2(q.x * cos(w) + q.y * sin(w), q.y * cos(w) - q.x * sin(w));
	float dick = zelle * 0.075;
	float d = length(vec2(max(abs(q.x) - zelle * 0.2, 0.0), q.y)) - dick;
	float a = 1.0 - smoothstep(-px * 0.7, px * 0.7, d);
	float licht = 0.75 + 0.4 * clamp(-d / dick, 0.0, 1.0);          // gewölbt
	return vec4(naschi_farbe(naschi_hash(c + 71.0)) * licht, a * (1.0 - smoothstep(zelle * 0.08, zelle * 0.2, px)));
}
