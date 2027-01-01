shader_type fog;
// Feiner Morgendunst dicht über dem See (DemoLook, Szenario Early Bird, nur Desktop) im Volumennebel der Engine: Wald, Features und Leute
// werfen darin Schatten und Lichtstrahlen. Das Raster ist grob, die sichtbaren Schwaden zeichnet nebelbank.gdshader.
uniform float dichte = 0.01;     // 1/m direkt über dem Wasser
uniform float hoehe = 3.0;       // m: so schnell wird er nach oben dünner

void fog() {
	DENSITY = dichte * exp(-max(WORLD_POSITION.y, 0.0) / max(hoehe, 0.1)) * smoothstep(-0.5, 0.05, WORLD_POSITION.y);
	ALBEDO = vec3(0.94, 0.97, 1.0);
}
