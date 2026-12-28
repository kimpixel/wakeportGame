// Regentropfen auf Wasser und Pfützen: je Zelle ein Ring, der aufgeht und verschwindet (xy = Neigung, z = Helligkeit)
vec3 rain_rings(vec2 p, float t) {
	vec3 sum = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 g = p * (k == 0 ? 1.9 : 3.1) + float(k) * 13.7;
		vec2 c = floor(g);
		float r1 = fract(sin(dot(mod(c, 289.0), vec2(12.9898, 78.233))) * 43758.5453);
		float cyc = t * (1.5 + r1) + r1 * 9.0;
		float age = fract(cyc);
		float r2 = fract(r1 * 57.31 + floor(cyc) * 0.618);
		vec2 rel = fract(g) - vec2(0.3 + 0.4 * r2, 0.3 + 0.4 * fract(r2 * 7.7));
		float r = length(rel);
		float d = (r - age * 0.3) / 0.045;
		float ring = exp(-d * d) * (1.0 - age) * smoothstep(0.0, 0.1, age);
		sum.xy += rel / max(r, 0.02) * d * ring;
		sum.z += ring * 0.5 + exp(-r * r * 500.0) * smoothstep(0.12, 0.0, age);
	}
	return sum;
}
