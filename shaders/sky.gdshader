shader_type sky;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
render_mode use_half_res_pass;     // plastische Wolken in halber Auflösung (vol_halb)
#endif
// Himmel mit Tageszeit und Wetter: Verlauf Horizont -> Zenit, Abend-/Morgenrot zur Sonne hin,
// Sonnenscheibe, ziehende Wolken (Bedeckungsgrad, bei Regen dunkle Wolkenballen), nachts Mond,
// Sterne, Milchstraße und die Lichtglocke von Frankfurt; Extras: Regenbogen, Kondensstreifen.

uniform vec3 sun_dir = vec3(0.0, 0.7, -0.7);   // zur Sonne (Welt)
uniform vec3 moon_dir = vec3(0.0, 0.57, 0.82); // zum Mond
uniform vec3 city_dir = vec3(-0.5, 0.0, -0.85); // waagrecht Richtung Frankfurt
uniform float day = 1.0;          // 0 = Nacht, 1 = Tag
uniform float golden = 0.0;       // tief stehende Sonne: warmes Licht
uniform float cloud = 0.0;        // 0 = klar, 1 = bedeckt
uniform float rain = 0.0;
uniform float snow = 0.0;         // Schneehimmel: hell-grau
uniform float rainbow = 0.0;      // Regenbogen (gegenüber der Sonne, 42°)
uniform float trails = 0.0;       // Kondensstreifen
uniform float energy = 1.0;       // Helligkeit (Browser-Renderer etwas dunkler)
uniform float radiance = 1.0;     // nur Spiegelungen/Umgebungslicht (nachts gedämpft, sonst glänzen helle Flächen)
uniform float polfilter = 0.0;        // tieferes Blau am Tag, wie ein Polfilter vor der Kamera (DemoLook)
uniform vec3 licht_ton = vec3(1.0); // Färbung nur für Spiegelungen/Umgebungslicht (DemoLook)
uniform vec3 flash_dir = vec3(0.0, 1.0, 0.0);  // zum Blitz in den Wolken
uniform float flash = 0.0;        // Blitz 0..1: Wolken leuchten um diese Richtung von innen
uniform float front = 0.0;        // abziehende Regenwolke gegenüber der Sonne (Szenario „Nach dem Schauer“, nach Foto)
uniform float strahlen = 0.0;     // Wolkendecke mit scharfen Lücken (dazu lichtstrahlen.gdshader)
#include "res://shaders/wolkendecke.gdshaderinc"
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
#include "res://shaders/wolken3d.gdshaderinc"
#endif
global uniform float storm;       // Gewitter: schwere Wolkenmassen, heller Streifen am Horizont
uniform float t = 0.0;            // Zeit für den Wolkenzug
global uniform float lava;        // Szenario „Lava“: Feuerhimmel, am Horizont bricht der Vogelsberg aus
uniform vec3 vulkan_dir = vec3(-0.7, 0.0, -0.7);   // waagrecht dorthin
uniform float ausbruch = 0.5;     // so stark speit er gerade (Weather.erupt): Fontäne und Schein in den Rauchwolken
global uniform float schoko;      // Schoko-See: rosa Himmel, Wolken aus Zuckerwatte, am Horizont ein Eisbecher
global uniform float weltall;     // Szenario „Weltraum“: schwarzer Himmel mit Nebeln, Ringplanet und Erde (weltall.gdshaderinc)
uniform sampler2D all_karte : filter_linear, repeat_enable, hint_default_black;      // Nebelkarte (WeltraumFx.nebel_karte)
uniform vec2 all_look = vec2(1.0, 1.0);      // Nebel, Sterne (WeltraumFx)
uniform sampler2D milch_karte : filter_linear, repeat_enable, hint_default_black;    // Milchstraße (NachtFx, milchkarte.gdshader)
uniform vec3 milch_pol = vec3(0.0, 1.0, 0.0);
uniform vec3 milch_kern = vec3(1.0, 0.0, 0.0);
uniform float milch_kraft = 1.0;
#include "res://shaders/nachthimmel.gdshaderinc"
#include "res://shaders/glut.gdshaderinc"
// Schleifengrenzen im Browser als Uniform statt als feste Zahl: sonst rollt der Übersetzer von Windows jede Schleife aus (das Rauschen steckt
// 15-mal im Himmel) und braucht je Fassung des Himmels 17 statt 7 s. Gleiches Bild. Nie setzen
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform int fuenf = 5;
uniform int bahnen = 26;
#else
const int fuenf = 5;
const int bahnen = 26;
#endif
#define ALL_STUFEN fuenf
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const float MILCH_HELL = 0.05;        // der Browser hellt den Nachthimmel stark auf (Weather.DARK_WEB)
#else
const float MILCH_HELL = 0.42;
#endif

