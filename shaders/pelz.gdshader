shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap;
// Pelzbesatz (Nikolaus-Kostüm, tools/character/build_nikolaus.py): mehrere Lagen übereinander, jede zeigt nur die Härchen, die bis
// zu ihr reichen. UV2.y = Lage (0 am Stoff, geschlossen … 1 Spitzen). Bewegt sich mit dem Stoff darunter.

uniform sampler2D haar : filter_linear_mipmap_anisotropic, repeat_enable;      // Höhe der Härchen
uniform vec3 farbe : source_color = vec3(0.93, 0.92, 0.89);
#include "cloth_move.gdshaderinc"

void vertex() {
	stoff_bewegen(VERTEX, NORMAL, UV2, CUSTOM0, MODEL_MATRIX);
}

void fragment() {
	float lage_ = 1.0 - UV2.y;
	float h = texture(haar, UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float tief = 0.9;             // Web: ohnehin dunkler beleuchtet
#else
	float tief = 0.62;
#endif
	ALBEDO = farbe * mix(tief, 1.0, clamp(max(lage_, 0.0) * 0.8 + h * 0.25, 0.0, 1.0));       // unten zwischen den Haaren dunkler
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	ALPHA = lage_ < 0.0 ? 1.0 : clamp((h - lage_) * 6.0 + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
