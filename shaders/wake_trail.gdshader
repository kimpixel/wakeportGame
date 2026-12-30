shader_type canvas_item;
render_mode blend_add, unshaded;

// Spur hinter einem Brett, von oben in die Spurkarte gezeichnet (scripts/wake_trail.gd). Das Band liegt quer über der
// Fahrlinie; was man sieht, rechnet dieser Shader je Bildpunkt aus dem Alter der Stelle (nach Fotos und Video des
// Nutzers): vom Brett läuft auf jeder Seite eine Welle nach außen, auf ihrem Kamm sitzt der Schaum (auf der
// Gischtseite dick und weit, auf der Kantenseite dünn). Der Schaum bleibt nach ein paar Metern liegen, die Welle
// läuft als Wellenzug weiter. Dazwischen die glatte Rinne, außen das Feld, in das die Wasserwand zurückfällt (erst
// geschlossen weiß, dann Streifen quer zur Spur). Nichts wird über die Zeit gespeichert: alles folgt aus dem Alter.
//
// shape = false: Schaum-Karte  (r Schaum, g Luft im Wasser)
// shape = true:  Form-Karte    (r Höhe in m, g Glätte, b Unruhe)

uniform float now = 0.0;
uniform bool shape = false;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float spread_min = 0.7;    // m: so weit läuft der Schaum ohne Kantendruck nach außen
uniform float spread_press = 1.2;  // m zusätzlich auf beiden Seiten bei vollem Kantendruck
uniform float spread_edge = 2.6;   // m zusätzlich auf der Gischtseite bei vollem Kantendruck
uniform float spread_t = 1.8;      // s: nach dieser Zeit bleibt der Schaum liegen, die Welle läuft weiter
uniform float line_w = 0.16;       // m Breite der Schaumlinie
uniform float line_life = 11.0;    // s
uniform float reach = 6.0;         // m: so weit fällt die Wasserwand bei vollem Druck
uniform float field_life = 2.2;    // s: so lange bleibt das Feld weiß
uniform float ridge_h = 0.09;      // m Höhe des Wulstes unter der Schaumlinie
uniform float ridge_life = 3.0;
uniform float slick_life = 18.0;   // s: so lange bleibt die Spur glatt
uniform float turb_life = 2.5;     // s: so lange ist das Wasser in der Spur aufgewühlt
uniform float wave_v = 2.0;        // m/s: so schnell läuft der Wellenzug weiter, wenn der Schaum liegen bleibt
uniform float wave_h = 0.09;       // m Höhe der Wellen
uniform float wave_life = 8.0;     // s

varying vec4 v_a;                  // Entstehungszeit, Kantendruck (+ Gischt nach rechts), Stärke aus dem Tempo, Aufwühlen
varying vec4 v_b;                  // halbe Breite am Brett, Zufall, Rand des Bands rechts, links (m)

void vertex() {
	v_a = CUSTOM0;
	v_b = CUSTOM1;
}

