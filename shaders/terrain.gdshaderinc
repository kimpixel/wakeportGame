// Gelände (terrain.gdshader) und, mit SPUR, die dünnen Netze für Reifenprofil und Fußabdrücke im Strand-Modus
// (terrain_spur.gdshader): sie zeigen denselben Boden, nur mit zusätzlichem Relief – darum sieht man keinen Rand.

// Luftbilder (DOP20, Hessen) – Nord oben, in UTM ausgerichtet.
uniform sampler2D dop_wide : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D dop_core : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Strandboden, in Blender gemalt (tools/strand/boden.py): Maske wie dop_core ausgerichtet, r = Sand, g = Gras, b = Erde,
// r und b zugleich voll = grauer Schotter (so reichen drei Kanäle; ein Übergang Sand/Erde kommt zusammen nie über 1).
// Sandtextur (build_sand.py): rg = Neigung, b = Helligkeit. Wiese (build_wiese.py): r = Gras, g = Erde, b = trocken
uniform sampler2D sand_mask : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D sand_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sand_color = vec3(0.658, 0.558, 0.413);   // setzt Terrain (SAND_COLOR), wie SAND in boden.py
uniform sampler2D meadow_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 grass_color = vec3(0.09, 0.15, 0.03);      // setzt Terrain (GRASS_COLOR …), wie GRAS … in boden.py
uniform vec3 dry_color = vec3(0.3, 0.26, 0.1);
uniform vec3 earth_color = vec3(0.16, 0.1, 0.055);
uniform vec3 gravel_color = vec3(0.2, 0.195, 0.19);
const float SAND_TILE = 4.0;        // m
const float TRITT_TILE = 5.2;
uniform sampler2D tritt_tex : filter_linear_mipmap_anisotropic, repeat_enable;   // tief zertretener Sand (build_sand.py)
// Spurenkarte aus Blender (strand_panel.py): r = zertreten, g = platt gefahren, b = Verfärbung; spur_rect = Ausschnitt in der dop_core-UV
uniform sampler2D spur_karte : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform vec4 spur_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 stain_color = vec3(0.80, 0.60, 0.40);      // Verfärbung (mal Sandfarbe), setzt Terrain
uniform vec3 hollow_color = vec3(0.90, 0.80, 0.68);     // dunkle Mulden sind etwas wärmer
// Nur im Strand-Modus am Desktop (Terrain.set_near), beim Fahren 0 = kostet nichts: echte Tiefe der Abdrücke (Parallaxe),
// Schatten in den Mulden und einzelne Körner. sand_hoehe: r = sand_tex, g = tritt_tex, 0..1 = -HUB/2..HUB/2 (build_sand.py)
uniform float tiefe = 0.0;
uniform sampler2D sand_hoehe : filter_linear_mipmap, repeat_enable;
uniform sampler2D korn_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 sonne = vec4(0.0, 1.0, 0.0, 0.0);          // Richtung zur Sonne, w = wie stark sie scheint
const float HUB = 0.16;
const float KORN_TILE = 0.4;
#ifdef SPUR
uniform sampler2D spur_tex : filter_linear_mipmap_anisotropic, repeat_enable;    // spuren.png
const float ZUG = 0.007;                // Anteil, um den das Netz zur Kamera rückt
varying vec3 v_quer;
varying float v_kraft;
varying float v_seite;                 // -1 = Streifen gespiegelt (rechter und linker Fuß)
varying vec3 v_oben;
#endif
#ifdef KRATER
uniform vec2 mitte;                    // Spiel-x/z
uniform float zufall = 0.0;
uniform float rest = 1.0;              // 1 frisch .. 0 vom Regen zugespült
uniform float glut = 0.0;              // 1 glühend .. 0 kalt
varying vec3 v_krater;                 // Abstand / Radius, Gefälle nach außen, 0
#else
// Blitzkrater (BeachWeather): hier weicht das Gelände nach unten, darüber liegt ein eigenes feines Netz. xy = Ort, z = Radius
uniform vec4 krater[16];
uniform int krater_n = 0;
#endif
uniform vec4 area_rect;   // dE0, dN0, dE1, dN1 relativ zum T2-Startmast
uniform vec4 core_rect;
uniform vec2 dir_u;       // T2-Richtung in (E, N)
uniform float brightness = 1.0;
uniform float tropft = 0.0;         // 1 = es regnet: Tropfenringe in den Pfützen
uniform float nass = 0.0;           // Regen im Strand-Modus (BeachWeather): dunkler nasser Sand, Pfützen in den Senken
#include "res://shaders/rain_rings.gdshaderinc"
#include "res://shaders/roof.gdshaderinc"
global uniform float snow;          // Schneedecke 0..1 (Weather, project.godot [shader_globals])
global uniform float eis;         // Nikolaus-Session: Schnee bis an die Eiskante
global uniform float lava;          // Szenario „Lava“: Ascheschicht, am Ufer glüht der Boden
global uniform float schoko;        // Schoko-See: Pfefferminzwiese, Strand aus Kekskrümeln, am Ufer Schokolade
global uniform float weltall;       // Szenario „Weltraum“: Mondstaub mit Kratern, das Ufer leuchtet

