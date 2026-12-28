shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Regenvorhang im Gewitter (Weather): Zylinder um die Kamera mit schrägen Streifen, die nach unten schießen, und
// Böen, die als hellere Schleier durchziehen. Füllt die Ferne, die die einzelnen Tropfen (Partikel) nicht
// erreichen, und kostet nur zwei Flächen.

#include "res://shaders/roof.gdshaderinc"

uniform float t = 0.0;
uniform float columns = 220.0;     // Streifen rundum (ganze Zahl, sonst Naht)
uniform float streak = 1.6;        // m Länge eines Streifens samt Lücke
uniform float speed = 17.0;        // m/s
uniform float radius = 9.0;
uniform vec2 wind = vec2(0.4, 0.15); // Versatz (x, z) je m Fall, gleiche Richtung wie die Tropfen
uniform float alpha = 0.3;
uniform vec3 tint = vec3(0.6, 0.66, 0.72);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying float v_y;
varying float v_rel;     // Höhe zur Kamera: nur damit schräg stellen, sonst biegen sich die Streifen bei hoher Kamera (Startseite) zu Bögen
varying vec3 v_w;

float h1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_y = v_w.y;
	v_rel = VERTEX.y;
}

void fragment() {
	if (v_w.y < roof_y(v_w.xz)) {
		discard;
	}
	float ang = UV.x * TAU;
	float lean = dot(wind, vec2(cos(ang), -sin(ang)));      // Wind quer zur Blickrichtung
	float u = UV.x * columns + v_rel * lean * columns / (TAU * radius);
	float id = mod(floor(u), columns);
	float r = h1(id + 1.0);
	float v = v_y / (streak * (0.7 + 0.6 * r)) + t * speed / streak * (0.85 + 0.3 * r) + r * 17.0;
	float cell = h1(id * 1.7 + mod(floor(v), 97.0) * 3.1);
	float x = abs(fract(u) - 0.3 - 0.4 * cell);
	float line = 1.0 - smoothstep(0.02, 0.05 + fwidth(u) * 0.7, x);
	float f = fract(v);
	line *= smoothstep(0.0, 0.35, f) * smoothstep(0.75, 0.5, f) * step(0.45, cell);
	// Böen: ziehende Schleier, dazwischen dünner
	float gust = texture(noise, vec2(UV.x * 3.0 + t * 0.03, v_y * 0.012 + t * 0.09)).r;
	gust = smoothstep(0.3, 0.7, gust);
	// oben und unten auslaufen (die Seite eines CylinderMesh hat UV.y 0 … 0,5), sonst sieht man von oben die Unterkante
	ALBEDO = tint;
	ALPHA = clamp(line * (0.35 + 0.65 * gust) + gust * 0.1, 0.0, 1.0) * alpha * smoothstep(1.0, 0.75, abs(UV.y * 4.0 - 1.0));
}
