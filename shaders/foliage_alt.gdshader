shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

// Frühere Bäume (scripts/trees_old.gd), umschaltbar gegen foliage.gdshader.
// Baumkronen (MultiMesh): Farbe je Baum aus der Instanzfarbe (sRGB), UV2.x = Verschattung im
// Kroneninneren. Zwei Materialien: dunkle, geschlossene Hülle und Blattkarten (cards) mit
// Blatt-/Nadeltextur, alpha-geschnitten. Leichter Wind.
uniform bool cards = false;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float brightness = 1.0;
global uniform float snow;          // Schneedecke 0..1 (Weather, project.godot [shader_globals])
global uniform float lava;          // Szenario „Lava“: verkohlt, innen glimmt es
global uniform float schoko;        // Schoko-See: Zuckerwatte
global uniform float weltall;       // Szenario „Weltraum“
#include "res://shaders/weltkraut.gdshaderinc"
global uniform float gi_an;
global uniform float feature_light;
#include "res://shaders/zuckerwatte.gdshaderinc"
global uniform float autumn;        // Herbstfärbung der Laubbäume 0..1 (Weather._leaves)
global uniform float bare;          // Laubbäume kahl 0..1 (Winter)
global uniform vec4 wind_now;       // Wetter-Wind (Weather._step_wind), w = mittlere Stärke in m/s
uniform float wind = 0.06;           // Ausschlag oben in m

varying float v_ao;
varying float v_tone;
varying vec3 v_wp;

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

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Wind: oben mehr als unten, je Baum eigene Phase; Blätter flattern zusätzlich
	float top = clamp(VERTEX.y + 0.5, 0.0, 1.5);
	float blow = mix(0.3, 3.4, smoothstep(0.0, 16.0, wind_now.w) );   // Wetter-Wind
	float ph = dot(origin.xz, vec2(0.37, 0.21));
	vec3 sway = vec3(sin(TIME * 1.1 + ph), 0.0, cos(TIME * 0.83 + ph * 1.3)) * wind * blow * top;
	if (cards) {
		sway += vec3(sin(TIME * 4.3 + wp.y * 3.0 + wp.x), sin(TIME * 3.1 + wp.z * 2.0), 0.0) * wind * 0.3 * blow;
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(sway, 0.0)).xyz;
	v_ao = UV2.x;
	v_wp = wp;
	v_tone = hash3(floor(origin * 0.5) + 0.5);
}

#include "res://shaders/glut.gdshaderinc"

void fragment() {
	vec3 c = to_linear(COLOR.rgb);
	// Laubbaum? (Instanzfarbe heller und grüner als Kiefer/Fichte, die bleiben im Herbst und Winter grün)
	float decid = smoothstep(0.27, 0.33, COLOR.g);
	float shade = mix(0.3, 1.15, v_ao) * (0.9 + 0.2 * v_tone);
	if (cards) {
		vec4 t = texture(leaf_tex, UV);
		// Mipmaps machen das Alpha in der Ferne dünn: je gröber die Stufe, desto mehr anheben
		vec2 px = UV * vec2(textureSize(leaf_tex, 0));
		float lod = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
		ALPHA = t.a * (1.0 + lod * 0.45);
		// Winter: die meisten Blätter sind weg (stückweise, je Blattbüschel)
		ALPHA *= step(bare * decid, hash3(floor(v_wp * 1.3) + 0.5));
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		c *= t.rgb * 1.25 * shade;
		// Blattkarten: beide Seiten gleich beleuchtet (Normale zeigt vom Kronenmittelpunkt weg)
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	} else {
		c *= shade * 0.85;
		if (!FRONT_FACING) {
			c *= 0.6;
		}
	}
	// etwas sattere Grüntöne (das bläuliche Himmelslicht macht sie sonst grau)
	c = max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.35), vec3(0.0));
	// Herbst: gelb bis rotbraun (je Baum anders); kahl: Hülle wird zu grau-braunem Astwerk
	float lumc = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 fall = mix(vec3(1.0, 0.68, 0.12), vec3(0.85, 0.3, 0.06), v_tone) * lumc * 2.3;
	c = mix(c, fall, autumn * decid);
	if (!cards) {
		c = mix(c, vec3(0.2, 0.17, 0.14) * shade, bare * decid);
	}
	// Schnee liegt oben auf der Krone
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	c = mix(c, vec3(0.78, 0.8, 0.85) * shade, snow * (0.2 + 0.6 * smoothstep(-0.1, 0.7, wn.y)));
	ALBEDO = c * brightness;
	ALBEDO = mix(ALBEDO, zuckerwatte(v_tone) * (0.42 + 0.5 * clamp(shade, 0.0, 1.2)), schoko);
	EMISSION = ALBEDO * 0.3 * gi_an * schoko * feature_light;
	ALBEDO = mix(ALBEDO, weltkraut(v_tone) * (0.35 + 0.8 * clamp(shade, 0.0, 1.2)), weltall);
	EMISSION += weltlicht(v_tone) * 0.05 * smoothstep(0.4, 1.0, v_ao) * weltall;
	if (lava > 0.0) {
		ALBEDO = mix(ALBEDO, vec3(0.018, 0.014, 0.013) * (0.4 + 1.2 * shade), lava * 0.93);
		EMISSION = glut(0.42 * smoothstep(0.7, 0.1, v_ao)) * lava * 0.6;
	}
	ROUGHNESS = 0.9;
}