varying vec2 v_rel;
varying float v_h;
varying vec2 v_xz;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_rel = vec2(-wp.z * dir_u.x + wp.x * dir_u.y, -wp.z * dir_u.y - wp.x * dir_u.x);
	v_h = wp.y;
	v_xz = wp.xz;
#ifdef KRATER
	v_krater = vec3(UV.x, UV2.y * rest, 0.0);
	VERTEX.y += UV2.x * rest;
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.998, 1.0);
#else
	for (int i = 0; i < krater_n; i++) {
		VERTEX.y -= 0.8 * step(distance(wp.xz, krater[i].xy), krater[i].z);
	}
#endif
#ifdef SPUR
	v_quer = (MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz;
	v_kraft = COLOR.a;
	v_seite = COLOR.r * 2.0 - 1.0;
	v_oben = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// ein wenig zur Kamera gezogen (Ort im Bild bleibt gleich): liegt immer knapp über dem Gelände. Am Rand (COLOR.g = 0) nicht, dort
	// läuft das Netz in den Boden aus: eine Kante in der Bildtiefe werfen die Kontaktschatten sonst als Rechteck auf den Sand
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * (1.0 - ZUG * COLOR.g), 1.0);
#endif
}

vec2 rect_uv(vec4 r) {
	return vec2((v_rel.x - r.x) / (r.z - r.x), (r.w - v_rel.y) / (r.w - r.y));
}

// Höhe des Sandreliefs in m
float relief(vec2 p, float tritt, float lod) {
	float a = textureLod(sand_hoehe, p / SAND_TILE, lod).r;
	float b = tritt > 0.02 ? textureLod(sand_hoehe, p / TRITT_TILE, lod).g : a;
	return (mix(a, b, tritt) - 0.5) * HUB;
}

// Mondkrater: je Zelle einer, verschieden groß. xy = Anstieg der Höhe, z = Helligkeit (Mulde dunkler, Wall heller)
vec3 mondkrater(vec2 p, float zelle) {
	vec2 c0 = floor(p / zelle);
	vec3 s = vec3(0.0, 0.0, 1.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = c0 + vec2(float(i), float(j));
			vec3 h = fract(vec3(c.xyx) * 0.1031);
			h += dot(h, h.yzx + 33.33);
			h = fract((h.xxy + h.yzz) * h.zyx);
			float r = zelle * (0.1 + 0.36 * h.z * h.z);
			vec2 q = p - (c + 0.25 + 0.5 * h.xy) * zelle;
			float l = length(q);
			float d = l / r;
			if (d < 1.6) {
				float steil = d < 0.8 ? d * 0.95 : mix(0.76, -0.5, smoothstep(0.8, 1.06, d)) * (1.0 - smoothstep(1.0, 1.6, d));
				s.xy += q / max(l, 0.001) * steil;
				s.z *= mix(1.0, mix(0.72, 1.22, smoothstep(0.55, 1.0, d)), (1.0 - smoothstep(1.05, 1.6, d)));
			}
		}
	}
	return s;
}

