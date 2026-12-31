shader_type spatial;
// Festmacher eines SUPs am Schwimmsteg (tools/strand/build_sup.py, gebaut in BeachSups): ein Ende hängt an der Öse des Stegs
// (UV2.y = 1) und geht mit ihm (FloatDock), das andere geht mit dem schaukelnden Brett mit (UV2.y = 0).

uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 versatz = vec3(0.0);  // so weit ist der Ring am Heck gerade aus der Ruhelage (m, in den Achsen des Netzes)
uniform vec3 steg = vec3(0.0);     // so weit ist die Öse am schaukelnden Steg aus der Ruhelage
uniform bool relief_an = false;    // nur Strand-Modus am Desktop (BeachProps.set_relief)
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rau : hint_default_white, filter_linear_mipmap_anisotropic;

void vertex() {
	VERTEX += versatz * (1.0 - UV2.y) + steg * UV2.y;
}

void fragment() {
	ALBEDO = texture(bild, UV).rgb;
	ROUGHNESS = 0.7;
	if (relief_an) {
		NORMAL_MAP = texture(relief, UV).rgb;
		ROUGHNESS = texture(rau, UV).r;
	}
}
