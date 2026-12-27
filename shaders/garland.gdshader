shader_type spatial;
render_mode cull_disabled;
// Wimpel- und Lichterketten im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): die Schnur schwingt um
// die gerade Linie zwischen ihren Haken (dort bleibt sie fest), Wimpel flattern zusätzlich um ihre Oberkante.
// CUSTOM0 = Punkt auf der Linie zwischen den Enden (Welt), wie tief im Wimpel (m, 0 = Schnur/Birne)
// CUSTOM1 = Richtung der Kette (Welt); aus BeachProps._build_garlands

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform sampler2D bild : source_color, filter_linear_mipmap;
uniform bool mit_bild = false;
uniform vec4 farbe : source_color = vec4(1.0);
uniform vec3 leuchten : source_color = vec3(0.0);
uniform float kraft = 1.0;         // heller in der Dämmerung (Weather._apply_lamps)
uniform float rau = 0.85;

void vertex() {
	float speed = length(wind_now.xy);
	float power = smoothstep(0.2, 15.0, speed);
	vec3 axis = CUSTOM1.xyz;
	vec3 side = normalize(cross(axis, vec3(0.0, 1.0, 0.0)));
	// Wind quer zur Kette hebt sie an, längs dazu schaukelt sie nur
	float cross_wind = dot(vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01), side);
	float run = dot(CUSTOM0.xyz, axis);
	float ph = wind_now.z * 0.8 + dot(CUSTOM0.xyz, side) * 1.7;
	float a = cross_wind * power * 0.9 + (0.03 + power * 0.45) * (sin(ph + run * 1.3) + 0.4 * sin(ph * 2.1 - run * 2.9));
	float down = CUSTOM0.w;
	vec3 h = VERTEX - CUSTOM0.xyz;
	h.y += down;                                   // erst die Schnur bzw. die Oberkante des Wimpels ...
	float s = sin(a);
	float c = cos(a);
	float hs = dot(h, side);
	vec3 q = h - side * hs - vec3(0.0, h.y, 0.0) + side * (hs * c - h.y * s) + vec3(0.0, h.y * c + hs * s, 0.0);
	if (down > 0.0) {                              // ... dann der Wimpel darunter
		float b = a + (0.04 + power * 0.75) * sin(wind_now.z * 1.7 + run * 7.0) + power * 0.35 * sin(wind_now.z * 2.9 - run * 11.0);
		q += side * sin(b) * down - vec3(0.0, cos(b) * down, 0.0);
		NORMAL = normalize(side * cos(b) + vec3(0.0, sin(b), 0.0)) * (dot(NORMAL, side) < 0.0 ? -1.0 : 1.0);
	}
	VERTEX = CUSTOM0.xyz + q;
}

void fragment() {
	ALBEDO = mit_bild ? texture(bild, UV).rgb : farbe.rgb;
	EMISSION = leuchten * kraft * mix(vec3(1.0), vec3(1.0, 0.68, 0.34), clamp((kraft - 1.0) / 6.0, 0.0, 1.0));   // hell und trotzdem warm
	ROUGHNESS = rau;
}
