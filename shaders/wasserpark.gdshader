shader_type spatial;
render_mode cull_disabled;            // Segel und Planen sind einzelne Flächen
// Aufblasbarer Wasserpark auf dem Badesee (scripts/water_park.gd): ein Netz für den ganzen Park, ein Zeichenaufruf.
// Eckpunkte in Spielkoordinaten, CUSTOM0 = Mitte des Teils (x, z), Drehung, Höhe des Teils; COLOR = Farbe der Plane (sRGB), a = Bild:
// 0 Plane, 0,5 Trittmatte, 1 Motive. `stand` lässt die Luft heraus: 1 prall … 0 versunken, jedes Teil etwas zeitversetzt.
// Verformung wie luft_weg() in tools/strand/build_wasserpark.py (dort in Blender abgenommen): beide zusammen ändern.
// Alles schwimmt auf der sichtbaren Wasserfläche (Water.float_params, gleiche Wellen wie Water.visible_height_at): nur Optik.

global uniform vec4 wind_now;         // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)
global uniform float feature_light;   // nachts helles Weiß abdunkeln (Weather)

uniform float stand = 1.0;
uniform float tiefe = 5.0;            // m, so weit sinkt alles (dann blendet das Spiel es aus)
uniform sampler2D plane_bild : filter_linear_mipmap_anisotropic, repeat_enable;      // ohne source_color: Farben mischen wie im Bauskript
uniform sampler2D matte_bild : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D motiv_bild : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool relief_an = false;       // Normalen und Rauheit: nur Strand-Modus am Desktop
uniform sampler2D plane_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plane_rau : filter_linear_mipmap, repeat_enable;
uniform sampler2D matte_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D matte_rau : filter_linear_mipmap, repeat_enable;

// Wellen (Water.float_params)
uniform float sim_time = 0.0;
uniform bool spitz = true;
uniform float swell = 1.0;
uniform float sea = 0.0;
uniform vec4 sea_k[3];                // Wellenzahl x, z, Kreisfrequenz, Phase
uniform vec2 hole_center;             // Mitte des feinen Wassergitters: weiter weg zeichnet das Wasser keine Windwellen
uniform int strike_count = 0;
uniform vec4 strikes[5];

const vec3 SEA_H = vec3(0.36, 0.36, 0.28);            // SEA in water.gd
const vec3 STEIF = vec3(0.9, 0.7, 0.45);              // die Teile sind steif: kurze Wellen heben sie weniger
const float VERSATZ = 0.35;                           // so viel später fangen die letzten Teile an
const float LEER = 0.7;                               // Anteil der Zeit bis zum leeren Teil, der Rest ist Versinken

varying float v_nass;

// Welle samt Ableitung nach a
vec2 welle(float a) {
	float s = sin(a);
	if (spitz) {
		float e = exp(s);
		return vec2((e - 1.2661) * 0.69, e * cos(a) * 0.69);
	}
	return vec2(s, cos(a));
}

// Wasserhöhe und Neigung (x, z) an p
vec3 wasser(vec2 p) {
	vec3 aus = vec3(0.0);
	vec2 w = welle(p.x * 0.31 + p.y * 0.17 + sim_time * 1.15) * 0.045 * swell;
	aus += vec3(w.x, w.y * vec2(0.31, 0.17));
	w = welle(-p.x * 0.23 + p.y * 0.47 + sim_time * 1.6) * 0.03 * swell;
	aus += vec3(w.x, w.y * vec2(-0.23, 0.47));
	w = welle(p.x * 0.71 - p.y * 0.53 + sim_time * 2.3) * 0.018 * swell;
	aus += vec3(w.x, w.y * vec2(0.71, -0.53));
	float nah = 1.0 - smoothstep(58.0, 76.0, distance(p, hole_center));      // SEA_NEAR, SEA_FAR
	if (sea * nah > 0.001) {
		float gruppe = 0.72 + 0.28 * sin(p.x * 0.047 - p.y * 0.071 + sim_time * 0.21) * sin(p.x * 0.083 + p.y * 0.039 - sim_time * 0.13);
		for (int i = 0; i < 3; i++) {
			vec4 k = sea_k[i];
			float a = k.x * p.x + k.y * p.y - k.z * sim_time + k.w;
			float e = exp(sin(a));
			float h = SEA_H[i] * STEIF[i] * sea * gruppe * nah * 0.69;
			aus += vec3((e - 1.2661) * h, e * cos(a) * h * k.xy);
		}
	}
	for (int i = 0; i < strike_count; i++) {                                 // Ringe der Blitzeinschläge (Water.strike_ring), nur die Höhe
		vec4 s = strikes[i];
		for (int j = 0; j < 3; j++) {
			float alter = sim_time - s.z - float(j);
			if (s.w > 0.0 && alter > 0.0 && alter < 7.0) {
				float front = 5.0 * alter + 0.3;
				float d = distance(p, s.xy) - front;
				float hoehe = j == 0 ? 0.5 : (j == 1 ? 0.36 : 0.24);
				aus.x += 0.7 * s.w * hoehe * exp(-d * d / 3.61) * (1.0 - exp(-alter * 3.0)) * exp(-alter * 0.3) / sqrt(1.0 + 0.1 * front) * cos(d * 1.15);
			}
		}
	}
	return aus;
}

