shader_type spatial;
// SUP umgefärbt (SupStroke.material): Bild der Leih-SUPs (sup_Sup.jpg), helle Flächen bekommen die Farbe grund, die türkisen Streifen
// die Farbe streifen; Schwarz, Grau und die Kleinteile (Paddel, Leinen, unterste Zeile des Bilds) bleiben.

uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 grund : source_color = vec3(1.0);
uniform vec3 streifen : source_color = vec3(0.3, 0.7, 0.6);

void fragment() {
	vec3 c = texture(bild, UV).rgb;
	float hell = min(c.r, min(c.g, c.b));
	float bunt = smoothstep(0.12, 0.30, c.g - c.r);                       // nur die Streifen sind türkis
	float weiss = smoothstep(0.22, 0.45, hell) * (1.0 - bunt);
	float brett = 1.0 - step(0.9167, UV.y);                               // 1408/1536: darunter Kleinteile (eigene Felder, kein Übergang)
	vec3 neu = mix(c, c * grund * 1.15, weiss);
	neu = mix(neu, streifen * clamp(c.g / 0.62, 0.0, 1.2), bunt);
	ALBEDO = mix(c, neu, brett);
	ROUGHNESS = 0.5;
	SPECULAR = 0.5;
}
