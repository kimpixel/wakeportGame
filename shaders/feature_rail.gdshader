shader_type spatial;
// Schwarzes Rail (Rohr, Halbrund-Rail, Rail im Transition Rail, schwarze Gleitflächen):
//  * matter Kunststoff/Pulverlack, kaum Glanz
//  * viele feine Kratzer längs (von Brettkanten und Finnen), oben auf der Gleitfläche am meisten
//  * vom Wasser aus verdreckt wie die weißen Teile (water_dirt)
// Längs = Achse des Rails: bei Rohren aus Util.beam (Einheitszylinder, Höhe gestreckt) lokal Y, sonst lokal -Z.

uniform vec3 base_color : source_color = vec3(0.06, 0.06, 0.07);
uniform bool tube = false;           // Zylinder aus Util.beam: Achse lokal Y, Länge = Streckung der Y-Achse
uniform float tube_r = 0.05;         // Radius des Rohrs (m), für den Umfang
uniform float seed = 0.0;            // Zufall je Teil (0..20)

varying vec3 mp;                     // Position im Mesh
varying vec3 wp;                     // Weltposition
varying vec3 wn;                     // Welt-Normale
varying float axis_len;              // Streckung der Rohrachse

uniform vec3 schwimm = vec3(0.0);     // schwimmendes Feature (FeatureRaft): Hebung bei x = z = 0 und Neigung, der Schmutzrand geht mit
global uniform float feature_light;  // Dämmerung/Nacht: helles Weiß abdunkeln (Weather, project.godot [shader_globals])
global uniform float feature_reflect; // Helligkeit der Spiegelung, nur im Web gebraucht (FeatureSet.dim_probe)
global uniform float eis;             // Nikolaus-Session: bereift
global uniform float lava;            // Der Boden ist Lava: das Rail glüht
global uniform float schoko;          // Schoko-See: Zuckerstange
global uniform float weltall;         // Szenario „Weltraum“: Leuchtröhre
#include "res://shaders/glut.gdshaderinc"
#include "res://shaders/feature_common.gdshaderinc"
#include "res://shaders/feature_weltall.gdshaderinc"

