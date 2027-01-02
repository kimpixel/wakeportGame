// Lage der Milchstraße am Himmel: gleich in ihrer Karte (milchkarte.gdshader) und im Himmel (sky.gdshader). Werte: NachtFx
const float MILCH_BREIT = 0.58;      // Sinus des größten Abstands vom Band

// pol = Richtung senkrecht zum Band, kern = Richtung der Zentralregion
vec2 milch_uv(vec3 d, vec3 pol, vec3 kern) {
	return vec2(atan(dot(d, cross(pol, kern)), dot(d, kern)) / 6.2831853 + 0.5, dot(d, pol) / (2.0 * MILCH_BREIT) + 0.5);
}
