// Zeltplane im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): zwischen den Pfosten und Dachsparren
// drückt der Wind die Plane ein bzw. zieht sie heraus und lässt sie schlagen; am Gestänge bleibt sie fest.
// CUSTOM0 = Lage auf der Fläche (u entlang, v nach oben, m), Feldbreite zwischen zwei Pfosten, Höhe der Fläche
// CUSTOM1 = Richtung von u (Welt), Art: 0 Wand (unten lose), 1 Dach, 2 Bogenkante über der Wand; aus BeachProps._build_tarp

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 dach = vec2(0.371, 0.928);        // Dachneigung: Höhe, Tiefe (Länge 1)

varying float v_shade;

// Auslenkung nach außen (m) an der Stelle p der Fläche; press = Winddruck (+ zieht heraus, - drückt hinein)
float bulge(vec2 p, vec2 field, float kind, float press, float power, float seed) {
	float across = abs(sin(PI * p.x / field.x));
	float h = clamp(p.y / field.y, 0.0, 1.0);
	bool roof = kind > 0.5 && kind < 1.5;
	float hold = roof ? sin(PI * h) : sqrt(max(1.0 - h * h, 0.0)) * mix(0.75, 1.0, smoothstep(0.0, 0.3, h));
	float ph = wind_now.z + seed + floor(p.x / field.x + 0.001) * 1.9;
	float wave = sin(p.x * 3.2 - ph * 1.1 + p.y * 1.7) * 0.6 + sin(p.x * 6.5 - ph * 1.9 - p.y * 3.1) * 0.3
		+ sin(p.y * 4.5 + ph * 1.4) * 0.3;
	float d = hold * (across * (press * 0.34 + wave * 0.2 * power) + 0.012 * across);
	if (kind > 1.5) {
		// hängt frei vor der Wand: weicht ihr aus und flattert
		float run = wind_now.z + seed;
		d = max(d, 0.0) + max(field.y + 0.02 - p.y, 0.0) * power * (0.35 + 0.3 * sin(p.x * 5.0 - run * 2.1) + 0.2 * sin(p.x * 11.0 + run * 3.3));
	}
	return d;
}

void vertex() {
	float speed = length(wind_now.xy);
	vec3 dir = vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01);
	float power = smoothstep(0.5, 15.0, speed);
	float kind = CUSTOM1.w;
	vec2 field = CUSTOM0.zw;
	vec3 tu = CUSTOM1.xyz;
	vec3 n = cross(tu, vec3(0.0, 1.0, 0.0));
	bool roof = kind > 0.5 && kind < 1.5;
	if (roof) {
		n = n * dach.x + vec3(0.0, dach.y, 0.0);
	}
	vec3 tv = cross(n, tu);
	// Luv drückt die Wand hinein, Lee und Dach zieht der Sog heraus
	float press = power * (roof ? 0.45 + 0.5 * dot(n, dir) : dot(n, dir));
	float seed = dot(n, vec3(2.1, 0.7, 3.7));
	vec2 p = CUSTOM0.xy;
	float d = bulge(p, field, kind, press, power, seed);
	float du = bulge(p + vec2(0.06, 0.0), field, kind, press, power, seed) - bulge(p - vec2(0.06, 0.0), field, kind, press, power, seed);
	float dv = bulge(p + vec2(0.0, 0.06), field, kind, press, power, seed) - bulge(p - vec2(0.0, 0.06), field, kind, press, power, seed);
	VERTEX += n * d;
	v_shade = clamp(du / 0.12 * 0.55 - dv / 0.12 * 0.35, -0.45, 0.3);      // Falten auch im trüben Licht sichtbar
	v_shade *= v_shade < 0.0 ? 1.0 : 0.4;
	NORMAL = normalize(NORMAL - tu * du / 0.12 - tv * dv / 0.12);
}
