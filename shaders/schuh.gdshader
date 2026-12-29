shader_type spatial;
render_mode cull_disabled;
// Schuhe (scripts/shoes.gd, Bilder aus tools/character/build_schuhe.py): helles Bild, Obermaterial wird eingefärbt.
// relief: Rot/Grün = Normale, Blau = Akzentfarbe. Obermaterial liegt im Bild oben (Schaft, Zunge, Riemen), Senkel, Futter und Sohle behalten ihre Farbe.

uniform vec3 farbe : source_color = vec3(1.0);
uniform vec3 akzent : source_color = vec3(0.12);
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : filter_linear_mipmap_anisotropic;
uniform sampler2D rau : hint_default_white, filter_linear_mipmap_anisotropic;

void fragment() {
	vec3 r = texture(relief, UV).rgb;
	vec2 p = UV * vec2(2048.0, 1024.0);
	bool ober = p.y < 345.0 || (p.y < 560.0 && p.x < 1015.0);
	ALBEDO = texture(bild, UV).rgb * (ober ? mix(farbe, akzent, smoothstep(0.3, 0.7, r.b)) : vec3(1.0));
	NORMAL_MAP = vec3(r.rg, 1.0);                // Godot rechnet z selbst aus
	ROUGHNESS = texture(rau, UV).g;
	SPECULAR = 0.4;
}
