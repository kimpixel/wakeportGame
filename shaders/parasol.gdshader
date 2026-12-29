shader_type spatial;
render_mode cull_disabled;
// Sonnenschirm vor dem Shop im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): das Tuch liegt an den acht
// Streben fest, dazwischen drückt der Wind die Felder ein bzw. zieht sie heraus, der Rand flattert.
// CUSTOM0 = x, z ab dem Mast (m, in den Achsen des Schirms), halbe Breite, Höhe unter der Randkante (Saum);
// CUSTOM1 = Richtung nach außen auf der Schirmseite (Welt); aus BeachProps._build_parasol

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform vec4 farbe : source_color = vec4(1.0);
uniform bool mit_bild = false;                  // bedrucktes Tuch (schwarzer Schirm), sonst einfarbig
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform bool relief_an = false;                 // Gewebe aus der Nähe: nur Strand-Modus am Desktop (BeachProps.set_relief)
uniform sampler2D relief : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;     // stoff_gewebe.png
const float TUCH = 1.561;                       // m Tuch je Bildbreite (4,0 m / 2,5625, tools/strand/build_schirm_schwarz.py)
uniform vec2 neigung = vec2(0.51, 0.86);        // Schirmseite: Höhe, Tiefe (Länge 1)

varying float v_shade;
varying vec3 v_quer;
varying vec3 v_hoch;

// Auslenkung nach außen (m); p = quer / nach außen auf der Schirmseite
float bulge(vec2 p, float wide, float press, float power, float seed) {
	float k = clamp(p.y / wide, 0.0, 1.0);
	float across = p.x / max(p.y, 0.001);                      // -1 Ecke .. 0 Mittelstrebe .. 1 Ecke
	float hold = abs(sin(PI * clamp(across, -1.0, 1.0)));       // an den Streben fest
	float ph = wind_now.z + seed + step(0.0, across) * 1.7;
	float wave = sin(p.x * 5.0 - ph * 1.3 + p.y * 2.0) * 0.6 + sin(p.y * 6.0 + ph * 1.9) * 0.4;
	float edge = k * k * k * k * sin(p.x * 9.0 - ph * 2.6);
	return hold * k * (press * 0.07 + (wave * 0.035 + edge * 0.04) * power + 0.004 * wave);
}

void vertex() {
	float speed = length(wind_now.xy);
	vec3 dir = vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01);
	float power = smoothstep(0.5, 15.0, speed);
	vec3 n = CUSTOM1.xyz * neigung.x + vec3(0.0, neigung.y, 0.0);      // eine Richtung je Seite: Tuch und Saum bleiben zusammen
	vec2 a = abs(CUSTOM0.xy);
	vec2 p = a.x > a.y ? vec2(CUSTOM0.y, a.x) : vec2(CUSTOM0.x, a.y);
	// Luv drückt das Tuch auf die Streben, Lee hebt es an; unter dem Schirm staut sich der Wind
	float press = power * (0.35 - 0.8 * dot(CUSTOM1.xyz, -dir));
	float seed = dot(CUSTOM1.xyz, vec3(2.1, 0.7, 3.7));
	float d = bulge(p, CUSTOM0.z, press, power, seed);
	float du = bulge(p + vec2(0.05, 0.0), CUSTOM0.z, press, power, seed) - bulge(p - vec2(0.05, 0.0), CUSTOM0.z, press, power, seed);
	VERTEX += n * d;
	float hang = CUSTOM0.w;                                      // Saum schlägt nach außen und innen
	VERTEX += CUSTOM1.xyz * hang * power * (0.35 + 0.6 * sin(p.x * 12.0 - (wind_now.z + seed) * 3.1));
	v_shade = clamp(du / 0.1 * 0.5, -0.3, 0.2);
	vec3 quer = cross(vec3(0.0, 1.0, 0.0), CUSTOM1.xyz);
	v_quer = (VIEW_MATRIX * vec4(quer, 0.0)).xyz;
	v_hoch = (VIEW_MATRIX * vec4(cross(NORMAL, quer), 0.0)).xyz;
}

void fragment() {
	vec3 c = mit_bild ? texture(bild, UV).rgb : farbe.rgb;
	ROUGHNESS = 0.85;
	if (relief_an) {
		vec3 g = texture(relief, UV * TUCH / 0.2).rgb;
		vec2 s = (g.rg * 4.0 - 2.0) * 0.5;
		NORMAL = normalize(NORMAL - v_quer * s.x + v_hoch * s.y);
		c *= mix(0.72, 1.1, g.b);
		ROUGHNESS = mix(0.95, 0.78, g.b);
	}
	ALBEDO = c * (1.0 + v_shade) * (FRONT_FACING ? 1.0 : 0.75);
	BACKLIGHT = c * 0.35;                                // Sonne scheint durchs Tuch
}
