shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Lichtball und Lichtschein am Einschlag (StrikeFx): weicher Fleck, zeigt immer zur Kamera.
// Der große Schein ersetzt echtes volumetrisches Licht (gibt es im Browser-Renderer nicht).

uniform float power = 0.0;
uniform float core = 0.0;        // Anteil gleißend weißer Kern
uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(0.6, 0.7, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 q = UV - 0.5;
	float r = length(q) * 2.0;
	// Kern mit ungleich langen Strahlen (explodierendes Wasser), sonst eine glatte Kugel
	float a = atan(q.y, q.x);
	float ray = 0.5 + 0.25 * sin(a * 7.0 + seed) + 0.17 * sin(a * 17.0 + seed * 2.3) + 0.12 * sin(a * 31.0 - seed);
	r *= mix(1.0, 1.45 - 0.65 * ray, core);
	float f = clamp(1.0 - r, 0.0, 1.0);
	float c = core * smoothstep(0.3, 0.75, f);
	ALBEDO = (tint * f * f * f + vec3(c)) * power;
}
