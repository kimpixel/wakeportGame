shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, ambient_light_disabled;
// Glaskugel um den Kopf im Szenario „Weltraum“ (WeltraumFx): in der Mitte klar, am Rand spiegelt sie, dazu ein Lichtfleck.
global uniform float feature_light;
varying vec3 wn;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float r = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rand = pow(r, 3.5);
	vec3 o = normalize(wn);
	float fenster = (1.0 - smoothstep(0.0, 0.1, abs(o.y - 0.62) - 0.1)) * (1.0 - smoothstep(0.0, 0.08, abs(r - 0.52) - 0.08));
	ALBEDO = vec3(0.55, 0.75, 1.0) * feature_light;
	EMISSION = (vec3(0.25, 0.45, 0.85) * rand * 0.5 + vec3(0.8, 0.9, 1.0) * fenster * 0.25) * feature_light;
	ALPHA = clamp(0.05 + rand * 0.75 + fenster * 0.35, 0.0, 0.85);
	ROUGHNESS = 0.04;
	SPECULAR = 0.7;
}
