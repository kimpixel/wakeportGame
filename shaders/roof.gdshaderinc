// Dachkarte des Strands (BeachRoof): Höhe des obersten Dachs je 25 cm. Regen, Schnee und Pfützen gibt es nur darüber bzw. daneben.
uniform sampler2D dach : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 dach_rect = vec4(0.0, 0.0, 1.0, 1.0);   // x, z, Breite, Tiefe (Welt)
uniform bool dach_an = false;

// Höhe des Dachs über dieser Stelle; -100 = freier Himmel
float roof_y(vec2 xz) {
	if (!dach_an) {
		return -100.0;
	}
	vec2 uv = (xz - dach_rect.xy) / dach_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return -100.0;
	}
	return textureLod(dach, uv, 0.0).r;
}
