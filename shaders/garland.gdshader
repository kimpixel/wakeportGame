shader_type spatial;
render_mode cull_disabled;
// Schnur und Wimpel der Wimpel- und Lichterketten im Wetter-Wind (globaler Shader-Parameter `wind_now`, Weather._step_wind): die Schnur schwingt um
// die gerade Linie zwischen ihren Haken (dort bleibt sie fest), Wimpel flattern zusätzlich um ihre Oberkante. Die Birnen: birne.gdshader.
#include "res://shaders/garland.gdshaderinc"

uniform sampler2D bild : source_color, filter_linear_mipmap;
uniform bool mit_bild = false;
uniform vec4 farbe : source_color = vec4(1.0);
uniform float rau = 0.85;

void fragment() {
	ALBEDO = mit_bild ? texture(bild, UV).rgb : farbe.rgb;
	ROUGHNESS = rau;
}
