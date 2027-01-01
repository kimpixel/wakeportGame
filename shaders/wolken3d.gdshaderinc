// Plastische Wolken (alle Szenarien, nur Desktop-Renderer): eine Schicht von decke_h bis decke_h + vol_dicke,
// durch die je Bildpunkt in Schritten gegangen wird. Wo Wolken stehen, sagt decke() (wolkendecke.gdshaderinc, dieselbe Karte wie
// für die Lichtstrahlen), Ballen und Fetzen kommen aus zwei 3D-Rauschbildern. Regler: F4, Bereich „Wolken 3D“ (Weather.VOL_*).
uniform float vol_an = 0.0;             // 0 … 1, blendet ein, sobald die Rauschbilder fertig sind
uniform bool vol_halb = true;           // in halber Auflösung rechnen (viel schneller, Wolken sind weich)
uniform sampler3D vol_form : repeat_enable, filter_linear;     // große Ballen, 0..1
uniform sampler3D vol_fein : repeat_enable, filter_linear;     // Fetzen am Rand, 0..1
uniform int vol_schritte = 160;
uniform int vol_licht_schritte = 8;
uniform float vol_dicke = 650.0;        // m
uniform float vol_dichte = 0.03;        // Trübung je m im Inneren
uniform float vol_bauch = 0.0;          // Unterseite hängt verschieden tief (Regen, Gewitter): Anteil der Schicht
uniform float vol_ballen = 0.42;
uniform float vol_ballen_m = 1500.0;    // m je Kachel (ca. 5 Ballen)
uniform vec3 vol_ort = vec3(0.0);       // Kacheln: Zug der Ballen
uniform float vol_weich = 0.16;         // Rand: klein = fest umrissen, groß = weich und verhangen (Gewitter)
uniform float vol_fetzen = 0.2;
uniform float vol_fetzen_m = 330.0;
uniform float vol_wirbel = 200.0;       // m, so weit wird der Umriss verzogen
uniform float vol_sonne = 1.0;
uniform float vol_himmel = 1.0;
uniform float vol_saum = 1.0;           // leuchtende Ränder zur Sonne hin
uniform float vol_dunst = 9000.0;       // m, ab hier verschwinden sie im Dunst
uniform float vol_quellen = 0.0;        // m, Ballen quellen langsam nach oben

float vol_remap(float v, float a, float b) {
	return clamp((v - a) / max(b - a, 1e-4), 0.0, 1.0);
}