// Hash ohne sin (sin mit großen Werten ist auf der GPU ungenau: Wolken bekamen kantige Facetten)
float h2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float h3(vec3 p) {
	vec3 p3 = fract(p * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));   // jede Stufe gedreht: keine Gitterkanten
	for (int k = 0; k < fuenf; k++) {
		v += a * n2(p);
		p = rot * p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// Regenbogenfarbe: u 0 = innen (violett) .. 1 = außen (rot)
vec3 spectrum(float u) {
	float hue = (1.0 - u) * 0.78;
	vec3 k = clamp(abs(fract(hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return k;
}

// Sterne: Zellen auf der Himmelskugel, je Zelle höchstens ein Stern mit eigener Helligkeit und Farbe
float stars(vec3 d, float scale, float thresh) {
	vec3 p = d * scale;
	vec3 c = floor(p);
	float r = h3(c);
	if (r < thresh) {
		return 0.0;
	}
	vec3 off = vec3(h3(c + 1.3), h3(c + 2.7), h3(c + 4.1)) * 0.6 + 0.2;
	float dist = length(fract(p) - off);
	float b = (r - thresh) / (1.0 - thresh);
	return smoothstep(0.32, 0.0, dist) * (0.25 + 1.5 * b * b);
}

// Farbe am Horizont (Rückgabe) und im Zenit nach Tageszeit
vec3 grundfarben(vec2 dh, vec2 sh, float twilight, out vec3 zen) {
	// Grundfarben Tag/Nacht
	zen = mix(vec3(0.004, 0.007, 0.022), vec3(0.2, 0.4, 0.78), day);
	vec3 hor = mix(vec3(0.016, 0.022, 0.045), vec3(0.68, 0.78, 0.9), day);
	float pol = polfilter * day * (1.0 - storm) * (1.0 - rain) * (1.0 - snow);
	zen = mix(zen, vec3(0.045, 0.19, 0.58), pol);
	hor = mix(hor, vec3(0.4, 0.6, 0.86), pol * 0.8);
	// Morgen-/Abendrot: am Horizont, zur Sonne hin am stärksten
	float toward = max(dot(dh, sh), 0.0);
	hor = mix(hor, vec3(1.0, 0.5, 0.25), twilight * (0.25 + 0.75 * toward * toward));
	// Blaue Stunde: kräftiges Tiefblau im Zenit, rosa Saum gegenüber der Sonne
	float blue_hour = smoothstep(0.05, 0.35, day) * smoothstep(0.75, 0.4, day);
	zen = mix(zen, vec3(0.06, 0.1, 0.32), blue_hour * 0.8);
	hor = mix(hor, vec3(0.55, 0.38, 0.5), blue_hour * 0.35 * (1.0 - toward));
	zen = mix(zen, vec3(0.25, 0.3, 0.55), twilight * 0.4 * (1.0 - blue_hour));
	zen = mix(zen, vec3(0.01, 0.1, 0.5), trails * 0.9 * day);   // Spätsommer-Blau beim Kondensstreifen-Himmel
	hor = mix(hor, vec3(0.42, 0.6, 0.86), trails * 0.6 * day);
	hor = mix(hor, vec3(0.5, 0.095, 0.018), lava * 0.95);
	zen = mix(zen, vec3(0.06, 0.016, 0.014), lava * 0.97);
	hor = mix(hor, vec3(0.98, 0.49, 0.58), schoko * 0.95);
	zen = mix(zen, vec3(0.13, 0.33, 0.78), schoko * 0.95);
	hor = mix(hor, vec3(0.03, 0.018, 0.07), weltall);
	zen = mix(zen, vec3(0.002, 0.002, 0.008), weltall);
	return hor;
}

#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
// Plastische Wolken mit dem Licht der Tageszeit: rgb = Farbe (mit Deckung), a = Durchsicht
vec4 wolken_bild(vec3 cam, vec3 d, vec2 pixel) {
	if (decke_menge > 0.98) {
		return vec4(0.0, 0.0, 0.0, 1.0);        // wolkenloses Szenario: nichts rechnen
	}
	float wuerfel = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	vec3 sd = normalize(sun_dir);
	vec3 zen;
	float twilight = golden * clamp(day * 1.5 + 0.2, 0.0, 1.0);
	vec3 hor = grundfarben(normalize(d.xz + vec2(1e-4)), normalize(sd.xz + vec2(1e-4)), twilight, zen);
	// Sonne, von knapp unter dem Horizont noch rot angestrahlt; danach schwaches Mondlicht
	vec3 ld = sd;
	vec3 lf = mix(vec3(1.0, 0.95, 0.86), vec3(1.0, 0.72, 0.45), golden) * day * smoothstep(-0.07, 0.1, sd.y);
	lf = mix(lf, vec3(0.72, 0.88, 1.0) * dot(lf, vec3(0.33)), storm);        // Gewitter: kühles Schieferblau
	lf *= (1.0 - 0.88 * storm) * (1.0 - 0.6 * rain * (1.0 - storm)) * (1.0 - 0.35 * snow);
	lf = mix(lf, vec3(0.22, 0.06, 0.02), lava);
	lf = mix(lf, vec3(1.0, 0.8, 0.82), schoko * 0.8);
	if (sd.y < -0.07) {
		ld = normalize(moon_dir);
		lf = vec3(0.5, 0.6, 0.9) * 0.05 * smoothstep(0.15, 0.02, day);
	}
	ld = normalize(vec3(ld.x, max(ld.y, 0.06), ld.z));
	vec3 oben = mix(vec3(0.36, 0.44, 0.56), vec3(0.5, 0.42, 0.5), twilight * 0.6);
	vec3 unten = mix(vec3(0.15, 0.175, 0.215), vec3(0.24, 0.17, 0.18), twilight * 0.6);
	oben = mix(oben, vec3(0.62, 0.64, 0.68), snow);
	unten = mix(unten, vec3(0.42, 0.44, 0.48), snow);
	oben = mix(oben, vec3(0.42, 0.45, 0.48), rain);
	unten = mix(unten, vec3(0.13, 0.145, 0.165), rain);
	oben = mix(oben, vec3(0.2, 0.25, 0.285), storm);
	unten = mix(unten, vec3(0.018, 0.027, 0.036), storm);
	float hell = mix(0.03, 1.0, day);
	vec3 ferne = mix(hor * 0.62, vec3(0.42, 0.45, 0.48) * hell, max(rain * 0.7, cloud * cloud * 0.6) * (1.0 - storm));
	ferne = mix(ferne, vec3(0.21, 0.26, 0.29) * hell, storm);
	// Rauch: oben schwarz, die Bäuche leuchten vom See und vom Vulkan
	oben = mix(oben, vec3(0.04, 0.02, 0.018), lava);
	unten = mix(unten, vec3(0.26, 0.045, 0.01), lava);
	ferne = mix(ferne, vec3(0.4, 0.075, 0.015), lava);
	oben = mix(oben, vec3(0.66, 0.43, 0.54), schoko);
	unten = mix(unten, vec3(0.46, 0.25, 0.37), schoko);
	ferne = mix(ferne, vec3(0.82, 0.5, 0.58), schoko);
	oben *= hell;
	unten = unten * hell + vec3(0.022, 0.013, 0.007) * (1.0 - day);       // nachts von unten orange angestrahlt (Frankfurt)
	vec4 blitz = vec4(0.0);
	if (flash > 0.0) {
		vec3 fd = normalize(flash_dir);
		blitz = vec4(cam.xz + normalize(fd.xz + vec2(1e-4)) * clamp(length(fd.xz) / max(fd.y, 0.15) * decke_h, 0.0, 1600.0), decke_h + vol_dicke * 0.3, flash).xzyw;
	}
	if (lava > 0.0) {
		// Der Vulkan leuchtet von innen in die Rauchwolken über ihm, bei jedem Ausbruch kräftig
		vec2 vd = normalize(vulkan_dir.xz);
		blitz = vec4(cam.x + vd.x * 1500.0, decke_h + vol_dicke * 0.25, cam.z + vd.y * 1500.0, ausbruch * lava * 0.6);
	}
	vec4 w = vol_wolken(cam, d, ld, lf, oben, unten, ferne, blitz, wuerfel);
	return w;
}
#endif

#include "res://shaders/eisbecher.gdshaderinc"

#include "res://shaders/weltall.gdshaderinc"

// Sternschnuppe: alle 6 s höchstens eine, jedes Mal woanders
float schnuppe(vec3 d) {
	float k = floor(t / 6.0);
	float x = fract(t / 6.0) * 6.0;
	if (x > 1.4 || h2(vec2(k, 3.0)) < 0.25) {
		return 0.0;
	}
	vec3 a = normalize(vec3(h2(vec2(k, 5.0)) - 0.5, 0.2 + 0.45 * h2(vec2(k, 7.0)), h2(vec2(k, 9.0)) - 0.5));
	vec3 w = normalize(cross(a, normalize(vec3(h2(vec2(k, 11.0)) - 0.5, 0.6, h2(vec2(k, 13.0)) - 0.5))));
	float hinten = x * 0.38 - atan(dot(d, w), dot(d, a));
	float quer = abs(dot(d, cross(a, w)));
	return (1.0 - smoothstep(0.0, 0.0016, quer)) * step(0.0, hinten) * exp(-hinten * 13.0) * smoothstep(0.0, 0.2, x) * (1.0 - smoothstep(0.8, 1.4, x));
}

// Himmel im Weltraum ohne Planeten (die kommen nach der Sonne)
vec3 weltraum(vec3 d, bool karte) {
	vec3 n = textureLod(all_karte, all_uv(d), 0.0).rgb;
	vec3 col = vec3(0.0015, 0.002, 0.006) + n * n * all_look.x;
	float dicht = dot(n, vec3(0.33));
	float st = stars(d, 260.0, 0.975 - dicht * 0.02);
	float gross = stars(d, 95.0, 0.99);
	float funkel = 0.8 + 0.2 * sin(t * 1.7 + h3(floor(d * 260.0)) * 40.0);
	vec3 ton = mix(vec3(0.7, 0.82, 1.0), vec3(1.0, 0.84, 0.66), h3(floor(d * 95.0) + 7.0));
	if (!karte) {
		col += (vec3(0.85, 0.9, 1.0) * st * funkel * 0.8 + ton * gross * gross * 2.6) * all_look.y;
		col += vec3(0.8, 0.9, 1.0) * schnuppe(d) * 2.0;
	}
	col += vec3(0.05, 0.03, 0.12) * exp(-max(d.y, 0.0) * 9.0);            // schwacher Schimmer über dem Boden: davor steht der Wald
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	col *= 1.9;              // der Browser zeigt dunkle Töne dunkler
#endif
	return col;
}

// Der Vogelsberg (erloschener Vulkan nordöstlich vom See) bricht wieder aus: Kegel mit Lavaströmen, Fontäne aus dem Krater,
// Aschesäule mit Glut von unten und ab und zu einem Blitz darin (höchstens einer alle 4 s, weich)
const float KEGEL = 0.27;         // Höhe des Kraters über dem Horizont (Bogenmaß)

vec3 vulkan(vec3 d, vec3 col, vec3 hor) {
	vec2 v = normalize(vulkan_dir.xz);
	vec2 e = normalize(d.xz + vec2(1e-4));
	float a = atan(e.x * v.y - e.y * v.x, dot(e, v));        // Winkel links/rechts vom Gipfel
	float h = asin(clamp(d.y, -1.0, 1.0));
	if (abs(a) > 1.1) {
		return col;
	}
	// Aschesäule: steigt aus dem Krater, wird breiter und treibt ab
	float hoch = h - KEGEL + 0.02;
	if (hoch > 0.0) {
		float mitte = 0.42 * hoch * hoch * 2.2;
		float breit = 0.035 + 0.42 * hoch;
		float x = (a - mitte) / breit;
		vec2 q = vec2(a * 6.5, h * 6.0 - t * 0.05);
		float ballen = fbm(q + vec2(fbm(q * 1.7 + t * 0.02) * 1.3, 0.0));
		float dicht = smoothstep(1.15, 0.55, abs(x) + (ballen - 0.5) * 1.3) * smoothstep(1.15, 0.5, h);
		vec3 rauch = mix(vec3(0.028, 0.016, 0.015), vec3(0.13, 0.06, 0.05), smoothstep(0.35, 0.75, ballen));
		rauch += glut(0.62) * (0.6 + 0.8 * ausbruch) * exp(-hoch * mix(8.0, 4.0, min(ausbruch * 0.5, 1.0))) * smoothstep(0.3, 0.7, ballen);       // von der Fontäne angestrahlt
		float runde = floor(t / 4.0);
		float al = fract(t / 4.0) * 4.0;
		if (h2(vec2(runde, 3.0)) > 0.45) {
			vec2 bl = vec2((h2(vec2(runde, 5.0)) - 0.5) * 0.2, 0.08 + 0.25 * h2(vec2(runde, 7.0)));
			float weit = length(vec2(a - mitte, hoch) - bl);
			rauch += vec3(1.0, 0.7, 0.6) * exp(-weit * weit * 90.0) * smoothstep(0.0, 0.08, al) * exp(-al * 3.0) * (0.4 + ballen);
		}
		col = mix(col, rauch, dicht * 0.96);
	}
	// Fontäne: Bögen aus Schmelze über dem Krater
	float fh = h - KEGEL + 0.015;
	if (fh > 0.0 && fh < 0.2 && abs(a) < 0.16) {
		float stoss = 0.6 + 0.2 * n2(vec2(t * 0.7, 1.0)) + 0.35 * min(ausbruch, 1.5);
		float strahl = n2(vec2(a / (0.25 + fh * 5.0) * 55.0, fh * 26.0 - t * 2.6));
		float form = smoothstep(1.0, 0.1, abs(a) / (0.018 + 0.42 * fh)) * smoothstep(0.17 * stoss, 0.02, fh);
		col += glut(clamp(form * (0.35 + 0.95 * strahl), 0.0, 1.0)) * form;
		col += vec3(1.4, 0.28, 0.04) * exp(-(a * a * 260.0 + fh * fh * 150.0)) * 0.8;
	}
	// Kegel: konkav wie ein Schichtvulkan, Krater oben abgeschnitten
	float kante = KEGEL * pow(clamp(1.0 - (abs(a) - 0.03) / 0.72, 0.0, 1.0), 2.1) + (n2(vec2(a * 34.0, 2.0)) - 0.5) * 0.012 + (n2(vec2(a * 110.0, 5.0)) - 0.5) * 0.004;
	kante = min(kante, KEGEL - 0.012 + 0.008 * n2(vec2(a * 160.0, 9.0)));
	float berg = smoothstep(-0.0015, 0.0015, kante - h);
	if (berg > 0.0) {
		float unter = KEGEL - h;                       // vom Krater abwärts
		vec3 fels = vec3(0.022, 0.012, 0.011) * (0.5 + 1.2 * fbm(vec2(a * 30.0, h * 45.0)));
		float hitze = 0.0;
		for (int k = 0; k < fuenf; k++) {
			float fk = float(k);
			float s = (h2(vec2(fk, 11.0)) - 0.5) * 1.5 + (fk - 2.0) * 0.35;
			float weg = s * unter * 1.35 + (n2(vec2(unter * 16.0, fk * 5.0)) - 0.5) * 0.05 * smoothstep(0.0, 0.08, unter);
			float br = 0.0035 + 0.02 * unter;
			float lang = 0.12 + 0.2 * h2(vec2(fk, 13.0));
			float strom = exp(-pow((a - weg) / br, 2.0)) * smoothstep(lang, lang * 0.6, unter);
			hitze = max(hitze, strom * (0.55 + 0.6 * n2(vec2(unter * 40.0 - t * 0.35, fk * 3.0))));
		}
		fels += glut(hitze * 0.95) + vec3(0.5, 0.07, 0.01) * exp(-unter * 26.0);
		fels = mix(fels, hor * 0.55, smoothstep(0.2, 0.0, h) * 0.6);          // Dunst am Fuß
		col = mix(col, fels, berg);
	}
	return col;
}

// Von oben (Startseite, Drohne) endet der Wald knapp unter dem Horizont: dort geht der Himmel mit derselben Farbe und denselben
// Wolken weiter wie am Horizont, sonst liegt ein heller Streifen dazwischen
const float UNTER = 0.06;

vec3 blick(vec3 e, bool karte) {
	vec3 d = normalize(e);
	return !karte && d.y < 0.002 && d.y > -UNTER ? normalize(vec3(d.x, 0.002, d.z)) : d;
}

void sky() {
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (AT_HALF_RES_PASS) {
		COLOR = vec3(0.0);
		ALPHA = 1.0;
		if (vol_halb && vol_an > 0.0 && !AT_CUBEMAP_PASS && blick(EYEDIR, false).y > 0.0) {
			vec4 w = wolken_bild(POSITION, blick(EYEDIR, false), FRAGCOORD.xy);
			COLOR = w.rgb;
			ALPHA = w.a;
		}
	} else {
#endif
	vec3 d = blick(EYEDIR, AT_CUBEMAP_PASS);
	float h = d.y;
	vec3 sd = normalize(sun_dir);
	float night = 1.0 - day;
	vec2 dh = normalize(d.xz + vec2(1e-4));
	vec2 sh = normalize(sd.xz + vec2(1e-4));
	float twilight = golden * clamp(day * 1.5 + 0.2, 0.0, 1.0);
	vec3 zen;
	vec3 hor = grundfarben(dh, sh, twilight, zen);
	vec3 col = mix(hor, zen, pow(clamp(h, 0.0, 1.0), 0.45));
	// Lichtglocke über Frankfurt (Stadt und Flughafen): orange am Horizont, nachts
	float city = pow(max(dot(dh, normalize(city_dir.xz)), 0.0), 3.0);
	float glow_h = exp(-max(h, 0.0) * 7.0);
	col += vec3(0.075, 0.042, 0.02) * night * glow_h * (0.35 + 0.65 * city) * (1.0 + cloud);
	// Bedeckt: grau, Regen dunkler, Schnee heller
	vec3 grey = mix(vec3(0.55, 0.58, 0.62), vec3(0.74, 0.76, 0.8), snow) * mix(0.05, 1.0, day) * (1.0 - 0.4 * rain);
	col = mix(col, grey, cloud * 0.85 * (1.0 - lava));
	// Unter dem Horizont: dunkler Dunst
	if (h < 0.0) {
		col = mix(col, col * 0.55, clamp(-h * 6.0, 0.0, 1.0));
	}
	float clear_sky = 1.0 - cloud * 0.9;
	if (h > 0.0 && day < 0.45) {
		float vis = smoothstep(0.45, 0.05, day) * clear_sky * smoothstep(0.0, 0.25, h);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		if (!AT_CUBEMAP_PASS) {
			col *= 1.0 - 0.4 * vis * smoothstep(0.22, 0.02, day) * (1.0 - weltall);      // dunkler Grund, damit sie leuchtet; das Licht auf See und Ufer bleibt gleich
		}
#endif
		// Milchstraße: fertig gerechnetes Bild entlang des Bandes; Spiegelungen und Umgebungslicht nehmen nur wenig davon
		vec2 mu = milch_uv(d, milch_pol, milch_kern);
		vec3 mw = mu.y > 0.0 && mu.y < 1.0 ? textureLod(milch_karte, mu, 0.0).rgb : vec3(0.0);
		mw *= mw;
		float band = clamp(dot(mw, vec3(0.45)), 0.0, 1.0);
		col += mw * milch_kraft * MILCH_HELL * clear_sky * smoothstep(0.22, 0.02, day) * smoothstep(0.015, 0.2, h) * (AT_CUBEMAP_PASS ? 0.25 : 1.0);
		// Sterne: viele schwache, wenige helle, im Band dichter; funkeln leicht
		float st = stars(d, 260.0, 0.985 - band * 0.09);
		st += stars(d, 110.0, 0.994) * 1.6;
		float tw = 0.75 + 0.25 * sin(t * 3.0 + h3(floor(d * 260.0)) * 40.0);
		col += vec3(0.9, 0.93, 1.0) * st * tw * vis * 0.9;
	}
	if (weltall > 0.0) {
		col = mix(col, weltraum(d, AT_CUBEMAP_PASS), weltall);
	}
	// Mond (nachts): Scheibe mit Flecken, Hof
	vec3 md = normalize(moon_dir);
	float cm = dot(d, md);
	float moon_vis = smoothstep(0.5, 0.1, day);
	if (moon_vis > 0.0) {
		float disk_m = smoothstep(0.99990, 0.99994, cm);
		vec3 mp = d - md * cm;
		float mare = fbm(mp.xz * 900.0 + mp.y * 600.0);
		vec3 moon_col = vec3(0.95, 0.93, 0.86) * mix(0.62, 1.05, smoothstep(0.35, 0.65, mare));
		float halo = pow(max(cm, 0.0), 2500.0) * 0.25 + pow(max(cm, 0.0), 60.0) * 0.035;
		float in_refl = AT_CUBEMAP_PASS ? 0.05 : 1.0;     // gespiegelt viel schwächer (sonst grelle Flecken auf den Features)
		col = mix(col, moon_col * 1.6 * in_refl, disk_m * moon_vis * (1.0 - 0.9 * cloud));
		col += vec3(0.55, 0.6, 0.7) * halo * moon_vis * (1.0 - 0.5 * cloud) * in_refl;
	}
	// Sonne
	float cs = dot(d, sd);
	vec3 sun_col = mix(vec3(1.0, 0.95, 0.85), vec3(1.0, 0.55, 0.25), golden);
	sun_col = mix(sun_col, vec3(1.0, 0.2, 0.05), lava);
	float disk = smoothstep(0.99955, 0.9998, cs);
	float glow = pow(max(cs, 0.0), 180.0) * 0.6 + pow(max(cs, 0.0), 12.0) * 0.12 * (1.0 - cloud) * (1.0 - 0.75 * weltall);
	sun_col = mix(sun_col, vec3(0.95, 0.97, 1.0), weltall);
	float above = smoothstep(-0.03, 0.02, sd.y);
	col += sun_col * (disk * 12.0 * (1.0 - 0.95 * cloud) + glow) * above;
	// Kondensstreifen ("Chemtrail"-Himmel): viele lange gerade Bahnen (Großkreise) kreuz und quer. Frische sind schmal,
	// hell, oft doppelt und haben vorne das Flugzeug; alte sind breit, fasrig und verwaschen und gehen über den ganzen Himmel.
	if (trails > 0.0 && h > 0.0) {
		float fade = smoothstep(0.0, 0.1, h) * (1.0 - cloud * 0.8);
		vec3 tc = mix(vec3(0.9, 0.92, 0.96), vec3(1.0, 0.85, 0.7), twilight * 0.6) * mix(0.05, 1.0, day);
		float acc = 0.0;
		for (int k = 0; k < bahnen; k++) {
			float fk = float(k);
			float th = h2(vec2(fk, 1.0)) * 6.2832;
			vec3 n = normalize(vec3(cos(th), (h2(vec2(fk, 2.0)) - 0.5) * 3.2, sin(th)));
			float dn = dot(d, n);
			float age = h2(vec2(fk, 3.0));               // 0 frisch … 1 alt
			float w = 0.0012 + 0.035 * age * age;
			if (abs(dn) > w * 3.5) {
				continue;
			}
			vec3 u = normalize(cross(vec3(0.0, 1.0, 0.0), n));
			vec3 b = cross(n, u);
			float phi = atan(dot(d, b), dot(d, u));
			float br = mix(0.95, 0.35, age);
			float line;
			if (age < 0.3) {
				// frisch: zwei Linien dicht nebeneinander, vorne fliegt das Flugzeug weiter (Streifen wächst)
				line = exp(-pow((dn - w * 0.9) / w, 2.0)) + exp(-pow((dn + w * 0.9) / w, 2.0)) * 0.8;
				float head = mod(h2(vec2(fk, 4.0)) * 6.28 + 0.003 * t, 6.28) - 3.14;
				float behind = mod(head - phi + 6.28, 6.28);
				line *= smoothstep(0.0, 0.03, behind) * (1.0 - smoothstep(1.2, 3.0, behind));
			} else {
				// alt: breit, ausgefranst, stellenweise aufgelöst
				line = exp(-pow(dn / w, 2.0));
				float fib = n2(vec2(phi * 25.0, dn / w * 2.0 + fk * 7.0));
				line *= 0.45 + 0.75 * fib;
				line *= smoothstep(0.15, 0.5, n2(vec2(phi * 3.0, fk * 3.3)));
			}
			acc += line * br;
		}
		col = mix(col, tc, clamp(acc, 0.0, 1.0) * trails * fade);
	}
	// Wolken: Ebene hoch über dem See, ziehen langsam (bei Regen schneller)
	float flach = 1.0;                // Anteil der flachen Wolken (Browser, Spiegelungen, bis die plastischen fertig sind)
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	flach = AT_CUBEMAP_PASS ? 1.0 : 1.0 - vol_an;
#endif
	vec3 frei = col;
	if (flach > 0.0 && storm > 0.0 && h > 0.0) {
		// Gewitter: tief hängende, verwirbelte Massen mit fast schwarzen Unterseiten; am Horizont reißt es auf,
		// davor hängen Regenfahnen
		vec2 uv = d.xz / (h + 0.26) * 0.95 + vec2(t * 0.012, t * 0.005);
		vec2 q = vec2(n2(uv * 1.3), n2(uv * 1.3 + 7.3)) * 0.8;
		float big = fbm(uv * 0.9 + q * 0.7);
		float fine = fbm(uv * 2.6 + q * 1.4 - vec2(t * 0.008, 0.0));
		float lump = smoothstep(0.3, 0.68, big * 0.62 + fine * 0.38);
		vec3 sc = mix(vec3(0.085, 0.11, 0.14), vec3(0.46, 0.52, 0.57), lump * lump);
		float ang = atan(d.z, d.x);
		float gap = smoothstep(0.2, 0.05, h + (big - 0.5) * 0.12);
		float veil = n2(dh * 7.0 + vec2(h * 5.0, 3.0)) * 0.6 + n2(dh * 19.0 + vec2(h * 14.0, 8.0)) * 0.4;
		sc = mix(sc, vec3(0.72, 0.79, 0.81) * (0.55 + 0.45 * veil), gap * 0.9);
		// Lichtstrahlen: brechen durch eine Wolkenlücke über dem Horizont (Seite der Sonne) und fächern nach unten auf
		float da = atan(sin(ang - atan(sh.y, sh.x)), cos(ang - atan(sh.y, sh.x)));
		vec2 rp = vec2(da, 0.62 - h);                 // Winkelabstand zur Lücke
		float rl = length(rp);
		float ra = atan(rp.x, max(rp.y, 0.001));
		float beams = n2(vec2(ra * 7.0 + t * 0.03, 2.0)) * 0.65 + n2(vec2(ra * 17.0 - t * 0.04, 5.0)) * 0.35;
		beams = smoothstep(0.35, 0.95, beams) * smoothstep(1.0, 0.3, abs(ra)) * smoothstep(0.0, 0.1, rp.y)
			* smoothstep(0.12, 0.4, rl) * smoothstep(1.0, 0.45, rl);
		sc += vec3(0.42, 0.45, 0.43) * beams + vec3(0.3, 0.32, 0.31) * exp(-rl * rl * 14.0) * lump;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		sc = pow(sc, vec3(1.7)) * 1.75;      // Desktop: kräftigerer Kontrast, sonst flau
#endif
		sc *= mix(0.05, 1.0, day);
		vec3 ohne = col;
		col = sc;
		if (flash > 0.0) {
			float near = max(dot(d, normalize(flash_dir)), 0.0);
			float lit_f = 0.12 + 0.5 * pow(near, 3.0) + 1.1 * pow(near, 22.0);
			col += vec3(0.62, 0.7, 1.0) * flash * lit_f * mix(0.3, 1.4, lump);
		}
		col = mix(ohne, col, storm);
	} else if (flach > 0.0 && strahlen > 0.0 && h > 0.0) {
		// Nach dem Schauer: aufgerissene Decke, klare Ränder, zur Sonne hin leuchtende Säume, dunkle Bäuche
		vec2 xz = POSITION.xz + d.xz / (h + 0.015) * decke_h;
		float weit = length(d.xz) / (h + 0.015);
		float lod = clamp(log2(weit * 0.55), 0.0, 6.0);
		vec2 sonne = POSITION.xz + sd.xz / max(sd.y, 0.1) * decke_h;
		float n = decke(xz, lod, sonne, sd.xz / max(sd.y, 0.1));
		float zart = 0.012 + 0.007 * weit;                       // Rand: nah gestochen, in der Ferne im Dunst weicher
		float cover = smoothstep(-zart, zart, n);
		float dick = smoothstep(0.0, 0.2, n);
		float zur = n - decke(xz + normalize(sd.xz) * 45.0, lod, sonne, sd.xz / max(sd.y, 0.1));     // Seite zur Sonne ist dünner = heller
		float saum = smoothstep(0.045, 0.0, n) * (0.03 + 1.1 * pow(max(cs, 0.0), 6.0)) * mix(1.0, 0.25, smoothstep(2.5, 7.0, weit));   // fern keine Linien
		vec3 cc = mix(vec3(0.4, 0.435, 0.49), vec3(0.12, 0.145, 0.19), dick);
		cc *= 1.0 + clamp(zur * 4.0, -0.25, 0.35);
		cc += mix(vec3(1.0, 0.97, 0.9), vec3(1.0, 0.8, 0.55), twilight) * saum;
		cc *= mix(0.05, 1.0, day);
		cc = mix(cc, hor * 0.6, smoothstep(0.13, 0.0, h) * 0.8);
		col = mix(col, mix(col * 0.65, cc, cover * smoothstep(0.0, 0.05, h)), strahlen);
	} else if (flach > 0.0 && h > 0.0) {
		vec2 uv = d.xz / (h + 0.08) * 0.9 + vec2(t * 0.004, t * 0.0015) * (1.0 + 2.0 * rain);
		float n = fbm(uv * 1.6);
		float cover = smoothstep(1.0 - cloud * 0.85 - 0.12, 1.15 - cloud * 0.85, n + 0.2 * cloud);
		cover *= smoothstep(0.0, 0.12, h);
		float lit = 0.55 + 0.45 * clamp(pow(max(cs, 0.0), 6.0) + sd.y, 0.0, 1.0);
		vec3 cc = mix(vec3(0.35, 0.37, 0.42), vec3(1.0, 1.0, 1.0), lit * (1.0 - 0.6 * cloud) * (1.0 - 0.5 * rain));
		// Wolkenballen: auch bei voller Bedeckung hell/dunkel, Regenwolken mit dunklen Unterseiten
		float mass = fbm(uv * 3.3 + vec2(5.2, 1.3));
		float body = smoothstep(0.25, 0.75, mass);
		cc *= mix(1.0, mix(0.55, 1.2, body), clamp(cloud * 1.2 - 0.2, 0.0, 1.0));
		cc *= 1.0 - rain * 0.45 * smoothstep(0.4, 0.8, n);
		cc = mix(cc, cc * vec3(1.0, 0.65, 0.45), twilight * 0.8);
		cc = mix(cc, vec3(0.8, 0.82, 0.86), snow * 0.5);
		cc = mix(cc, mix(vec3(0.5, 0.1, 0.02), vec3(0.05, 0.022, 0.02), body), lava);
		cc = mix(cc, mix(vec3(0.86, 0.5, 0.64), vec3(1.0, 0.8, 0.87), body), schoko);
		cc *= mix(0.05, 1.0, day);
		cc += vec3(0.05, 0.03, 0.015) * night * (0.4 + 0.6 * city) * glow_h * 2.0;   // von unten orange angestrahlt
		col = mix(col, cc, cover * 0.95);
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (flach < 1.0 && h > 0.0) {
		vec4 w = vol_halb ? HALF_RES_COLOR : wolken_bild(POSITION, d, FRAGCOORD.xy);
		col = mix(col, mix(frei * mix(1.0, 0.72, strahlen), vec3(0.17, 0.215, 0.245) * mix(0.05, 1.0, day), storm) * w.a + w.rgb, 1.0 - flach);
	}
#endif
	// Abziehender Schauer (Foto des Nutzers): große weiche graue Wolke hinter dem Regenbogen mit klarer Unterkante, darunter ein
	// heller, warmer Streifen über dem Wald; zur Sonne hin ist der Himmel schon wieder frei
	if (front > 0.0 && h > 0.0) {
		float weg = smoothstep(0.35, -0.45, dot(d, sd));               // 1 = von der Sonne abgewandt
		vec2 fuv = d.xz / (h + 0.35) * 0.9 + vec2(t * 0.0015, 0.0);
		float gross = fbm(fuv + 3.1);
		float zart = fbm(fuv * 2.7 + gross);
		vec3 hell = mix(vec3(0.72, 0.66, 0.53), vec3(0.5, 0.53, 0.53), smoothstep(0.02, 0.3, h));
		hell = mix(hell, vec3(0.42, 0.45, 0.47), smoothstep(0.45, 0.7, n2(vec2(atan(d.z, d.x) * 5.0, h * 34.0))) * 0.35);   // flache Bänke
		float kante = h - 0.22 + (gross - 0.5) * 0.34 + (zart - 0.5) * 0.1;
		float bank = smoothstep(-0.02, 0.07, kante);
		vec3 dunkel = mix(vec3(0.2, 0.215, 0.225), vec3(0.33, 0.34, 0.34), smoothstep(0.3, 0.7, zart));
		vec3 fc = mix(hell, dunkel, bank) * mix(0.05, 1.0, day);
		col = mix(col, fc, front * weg * 0.94);
	}
	// Regenbogen: Hauptbogen 40,5..42,5° um den Gegenpunkt der Sonne (rot außen), schwacher Nebenbogen verkehrt
	if (rainbow > 0.0 && h > -0.01) {
		float a = degrees(acos(clamp(dot(d, -sd), -1.0, 1.0)));
		float u1 = (a - 40.4) / 2.3;
		float w1 = smoothstep(0.0, 0.2, u1) * smoothstep(1.0, 0.8, u1);
		float u2 = (a - 50.2) / 3.2;
		float w2 = smoothstep(0.0, 0.25, u2) * smoothstep(1.0, 0.75, u2);
		float inside = smoothstep(40.5, 30.0, a) * 0.04;     // innen heller
		float strength = rainbow * above * day * smoothstep(-0.01, 0.06, h);
		col += (spectrum(clamp(u1, 0.0, 1.0)) * w1 * 0.22 + spectrum(1.0 - clamp(u2, 0.0, 1.0)) * w2 * 0.07
			+ vec3(inside)) * strength;
	}
	if (lava > 0.0 && h > -0.07) {
		col = mix(col, vulkan(d, col, hor), lava);
	}
	if (schoko > 0.0 && h > -0.07) {
		col = mix(col, eisbecher(d, col, hor, sd, normalize(vulkan_dir.xz)), schoko);
	}
	if (weltall > 0.0 && h > -0.07) {
		col = mix(col, all_koerper(d, vulkan_dir, sd, AT_CUBEMAP_PASS ? 0.02 : 0.0012, col), weltall);
	}
	COLOR = col * energy;
	if (AT_CUBEMAP_PASS) {
		COLOR *= radiance * licht_ton;
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	}
#endif
}
