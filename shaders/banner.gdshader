shader_type spatial;
render_mode cull_disabled;
// Textilbanner am blauen Tor (tools/strand/build_torbanner.py, gebaut in BeachProps._build_bar): die Falten stecken im Netz, der
// Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind) bläht das Tuch zwischen den Ösen und lässt es flattern.
// Es kann nur vom Torflügel weg, dahinter ist der Rahmen.
// CUSTOM0.x = Beweglichkeit (0 = an der Öse, 1 = Mitte), CUSTOM0.yz = Lage im Tuch (m: entlang, hoch)

global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 aussen = vec3(1.0, 0.0, 0.0);     // vom Flügel weg (Welt)
uniform bool relief_an = false;                // Gewebe aus der Nähe: nur Strand-Modus am Desktop (BeachProps.set_relief)
uniform sampler2D relief : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;     // stoff_gewebe.png

varying vec2 v_lage;
varying vec3 v_quer;
varying vec3 v_hoch;

float welle(vec2 p, float power, float druck) {
	float t = wind_now.z;
	float w = sin(p.x * 3.4 - t * 1.1 + p.y * 1.9) * 0.55 + sin(p.x * 7.3 - t * 1.9 - p.y * 3.3) * 0.28 + sin(p.y * 6.1 + t * 1.5 + p.x) * 0.22;
	return power * (0.055 + 0.075 * max(druck, 0.0) + 0.05 * w) + 0.0015 * sin(t * 0.7 + p.x * 3.0);
}

void vertex() {
	float speed = length(wind_now.xy);
	float power = smoothstep(0.4, 15.0, speed);
	float druck = dot(wind_now.xy, aussen.xz) / max(speed, 0.01);      // von hinten durch die Stäbe: bläht sich, von vorn: liegt an
	vec3 quer = normalize(cross(vec3(0.0, 1.0, 0.0), aussen));
	vec2 p = CUSTOM0.yz;
	float w = CUSTOM0.x;
	float d = welle(p, power, druck);
	float du = (welle(p + vec2(0.05, 0.0), power, druck) - d) / 0.05;
	float dv = (welle(p + vec2(0.0, 0.05), power, druck) - d) / 0.05;
	VERTEX += aussen * max(d, 0.0) * w;
	NORMAL = normalize(NORMAL - (quer * du + vec3(0.0, 1.0, 0.0) * dv) * w);
	v_lage = p;
	v_quer = (VIEW_MATRIX * vec4(quer, 0.0)).xyz;
	v_hoch = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec3 c = texture(bild, UV).rgb;
	if (!FRONT_FACING) {
		c = mix(c, vec3(0.012), 0.92);         // Rückseite unbedruckt, der Druck schlägt nur ganz schwach durch
	}
	float rau = 0.82;
	if (relief_an) {
		vec3 g = texture(relief, v_lage / 0.2).rgb;
		vec2 s = (g.rg * 4.0 - 2.0) * 0.5;
		NORMAL = normalize(NORMAL - v_quer * s.x + v_hoch * s.y);
		c *= mix(0.72, 1.1, g.b);
		rau = mix(0.95, 0.78, g.b);
	}
	ALBEDO = c;
	ROUGHNESS = rau;
	SPECULAR = 0.35;
}