// Dichte 0..1 an einer Stelle; fein = mit Fetzen am Rand (für die Schritte zum Licht genügt es grob)
float vol_wolke(vec3 p, vec3 cam, vec2 schief, float lod, bool fein) {
	float y = (p.y - decke_h) / vol_dicke;
	if (y <= 0.0 || y >= 1.0) {
		return 0.0;
	}
	// Die Karte gibt nur die großen Formen (grobe Stufe, feine würden senkrecht zu Streifen). Der Riss um die Sonne läuft schräg
	// zur Sonne hin durch die Schicht, sonst schaute man nicht hindurch
	vec2 auf = schief * (p.y - decke_h);
	vec3 q = vec3(p.x + decke_zug.x, p.y - vol_quellen, p.z + decke_zug.y);
	// Umriss verwirbeln: an den steilen Rändern um die Sonne griffen die Fetzen unten sonst kaum, die Wolke sah dort glatt aus
	vec2 wirbel = vec2(textureLod(vol_fein, q / 900.0, 0.0).r, textureLod(vol_fein, q.zxy / 900.0 + 0.37, 0.0).r) * 1.0
		+ vec2(textureLod(vol_fein, q.yzx / 300.0, 0.0).r, textureLod(vol_fein, q.xzy / 300.0 + 0.61, 0.0).r) * 0.45 - 0.85;
	float n = decke(p.xz + wirbel * vol_wirbel, 4.5 + lod * 0.5, cam.xz + schief * (decke_h - cam.y) + auf, schief);
	if (n < -0.16) {
		return 0.0;
	}
	float form = smoothstep(0.25, 0.85, textureLod(vol_form, p / vol_ballen_m + vol_ort, 0.0).r);
	if (vol_bauch > 0.0) {
		// hängende Bäuche: große Beulen und kleinere dazwischen, manche Stellen reichen weit herunter
		float tief = smoothstep(0.3, 0.8, textureLod(vol_form, vec3(q.x, p.y + vol_quellen * 0.5, q.z) / 4600.0, 0.0).r) * 0.65
			+ smoothstep(0.3, 0.8, textureLod(vol_form, vec3(q.z, p.y + vol_quellen, q.x) / 1900.0 + 0.4, 0.0).r) * 0.35;
		float boden = vol_bauch * (1.0 - tief);
		y = (y - boden) / (1.0 - boden);
		if (y <= 0.0) {
			return 0.0;
		}
	}
	// flacher Boden, oben gewölbt: je dichter die Karte, desto höher der Turm
	float hoehe = n * 4.2 + (form - 0.5) * vol_ballen * 2.0;
	float d = hoehe - y * 0.95 + 0.06;
	d = min(d, hoehe + 0.02) * smoothstep(0.0, 0.07, y + (form - 0.5) * 0.05);
	if (d <= 0.0) {
		return 0.0;
	}
	if (fein) {
		float f = textureLod(vol_fein, q / vol_fetzen_m, 0.0).r * 0.42
			+ textureLod(vol_fein, q.zxy / (vol_fetzen_m * 0.37), 0.0).r * 0.34 + textureLod(vol_fein, q.yzx / (vol_fetzen_m * 0.13), 0.0).r * 0.24;
		f = smoothstep(0.2, 0.85, f);
		d -= mix(f, 1.0 - f, clamp(y * 9.0, 0.0, 1.0)) * vol_fetzen * (1.0 - smoothstep(0.15, 0.9, d));   // unten faserig, oben blumig
	}
	return smoothstep(0.0, vol_weich, d);
}

float vol_hg(float c, float g) {
	return (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * c, 1e-4), 1.5);
}

// Trübung auf dem Weg zur Sonne, Schritte werden länger
float vol_schatten(vec3 p, vec3 sd, vec3 cam, vec2 schief) {
	float tau = 0.0;
	float s = 0.0;
	float ds = vol_dicke * 0.9 / (float(vol_licht_schritte) * float(vol_licht_schritte));
	for (int i = 0; i < vol_licht_schritte; i++) {
		float l = ds * float(2 * i + 1);
		tau += vol_wolke(p + sd * (s + l * 0.5), cam, schief, 1.0, i < 3) * l;
		s += l;
	}
	return tau * vol_dichte;
}

uniform vec3 vol_blitz_farbe = vec3(0.62, 0.7, 1.0);     // Licht in den Wolken: Blitz bläulich, Vulkan orange (Lava)

