shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Geschlossenes Kronendach des Waldes außerhalb des Datengebiets (bis zum Horizont).
uniform vec3 base_color : source_color = vec3(0.11, 0.2, 0.1);
uniform float brightness = 1.0;
global uniform float autumn;
global uniform float bare;
global uniform float snow;          // Schneedecke 0..1 (Weather, project.godot [shader_globals])
global uniform float lava;          // Szenario „Lava“: der ferne Wald glimmt
global uniform float schoko;        // Schoko-See: Zuckerwatte
#include "res://shaders/zuckerwatte.gdshaderinc"
global uniform float weltall;       // Szenario „Weltraum“
#include "res://shaders/weltkraut.gdshaderinc"

varying float v_n;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float canopy(vec2 p) {
	return noise(p * 0.035) * 0.65 + noise(p * 0.009) * 0.35;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = canopy(wp.xz);
	const float A = 9.0;
	const float STEP = 6.0;
	VERTEX.y += n * A;
	NORMAL = normalize(vec3((n - canopy(wp.xz + vec2(STEP, 0.0))) * A, STEP, (n - canopy(wp.xz + vec2(0.0, STEP))) * A));
	v_n = n;
}

void fragment() {
	vec3 col = mix(base_color, vec3(0.2, 0.13, 0.04), autumn * 0.45);   // ferner Mischwald: Herbstton
	col = mix(col, vec3(0.13, 0.11, 0.09), bare * 0.5);                // Winter: kahle Laubbäume grau-braun
	ALBEDO = mix(col, vec3(0.62, 0.64, 0.68), snow * 0.55) * (0.7 + 0.6 * v_n) * brightness;
	ALBEDO = mix(ALBEDO, vec3(0.02, 0.015, 0.014), lava * 0.95);
	EMISSION = vec3(1.0, 0.16, 0.02) * lava * 0.35 * smoothstep(0.5, 0.2, v_n);
	ALBEDO = mix(ALBEDO, zuckerwatte(fract(v_n * 3.0)) * (0.35 + 0.6 * v_n), schoko);
	ALBEDO = mix(ALBEDO, weltkraut(fract(v_n * 3.0)) * (0.35 + 0.6 * v_n), weltall);
	EMISSION += weltlicht(fract(v_n * 3.0)) * 0.03 * smoothstep(0.4, 0.8, v_n) * weltall;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
