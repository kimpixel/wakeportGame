shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Bart aus Haarkarten (tools/character/build_leute.py): Strähnen mit ausgestanzten Spitzen, bewegt sich leicht im Wetter-Wind.
// UV2.x = Weg vom Ansatz (0) bis zur Spitze (1).

uniform sampler2D haar : source_color, filter_linear_mipmap_anisotropic;
global uniform vec4 wind_now;      // Windgeschwindigkeit x, z (m/s, mit Böen), Flatter-Phase, mittlere Stärke (m/s)

void vertex() {
	float speed = length(wind_now.xy);
	float w = UV2.x * UV2.x * smoothstep(0.3, 12.0, speed);
	vec2 dir = wind_now.xy / max(speed, 0.01);
	float swing = 0.6 + 0.4 * sin(wind_now.z * 1.1 + VERTEX.y * 9.0) + 0.15 * sin(wind_now.z * 2.7 + VERTEX.x * 40.0);
	vec3 push = (inverse(MODEL_MATRIX) * vec4(dir.x, 0.25, dir.y, 0.0)).xyz;
	VERTEX += push * w * swing * 0.075;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;            // Karten haben die Normale des ganzen Barts, egal von welcher Seite man sie sieht
	}
	vec4 c = texture(haar, UV);
	ALBEDO = c.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
