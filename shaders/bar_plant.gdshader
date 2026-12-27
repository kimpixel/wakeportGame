shader_type spatial;
render_mode cull_disabled;
// Kräuter und Schilfbündel der Außenbar im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind).
// CUSTOM0.x = Biegsamkeit (0 = fest, 1 = Spitze der langen Halme), aus BeachProps._build_bar

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform sampler2D bild : source_color, filter_linear_mipmap;

void vertex() {
	float speed = length(wind_now.xy);
	vec3 dir = vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01);
	float power = smoothstep(0.2, 16.0, speed);
	float w = CUSTOM0.x;
	float ph = wind_now.z * 0.8 + dot(VERTEX, vec3(3.1, 1.3, 2.7));
	float bend = power * 0.38 + (0.008 + power * 0.12) * sin(ph) + power * 0.05 * sin(ph * 2.7);
	VERTEX += (dir * bend - vec3(0.0, bend * bend * 0.8, 0.0)) * w;
}

void fragment() {
	ALBEDO = texture(bild, UV).rgb;
	ROUGHNESS = 0.8;
}
