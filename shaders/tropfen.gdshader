shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, world_vertex_coords;

// Tropfen der Gischt (scripts/spray.gd): jeder Partikel ist ein kleiner Wassertropfen, in Flugrichtung gestreckt
// (der Emitter richtet die y-Achse nach dem Tempo aus), immer zur Kamera gedreht. Die meisten sind winzig, wenige
// dick; einzelne blitzen in der Sonne auf. Unbeleuchtet: die Helligkeit kommt vom Tageslicht (light).

uniform float size = 0.022;       // m Breite eines mittleren Tropfens
uniform float stretch = 2.0;      // so viel länger als breit (Bewegungsunschärfe)
uniform float light = 1.0;        // Tageslicht 0..1
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.85);
uniform float glint = 1.0;        // Aufblitzen in der Sonne
global uniform float lava;        // Szenario „Lava“: Funken statt Wassertropfen
global uniform float schoko;      // Schoko-See: Schokolade, dazwischen Sahne
global uniform float weltall;     // Szenario „Weltraum“: leuchtender Sternenstaub

varying float v_rnd;
varying float v_fade;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 fly = normalize(MODEL_MATRIX[1].xyz);
	float s = length(MODEL_MATRIX[0].xyz);
	float rnd = fract(float(INSTANCE_ID) * 0.61803);
	float rnd2 = fract(float(INSTANCE_ID) * 0.75488 + 0.31);
	// die meisten winzig, wenige dick; mehr Druck auf der Kante (s) macht sie nur wenig größer
	float w = size * (0.8 + 0.15 * s) * (0.45 + 1.9 * rnd * rnd * rnd);
	float len = w * (1.0 + stretch * (0.5 + rnd2));
	vec3 to_cam = CAMERA_POSITION_WORLD - c;
	// kleiner als ein Bildpunkt: nicht flimmern, sondern einen Bildpunkt breit und entsprechend durchsichtiger
	float px = length(to_cam) * 2.2 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);   // im Desktop-Renderer ist y gespiegelt
	v_fade = clamp(w / px, 0.12, 1.0) * clamp(len / px, 0.3, 1.0);
	w = max(w, px);
	len = max(len, px);
	vec3 side = normalize(cross(fly, to_cam));
	vec2 q = UV - 0.5;
	VERTEX = c + side * q.x * w - fly * q.y * len;
	NORMAL = normalize(to_cam);
	v_rnd = rnd;
}

#include "res://shaders/glut.gdshaderinc"

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;                     // q.y < 0 = vorne (Flugrichtung)
	// vorne rund, nach hinten läuft der Tropfen spitz aus
	float a = smoothstep(1.0, 0.35, length(vec2(q.x * (1.0 + 0.5 * max(q.y, 0.0)), q.y)));
	float core = smoothstep(0.75, 0.0, length(vec2(q.x * 1.3, q.y + 0.25)));
	vec3 col = mix(vec3(0.7, 0.8, 0.9), vec3(1.0), core) * light;
	float flash = step(0.9, fract(v_rnd * 17.3 + TIME * (2.0 + 3.0 * v_rnd)));
	col += sun_tint * flash * core * glint * light;
	col = mix(col, mix(mix(vec3(0.1, 0.038, 0.015), vec3(0.24, 0.085, 0.035), core), vec3(0.93, 0.8, 0.66), step(0.8, fract(v_rnd * 7.7))) * light
		+ sun_tint * core * core * 0.05 * light, schoko);
	col = mix(col, mix(mix(vec3(0.1, 0.5, 1.0), vec3(0.7, 0.3, 1.0), step(0.6, fract(v_rnd * 5.3))), vec3(1.0), core * 0.75) * (0.7 + 0.9 * core * fract(v_rnd * 9.1)), weltall);
	// Funken: heiß los, im Flug kühler (COLOR.a sinkt zum Ende hin), jeder anders
	ALBEDO = mix(col, glut(0.45 + 0.35 * v_rnd + 0.3 * core * COLOR.a), lava);
	ALPHA = a * COLOR.a * v_fade * mix(0.5 + 0.5 * core, 1.0, schoko);
}