// luft_weg() aus dem Bauskript: p im Teil (x, y wie in Blender, z = Höhe), luft 1 prall … 0 leer … -1 versunken
vec3 luft_weg(vec3 p, float luft, float hoch, float zufall) {
	float l = max(luft, 0.0);
	float w = 1.0 - l;
	float h = clamp(p.z / hoch, 0.0, 1.0);
	float voll = l * l * (3.0 - 2.0 * l);
	float k = 0.045 + 0.955 * pow(voll + 1e-6, 1.0 + 0.9 * h);
	float beule = sin(2.3 * p.x + 1.7 * p.y + zufall) * sin(1.9 * p.y - 1.4 * p.x + zufall * 2.0);
	float knitter = sin(7.1 * p.x - 3.7 * p.y + 2.6 * p.z + zufall) * sin(5.9 * p.y + 4.3 * p.x + zufall * 3.0);
	float z1 = -0.08 + (p.z + 0.08) * k * (1.0 + 0.28 * w * l * 4.0 * beule * h);
	z1 += w * (0.055 * beule + 0.030 * knitter);
	float fall = max(p.z - z1, 0.0);
	float ri = zufall * 2.4 + 0.9 * sin(0.8 * p.x + zufall) + 0.9 * sin(0.7 * p.y);
	float weit = 0.42 * fall * h * w;
	vec3 q = vec3(p.xy + vec2(cos(ri), sin(ri)) * weit + 0.05 * w * h * vec2(knitter, beule), z1);
	if (luft < 0.0) {                     // eine Seite geht zuerst unter
		float s = -luft;
		float schief = 0.5 + 0.5 * sin(0.45 * p.x + 0.35 * p.y + zufall);
		q.z -= tiefe * clamp(s * 1.5 - 0.5 * schief * (1.0 - s), 0.0, 1.5) / 1.5;
	}
	return q;
}

void vertex() {
	vec2 mitte = CUSTOM0.xy;
	float zufall = fract(sin(dot(mitte, vec2(12.9898, 78.233))) * 43758.5453) * TAU;
	float weg = clamp((1.0 - stand) * (1.0 + VERSATZ) - zufall / TAU * VERSATZ, 0.0, 1.0);
	float luft = weg < LEER ? 1.0 - weg / LEER : -(weg - LEER) / (1.0 - LEER);
	vec3 p = VERTEX;
	if (weg > 0.0) {
		float c = cos(CUSTOM0.z);
		float s = sin(CUSTOM0.z);
		mat2 hin = mat2(vec2(c, -s), vec2(s, c));                              // Spiel -> Teil (Blender-Achsen, y = -z)
		mat2 her = mat2(vec2(c, s), vec2(-s, c));
		vec3 a = vec3(hin * vec2(p.x - mitte.x, mitte.y - p.z), p.y);
		vec3 n = vec3(hin * vec2(NORMAL.x, -NORMAL.z), NORMAL.y);
		vec3 t = normalize(abs(n.z) < 0.9 ? cross(n, vec3(0.0, 0.0, 1.0)) : cross(n, vec3(1.0, 0.0, 0.0)));
		vec3 b = cross(n, t);
		vec3 q = luft_weg(a, luft, CUSTOM0.w, zufall);
		vec3 qt = luft_weg(a + t * 0.04, luft, CUSTOM0.w, zufall) - q;
		vec3 qb = luft_weg(a + b * 0.04, luft, CUSTOM0.w, zufall) - q;
		n = normalize(cross(qt, qb) + n * 1e-6);
		vec2 xy = her * q.xy;
		p = vec3(mitte.x + xy.x, q.z, mitte.y - xy.y);
		xy = her * n.xy;
		NORMAL = vec3(xy.x, n.z, -xy.y);
	}
	v_nass = 1.0 - smoothstep(0.02, 0.22, p.y);
	// Wellen: heben und kippen, was hoch ist, schwankt mit; dazu drückt der Wind die Türme
	vec3 w = wasser(p.xz) * mix(1.0, 0.3, clamp(-luft * 2.0, 0.0, 1.0));
	float hoch = max(p.y, 0.0);
	p.xz -= w.yz * hoch;
	p.xz += wind_now.xy * hoch * hoch * 2.2e-4 * (1.0 + 0.6 * sin(wind_now.z * 0.8 + zufall));
	p.y += w.x;
	VERTEX = p;
}

void fragment() {
	vec3 bild;
	float rau;
	if (COLOR.a < 0.25) {
		bild = texture(plane_bild, UV).rgb / vec3(0.90, 0.90, 0.885) * COLOR.rgb;      // weiße Plane, eingefärbt (TON im Bauskript)
		rau = 0.36;
	} else if (COLOR.a < 0.75) {
		bild = texture(matte_bild, UV).rgb;
		rau = 0.74;
	} else {
		bild = texture(motiv_bild, UV).rgb;
		rau = 0.36;
	}
	if (relief_an) {
		if (COLOR.a > 0.25 && COLOR.a < 0.75) {
			NORMAL_MAP = texture(matte_relief, UV).rgb;
			rau = texture(matte_rau, UV).r;
		} else {
			NORMAL_MAP = texture(plane_relief, UV).rgb;
			rau = texture(plane_rau, UV).r;
		}
	}
	bild = mix(bild, bild * 0.86, v_nass);                                             // an der Wasserlinie nass
	ALBEDO = mix(pow((bild + 0.055) / 1.055, vec3(2.4)), bild / 12.92, lessThan(bild, vec3(0.04045))) * mix(0.35, 1.0, feature_light);
	ROUGHNESS = mix(rau, 0.16, v_nass);
	SPECULAR = 0.5 * mix(0.3, 1.0, feature_light);
}
