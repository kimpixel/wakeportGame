shader_type spatial;
// Durchhängende Seile der Absperrung (tools/strand/absperrung.py, gebaut in BeachProps._build_ropes): sie pendeln quer zum Seil im
// Wetter-Wind, an den Pfosten sind sie fest.
// UV2.x = Zufallswert je Feld und Seil, UV2.y = 1 - Durchhang (m unter der Geraden zwischen den Bohrungen; glTF dreht v um)

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform bool relief_an = false;    // nur Strand-Modus am Desktop (BeachProps.set_relief)
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rau : hint_default_white, filter_linear_mipmap_anisotropic;

void vertex() {
	float hang = max(1.0 - UV2.y, 0.0);
	float speed = length(wind_now.xy);
	float power = smoothstep(0.3, 16.0, speed);
	vec3 dir = vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01);
	float seed = UV2.x * 40.0;
	// Winkel des Pendels: der Wind drückt es zur Seite, dazu schwingt es langsam
	float a = power * 0.45 + (0.015 + power * 0.22) * sin(wind_now.z * 0.8 + seed) + power * 0.06 * sin(wind_now.z * 2.1 + seed * 1.7);
	VERTEX += dir * sin(a) * hang + vec3(0.0, (1.0 - cos(a)) * hang, 0.0);
}

void fragment() {
	ALBEDO = texture(bild, UV).rgb;
	ROUGHNESS = 0.85;
	if (relief_an) {
		NORMAL_MAP = texture(relief, UV).rgb;
		ROUGHNESS = texture(rau, UV).r;
	}
}
