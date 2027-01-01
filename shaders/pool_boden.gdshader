shader_type spatial;
// Becken des 6-Stair Pools im Demo-Bild (DemoLook): dieselbe blaue Farbe wie im Spiel, dazu unter Wasser tanzende Lichtlinien (Kaustik):
// die Wellen bündeln das Sonnenlicht wie Linsen. Sie hängen am Sonnenlicht, im Schatten und bei Wolken verschwinden sie von selbst.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 farbe : source_color = vec3(0.16, 0.42, 0.62);
uniform float kraft = 1.0;
uniform float spiegel = 1.1;             // m Höhe des Wasserspiegels
global uniform float feature_light;

varying vec3 wp;
varying float linien;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Lichtlinien: mehrmals verbogene Wellen, an den Umkehrstellen laufen sie zu hellen Linien zusammen
float kaustik(vec2 p, float t) {
	vec2 i = p;
	float c = 1.0;
	for (int n = 0; n < 5; n++) {
		float s = t * (1.0 - 3.5 / float(n + 1));
		i = p + vec2(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + s) / 0.005), p.y / (cos(i.y + s) / 0.005)));
	}
	c = 1.17 - pow(c / 5.0, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.0);
}

void fragment() {
	ALBEDO = farbe * feature_light;
	ROUGHNESS = 0.55;
	float unter = smoothstep(spiegel + 0.02, spiegel - 0.06, wp.y);
	// Wände: das Muster läuft mit der Höhe weiter, sonst zieht es sich zu Streifen
	vec2 p = wp.xz + vec2(wp.y * 0.8, wp.y * 0.6);
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float nah = 1.0 - smoothstep(0.08, 0.35, px);           // von weitem feiner als ein Bildpunkt: Mittelwert statt Flimmern
	float a = kaustik(mod(p * 2.4, TAU) - 250.0, TIME * 0.55);
	float b = kaustik(mod(p * 1.7 + 2.1, TAU) - 250.0, TIME * 0.42 + 9.0);
	linien = mix(0.18, min(a, b) * 1.3 + a * 0.25, nah) * unter * kraft;
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float mehr = LIGHT_IS_DIRECTIONAL ? 1.0 + linien * 3.2 : 1.0;
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * mehr / PI;
}
