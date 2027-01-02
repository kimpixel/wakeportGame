shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Milchstraße für den Nachthimmel: einmal in ein Bild gerechnet (NachtFx.milch_karte), der Himmel (sky.gdshader) liest es nur noch.
// x = Länge entlang des Bandes (Mitte = helle Zentralregion), y = Abstand vom Band (Sinus, bis MILCH_BREIT). Gespeichert ist die Wurzel.
#include "res://shaders/weltall.gdshaderinc"
#include "res://shaders/nachthimmel.gdshaderinc"

float grat(vec3 p) {
	return 1.0 - abs(2.0 * all_fbm(p) - 1.0);
}

void fragment() {
	float l = (UV.x - 0.5) * 6.2831853;
	float sb = (UV.y - 0.5) * 2.0 * MILCH_BREIT;
	float cb = sqrt(1.0 - sb * sb);
	vec3 q = vec3(cos(l) * cb, sb, sin(l) * cb);
	vec3 w = vec3(all_fbm(q * 3.1 + 4.0), all_fbm(q * 3.1 + 19.0), all_fbm(q * 3.1 + 41.0)) - 0.5;
	float kern = exp(-l * l / 0.42);                                       // Zentralregion: breiter, heller, wärmer
	float fern = 0.62 + 0.38 * cos(l);
	float b = sb + (all_fbm(vec3(q.x, 0.0, q.z) * 2.2 + 7.0) - 0.5) * 0.09;     // das Band schlängelt sich etwas
	float breit = mix(0.085, 0.15, kern) * (0.8 + 0.5 * all_fbm(q * 2.6 + 60.0));
	float band = exp(-b * b / (breit * breit));
	float schein = exp(-b * b / 0.075) * 0.16;
	// Sternwolken: große Ballen, darin feine
	float wolke = smoothstep(0.28, 0.72, all_fbm(q * 6.0 + w * 2.2));
	float fein = smoothstep(0.3, 0.75, all_fbm(q * 19.0 + w * 5.0 + 11.0));
	float hell = band * (0.25 + 0.85 * wolke) * (0.6 + 0.6 * fein) * (0.55 + 0.45 * fern + 0.9 * kern) + schein;
	// Dunkle Staubbänder: der große Spalt in der Mitte, von dem Fasern abgehen
	float mitte = b - 0.012 - (all_fbm(vec3(l * 2.3, 3.0, 8.0)) - 0.5) * 0.1;
	float spalt = exp(-mitte * mitte / 0.0011) * smoothstep(0.25, 0.55, all_fbm(q * 4.2 + w * 3.0 + 27.0));
	float fasern = pow(grat(q * 5.5 + w * 3.4 + 33.0), 5.0) * exp(-b * b / 0.012);
	float staub = clamp(spalt * 1.15 + fasern * 0.9, 0.0, 1.0) * smoothstep(0.2, 0.6, all_fbm(q * 15.0 + w * 4.0) + 0.18);
	hell *= 1.0 - 0.93 * staub;
	hell = pow(hell, 1.35) * 1.5;                                            // helle Sternwolken stechen heraus
	vec3 ton = mix(vec3(0.3, 0.5, 1.0), vec3(1.0, 0.68, 0.38), clamp(kern * 1.1 + 0.25 * wolke * fern, 0.0, 1.0) * (0.55 + 0.45 * band));
	vec3 col = ton * hell * 0.85;
	col += vec3(0.5, 0.16, 0.05) * staub * band * 0.08 * (0.4 + kern);            // Staub schimmert rötlich
	// Leuchtende Gasnebel: wenige kleine rosa Flecken im Band
	float gas = smoothstep(0.66, 0.84, all_fbm(q * 9.0 + 71.0)) * exp(-b * b / 0.009);
	col += vec3(1.0, 0.2, 0.36) * gas * 0.55 * (0.5 + fein);
	// Sternenstaub: unzählige Sterne unter der Auflösung des Auges
	float korn = all_h(floor(vec3(UV / TEXTURE_PIXEL_SIZE * 1.0, 3.0)));
	col *= 0.55 + 0.6 * korn;
	float punkt = all_h(floor(vec3(FRAGCOORD.xy, 9.0)));
	float groesse = all_h(floor(vec3(FRAGCOORD.yx, 23.0)));
	col += mix(vec3(0.7, 0.82, 1.0), vec3(1.0, 0.85, 0.68), korn) * smoothstep(0.93, 1.0, punkt) * groesse * groesse * (0.1 * band + 2.6 * hell);
	col *= smoothstep(1.0, 0.8, abs(UV.y - 0.5) * 2.0);
	COLOR = vec4(sqrt(max(col, vec3(0.0))), 1.0);
}
