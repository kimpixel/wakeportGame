shader_type spatial;
render_mode cull_disabled;
// Zeltplane im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): zwischen den Pfosten und Dachsparren
// drückt der Wind die Plane ein bzw. zieht sie heraus und lässt sie schlagen; am Gestänge bleibt sie fest.
// CUSTOM0 = Lage auf der Fläche (u entlang, v nach oben, m), Feldbreite zwischen zwei Pfosten (0 = fest), Höhe der Fläche
// CUSTOM1 = Richtung von u (Welt), Art: 0 Wand (unten lose), 1 Dach; aus BeachProps._build_tarp

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform vec4 farbe : source_color = vec4(0.93, 0.93, 0.92, 1.0);

// Auslenkung nach außen (m) an der Stelle p der Fläche; press = Winddruck (+ zieht heraus, - drückt hinein)
float bulge(vec2 p, vec2 field, float roof, float press, float power, float seed) {
	float across = abs(sin(PI * p.x / field.x));
	float h = clamp(p.y / field.y, 0.0, 1.0);
	float hold = roof > 0.5 ? sin(PI * h) : sqrt(max(1.0 - h * h, 0.0)) * mix(0.75, 1.0, smoothstep(0.0, 0.3, h));
	float ph = wind_now.z + seed + floor(p.x / field.x) * 1.9;
	float wave = sin(p.x * 3.2 - ph * 1.1 + p.y * 1.7) * 0.6 + sin(p.x * 6.5 - ph * 1.9 - p.y * 3.1) * 0.3
		+ sin(p.y * 4.5 + ph * 1.4) * 0.3;
	return hold * (across * (press * 0.34 + wave * 0.2 * power) + 0.012 * across);
}

varying float v_shade;

void vertex() {
	v_shade = 0.0;
	vec2 field = CUSTOM0.zw;
	if (field.x > 0.0) {
		float speed = length(wind_now.xy);
		vec3 dir = vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01);
		float power = smoothstep(0.5, 15.0, speed);
		float roof = CUSTOM1.w;
		vec3 n = NORMAL;
		vec3 tu = CUSTOM1.xyz;
		vec3 tv = normalize(cross(n, tu));
		tv *= tv.y < 0.0 ? -1.0 : 1.0;
		// Luv drückt die Wand hinein, Lee und Dach zieht der Sog heraus
		float press = power * (roof > 0.5 ? 0.45 + 0.5 * dot(n, dir) : dot(n, dir));
		float seed = dot(n, vec3(2.1, 0.7, 3.7));
		vec2 p = CUSTOM0.xy;
		float d = bulge(p, field, roof, press, power, seed);
		float du = bulge(p + vec2(0.06, 0.0), field, roof, press, power, seed) - bulge(p - vec2(0.06, 0.0), field, roof, press, power, seed);
		float dv = bulge(p + vec2(0.0, 0.06), field, roof, press, power, seed) - bulge(p - vec2(0.0, 0.06), field, roof, press, power, seed);
		VERTEX += n * d;
		v_shade = clamp(du / 0.12 * 0.55 - dv / 0.12 * 0.35, -0.45, 0.3);      // Falten auch im trüben Licht sichtbar
		NORMAL = normalize(n - tu * du / 0.12 - tv * dv / 0.12);
	}
}

void fragment() {
	ALBEDO = farbe.rgb * (1.0 + v_shade * (v_shade < 0.0 ? 1.0 : 0.4));
	ROUGHNESS = 0.7;
}
