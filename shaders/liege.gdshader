shader_type spatial;
render_mode cull_disabled;
// Tuch der Liegestühle (tools/strand/build_liegestuhl.py, gebaut in BeachProps._build_lounger): zwischen den Stangen fest, dazwischen
// drückt der Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind) es in die Mulde oder hebt es an und lässt es zittern.
// CUSTOM0 = Richtung nach oben aus dem Tuch (im Modell, auf Vorder- und Rückseite gleich), Beweglichkeit (0 an den Stangen, 1 Mitte)

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform bool relief_an = false;    // Gewebe und Nähte aus der Nähe: nur Strand-Modus am Desktop (BeachProps.set_relief)
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rau : hint_default_white, filter_linear_mipmap_anisotropic;

float hub(vec2 p, float druck, float power, float phase) {
	float zittern = sin(p.y * 9.0 - phase * 2.3 + p.x * 3.0) * 0.6 + sin(p.x * 11.0 + phase * 1.7) * 0.4;
	return power * (0.07 * druck + 0.012 * zittern);
}

void vertex() {
	float speed = length(wind_now.xy);
	float power = smoothstep(0.8, 15.0, speed);
	vec3 hoch = CUSTOM0.xyz;
	vec3 welt = normalize(mat3(MODEL_MATRIX) * hoch);
	float druck = dot(vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01), welt);     // von hinten: hebt sich, von vorn: Mulde
	float phase = wind_now.z + MODEL_MATRIX[3].x * 1.3;
	vec3 quer = normalize(cross(vec3(0.0, 1.0, 0.0), hoch) + vec3(0.0001, 0.0, 0.0));
	vec3 lang = cross(hoch, quer);
	vec2 p = vec2(dot(VERTEX, quer), dot(VERTEX, lang));
	float h = hub(p, druck, power, phase);
	float du = (hub(p + vec2(0.02, 0.0), druck, power, phase) - h) / 0.02;
	float dv = (hub(p + vec2(0.0, 0.02), druck, power, phase) - h) / 0.02;
	float seite = dot(NORMAL, hoch) < 0.0 ? -1.0 : 1.0;
	NORMAL = normalize(NORMAL - (quer * du + lang * dv) * CUSTOM0.w * seite);
	VERTEX += hoch * h * CUSTOM0.w;
}

void fragment() {
	ALBEDO = texture(bild, UV).rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	if (relief_an) {
		NORMAL_MAP = texture(relief, UV).rgb;
		ROUGHNESS = texture(rau, UV).r;
	}
	BACKLIGHT = ALBEDO * 0.12;
}
