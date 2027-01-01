// Ort auf der Nebelkarte (Szenario „Weltraum“) für eine Blickrichtung
vec2 all_uv(vec3 d) {
	return vec2(atan(d.z, d.x) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.1415927);
}
