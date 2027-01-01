// Zuckerwatte (Szenario „Schoko-See“): je Baum eine Farbe, r = Zufall 0..1
vec3 zuckerwatte(float r) {
	vec3 c = r < 0.45 ? vec3(0.96, 0.5, 0.66) : (r < 0.65 ? vec3(0.98, 0.72, 0.78) : (r < 0.85 ? vec3(0.52, 0.76, 0.96) : vec3(0.76, 0.62, 0.95)));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c *= 0.68;             // dort überstrahlt die Sonnenseite
#endif
	return c;
}
