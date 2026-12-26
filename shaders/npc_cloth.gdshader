shader_type spatial;
render_mode cull_back;
// Strand-Figuren: Körper und Kleidung in einem Netz. Die Kleidung wird um das Ergebnis der Stoffsimulation (ClothSim) verschoben:
// weg = Tabelle der Stoffpunkte (Spalte = Winkel, Zeile = Schlauch × Reihe), UV2.x = Schlauch + Winkel, UV2.y = 0 fest … 1 Saum.
uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic;
uniform float rau = 0.72;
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
	float v = fract(ry);
	return mix(mix(punkt(tube, c, r), punkt(tube, c + 1, r), u), mix(punkt(tube, c, r + 1), punkt(tube, c + 1, r + 1), u), v);
}

void vertex() {
	if (UV2.y > 0.001) {
		int tube = int(UV2.x);
		float a = (fract(UV2.x) - 0.01) / 0.98;
		vec3 o = lage(tube, a, UV2.y);
		// Falten im Licht: Normale nach dem Gefälle der Verschiebung kippen
		vec3 da = lage(tube, a + 0.05, UV2.y) - lage(tube, a - 0.05, UV2.y);
		vec3 dy = o - lage(tube, a, max(UV2.y - 0.15, 0.0));
		vec3 side = cross(vec3(0.0, 1.0, 0.0), NORMAL);
		float sl = length(side);
		if (sl > 0.2) {
			side /= sl;
			float um = tube == 0 ? 0.10 : 0.05;      // Stoffweg zu den Schritten oben, in m
			NORMAL = normalize(NORMAL - side * clamp(dot(da, NORMAL) / um, -0.7, 0.7) + vec3(0.0, 1.0, 0.0) * clamp(dot(dy, NORMAL) / 0.06, -0.7, 0.7));
		}
		VERTEX += o;
	}
}

void fragment() {
	ALBEDO = texture(farbe, UV).rgb;
	ROUGHNESS = rau;
	SPECULAR = 0.5;
}
