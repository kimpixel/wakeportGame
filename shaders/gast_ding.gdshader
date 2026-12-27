shader_type spatial;
render_mode cull_disabled;
// Sachen der Badegäste (tools/strand/build_gaeste_dinge.py): Farbe je Eckpunkt, Weiß wird mit farbe eingefärbt.
// tuch = Schirmtuch: Schwarz wird farbe2 (Bahnen im Wechsel), Rand und Volant bewegen sich im Wetter-Wind.

global uniform vec4 wind_now;
uniform vec3 farbe : source_color = vec3(1.0);
uniform vec3 farbe2 : source_color = vec3(0.93, 0.92, 0.88);
uniform bool tuch = false;

void vertex() {
	if (tuch) {
		float r = length(VERTEX.xz);
		float s = clamp(wind_now.w / 9.0, 0.03, 1.3);
		float a = atan(VERTEX.z, VERTEX.x);
		VERTEX.y += (0.035 * sin(wind_now.z + a * 3.0) + 0.02 * sin(wind_now.z * 1.7 - a * 5.0)) * s * r * r;
		float volant = smoothstep(-0.43, -0.53, VERTEX.y) * step(1.0, r + 0.03);
		vec3 w = (inverse(MODEL_MATRIX) * vec4(wind_now.x, 0.0, wind_now.y, 0.0)).xyz;
		VERTEX += w * volant * 0.012 * (1.0 + 0.6 * sin(wind_now.z * 1.4 + a * 8.0));
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = pow(c, vec3(1.0 / 2.2));             // der Web-Renderer erwartet hier sRGB, sonst zu dunkel
#endif
	float hell = smoothstep(0.93, 0.97, min(c.r, min(c.g, c.b)));
	c = mix(c, farbe, hell);
	if (tuch) {
		c = mix(farbe2, farbe, hell);
		BACKLIGHT = c * 0.35;
	}
	ALBEDO = c;
	ROUGHNESS = 0.72;
	SPECULAR = 0.35;
}
