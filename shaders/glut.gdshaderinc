// Farbe glühender Lava (Szenario „Lava“): h = Hitze 0 kalt … 1 weißgelb, linear und heller als 1 (strahlt über den Glow aus).
// Der Browser-Renderer schneidet bei 1 ab, dort schwächer.
vec3 glut(float h) {
	h = clamp(h, 0.0, 1.2);
	vec3 c = vec3(3.6 * h * sqrt(h), 1.35 * h * h * h, 0.22 * h * h * h * h * h * h);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c * 0.75;
#else
	return c;
#endif
}
