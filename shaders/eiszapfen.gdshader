shader_type spatial;
// Eiszapfen an den Kanten der Features und dicke Schollen-Kanten (nur Optik, FeaturePart._build_icicles). Undurchsichtig, der Rand leuchtet
// heller als die Mitte, wie Licht in klarem Eis. Wächst mit dem Szenario (eis 0..1).
global uniform float eis;
global uniform float feature_light;
varying float v_y;
varying float v_rnd;

void vertex() {
	v_rnd = fract(float(INSTANCE_ID) * 0.61803);
	v_y = 0.5 - VERTEX.y;                              // 0 oben … 1 Spitze
	float knubbel = 1.0 + 0.16 * sin(v_y * (17.0 + 9.0 * v_rnd) + v_rnd * 20.0);
	VERTEX.xz *= knubbel;
	NORMAL = normalize(vec3(NORMAL.x, 0.0, NORMAL.z));       // Zapfen sind stark gestreckt: die Neigung des Kegels fällt nicht ins Gewicht
	VERTEX.xz *= eis;
	VERTEX.y = 0.5 - v_y * eis;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col = mix(vec3(0.13, 0.33, 0.4), vec3(0.7, 0.85, 0.92), pow(1.0 - facing, 1.3) * 0.9 + 0.12 * v_rnd);
	col = mix(col, vec3(0.7, 0.79, 0.88), 1.0 - smoothstep(0.0, 0.14, v_y));       // oben im Schnee der Kante
	ALBEDO = col * feature_light;
	ROUGHNESS = 0.07;
	SPECULAR = 0.8 * feature_light;
}