void vertex() {
	mp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	axis_len = length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	float sd = seed;
	// c.x = quer (m, um den Umfang), c.y = längs (m)
	vec2 c;
	if (tube) {
		c = vec2(atan(mp.z, mp.x) * tube_r, mp.y * axis_len);
	} else {
		c = vec2(mp.x, -mp.z);
	}
	vec3 col = base_color;
	float rough = 0.78;
	// leicht fleckig: ausgeblichen von Sonne, Wachs- und Kalkreste
	float mott = fbm(vec3(c.x * 4.0, c.y * 0.5, sd));
	col *= mix(0.85, 1.35, smoothstep(0.3, 0.8, mott));
	rough += (mott - 0.5) * 0.12;
	// oben (Gleitfläche) zerkratzt, unten kaum
	float top = smoothstep(-0.3, 0.75, normalize(wn).y);
	// Kratzer: sehr fein, lang gezogen, mehrere Lagen mit leicht verschiedener Richtung
	float s1 = noise(vec3(c.x * 150.0, c.y * 0.7, 2.3 + sd));
	float s2 = noise(vec3((c.x + c.y * 0.012) * 260.0 + 5.0, c.y * 1.3, 6.1 + sd));
	float s3 = noise(vec3((c.x - c.y * 0.02) * 80.0 + 11.0, c.y * 2.2, 9.7 + sd)) * smoothstep(0.35, 0.65, noise(vec3(c.x * 3.0, c.y * 0.8, sd + 4.0)));
	// in der Ferne (Linien feiner als ein Pixel) ausblenden, sonst Moiré; dann nur noch etwas heller
	float px = fwidth(c.x);
	float aa1 = 1.0 - smoothstep(0.35, 0.8, px * 150.0);
	float aa2 = 1.0 - smoothstep(0.35, 0.8, px * 260.0);
	float aa3 = 1.0 - smoothstep(0.35, 0.8, px * 80.0);
	float fine = smoothstep(0.8, 0.95, s1) * aa1 + smoothstep(0.82, 0.95, s2) * aa2 * 0.8;
	float deep = smoothstep(0.88, 0.97, s3) * aa3;
	col = mix(col, vec3(0.11), (1.0 - aa2) * 0.3 * top);
	float scratch = clamp(fine * 0.7 + deep, 0.0, 1.0) * mix(0.25, 1.0, top);
	// Kratzer im schwarzen Kunststoff sind heller grau und rauer
	col = mix(col, vec3(0.2, 0.2, 0.2), scratch * 0.55);
	rough = mix(rough, 0.9, scratch * 0.6);
	// abgeriebene, etwas glattere Laufspur oben in der Mitte
	float wear = smoothstep(0.85, 1.0, normalize(wn).y) * smoothstep(0.35, 0.7, noise(vec3(c.x * 30.0, c.y * 0.3, sd + 2.0)));
	rough = mix(rough, 0.6, wear * 0.5);
	col = water_dirt(col, wp.y - schwimm.x - dot(schwimm.yz, wp.xz), vec3(c.x, mp.y, c.y), sd, 1.0, rough);
	if (eis > 0.0) {
		// Reif: an den Seiten dicht, die Gleitfläche oben ist blank gefahren und bleibt schwarz
		float kalt = fbm(vec3(c.x * 7.0, c.y * 1.9, sd + 1.0));
		float korn = noise(vec3(c.x * 120.0, c.y * 120.0, sd));
		float reif = smoothstep(0.34, 0.72, kalt + (korn - 0.5) * 0.12) * mix(0.75, 0.16, smoothstep(0.35, 0.9, normalize(wn).y)) * eis;
		col = mix(col, vec3(0.5, 0.6, 0.69), reif);
		rough = mix(rough, 0.95, reif);
	}
	ALBEDO = col * feature_light;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	SPECULAR = 0.3 * feature_light;
	if (lava > 0.0) {
		// hell glühendes Stahlrohr (Nutzervorgabe): oben gelb, zu den Seiten hin orange, so bleibt es rund; wenig dunkler Zunder
		float zone = noise(vec3(c.y * 0.55, sd, 1.0)) * 0.6 + noise(vec3(c.y * 1.9, c.x * 2.0, sd + 7.0)) * 0.4;
		float h = mix(0.76, 0.92, smoothstep(0.3, 0.75, zone)) * (0.97 + 0.03 * sin(TIME * 0.6 + sd + c.y * 0.8));
		h *= mix(0.68, 1.0, smoothstep(0.1, 0.9, dot(NORMAL, VIEW))) * mix(0.84, 1.0, top);
		h += scratch * 0.05;
		h -= 0.2 * smoothstep(0.66, 0.82, noise(vec3(c.x * 34.0, c.y * 9.0, sd + 3.0))) * aa3;
		ALBEDO = mix(ALBEDO, vec3(0.045, 0.036, 0.034), lava);
		EMISSION = glut(h) * lava;
	}
	if (schoko > 0.0) {
		// Zuckerstange: breite rote und dünne rote Streifen laufen schräg um das weiße Rohr
		float um = tube ? atan(mp.z, mp.x) / TAU : c.x * 1.1;
		float s = c.y / 0.6 + um;
		float w = (fwidth(c.y) + (tube ? fwidth(mp.x) + fwidth(mp.z) : fwidth(c.x))) / 0.6 + 0.004;
		float q = abs(fract(s) - 0.5);
		float rot = smoothstep(0.27 - w, 0.27 + w, q);
		rot = max(rot, 1.0 - smoothstep(0.03, 0.03 + w, abs(q - 0.12)));
		rot = mix(rot, 0.5, smoothstep(0.15, 0.4, w));
		vec3 zucker = mix(vec3(0.93, 0.9, 0.87), vec3(0.78, 0.02, 0.045), rot);
		zucker = mix(zucker, zucker * 0.8, scratch * 0.5);
		ALBEDO = mix(ALBEDO, zucker * feature_light, schoko);
		ROUGHNESS = mix(ROUGHNESS, 0.16, schoko);
		SPECULAR = mix(SPECULAR, 0.5 * feature_light, schoko);
	}
	if (weltall > 0.0) {
		// Leuchtröhre: in der Mitte fast weiß, zum Rand hin die volle Farbe; dunkle Fassungen alle 2 m
		vec3 neon = leuchtfarbe(sd + 0.9);
		float mitte = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fass = smoothstep(0.045, 0.045 + fwidth(c.y), abs(fract(c.y / 2.0 + 0.5) - 0.5) * 2.0);
		float l = (0.85 + 0.15 * sin(TIME * 1.2 - c.y * 0.9 + sd)) * (1.0 - scratch * 0.35);
		ALBEDO = mix(ALBEDO, mix(vec3(0.1, 0.105, 0.12), neon * 0.25, fass), weltall);
		EMISSION = mix(neon * 0.95, mix(neon, vec3(1.0), 0.72) * 1.35, pow(mitte, 2.5)) * l * fass * station_licht * weltall;
		ROUGHNESS = mix(ROUGHNESS, 0.25, weltall);
	}
	if (CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		RADIANCE = vec4(0.0, 0.0, 0.0, 1.0 - min(feature_reflect, 1.0));      // Web: Spiegelung dämpfen (Desktop: Util.probe_dim)
	}
}
