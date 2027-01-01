shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

// Baumkronen (MultiMesh): Farbe je Baum aus der Instanzfarbe (sRGB), UV2.x = Verschattung im
// Kroneninneren, UV2.y = Farbton der Astpartie. Zwei Materialien: dunkle, geschlossene Hülle und Blattkarten (cards) mit
// Blatt-/Nadelbild, alpha-geschnitten (die Mipmaps behalten ihre Deckung: Import „preserve_alpha_test_coverage“).
// Jeder Baum verformt sich ein wenig anders (sonst erkennt man die drei Varianten je Art wieder). Leichter Wind.
uniform bool cards = false;
uniform bool solid = false;          // Hülle ohne Lücken (Schatten, sehr ferne Klumpen)
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float rows = 1.0;            // 2 = unter den Blättern stehen im Bild die kahlen Zweige (laub.png)
uniform float brightness = 1.0;
global uniform float snow;          // Schneedecke 0..1 (Weather, project.godot [shader_globals])
global uniform float autumn;        // Herbstfärbung der Laubbäume 0..1 (Weather._leaves)
global uniform float bare;          // Laubbäume kahl 0..1 (Winter)
global uniform float lava;          // Szenario „Lava“: verkohlt, innen glimmt es
global uniform float schoko;        // Schoko-See: Zuckerwatte
global uniform float weltall;       // Szenario „Weltraum“: dunkles Laub, das von innen leuchtet
global uniform float gi_an;         // Global Illumination läuft (DemoLook): rechnet das Innere der Kronen schwarz
global uniform float feature_light;
global uniform vec4 wind_now;       // Wetter-Wind (Weather._step_wind), w = mittlere Stärke in m/s
uniform float wind = 0.06;           // Ausschlag oben in m

varying float v_ao;
varying float v_tone;
varying float v_clump;
varying float v_bare;                // 1 = kahle Zweige

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Instanzfarbe ist sRGB; der Compatibility-Renderer (Web) liefert sie schon linear.
vec3 to_linear(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}

// Laubbaum? (Instanzfarbe heller und grüner als Kiefer/Fichte, die bleiben im Herbst und Winter grün)
float is_decid(float g) {
	return smoothstep(0.27, 0.33, g);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float ph = dot(origin.xz, vec2(0.37, 0.21));
	// eigene Form je Baum: Krone nach oben hin verschoben, verschieden dick (nur schmaler, nie breiter als das Hüllmaß)
	vec4 own = sin(vec4(4.1, 3.3, 7.0, 2.0) * VERTEX.y + ph * vec4(5.3, 7.1, 9.7, 3.9));
	VERTEX.xz = VERTEX.xz * (0.89 + 0.07 * own.z + 0.04 * own.w) + own.xy * 0.06;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Wind: oben mehr als unten, je Baum eigene Phase; Blätter flattern zusätzlich
	float top = clamp(VERTEX.y + 0.5, 0.0, 1.5);
	float blow = mix(0.3, 3.4, smoothstep(0.0, 16.0, wind_now.w) );   // Wetter-Wind
	vec3 sway = vec3(sin(TIME * 1.1 + ph), 0.0, cos(TIME * 0.83 + ph * 1.3)) * wind * blow * top;
	if (cards) {
		sway += vec3(sin(TIME * 4.3 + wp.y * 3.0 + wp.x), sin(TIME * 3.1 + wp.z * 2.0), 0.0) * wind * 0.3 * blow;
	}
	// Welt -> Baum ohne inverse(): Drehung und Maßstab je Achse
	mat3 m = mat3(MODEL_MATRIX);
	VERTEX += (sway * m) / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
	// Winter: je Karte entscheidet der Zufall (Farbton der Partie), ob sie noch Blätter trägt; die Hülle schrumpft weg
	float gone = bare * is_decid(COLOR.g);
	v_bare = 0.0;
	UV.y /= rows;
	if (cards) {
		v_bare = step(fract(UV2.y * 7.3 + ph), gone * 1.001 - 0.001);
		UV.y += v_bare * 0.5;
	} else {
		VERTEX *= 1.0 - max(min(gone * 1.1, 1.0), snow * 0.35);   // im Schnee tiefer im Laub (sonst graue Flächen)
	}
	v_ao = UV2.x;
	v_clump = UV2.y;
	v_tone = hash3(floor(origin * 0.5) + 0.5);
}

