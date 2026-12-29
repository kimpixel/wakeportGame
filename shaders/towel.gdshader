shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Handtuch am Strand (BeachGuests._towel): Frottee mit Schlingen, flach gewebte Bordüre vor beiden Enden, umgenähter Saum.
// UV in m vom Eck, u = Breite, v = Länge. Stoffkarte aus tools/strand/build_stoff.py (Fabric), ohne Karte glatte Farbe.

uniform vec3 farbe : source_color = vec3(0.2, 0.5, 0.6);
uniform vec3 streifen : source_color = vec3(0.9);
uniform vec2 masse = vec2(0.95, 1.95);
uniform sampler2D stoff : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gewebe = 0.0;

float vh(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.y * 7.31); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(vh(i), vh(i + vec2(1.0, 0.0)), f.x), mix(vh(i + vec2(0.0, 1.0)), vh(i + vec2(1.0, 1.0)), f.x), f.y) - 0.5;
}

float zwischen(float x, float a, float b, float w) { return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x)); }

uniform vec4 schwung = vec4(0.0);   // Ausschütteln (GuestFlow._schuetteln): x = Ausschlag in m, y = Phase, z = Griffende (0 = bei v 0, 1 = am anderen Ende)

void vertex() {
	if (schwung.x > 0.0) {                        // Welle läuft vom Griff zum freien Ende, das am weitesten ausschlägt
		float s = abs(UV.y / masse.y - schwung.z);
		VERTEX.y += schwung.x * sin(s * 7.5 - schwung.y) * smoothstep(0.0, 0.3, s);
	}
}

void fragment() {
	vec2 rand = min(UV, masse - UV);              // Abstand zu den Kanten
	float an = step(0.001, gewebe);
	vec4 s = mix(vec4(0.5, 0.5, 0.75, 1.0), texture(stoff, UV / 0.25), an);
	float w = max(fwidth(UV.y), 0.0005);

	// flach gewebt: Bordüre (9 bis 13 cm vor dem Ende) und Saum
	float flach = max(zwischen(rand.y, 0.09, 0.13, 0.0015 + w), 1.0 - smoothstep(0.012, 0.015 + w, min(rand.x, rand.y)));

	// Streifen quer: Rand franst mit den Schlingen etwas aus
	float t = UV.y / masse.y * 26.0;
	t += (s.b - 0.5) * 0.09 * an + vnoise(UV * vec2(160.0, 20.0)) * 0.05 * an;
	float tw = 0.012 + fwidth(UV.y / masse.y * 26.0);
	float m = mod(t, 13.0);
	float st = max(max(zwischen(m, 3.0, 5.0, tw), zwischen(m, 9.0, 10.0, tw)), 1.0 - zwischen(t, 1.0, 25.0, tw));
	vec3 c = mix(farbe, streifen, clamp(st, 0.0, 1.0));

	// Strichrichtung: der Flor liegt fleckweise anders und wirkt dort heller oder dunkler
	float strich = vnoise(UV * 9.0) + 0.6 * vnoise(UV * 23.0 + 7.0) + 0.35 * vnoise(UV * 70.0);
	float flor = 1.0 - flach;
	c *= 1.0 + 0.20 * strich * flor * an;

	// Schatten zwischen den Schlingen
	float tief = mix(1.0, mix(0.62, 1.32, smoothstep(0.1, 0.8, s.b)), flor * min(gewebe, 1.0));
	c *= tief;

	// Rippen der Bordüre, 4 mm
	float rq = UV.y / 0.004;
	float rippe = flach * an * (1.0 - smoothstep(0.25, 0.6, fwidth(rq)));
	c *= 1.0 - rippe * 0.16 * (0.5 - 0.5 * cos(rq * 6.2832));

	// Relief: Steigung der Karte in den Blickraum umrechnen (keine Tangenten nötig)
	vec2 slope = (s.rg * 4.0 - 2.0) * gewebe * flor;
	slope.y += rippe * 0.35 * sin(rq * 6.2832);
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, NORMAL);
	vec3 r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	vec3 grad = sign(det) * (dot(slope, dFdx(UV)) * r1 + dot(slope, dFdy(UV)) * r2);
	vec3 tilt = grad / max(abs(det), 1e-9);
	NORMAL = normalize(NORMAL - tilt * min(1.0, 1.3 / max(length(tilt), 1e-5)));

	// feiner Flaum: flach gesehen heller (nicht RIM, das leuchtet auch im Schatten)
	c *= 1.0 + 0.45 * flor * an * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = min(c, vec3(0.92));
	AO = mix(1.0, tief, 0.6);
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(1.0, 0.8, flach);
	SPECULAR = 0.15;
}