// Farbe (schon mit Deckung malgenommen) und Durchsicht a. wuerfel = Versatz 0..1 gegen Stufen
vec4 vol_wolken(vec3 cam, vec3 dir, vec3 sd, vec3 sonne_farbe, vec3 oben, vec3 unten, vec3 ferne, vec4 blitz, float wuerfel) {
	if (dir.y <= 0.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	// Knapp über dem Horizont ist die Wolkenschicht zu weit weg für einzelne Wolken: dort gehen sie in gleichmäßigen Dunst über.
	// Früher hörten sie einfach auf, das war ein heller Streifen über dem Wald
	float tief = dir.y;
	float rand = max(0.013, (decke_h - cam.y) / (vol_dunst * 2.9));
	float schleier = 1.0 - smoothstep(rand, rand * 1.8 + 0.02, tief);
	float dunst_a = smoothstep(0.25, 1.0, decke_menge);         // Durchsicht dort: je nach Bedeckung
	if (tief <= rand) {
		return vec4(ferne * (1.0 - dunst_a), dunst_a);
	}
	float t0 = (decke_h - cam.y) / dir.y;
	float t1 = min((decke_h + vol_dicke - cam.y) / dir.y, t0 + 9000.0);
	if (t0 > vol_dunst * 3.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec2 schief = sd.xz / max(sd.y, 0.1);
	float ds = (t1 - t0) / float(vol_schritte);
	float lod = clamp(log2(t0 / 2500.0), 0.0, 4.0);
	float c = dot(dir, sd);
	// zur Sonne hin stark gestreut (leuchtende Säume), dazu ein breiter Anteil; drei Stufen Mehrfachstreuung
	float ph[3];
	float g = 1.0;
	for (int k = 0; k < 3; k++) {
		ph[k] = mix(vol_hg(c, -0.15 * g), vol_hg(c, 0.55 * g), 0.55) + 0.22 * vol_saum * min(vol_hg(c, 0.86 * g), 14.0);
		g *= 0.5;
	}
	float durch = 1.0;
	vec3 farbe = vec3(0.0);
	float weg = 0.0;
	float gewicht = 0.0;
	float strecke = t0 + ds * wuerfel;
	for (int i = 0; i < vol_schritte; i++) {
		vec3 p = cam + dir * strecke;
		float d = vol_wolke(p, cam, schief, lod, true);
		if (d > 0.002) {
			float y = (p.y - decke_h) / vol_dicke;
			float tau = vol_schatten(p, sd, cam, schief);
			float puder = 1.0 - 0.75 * exp(-(d * 0.6 + tau) * 3.0);
			puder = mix(puder, 1.0, clamp(c * 0.5 + 0.5, 0.0, 1.0));      // gegen die Sonne leuchten dünne Ränder
			vec3 l = vec3(0.0);
			float a = 1.0;
			float b = 1.0;
			for (int k = 0; k < 3; k++) {
				l += sonne_farbe * a * ph[k] * exp(-tau * b);
				a *= 0.5;
				b *= 0.32;
			}
			l *= 0.42 * puder * vol_sonne;
			// Licht von oben: Gewitter nach Dicke, sonst nach Höhe. Weich gemischt, sonst springt der Himmel im Übergang
			float hell_y = smoothstep(0.0, mix(0.9, max(vol_bauch, 0.05) * 1.05, smoothstep(0.0, 0.1, vol_bauch)), y);
			l += mix(unten, oben, mix(hell_y, smoothstep(0.1, 0.85, exp(-tau * 0.9)), smoothstep(0.16, 0.75, vol_weich))) * mix(1.0, 0.55, d * (1.0 - y)) * vol_himmel;
			if (blitz.w > 0.0) {
				// Blitz in der Wolke: leuchtet von innen, dichte Stellen davor bleiben dunkler
				vec3 bv = p - blitz.xyz;
				l += vol_blitz_farbe * blitz.w * (4.5 / (1.0 + dot(bv, bv) / 90000.0) + 0.12) * mix(1.0, 0.45, d);
			}
			float tr = exp(-d * vol_dichte * ds);
			farbe += durch * (1.0 - tr) * l;
			weg += strecke * durch * (1.0 - tr);
			gewicht += durch * (1.0 - tr);
			durch *= tr;
			if (durch < 0.01) {
				durch = 0.0;
				break;
			}
		}
		strecke += ds;
	}
	// Ferne: die Wolken gehen im Dunst auf
	float nah = exp(-pow(weg / max(gewicht, 1e-4) / vol_dunst, 1.5)) * smoothstep(0.012, 0.06, tief);
	farbe = mix(ferne * (1.0 - durch), farbe, nah);
	return mix(vec4(farbe, durch), vec4(ferne * (1.0 - dunst_a), dunst_a), schleier);
}
