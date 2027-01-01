// Bewegung des Stoffs im Vertex-Shader (Fahrtwind, Schwerkraft, ClothSim), gemeinsam für cloth.gdshader und pelz.gdshader.
// Beschreibung im Kopf von cloth.gdshader.
uniform float flutter = 1.0;          // 0 = liegt an (Neopren)
uniform vec3 wind = vec3(0.0);        // Luftströmung relativ zum Fahrer, Welt (m/s)
uniform float phase = 0.0;            // Flattern, läuft bei mehr Wind schneller (RiderLook)
uniform vec3 gravity = vec3(0.0, -1.0, 0.0);   // wirksame Schwerkraft / g (Welt; freier Fall ≈ 0)
uniform vec3 body_up = vec3(0.0, 1.0, 0.0);    // Achse des Körperteils (Welt): Rumpf bzw. Hüfte über den Knien
uniform float sag = 0.05;             // m: so weit rutscht loser Stoff bei voller Abweichung von der Ruhe
uniform float wind_amp = 0.05;        // m: Aufblähen bei vollem Fahrtwind
// Eigener Fahrer: echte Stoffsimulation (ClothSim) statt der Näherung. schlauch = Schlauch + Winkel, 0 fest … 1 Saum, gehört zur Simulation
uniform bool sim = false;
uniform sampler2D weg : filter_nearest;
const int COLS = 10;
const int ROWS = 4;

vec3 punkt(int tube, int c, int r) {
	return texelFetch(weg, ivec2((c + COLS) % COLS, tube * ROWS + clamp(r, 0, ROWS - 1)), 0).xyz;
}

vec3 lage(int tube, float a, float y) {
	float ca = a * float(COLS);
	float ry = y * float(ROWS - 1);
	int c = int(floor(ca));
	int r = int(floor(ry));
	float u = smoothstep(0.0, 1.0, fract(ca));
	return mix(mix(punkt(tube, c, r), punkt(tube, c + 1, r), u), mix(punkt(tube, c, r + 1), punkt(tube, c + 1, r + 1), u), fract(ry));
}

void stoff_bewegen(inout vec3 punkt_, inout vec3 normale, vec2 lose, vec4 schlauch, mat4 modell) {
	float loose = lose.x * flutter;
	if (sim && schlauch.z > 0.5) {
		if (schlauch.y > 0.001) {
			int tube = int(schlauch.x);
			float a = (fract(schlauch.x) - 0.01) / 0.98;
			vec3 o = lage(tube, a, schlauch.y);
			vec3 da = lage(tube, a + 0.05, schlauch.y) - lage(tube, a - 0.05, schlauch.y);
			vec3 dy = o - lage(tube, a, max(schlauch.y - 0.15, 0.0));
			vec3 side = cross(vec3(0.0, 1.0, 0.0), normale);
			float sl = length(side);
			if (sl > 0.2) {          // Falten im Licht
				float um = tube == 0 ? 0.10 : 0.05;
				normale = normalize(normale - side / sl * clamp(dot(da, normale) / um, -0.7, 0.7) + vec3(0.0, 1.0, 0.0) * clamp(dot(dy, normale) / 0.06, -0.7, 0.7));
			}
			punkt_ += o;
		}
	} else if (loose > 0.001) {
		mat3 to_world = mat3(modell);
		vec3 wp = (modell * vec4(punkt_, 1.0)).xyz;
		vec3 wn = normalize(to_world * normale);
		vec3 d = vec3(0.0);
		// Fahrtwind
		float speed = length(wind);
		if (speed > 0.05) {
			vec3 wd = wind / speed;
			float s = clamp(speed / 10.0, 0.0, 1.0);
			float lee = clamp(dot(wn, wd) + 0.25, 0.0, 1.0);        // auch etwas an den Seiten
			float t = phase;     // Phase nur aus der Lage: Nachbarn bewegen sich gemeinsam
			float wave = 0.5 + 0.5 * sin(t - dot(wp, wd) * 14.0) * sin(t * 0.4 + dot(wp, vec3(5.3, 7.1, 3.7)));
			d += (wn * (0.25 + 0.75 * wave) + wd * 0.6) * lee * s * s * wind_amp * loose;
		}
		// Schwerkraft: Abweichung von der Ruhe (aufrecht, 1 g nach unten) = gravity + body_up
		vec3 g = gravity + normalize(body_up);
		vec3 gt = g - wn * dot(g, wn);                      // entlang des Stoffs rutschen ...
		d += (gt + wn * max(dot(g, wn), 0.0)) * sag * loose; // ... oder vom Körper weg hängen
		punkt_ += inverse(to_world) * d;
	}
}
