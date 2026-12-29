shader_type spatial;
render_mode cull_disabled;
// Kappen der Badegäste (tools/strand/kappe.py, kappe_klassisch.py): Stoffbild aus dem Modell, Weiß (Farbe je Eckpunkt) wird eingefärbt.
// Der Aufnäher der klassischen Kappe liegt im Bild rechts oben; dort stehen acht Logos (2 x 4 Felder), logo wählt eines aus.

uniform vec3 farbe : source_color = vec3(1.0);
uniform int logo = 0;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rau : hint_default_white, filter_linear_mipmap_anisotropic;

void fragment() {
	vec3 c = COLOR.rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = pow(c, vec3(1.0 / 2.2));             // wie gast_ding.gdshader
#endif
	c = mix(c, farbe, smoothstep(0.93, 0.97, min(c.r, min(c.g, c.b))));
	vec2 uv = UV;
	if (UV.x > 0.5 && UV.y < 0.5) {
		uv += vec2(float(logo % 2) * 0.25, float(logo / 2) * 0.125);
	}
	ALBEDO = textureGrad(bild, uv, dFdx(UV), dFdy(UV)).rgb * c;
	NORMAL_MAP = textureGrad(relief, uv, dFdx(UV), dFdy(UV)).rgb;
	ROUGHNESS = textureGrad(rau, uv, dFdx(UV), dFdy(UV)).g;
	SPECULAR = 0.35;
}
