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
#ifdef SPUR
uniform sampler2D spur_tex : filter_linear_mipmap_anisotropic, repeat_enable;    // spuren.png
varying vec3 v_quer;
varying float v_kraft;
varying float v_seite;                 // -1 = Streifen gespiegelt (rechter und linker Fuß)
varying vec3 v_oben;
#endif
uniform vec4 area_rect;   // dE0, dN0, dE1, dN1 relativ zum T2-Startmast
uniform vec4 core_rect;
uniform vec2 dir_u;       // T2-Richtung in (E, N)
uniform float brightness = 1.0;
global uniform float snow;          // Schneedecke 0..1 (Weather, project.godot [shader_globals])

varying vec2 v_rel;
varying float v_h;
varying vec2 v_xz;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_rel = vec2(-wp.z * dir_u.x + wp.x * dir_u.y, -wp.z * dir_u.y - wp.x * dir_u.x);
	v_h = wp.y;
	v_xz = wp.xz;
#ifdef SPUR
	v_quer = (MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz;
	v_kraft = COLOR.a;
	v_seite = COLOR.r * 2.0 - 1.0;
	v_oben = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// ein wenig zur Kamera gezogen (Ort im Bild bleibt gleich): liegt immer knapp über dem Gelände
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.993, 1.0);
#endif
}

vec2 rect_uv(vec4 r) {
	return vec2((v_rel.x - r.x) / (r.z - r.x), (r.w - v_rel.y) / (r.w - r.y));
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
	if (m > 0.004) {
		vec3 s = textureGrad(sand_tex, suv, sdx, sdy).rgb;
		// zweite, gedrehte Lesung in anderer Größe: bricht die sichtbare Wiederholung in der Ferne
		vec2 q = vec2(suv.x * 0.21 - suv.y * 0.11, suv.x * 0.11 + suv.y * 0.21);
		float fleck = textureGrad(sand_tex, q, sdx * 0.24, sdy * 0.24).b - 0.5;
		float gross = textureGrad(sand_tex, q.yx * 0.23, sdx * 0.055, sdy * 0.055).b - 0.5;     // Flecken von 5 bis 15 m
		// Rand zum Grün: die Maske ist weich (ca. 1,5 m, master.py SAND_WEICH), Rauschen in zwei Größen macht Zungen, Inseln und gestreute Körner daraus
		float rauh = (fleck * 3.5 + (s.b - 0.5) * 1.5) * 4.0 * m * (1.0 - m);
		sand = mix(smoothstep(0.2, 0.8, m + rauh), smoothstep(0.0, 1.0, m), 0.3);   // dazu ein feiner Sandschleier
		// Spuren: d = Neigung (xy) und Helligkeit (z)
		vec2 ks = (uc - spur_rect.xy) / (spur_rect.zw - spur_rect.xy);
		vec3 sp = all(greaterThan(ks, vec2(0.0))) && all(lessThan(ks, vec2(1.0))) ? textureLod(spur_karte, ks, 0.0).rgb : vec3(0.0);
		float platt = smoothstep(0.0, 1.0, sp.g * (1.0 + fleck * 2.0));
		vec3 d = vec3(s.rg - 0.5, s.b);
		float tritt = clamp(sp.r * (1.0 + fleck * 2.0) + smoothstep(0.03, 0.16, gross + fleck * 0.3) * 0.5, 0.0, 1.0) * (1.0 - platt);
		if (tritt > 0.02) {
			vec3 tt = textureGrad(tritt_tex, suv * (SAND_TILE / TRITT_TILE), sdx * (SAND_TILE / TRITT_TILE), sdy * (SAND_TILE / TRITT_TILE)).rgb;
			d = mix(d, vec3((tt.rg - 0.5) * (1.7 + 0.7 * sp.r), tt.b), tritt);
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
		vec3 sc = sand_color * (0.6 + 0.8 * d.z) * (1.0 + fleck * 0.25 + gross * 0.4);
		sc *= mix(hollow_color, vec3(1.0), smoothstep(0.25, 0.55, d.z));
		// Verfärbungen: gemalt, dazu ganz schwach von selbst
		sc *= mix(vec3(1.0), stain_color, clamp(sp.b * (0.75 + (fleck + gross) * 2.5) + clamp(-gross * 1.5 - 0.06, 0.0, 0.2), 0.0, 1.0));
#ifdef SPUR
		vec3 n = normalize(v_oben);            // gespiegelte Abdrücke zeigen sonst nach unten
#else
		vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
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
		col = mix(col, sc, sand);
		n += vec3(d.x, 0.0, -d.y) * sand * anteil;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	// unter Wasser: heller Kies, wird vom Wasser ohnehin verdeckt
	col = mix(col, vec3(0.45, 0.5, 0.42), smoothstep(-0.05, -0.6, v_h));
	// Schnee: alles über dem Wasser, flache Stellen voll
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	col = mix(col, vec3(0.86, 0.88, 0.92), snow * smoothstep(0.1, 0.5, v_h) * clamp(0.5 + wn.y * 0.6, 0.0, 1.0));
	ALBEDO = col * brightness;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
