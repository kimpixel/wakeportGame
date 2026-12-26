shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Blitzkanal (StrikeFx): Band entlang des Kanals, dreht sich um seine Achse immer zur Kamera.
// VERTEX = Punkt auf dem Kanal (Welt), NORMAL = Richtung des Kanals, UV = (Seite -1..1, 0 oben .. 1 unten),
// UV2.x = halbe Breite in m, UV2.y = Helligkeit.

uniform float power = 0.0;       // 0 = aus, 1 = Hauptblitz
uniform float halo = 0.0;        // 0 = scharfer Kanal, 1 = weicher Lichtschein
uniform float thin = 1.0;        // Nachblitz dünner
uniform vec3 tint : source_color = vec3(0.62, 0.72, 1.0);

varying float v_bright;

void vertex() {
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	float d = length(to_cam);
	vec3 side = cross(NORMAL, to_cam / max(d, 0.01));
	float l = length(side);
	side = l > 0.001 ? side / l : vec3(1.0, 0.0, 0.0);
	// fern nie dünner als etwa ein Bildpunkt, sonst flimmert der Kanal
	float w = max(UV2.x * thin, d * mix(0.0022, 0.012, halo));
	VERTEX += side * UV.x * w;
	v_bright = UV2.y;
}

void fragment() {
	float x = abs(UV.x);
	float a;
	vec3 c;
	if (halo > 0.5) {
		a = pow(1.0 - x, 3.0) * 0.55;
		c = tint;
	} else {
		float core = 1.0 - smoothstep(0.12, 0.45, x);
		a = max(core, pow(1.0 - x, 2.0) * 0.6);
		c = mix(tint, vec3(1.0), core);
	}
	a *= 1.0 - smoothstep(0.985, 1.0, UV.y) * halo;      // Lichtschein läuft unten weich aus
	ALBEDO = c * a * v_bright * power * 1.6;
}