void fragment() {
	float age = now - v_a.x;
	float edge = v_a.y;
	float power = v_a.z;
	float churn = v_a.w;
	float half_w = v_b.x;
	float seed = v_b.y;
	float lat = UV.x;                              // m quer zur Fahrt, + = rechts
	float along = UV.y;                            // m entlang der Spur
	float sd = lat < 0.0 ? -1.0 : 1.0;
	float d = abs(lat);
	float press = abs(edge);
	float q = clamp(edge * sd, 0.0, 1.0);          // diese Seite ist die Gischtseite: Kantendruck, sonst 0
	// am Rand des Bands läuft alles weich aus (in engen Kurven ist es innen schmaler)
	float start = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.8, 1.0, d / max(sd > 0.0 ? v_b.z : v_b.w, 0.1)));

	float clump = texture(noise, vec2(along * 0.09 + seed, sd * 0.31 + 0.2)).r;
	float fine = texture(noise, vec2(along * 0.45 + seed, d * 0.25 + 0.6)).r;
	float wob = texture(noise, vec2(along * 0.21 + seed * 2.0, sd * 0.17 + 0.8)).r;

	// Kamm der Welle, die das Brett zur Seite schiebt: öffnet sich am Brett sofort zu einem V und wird langsamer.
	// Der Schaum sitzt auf diesem Kamm und bleibt nach spread_t liegen (c), die Welle läuft weiter (cw).
	float out_m = spread_min + spread_press * press + spread_edge * q;
	float c0 = half_w + out_m * (0.4 * (1.0 - exp(-age / 0.22)) + 0.6 * (1.0 - exp(-age / spread_t)));
	float cw = c0 + wave_v * (age - spread_t * (1.0 - exp(-age / spread_t)));
	// Schaumlinie: kein gleichmäßiger Strich – sie schlängelt sich, ist mal dick, mal dünn, außen (wo die kleine
	// Welle bricht) scharf, nach innen läuft sie in Fetzen aus
	float c = c0 + (clump - 0.5) * 0.3 * min(age, 1.5) + (wob - 0.5) * 0.14 * min(age * 2.0, 1.0);
	float sig = line_w * (0.55 + 0.9 * q) * (1.0 + 0.22 * age) * (0.55 + 0.9 * wob);
	float amp = power * (0.35 + 0.3 * press) + 1.1 * q * sqrt(q);
	float life = line_life * (0.45 + 0.75 * max(q, 0.3 * press));
	float off = d - c;
	float so = off > 0.0 ? sig * 0.75 : sig * (1.6 + 1.2 * q);
	float gauss = exp(-off * off / (so * so));
	// Wellenzug: vorderster Kamm bei cw, dahinter zwei weitere; die Wellen werden mit dem Alter länger
	float lam = 0.9 + 0.34 * age;
	float xw = d - cw;
	// Rinne zwischen den Linien
	float mid = 1.0 - smoothstep(c * 0.35, c, d);

	// Feld der zurückfallenden Wasserwand: liegt, wo das Wasser aufkommt, die Schaumlinie läuft hindurch
	float reach_m = reach * pow(q, 1.3);
	float u = (d - half_w - 0.75 * (c0 - half_w)) / max(reach_m, 0.05);
	float al = age - (0.12 + 0.55 * u * sqrt(q));  // s seit das Wasser hier aufgekommen ist
	float field = q > 0.04 ? smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.55, 1.0, u)) * smoothstep(0.0, 0.12, al) : 0.0;
	float al0 = max(al, 0.0);

	vec3 o;
	if (!shape) {
		// frisch dicht, danach bleibt lange ein dünner Rest, der in Stücke zerfällt
		float gaps = mix(1.0, smoothstep(0.3, 0.62, texture(noise, vec2(along * 0.16 + seed * 5.0, sd * 0.23)).r) * 1.25,
			clamp(age / 3.5, 0.0, 0.85) * (1.0 - 0.6 * q));
		float fade = 1.3 * exp(-age / 0.6) + 1.0 * exp(-age / life);
		float line = amp * gauss * fade * (0.5 + 0.95 * fine) * gaps;
		// auf der Gischtseite bricht auch der zweite Kamm dahinter
		float off2 = off + lam;
		line += 0.45 * amp * q * exp(-off2 * off2 / (so * so)) * fade * (0.3 + 1.1 * fine) * gaps * smoothstep(0.3, 1.2, age);
		// direkt hinter dem Brett ist die ganze Rinne weiß; quer gestellt (Drift) viel breiter und länger
		float wash = power * (0.8 + 1.3 * churn + 0.6 * press) * mid * exp(-age / (0.16 + 0.95 * churn + 0.12 * press))
			* (0.6 + 0.8 * fine);
		// Feld: erst geschlossen, dann reißt es in Streifen quer zur Spur auf
		float st = texture(noise, vec2(along * 0.7 + seed, u * 0.33 + 0.5)).r;
		float sp = texture(noise, vec2(along * 2.1, d * 2.1 + seed)).r;
		float streak = smoothstep(0.38, 0.7, st * 0.7 + sp * 0.3);
		float spray = q * 1.5 * field * exp(-al0 / (0.5 + field_life * q)) * mix(streak * 1.3, 1.0, exp(-al0 / 0.5) * q);
		float air = min(amp, 1.5) * exp(-off * off / (sig * sig * 6.8)) * exp(-age / (life * 2.0))
			+ mid * power * (0.35 + churn) * exp(-age / (1.2 + 2.0 * churn))
			+ 0.5 * q * field * exp(-al0 / (1.0 + 2.0 * q));
		o = vec3(line + wash + spray, air, 0.0) * start;
	} else {
		float sr = sig * 1.8 + 0.08;
		float ridge = ridge_h * (0.35 * power + q + 0.3 * press) * exp(-off * off / (sr * sr)) * exp(-age / ridge_life);
		float trough = ridge_h * 0.7 * power * (0.5 + press) * (1.0 - smoothstep(0.0, min(c, 1.2), d)) * exp(-age / 1.4);
		float slick = smoothstep(c + 0.35, c - 0.15, d) * clamp(power * 1.5, 0.0, 1.0) * smoothstep(0.2, 1.2, age)
			* (1.0 - smoothstep(slick_life * 0.45, slick_life, age));
		float turb = (smoothstep(c + 0.3, c * 0.5, d) + q * field) * power * exp(-age / turb_life);
		float pack = (xw + 0.8 * lam) / (1.7 * lam);
		float waves = wave_h * (0.45 * power + 0.8 * press + 0.5 * q) / sqrt(1.0 + 0.6 * age) * exp(-age / wave_life)
			* (1.0 - smoothstep(0.7, 1.0, age / wave_life)) * exp(-pack * pack) * cos(TAU * xw / lam) * (0.55 + 0.9 * clump);
		o = vec3(ridge - trough + waves, slick + 0.4 * q * field * exp(-al0 / 6.0), turb) * start;
	}
	COLOR = vec4(o, 1.0);
}
