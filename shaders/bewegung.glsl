#[versions]

tiefe = "#define TIEFE";
tempo = "#define TEMPO";
wischen = "#define WISCHEN";
kopie = "#define KOPIE";

#[compute]
#version 450

#VERSION_DEFINES

// Bewegungsunschärfe (scripts/motion_blur.gd), vier Durchgänge:
//   tiefe    vor dem Wasser: Entfernung der festen Dinge merken
//   tempo    danach: wie weit sich jeder Bildpunkt während der Belichtung bewegt. Die Kamerabewegung wird aus der Entfernung
//            gerechnet (gilt auch für das durchsichtige Wasser), die Eigenbewegung (Figur, Brett) kommt aus dem Tempo-Bild von Godot
//   wischen  entlang dieser Strecke mitteln
//   kopie    zurück ins Bild
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(push_constant, std430) uniform Werte {
	vec4 r0;            // Kamera jetzt -> Kamera im Bild davor (3 Zeilen)
	vec4 r1;
	vec4 r2;
	vec2 groesse;
	vec2 proj;
	float nah;
	float fern;
	float kraft;        // Belichtung im Verhältnis zur Bildzeit
	float grenze;       // höchstens so lang (Anteil der Bildhöhe)
	float schritte;
	float figur;        // Anteil der Belichtung für alles, was sich selbst bewegt
	float leer1;
	float leer2;
} w;

#if defined(TIEFE)
layout(set = 0, binding = 0) uniform sampler2D tiefe_tex;
layout(set = 0, binding = 1, r32f) uniform restrict writeonly image2D ziel;
#elif defined(TEMPO)
layout(set = 0, binding = 0) uniform sampler2D tiefe_tex;
layout(set = 0, binding = 1) uniform sampler2D fest_tex;
layout(set = 0, binding = 2) uniform sampler2D tempo_tex;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D ziel;
#elif defined(WISCHEN)
layout(set = 0, binding = 0) uniform sampler2D bild_tex;
layout(set = 0, binding = 1) uniform sampler2D weg_tex;
layout(set = 0, binding = 2, rgba16f) uniform restrict writeonly image2D ziel;
#else
layout(set = 0, binding = 0) uniform sampler2D bild_tex;
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2D ziel;
#endif

float meter(float d) {
	return w.nah * w.fern / (w.nah + d * (w.fern - w.nah));      // Tiefenpuffer umgekehrt: 1 = nah, 0 = fern
}

// Weg eines ruhenden Punkts im Bild (Anteil des Bilds) seit dem Bild davor
vec2 kamera_weg(vec2 uv, float z) {
	vec4 p = vec4((uv.x * 2.0 - 1.0) / w.proj.x * z, (1.0 - uv.y * 2.0) / w.proj.y * z, -z, 1.0);
	vec3 q = vec3(dot(w.r0, p), dot(w.r1, p), dot(w.r2, p));
	if (q.z > -0.01) {
		return vec2(0.0);
	}
	vec2 n = q.xy * w.proj / -q.z;
	return vec2(n.x * 0.5 + 0.5, 0.5 - n.y * 0.5) - uv;
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, ivec2(w.groesse)))) {
		return;
	}
	vec2 uv = (vec2(px) + 0.5) / w.groesse;
#if defined(TIEFE)
	imageStore(ziel, px, vec4(meter(texelFetch(tiefe_tex, px, 0).r)));
#elif defined(TEMPO)
	float z = meter(texelFetch(tiefe_tex, px, 0).r);
	vec2 weg = kamera_weg(uv, z);
	float fest = texelFetch(fest_tex, px, 0).r;
	if (fest < w.fern * 0.9 && abs(fest - z) < 0.01 * z + 0.02) {    // nichts Durchsichtiges (Wasser) davor
		vec2 eigen = texelFetch(tempo_tex, px, 0).xy - kamera_weg(uv, fest);
		if (all(lessThan(abs(eigen), vec2(0.12)))) {                 // Himmel steht als -1 darin
			weg += eigen;
			weg *= mix(1.0, w.figur, smoothstep(0.004, 0.015, length(eigen) * w.kraft));
		}
	}
	weg *= w.kraft;
	vec2 form = vec2(w.groesse.x / w.groesse.y, 1.0);
	float lang = length(weg * form);
	weg *= w.grenze / max(w.grenze + lang, 1e-5);                    // weich begrenzt
	imageStore(ziel, px, vec4(weg, z, 0.0));
#elif defined(WISCHEN)
	vec4 mitte = texelFetch(bild_tex, px, 0);
	vec3 m = texelFetch(weg_tex, px, 0).xyz;
	float lang = length(m.xy * w.groesse);
	if (lang < 1.0) {
		imageStore(ziel, px, mitte);
		return;
	}
	float j = fract(52.9829189 * fract(dot(vec2(px), vec2(0.06711056, 0.00583715)))) - 0.5;   // versetzt, sonst Stufen
	int n = int(clamp(ceil(lang * 0.5), 4.0, w.schritte));
	vec3 summe = mitte.rgb;
	float ganz = 1.0;
	for (int i = 0; i < n; i++) {
		float k = (float(i) + 0.5 + j) / float(n) - 0.5;
		vec2 p = uv + m.xy * k;
		if (any(lessThan(p, vec2(0.0))) || any(greaterThan(p, vec2(1.0)))) {
			continue;
		}
		vec3 s = texelFetch(weg_tex, ivec2(p * w.groesse), 0).xyz;
		// Etwas davor (Fahrer vor dem See) zählt nur, wenn es sich selbst so weit bewegt: sonst verschmiert die Figur in den Hintergrund
		float davor = smoothstep(0.03, 0.10, (m.z - s.z) / m.z);
		float reicht = smoothstep(0.6, 1.0, length(s.xy * w.groesse) * 0.5 / max(abs(k) * lang, 0.5));
		float g = mix(1.0, reicht, davor);
		summe += min(textureLod(bild_tex, p, 0.0).rgb, vec3(24.0)) * g;   // Glitzer nicht zu Strichen aufblasen
		ganz += g;
	}
	imageStore(ziel, px, vec4(summe / ganz, mitte.a));
#else
	imageStore(ziel, px, texelFetch(bild_tex, px, 0));
#endif
}