void fragment() {
	vec2 uw = rect_uv(area_rect);
	vec3 col = texture(dop_wide, clamp(uw, vec2(0.001), vec2(0.999))).rgb;
	vec2 uc = rect_uv(core_rect);
	vec2 edge = min(uc, 1.0 - uc);
	float core_w = clamp(min(edge.x, edge.y) * 20.0, 0.0, 1.0);
	if (core_w > 0.0) {
		col = mix(col, texture(dop_core, uc).rgb, core_w);
	}
	// Uferstreifen: Wo das Luftbild noch Wasser zeigt, das Gelände aber schon Land ist,
	// würde türkise Textur auf der Böschung liegen – dort nassen Ufersand zeigen.
	float watery = smoothstep(1.15, 1.45, min(col.g, col.b) / max(col.r, 0.02))
		* smoothstep(0.25, 0.35, col.b) * step(col.g * 0.85, col.b);   // nur helles Türkis, kein Waldschatten
	col = mix(col, vec3(0.55, 0.5, 0.4), watery * (1.0 - smoothstep(1.5, 3.0, v_h)));
	// Gemalter Sand. Ableitungen vorher, damit nur dort gelesen wird, wo auch Sand ist.
	vec2 suv = v_xz / SAND_TILE;
	vec2 sdx = dFdx(suv);
	vec2 sdy = dFdy(suv);
	vec3 mk = core_w > 0.0 ? texture(sand_mask, uc).rgb * core_w : vec3(0.0);
	float m = min(mk.r + mk.g + mk.b, 1.0);
	float sand = 0.0;
	float feucht = 0.0;                    // nasser Sand (Glanz)
	float pf = 0.0;                        // Pfütze
#ifdef KRATER
	float glas = 0.0;
#endif
	if (m > 0.004) {
		// zweite, gedrehte Lesung in anderer Größe: bricht die sichtbare Wiederholung in der Ferne
		vec2 q = vec2(suv.x * 0.21 - suv.y * 0.11, suv.x * 0.11 + suv.y * 0.21);
		float fleck = textureGrad(sand_tex, q, sdx * 0.24, sdy * 0.24).b - 0.5;
		float gross = textureGrad(sand_tex, q.yx * 0.23, sdx * 0.055, sdy * 0.055).b - 0.5;     // Flecken von 5 bis 15 m
		// Spuren: d = Neigung (xy) und Helligkeit (z)
		vec2 ks = (uc - spur_rect.xy) / (spur_rect.zw - spur_rect.xy);
		vec3 sp = all(greaterThan(ks, vec2(0.0))) && all(lessThan(ks, vec2(1.0))) ? textureLod(spur_karte, ks, 0.0).rgb : vec3(0.0);
		float platt = smoothstep(0.0, 1.0, sp.g * (1.0 + fleck * 2.0));
		float tritt = clamp(sp.r * (1.0 + fleck * 2.0) + smoothstep(0.03, 0.16, gross + fleck * 0.3) * 0.5, 0.0, 1.0) * (1.0 - platt);
#ifdef KRATER
		tritt = max(tritt, rest * (1.0 - smoothstep(1.0, 2.2, v_krater.x + fleck)));       // aufgewühlt
#endif
		// Nähe: der Blickstrahl läuft durchs Relief, bis er den Sand trifft; von dort ein zweiter zur Sonne
		vec2 ort = v_xz;
		float abstand = tiefe > 0.0 ? length(VERTEX) : 99.0;
		float schatten = 0.0;
		float kraft = tiefe * (1.0 - smoothstep(9.0, 15.0, abstand)) * (1.0 - platt * 0.8) * smoothstep(0.3, 0.8, m);
		if (kraft > 0.01) {
			vec3 blick = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
			vec2 schritt = blick.xz / max(blick.y, 0.22);
			float lod = clamp(log2(abstand * 0.45), 0.0, 4.0);
			float oben = 0.055;
			float vorher = 0.0;
			float y = oben;
			for (int i = 0; i < 14; i++) {
				float u = y - relief(v_xz + schritt * y * kraft, tritt, lod);
				if (u <= 0.0) {
					y += 0.01 * (-u) / max(vorher - u, 1e-5);
					break;
				}
				vorher = u;
				y -= 0.01;
			}
			ort += schritt * y * kraft;
			suv = ort / SAND_TILE;
			if (sonne.w > 0.01) {
				float h0 = relief(ort, tritt, lod);
				vec2 hin = sonne.xz / max(sonne.y, 0.12);
				for (int i = 1; i <= 7; i++) {
					float hoch = 0.0018 * float(i * i);
					schatten = max(schatten, (relief(ort + hin * hoch, tritt, lod) - h0 - hoch) / (0.003 + hoch * 0.25));
				}
				schatten = clamp(schatten, 0.0, 1.0) * kraft * sonne.w;
			}
		}
		vec3 s = textureGrad(sand_tex, suv, sdx, sdy).rgb;
		// Rand zum Grün: die Maske ist weich (ca. 1,5 m, master.py SAND_WEICH), Rauschen in zwei Größen macht Zungen, Inseln und gestreute Körner daraus
		float rauh = (fleck * 3.5 + (s.b - 0.5) * 1.5) * 4.0 * m * (1.0 - m);
		sand = mix(smoothstep(0.2, 0.8, m + rauh), smoothstep(0.0, 1.0, m), 0.3);   // dazu ein feiner Sandschleier
		vec3 d = vec3((s.rg - 0.5) * 1.5, s.b);
		if (tritt > 0.02) {
			vec3 tt = textureGrad(tritt_tex, suv * (SAND_TILE / TRITT_TILE), sdx * (SAND_TILE / TRITT_TILE), sdy * (SAND_TILE / TRITT_TILE)).rgb;
			d = mix(d, vec3((tt.rg - 0.5) * (2.2 + 0.6 * sp.r), tt.b), tritt);
		}
		d = mix(d, vec3(d.xy * 0.18, 0.53 + (d.z - 0.5) * 0.3 - 0.09 * smoothstep(0.62, 0.85, sp.g)), platt);   // Radspuren etwas dunkler
#ifdef SPUR
		vec4 k = texture(spur_tex, UV);
		vec3 quer = normalize(v_quer);
		d = mix(d, vec3(d.xy * 0.25, 0.5 + (d.z - 0.5) * 0.4), k.a * v_kraft);
		vec2 kn = (k.rg - 0.5) * 2.4 * v_kraft;
		d.xy += vec2(quer.x, -quer.z) * kn.x + vec2(-quer.z, -quer.x) * kn.y * v_seite;
		d.z += (k.b - 0.5) * v_kraft;
#endif
		if (tiefe > 0.0 && abstand < 9.0) {                    // einzelne Körner
			vec3 korn = texture(korn_tex, ort / KORN_TILE).rgb - 0.5;
			korn *= tiefe * (1.0 - smoothstep(4.0, 9.0, abstand));
			d += vec3(korn.xy * 0.8, korn.z * 0.9);
		}
		vec3 sc = sand_color * (0.6 + 0.8 * d.z) * (1.0 + fleck * 0.25 + gross * 0.4);
		sc *= mix(hollow_color, vec3(1.0), smoothstep(0.25, 0.55, d.z));
		sc *= 1.0 - 0.45 * schatten;
		// Verfärbungen: gemalt, dazu ganz schwach von selbst
		sc *= mix(vec3(1.0), stain_color, clamp(sp.b * (0.75 + (fleck + gross) * 2.5) + clamp(-gross * 1.5 - 0.06, 0.0, 0.2), 0.0, 1.0));
#ifdef SPUR
		vec3 n = normalize(v_oben);            // gespiegelte Abdrücke zeigen sonst nach unten
#else
		vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
#endif
#ifdef KRATER
		vec2 weg = v_xz - mitte;
		float wi = atan(weg.y, weg.x);
		vec2 aus = weg / max(length(weg), 0.02);
		n = normalize(n - vec3(aus.x, 0.0, aus.y) * v_krater.y);
		// feuchter Sand aus der Tiefe: in der Mulde und als Strahlen nach außen geworfen
		float strahl = smoothstep(-0.1, 1.1, sin(wi * 7.0 + zufall) + 0.7 * sin(wi * 12.0 + zufall * 3.0) + fleck * 5.0 + (s.b - 0.5) * 2.0);
		float auswurf = mix(1.0, strahl, smoothstep(0.8, 1.35, v_krater.x)) * (1.0 - smoothstep(1.2, 2.5, v_krater.x));
		sc *= mix(vec3(1.0), vec3(0.44, 0.38, 0.32), auswurf * rest);
		// Mitte verschmort, der Quarz zu Glas geschmolzen
		float ruf = v_krater.x + (s.b - 0.5) * 0.5 + fleck * 0.5;
		sc *= mix(1.0, 0.22, (1.0 - smoothstep(0.15, 0.75, ruf)) * rest);
		glas = (1.0 - smoothstep(0.08, 0.27, ruf)) * rest;
#endif
		// nasser Saum am Wasser; an Abbruchkanten liegt feuchter, dunklerer Sand frei
		sc *= mix(0.62, 1.0, smoothstep(0.05, 0.4, v_h)) * mix(vec3(0.76, 0.70, 0.63), vec3(1.0), smoothstep(0.72, 0.93, n.y));
		float anteil = 1.0;                                    // Sand gegen Gras und Erde
		if (mk.g + mk.b > 0.004) {
			vec3 w = textureGrad(meadow_tex, suv, sdx, sdy).rgb;
			// Übergänge untereinander ebenfalls ausgefranst: das Rauschen entscheidet, wer gewinnt
			vec3 g = pow(max(mk + vec3(-1.0, 1.0, 0.4) * (fleck * 1.6 + (w.r - 0.5) * 0.5) * 4.0 * mk * (1.0 - mk), 0.0), vec3(5.0));
			g /= max(g.r + g.g + g.b, 1e-6);
			vec3 gras = mix(grass_color, dry_color, clamp((w.b - 0.45) * 1.5 + fleck * 2.0, 0.0, 0.85)) * (0.35 + 1.3 * w.r);
			vec3 erde = earth_color * (0.45 + 1.1 * w.g) * (1.0 + fleck * 0.8);
			sc = sc * g.r + gras * g.g + erde * g.b;
			anteil = g.r;
			// Schotter: feine graue Steinchen (Erdtextur in halber Größe), am Rand mit Sand verweht
			float schotter = smoothstep(0.25, 0.75, mk.r + mk.b - 1.0 + (fleck * 2.0 + (w.g - 0.5) * 0.7) * mk.b * (1.0 - mk.b) * 4.0);
			if (schotter > 0.004) {
				float st = textureGrad(meadow_tex, suv.yx * 2.3, sdx.yx * 2.3, sdy.yx * 2.3).g;
				sc = mix(sc, gravel_color * (0.45 + 1.1 * st) * (1.0 + fleck * 0.7 + gross * 0.8), schotter);
				anteil = mix(anteil, 0.12, schotter);
			}
		}
		float nass_hier = nass;
		if (nass > 0.0 && dach_an) {              // unter Dächern trocken, am Rand ausgefranst
			float frei = 0.0;
			for (int k = 0; k < 4; k++) {
				vec2 o = (vec2(float(k & 1), float(k >> 1)) - 0.5) * 0.3 + fleck * 0.8;
				frei += step(roof_y(v_xz + o), v_h + 1.0) * 0.25;
			}
			nass_hier *= frei;
		}
		feucht = nass_hier;
		if (nass_hier > 0.0) {
			sc *= mix(vec3(1.0), vec3(0.50, 0.44, 0.38), nass_hier);
			// Wasser steht, wo es eben ist: in großen flachen Senken, in Fahrspuren und zuerst in den Tritten
			float senke = 0.5 - textureLod(sand_tex, q.yx * 0.17 + 0.37, 5.0).b;        // unscharf gelesen: runde, zusammenhängende Lachen
			float tief = senke * 2.0 - fleck * 0.10 + (0.5 - s.b) * 0.04 + sp.g * 0.03;
			pf = smoothstep(0.125, 0.14, tief + 0.045 * nass_hier) * smoothstep(0.3, 0.8, nass_hier / nass) * smoothstep(0.975, 0.992, n.y) * smoothstep(0.35, 0.6, v_h) * sand * anteil;
			sc *= 1.0 - 0.45 * max(pf, 0.6 * smoothstep(0.07, 0.13, tief + 0.045 * nass_hier) * nass_hier);
			d.xy *= 1.0 - pf;
			float weit = length((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
			if (pf > 0.01 && weit < 24.0) {
				d.xy += rain_rings(v_xz * 1.6, TIME).xy * vec2(1.0, -1.0) * 0.22 * pf * (1.0 - smoothstep(10.0, 24.0, weit)) * nass_hier * tropft;
			}
		}
		col = mix(col, sc, sand);
		n += vec3(d.x, 0.0, -d.y) * sand * anteil;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	// unter Wasser: heller Kies, wird vom Wasser ohnehin verdeckt
	col = mix(col, vec3(0.45, 0.5, 0.42), smoothstep(-0.05, -0.6, v_h));
	// Schnee: alles über dem Wasser, flache Stellen voll
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	col = mix(col, vec3(0.86, 0.88, 0.92), snow * smoothstep(mix(0.1, -0.12, eis), mix(0.5, 0.06, eis), v_h) * clamp(0.5 + wn.y * 0.6, 0.0, 1.0));
	ALBEDO = col * brightness;
	if (lava > 0.0) {
		float asche = dot(col, vec3(0.3, 0.59, 0.11));
		ALBEDO = mix(ALBEDO, vec3(0.5, 0.45, 0.43) * asche * 0.75 * brightness, lava * 0.85);
	}
	if (schoko > 0.0) {
		float g = dot(col, vec3(0.3, 0.59, 0.11));
		vec3 naschen = mix(vec3(0.16, 0.5, 0.3) * (0.5 + 2.2 * g), vec3(0.78, 0.5, 0.27) * (0.3 + 0.95 * g), sand);
		naschen = mix(naschen, vec3(0.11, 0.042, 0.017), smoothstep(0.16, 0.05, v_h));
		ALBEDO = mix(ALBEDO, naschen * brightness, schoko);
	}
	float ufer_licht = 0.0;
	if (weltall > 0.0) {
		float g = dot(col, vec3(0.3, 0.59, 0.11));
		float weit = length((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
		vec3 gross = mondkrater(v_xz, 7.0);
		vec3 klein = weit < 60.0 ? mondkrater(v_xz + 41.0, 1.7) : vec3(0.0, 0.0, 1.0);
		float k2 = 1.0 - smoothstep(25.0, 60.0, weit);
		vec3 staub = mix(vec3(0.24, 0.23, 0.27), vec3(0.46, 0.45, 0.5), sand) * (0.55 + 1.1 * g) * gross.z * mix(1.0, klein.z, k2);
		ALBEDO = mix(ALBEDO, staub * brightness, weltall);
		vec3 mn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		mn -= vec3(gross.x, 0.0, gross.y) * 0.75 + vec3(klein.x, 0.0, klein.y) * 0.6 * k2;
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(normalize(mn), 0.0)).xyz, weltall));
		ufer_licht = weltall * (1.0 - smoothstep(0.02, 0.3, v_h)) * smoothstep(-0.5, -0.05, v_h);
	}
	ROUGHNESS = mix(mix(0.95, 0.68, feucht * sand), 0.04, pf);
	SPECULAR = mix(0.2, 0.5, max(pf, feucht * sand * 0.5));
#ifdef KRATER
	ROUGHNESS = mix(ROUGHNESS, 0.18, glas);
	SPECULAR = mix(SPECULAR, 0.6, glas);
	EMISSION = mix(vec3(0.9, 0.06, 0.0), vec3(1.0, 0.42, 0.08), glut) * glas * glut * 3.0;
#else
	EMISSION = vec3(1.1, 0.14, 0.01) * lava * (1.0 - smoothstep(0.0, 0.55, v_h)) * smoothstep(-0.6, -0.1, v_h) + vec3(0.05, 0.3, 0.55) * ufer_licht * 0.5;
#endif
}
