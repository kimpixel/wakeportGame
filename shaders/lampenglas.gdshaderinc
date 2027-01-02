// Glas der Lampen am Strand (Nutzervorgabe: am Tag nicht gelb-weiß, sondern durchsichtig): von vorn fast klar, zum Rand hin spiegelt es und wird dichter.
// n, v = NORMAL und VIEW; an = Weather.lamps (0 am Tag … 1 im Dunkeln)

float glas_rand(vec3 n, vec3 v) {
	float k = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	return k * k * k;
}
