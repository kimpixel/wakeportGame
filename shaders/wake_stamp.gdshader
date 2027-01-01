shader_type canvas_item;
render_mode blend_add, unshaded;

// Einschlag ins Wasser (Landung, Sturz), von oben in die Spurkarte gezeichnet (scripts/wake_trail.gd, stamp):
// in der Mitte kurz geschlossen weiß, ein ausgefranster Schaumkranz läuft nach außen, darum herum fallen die
// Tropfen des Kranzes in Strahlen zurück. Wie wake_trail.gdshader rein aus dem Alter gerechnet.
//
// shape = false: Schaum-Karte (r Schaum, g Luft im Wasser); shape = true: Form-Karte (r Höhe, g Glätte, b Unruhe)

uniform float now = 0.0;
uniform bool shape = false;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying vec4 v_a;                  // Entstehungszeit, Stärke 0..1, Zufall, halbe Kantenlänge des Vierecks

void vertex() {
	v_a = CUSTOM0;
}

void fragment() {
	float age = now - v_a.x;
	float k = v_a.y;
	float seed = v_a.z;
	float d = length(UV);                           // m vom Einschlag
	float ang = atan(UV.y, UV.x) / TAU + seed;      // ganze Zahl mal ang kachelt ohne Naht
	float fray = texture(noise, vec2(ang * 2.0, seed * 3.1)).r - 0.5;
	float spokes = texture(noise, vec2(ang * 9.0, d * 0.12 + seed)).r;
	float start = smoothstep(0.0, 0.05, age);
	float rr = 0.3 + (1.0 + 2.2 * k) * (1.0 - exp(-age / 0.8)) * (1.0 + fray * 0.35);
	float sig = 0.1 + 0.12 * k + 0.05 * age;
	float ring = exp(-(d - rr) * (d - rr) / (sig * sig));
	float inner = 1.0 - smoothstep(rr * 0.4, rr, d);
	float u = (d - rr) / (0.8 + 2.5 * k);
	float al = age - (0.25 + 0.4 * u);
	float al0 = max(al, 0.0);
	float drops = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.5, 1.0, u)) * smoothstep(0.0, 0.1, al)
		* exp(-al0 / (0.5 + 1.2 * k)) * smoothstep(0.42, 0.68, spokes);
	vec3 o;
	if (!shape) {
		float foam = (0.6 + 1.6 * k) * ring * exp(-age / (1.2 + 2.5 * k)) * (0.6 + 0.8 * spokes)
			+ (0.8 + 1.6 * k) * inner * exp(-age / (0.5 + 0.9 * k))
			+ k * 1.3 * drops;
		float air = (0.5 + k) * (1.0 - smoothstep(rr * 0.6, rr * 1.15, d)) * exp(-age / (1.6 + 3.0 * k));
		o = vec3(foam, air, 0.0);
	} else {
		float turb = (1.0 - smoothstep(rr * 0.7, rr * 1.3, d)) * (0.5 + k) * exp(-age / 2.5);
		float slick = inner * smoothstep(0.8, 2.5, age) * (1.0 - smoothstep(6.0, 12.0, age)) * (0.4 + 0.6 * k);
		// die Kreiswelle des Einschlags, gleiche Formel wie Water.ring (dort bewegt sie die Fläche und den Fahrer;
		// hier steht sie fein aufgelöst für die Neigung)
		float dr = d - (2.6 * age + 0.3);
		float wave = k * 3.0 * 0.2 * exp(-dr * dr / 0.81) * (1.0 - exp(-age * 3.0)) * exp(-age * 0.55)
			/ sqrt(1.0 + 0.35 * (2.6 * age + 0.3)) * cos(dr * 3.0) * (1.0 - smoothstep(4.4, 5.6, age));
		o = vec3(0.05 * (0.4 + k) * ring * exp(-age / 1.5) + wave, slick, turb);
	}
	COLOR = vec4(o * start * (1.0 - smoothstep(0.9, 1.0, d / v_a.w)), 1.0);
}
