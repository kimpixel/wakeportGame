shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Wasserwand (scripts/spray_sheet.gd), nach Fotos und Video des Nutzers: an der Kante hebt das Brett einen dünnen,
// klaren Wasserfilm an (durchscheinend, mit Glanzlicht), der im Flug weiß wird und dann zerreißt – erst Löcher und
// Finger in Flugrichtung, am Ende nur noch Fetzen (die Tropfen übernehmen). Kein gleichmäßiges weißes Tuch.
// Das Muster hängt am Wasser (UV.x = Zeit, zu der es die Kante verlassen hat, UV.y = flache bis steile Bahn) und
// fliegt mit. Unbeleuchtet: Helligkeit vom Tageslicht (light), Schattierung aus der Lage zur Sonne.

uniform sampler2D streaks : filter_linear_mipmap, repeat_enable;   // Streifen in Flugrichtung (Alpha)
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;     // Zerreißen
uniform float light = 1.0;        // Tageslicht 0..1
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.3);   // zur Sonne (Welt)
uniform float tear = 1.0;         // wie stark die Wand zerreißt
uniform float glass = 1.0;        // wie klar der Wasserfilm an der Kante ist
global uniform float lava;        // Szenario „Lava“: Vorhang aus Schmelze
global uniform float schoko;      // Schoko-See: Vorhang aus flüssiger Schokolade
global uniform float weltall;     // Szenario „Weltraum“: Vorhang aus Sternenstaub
#include "res://shaders/glut.gdshaderinc"

void fragment() {
	float life = UV2.x;            // 0 an der Kante … 1 am Ende des Flugs
	float f = UV.y;                // 0 flachste … 1 steilste Bahn
	float streak = texture(streaks, UV).a;
	// Rauschen kräftig gespreizt (sonst reißt die Wand an einer glatten Linie ab statt in Löchern und Fingern);
	// die Streifen ziehen die Risse in Flugrichtung
	// Maßstab: 1 in UV.x sind rund 8 m Wand, f = 0..1 nur 1 – 3 m: Finger ca. 0,5 m lang und wenige cm breit,
	// darüber grobe Flecken, in denen die Wand früher oder später aufgeht
	float big = texture(noise, vec2(UV.x * 0.7, f * 1.1)).r;
	float n = smoothstep(0.25, 0.75, texture(noise, vec2(UV.x * 3.1, f * 5.0)).r) * 0.5
		+ smoothstep(0.3, 0.7, texture(noise, vec2(UV.x * 9.0, f * 14.0 + 0.3)).r) * 0.3
		+ smoothstep(0.3, 0.7, big) * 0.2;
	float pat = n * 0.8 + (streak - 0.4) * 0.5;
	// Schwelle steigt mit dem Flug und zur steilsten Bahn hin: dort reißt die Wand zuerst auf
	float cut = (-0.2 + 1.3 * pow(smoothstep(0.08, 1.0, life), 1.1) + 0.4 * f * sqrt(f)) * tear;
	float torn = smoothstep(cut - 0.07, cut + 0.07, pat);
	float white = smoothstep(0.04, 0.32, life);
	vec3 nrm = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 to_cam = normalize(-VERTEX);
	nrm *= sign(dot(nrm, to_cam));
	vec3 l = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	// dünne Wand: Licht kommt auch von hinten durch
	float lit = abs(dot(nrm, l));
	vec3 foam = mix(vec3(0.66, 0.77, 0.88), vec3(1.0), 0.4 + 0.6 * lit) * (0.8 + 0.25 * streak);
	float spec = pow(max(dot(reflect(-l, nrm), to_cam), 0.0), 40.0);
	vec3 film = vec3(0.5, 0.68, 0.76) + spec * 1.3;
	vec3 col = mix(mix(foam, film, glass), foam, white);
	ALBEDO = col * light;
	ALPHA = COLOR.a * torn * mix(mix(1.0, 0.4, glass), 1.0, white) * mix(0.55, 1.0, streak);
	if (schoko > 0.0) {
		// undurchsichtig und blank; dünn gezogen wird sie heller
		vec3 s = mix(vec3(0.13, 0.05, 0.02), vec3(0.27, 0.115, 0.045), 0.45 * white + 0.35 * streak) * (0.55 + 0.6 * lit) + vec3(1.0, 0.9, 0.8) * spec * 0.5;
		ALBEDO = mix(ALBEDO, s * light, schoko);
		ALPHA = mix(ALPHA, COLOR.a * torn * mix(0.85, 1.0, streak), schoko);
	}
	if (weltall > 0.0) {
		vec3 s = mix(mix(vec3(0.03, 0.1, 0.32), vec3(0.16, 0.5, 1.0), streak), vec3(0.62, 0.42, 1.0), 0.75 * smoothstep(0.25, 0.9, life)) * (0.5 + 0.7 * white) + vec3(0.8, 0.9, 1.0) * (spec * 0.6 + 0.5 * smoothstep(0.75, 0.95, streak));
		ALBEDO = mix(ALBEDO, s, weltall);
	}
	if (lava > 0.0) {
		// an der Kante gelbweiß, im Flug kühlt sie ab und reißt zu roten Fetzen
		float h = mix(1.0, 0.42, smoothstep(0.0, 0.75, life)) * (0.75 + 0.35 * streak) - 0.12 * (1.0 - torn);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		h *= 0.72;            // schneidet bei 1 ab: durchsichtiges Gelb über Schwarz wird sonst oliv
#endif
		ALBEDO = mix(ALBEDO, glut(h), lava);
		ALPHA = mix(ALPHA, COLOR.a * torn * mix(0.7, 1.0, streak), lava);
	}
}