#include "res://shaders/weltkraut.gdshaderinc"
#include "res://shaders/zuckerwatte.gdshaderinc"
#include "res://shaders/glut.gdshaderinc"

void fragment() {
	vec3 c = to_linear(COLOR.rgb) * brightness;
	float decid = is_decid(COLOR.g);
	float shade = mix(0.2, 1.2, v_ao) * (0.9 + 0.2 * v_tone);
	// Astpartien: mal kühler, mal wärmer grün
	c *= mix(vec3(0.84, 0.9, 1.0), vec3(1.3, 1.05, 0.85), v_clump);
	vec4 t = texture(leaf_tex, UV);
	if (cards) {
		// Karten, die man fast von der Kante sieht, lösen sich auf (sonst verschmierte Striche)
		vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		ALPHA = t.a * smoothstep(0.12, 0.42, abs(dot(face, VIEW)));
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		c *= t.rgb * (0.35 + t.g * 1.75) * shade;     // Kontrast: Lücken zwischen den Blättern tiefer
		// Blattkarten: beide Seiten gleich beleuchtet (Normale zeigt vom Kronenmittelpunkt weg)
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	} else {
		// Blattmuster mit Lücken, damit man aus der Nähe keine glatte Fläche sieht
		ALPHA = solid ? 1.0 : t.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		c *= shade * mix(0.3, 1.6 * t.g, t.a);
		if (!FRONT_FACING) {
			c *= 0.6;
		}
	}
	// etwas sattere Grüntöne (das bläuliche Himmelslicht macht sie sonst grau)
	c = max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.12), vec3(0.0));
	// Herbst: gelb bis rotbraun (je Baum anders); kahl: graubraune Zweige
	float lumc = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 fall = mix(vec3(1.0, 0.68, 0.12), vec3(0.85, 0.3, 0.06), v_tone) * lumc * 2.3;
	c = mix(c, fall, autumn * decid);
	c = mix(c, vec3(0.13, 0.105, 0.08) * (0.5 + 0.7 * v_ao), v_bare);
	// Schnee liegt oben auf der Krone
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	c = mix(c, vec3(0.78, 0.8, 0.85) * shade * (0.5 + 0.75 * t.g), snow * (0.2 + 0.6 * smoothstep(-0.1, 0.7, wn.y)) * (1.0 - 0.35 * v_bare));
	ALBEDO = c;
	if (lava > 0.0) {
		ALBEDO = mix(c, vec3(0.018, 0.014, 0.013) * (0.4 + 1.2 * shade), lava * 0.93);
		// Glut wandert durch die Krone: innen und unten am stärksten, je Astpartie verschieden
		float g = 0.5 + 0.5 * sin(TIME * (0.5 + 0.7 * v_clump) + v_clump * 31.0 + v_tone * 17.0);
		EMISSION = glut((0.16 + 0.34 * g) * smoothstep(0.75, 0.1, v_ao) + 0.42 * g * smoothstep(0.86, 1.0, v_clump)) * t.g * lava;
	}
	if (schoko > 0.0) {
		c = mix(c, zuckerwatte(v_tone) * (0.42 + 0.5 * clamp(shade, 0.0, 1.2)) * (0.86 + 0.28 * t.g) * mix(0.93, 1.06, v_clump), schoko);
		ALBEDO = c;
		EMISSION = c * 0.3 * gi_an * schoko * feature_light;
	}
	if (weltall > 0.0) {
		float puls = 0.7 + 0.3 * sin(TIME * 0.5 + v_clump * 23.0 + v_tone * 11.0);
		c = mix(c, weltkraut(v_tone) * (0.35 + 0.8 * clamp(shade, 0.0, 1.2)) * (0.6 + 0.8 * t.g), weltall);
		ALBEDO = c;
		EMISSION += weltlicht(v_tone) * (0.012 + 0.3 * smoothstep(0.72, 1.0, v_clump) * puls * smoothstep(0.35, 0.9, v_ao)) * t.g * weltall;
	}
	if (cards) {
		BACKLIGHT = c * 0.45;        // Sonne scheint durch die Blätter
	}
	ROUGHNESS = 0.9;
}
