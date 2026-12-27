shader_type spatial;
render_mode cull_disabled;
// Palmen im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): der Stamm steht fest, die Krone schwingt um
// ihren Ansatz, Blätter legen sich mit dem Wind um (Länge bleibt gleich) und ihre Spitzen flattern.
// CUSTOM0 = Kronenansatz (Welt), Abstand vom Blattansatz im Fächer 0..1 (−1 = Stamm, fest), aus BeachProps._build_palms

uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform bool relief_an = false;    // nur Strand-Modus am Desktop (BeachProps.set_relief)
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rau : hint_default_white, filter_linear_mipmap_anisotropic;
global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)

void vertex() {
	if (CUSTOM0.w >= 0.0) {
		float speed = length(wind_now.xy);
		vec3 dir = vec3(wind_now.x, 0.0, wind_now.y) / max(speed, 0.01);
		float power = smoothstep(0.2, 16.0, speed);
		vec3 r = VERTEX - CUSTOM0.xyz;
		float len = length(r);
		float seed = CUSTOM0.x * 1.3 + CUSTOM0.z * 0.7;
		// Alles bis auf das Flattern hängt nur vom Ort ab: Stiel und Fächer bleiben am Ansatz zusammen
		float around = atan(r.z, r.x);
		float ph = wind_now.z * 0.45 + seed;
		float swing = sin(ph + around * 2.0 + r.y * 2.0) + 0.5 * sin(ph * 1.9 - around * 3.0);
		float w = pow(clamp(len / 0.9, 0.0, 1.3), 1.4);
		vec3 push = dir * (power * 0.95 + (0.01 + power * 0.22) * swing);
		push.y += (0.008 + power * 0.17) * sin(ph * 1.4 + around * 3.0) - power * 0.1;
		vec3 q = normalize(r / max(len, 0.001) + push * w) * len;
		float rel = CUSTOM0.w;
		q += NORMAL * sin(wind_now.z * 1.6 + seed + around * 9.0 + UV.x * 40.0) * rel * rel * (0.002 + 0.1 * power);
		VERTEX = CUSTOM0.xyz + q;
	}
}

void fragment() {
	vec4 c = texture(bild, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.8;
	if (relief_an) {
		NORMAL_MAP = texture(relief, UV).rgb;
		ROUGHNESS = texture(rau, UV).r;
	}
}
