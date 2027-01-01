// Pflanzen im Szenario „Weltraum“: dunkles, fremdes Laub, das von innen leuchtet. r = Zufall je Baum 0..1
vec3 weltkraut(float r) {
	return r < 0.38 ? vec3(0.07, 0.035, 0.16) : (r < 0.68 ? vec3(0.018, 0.095, 0.125) : (r < 0.9 ? vec3(0.03, 0.045, 0.17) : vec3(0.16, 0.03, 0.12)));
}

vec3 weltlicht(float r) {
	return r < 0.38 ? vec3(0.5, 0.2, 1.0) : (r < 0.68 ? vec3(0.05, 0.85, 0.75) : (r < 0.88 ? vec3(0.2, 0.42, 1.0) : vec3(1.0, 0.22, 0.6)));
}
