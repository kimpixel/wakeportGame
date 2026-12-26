shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Fahnen am Strand im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): bei Flaute hängt das Tuch
// herunter, mit dem Wind hebt es sich, dreht sich in Windrichtung und flattert; Beachflags biegen sich mit der Stange.
// Alles aus Lage im Tuch und Fußpunkt des Mastes berechnet (BeachProps._build_flags):
// CUSTOM0 = Abstand vom Mast, Höhe, Tiefe (m), Drehung aus dem Blender-Master (rad)
// CUSTOM1 = Fußpunkt (Welt), Art: > 0 Tuch am Mast (Breite in m), < 0 Tuch einer Beachflag (−Oberkante), 0 Stange
// COLOR = Farbe, Alpha = Seite des Tuchs (1 vorne, 0 hinten, 0,5 eine Lage für beide)

uniform sampler2D druck : source_color, filter_linear_mipmap_anisotropic;
uniform bool bedruckt = false;
global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)

vec3 cloth(vec2 p, float kind, float speed, float seed) {
	float u = max(p.x, 0.0);
	float ph = wind_now.z + seed;
	float power = smoothstep(0.3, 14.0, speed);
	if (kind > 0.0) {
		float lift = smoothstep(0.0, 7.0, speed);
		float droop = mix(1.22, 0.07, lift) + 0.05 * sin(ph * 0.31);
		float s = clamp(u / kind, 0.0, 1.0);
		float size = sqrt(kind);
		float a = 0.21 * size * pow(s, 0.7) * power;
		float z = sin(u * 6.5 / size - ph + p.y * 0.9) * a + sin(u * 14.0 / size - ph * 1.7 + p.y * 2.1) * a * 0.35;
		z += sin(u * 12.0 / size + p.y * 1.4) * 0.07 * (1.0 - lift) * smoothstep(0.0, 0.25, u);      // Falten im hängenden Tuch
		return vec3(u * cos(droop), p.y - u * sin(droop) + sin(u * 5.0 - ph * 1.3) * a * 0.25, z);
	}
	// Beachflag: an Stange und Oberkante gespannt, nur die freie Kante flattert
	float w = clamp(u / 0.6, 0.0, 1.3) * smoothstep(0.05, 1.1, -kind - p.y);
	float z = (sin(u * 6.0 - ph * 1.2 + p.y * 2.2) * 0.15 + sin(u * 11.0 - ph * 2.1 - p.y * 3.5) * 0.06) * power * w;
	return vec3(p.x, p.y, z);
}

void vertex() {
	float kind = CUSTOM1.w;
	float speed = length(wind_now.xy);
	float seed = CUSTOM1.x * 1.7 + CUSTOM1.z * 0.9;
	vec3 p = CUSTOM0.xyz;
	vec3 n = NORMAL;
	if (kind != 0.0) {
		vec3 tu = cloth(p.xy + vec2(0.03, 0.0), kind, speed, seed) - cloth(p.xy - vec2(0.03, 0.0), kind, speed, seed);
		vec3 tv = cloth(p.xy + vec2(0.0, 0.03), kind, speed, seed) - cloth(p.xy - vec2(0.0, 0.03), kind, speed, seed);
		n = normalize(cross(tu, tv));
		float side = COLOR.a * 2.0 - 1.0;
		p = cloth(p.xy, kind, speed, seed) + n * side * 0.002;
		n *= side < -0.5 ? -1.0 : 1.0;
	}
	if (kind <= 0.0) {
		// Stange biegt sich mit dem Wind
		float lean = smoothstep(3.0, 16.0, speed) * (0.75 + 0.08 * sin(wind_now.z * 0.6 + seed));
		float h = clamp(p.y / 4.4, 0.0, 1.0);
		p.x += lean * h * h;
		p.y -= lean * lean * h * h * 0.12;
	}
	// in den Wind drehen: bei Flaute wie im Blender-Master aufgestellt
	float to = atan(-wind_now.y, wind_now.x) - CUSTOM0.w;
	to = atan(sin(to), cos(to));
	float a = CUSTOM0.w + to * smoothstep(1.0, 6.0, speed) + 0.1 * sin(wind_now.z * 0.23 + seed) * smoothstep(0.5, 6.0, speed);
	mat3 turn = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	VERTEX = CUSTOM1.xyz + turn * p;
	NORMAL = turn * n;
}

void fragment() {
	if (bedruckt) {
		if (!FRONT_FACING) discard;        // zwei Lagen, je Seite eine: Schrift von beiden Seiten lesbar
		ALBEDO = texture(druck, UV).rgb;
	} else {
		ALBEDO = COLOR.rgb;
	}
	ROUGHNESS = 0.82;
}
