import * as THREE from 'three';

// Hinter dem Szenarien-Film zeigt die 3D-Szene dieselbe Stelle wie das Video. Damit auch die Farben am Rand zusammenpassen, setzt
// sich der verkleinerte Film nach außen fort: am Rand fast scharf, weiter weg immer weicher. himmelbild/seebild = Film über bzw.
// unter dem Horizont, fenster = Video in Bildpunkten (links, Horizont, Breite, Höhe des Teils), film = Stärke 0..1
export const filmwerte = {film: {value: 0}, vorn: {value: new THREE.Color()}, hebe: {value: new THREE.Color(0, 0, 0)}, himmelbild: {value: null}, seebild: {value: null}, ueber: {value: new THREE.Vector4(0, 0, 1, 1)}, unter: {value: new THREE.Vector4(0, 0, 1, 1)}};
const AUSSEN = `
  uniform float film;
  vec3 aussen(sampler2D bild, vec4 f){
    vec2 u = (gl_FragCoord.xy - f.xy) / f.zw, k = clamp(u, .02, .98);
    return textureLod(bild, k, clamp(1.2 + length((u - k) * vec2(1., .6)) * 5., 1.2, 4.6)).rgb;
  }`;

// Wellenbild wie im Spiel: Ausschnitt eines Windseegangs aus vielen hundert Wellen (tools/wasser/build_wellen.js); r, g = Neigung.
// Bis es geladen ist, bleibt der See glatt (bereit 0)
const wellenbild = {value: null}, bereit = {value: 0};
function ladeWellen() {
  if (wellenbild.value) return;
  const t = new THREE.TextureLoader().load(new URL('../bilder/wellen.png', import.meta.url).href, () => { bereit.value = 1; });
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 4;
  wellenbild.value = t;
}

// See: Wellen aus dem Wellenbild, Spiegelung des Himmels nach Blickwinkel, Sonnenglitzern, Dunst zum Horizont
// mitFilm: nur die Szene hinter den Szenarien gleicht sich an das Video an, sonst färbt der letzte Film auch Setups und Start ein
export function wasser(groesse = 4000, wellen = 1, mitFilm = false) {
  ladeWellen();
  const m = new THREE.ShaderMaterial({
    uniforms: {
      zeit: {value: 0}, wellen: {value: wellen}, oben: {value: new THREE.Color()}, horizont: {value: new THREE.Color()}, tief: {value: new THREE.Color()},
      hell: {value: new THREE.Color()}, sonne: {value: new THREE.Color()}, richtung: {value: new THREE.Vector3(0, 1, 0)}, dunst: {value: .001}, kraft: {value: 1},
      wellenbild, bereit,
      film: mitFilm ? filmwerte.film : {value: 0}, seebild: filmwerte.seebild, unter: filmwerte.unter, vorn: filmwerte.vorn,
    },
    vertexShader: `varying vec3 w; void main(){ vec4 p = modelMatrix * vec4(position, 1.); w = p.xyz; gl_Position = projectionMatrix * viewMatrix * p; }`,
    fragmentShader: `
      uniform float zeit, dunst, wellen, kraft; uniform vec3 oben, horizont, tief, hell, sonne, richtung, vorn; varying vec3 w; uniform sampler2D seebild, wellenbild; uniform float bereit; uniform vec4 unter; ${AUSSEN}
      float zufall(vec2 p){ vec3 q = fract(p.xyx * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
      float feld(vec2 p){
        vec2 i = floor(p), f = fract(p); f = f * f * f * (f * (f * 6. - 15.) + 10.);
        return mix(mix(zufall(i), zufall(i + vec2(1., 0.)), f.x), mix(zufall(i + vec2(0., 1.)), zufall(i + 1.), f.x), f.y);
      }
      // Eine Lage des Wellenbilds: d = Windrichtung (cos, sin), k = 1 / Kachel in m, s = Tempo in m/s
      vec2 lage(vec2 p, vec2 d, float k, float s, float ab){
        vec2 a = (texture2D(wellenbild, vec2(dot(p, d) - s * zeit, dot(p, vec2(-d.y, d.x))) * k + ab).rg - .5) * 8.;
        return d * a.x + vec2(-d.y, d.x) * a.y;
      }
      void main(){
        vec3 v = cameraPosition - w; float dist = length(v); v /= dist;
        float nah = exp(-dist * .012);
        // Drei Größen gedreht übereinander, damit sich nichts sichtbar wiederholt; ganz nah dazu kurzes Gekräusel. Das Feld macht Böen
        vec2 q = w.xz;
        vec2 g = lage(q, vec2(.946, .324), .0104, 3.4, 0.) * .044 + lage(q, vec2(.53, .848), .0192, 2.4, .37) * .04 + lage(q, vec2(.83, .558), .0476, 1.5, .74) * .03;
        if (nah > .05) g += lage(q, vec2(.62, .785), .131, .9, .21) * .03 * nah;
        g *= mix(.6, 1.4, feld((q - vec2(.8, .6) * zeit * 1.5) * .019)) * bereit;
        vec3 n = normalize(vec3(-g.x * wellen, 1., -g.y * wellen));
        float f = .03 + .97 * pow(1. - max(dot(n, v), 0.), 5.);
        vec3 r = reflect(-v, n); r.y = abs(r.y);
        vec3 himmel = mix(horizont, oben, pow(clamp(r.y, 0., 1.), .55));
        vec3 c = mix(mix(tief, hell, clamp(.35 + dot(g, vec2(4., 3.)), 0., 1.) * .55), himmel, clamp(f, 0., .86));
        c += sonne * kraft * (pow(max(dot(r, normalize(richtung)), 0.), 260.) * 1.1 + pow(max(dot(r, normalize(richtung)), 0.), 22.) * .07);
        c = mix(horizont, c, exp(-pow(dist * dunst, 1.4)) * exp(-dist * .0009));
        if (film > 0.) {
          // Farbe des Sees aus dem Video (ohne Gischt), dazu eigene Wellen; nur dicht am Rand zieht das Videobild selbst hinein
          vec2 u = (gl_FragCoord.xy - unter.xy) / unter.zw;
          // vorn im Bild eine andere Farbe als am Horizont (flacher Blick spiegelt den Himmel)
          vec3 see = mix(vorn, tief * 1.25, smoothstep(.35, 1., u.y)) * mix(.8, 1.35, clamp(.4 + dot(g, vec2(7., 5.)), 0., 1.));
          see = mix(see, himmel, clamp(f, 0., .4)) * clamp(1. + dot(g, vec2(-2., 3.)), .7, 1.4) + sonne * kraft * pow(max(dot(r, normalize(richtung)), 0.), 180.) * .8;
          float weg = length((u - clamp(u, 0., 1.)) * vec2(1., .7));
          see = mix(see, aussen(seebild, unter), .55 * exp(-weg * 9.) + .25 * smoothstep(60., 300., dist));
          c = mix(c, see, film);
        }
        gl_FragColor = vec4(c, 1.);
        #include <colorspace_fragment>
      }`,
  });
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(groesse, groesse).rotateX(-Math.PI / 2), m);
  return mesh;
}

// Regenbogen, Kondensstreifen und Sterne liegen im Spiel fest am Himmel (shaders/sky.gdshader). Gleich gerechnet laufen sie
// neben dem Video genau dort weiter, wo sie am Rand aufhören
const HIMMELSZEICHEN = `
  float h2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float h3(vec3 p) {
	vec3 p3 = fract(p * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
  vec3 spektrum(float u){ return clamp(abs(fract((1. - u) * .78 + vec3(0., 2. / 3., 1. / 3.)) * 6. - 3.) - 1., 0., 1.); }
  float stern(vec3 d, float m, float ab){
    vec3 p = d * m, z = floor(p); float r = h3(z);
    if (r < ab) return 0.;
    float b = (r - ab) / (1. - ab);
    return smoothstep(.32, 0., length(fract(p) - vec3(h3(z + 1.3), h3(z + 2.7), h3(z + 4.1)) * .6 - .2)) * (.25 + 1.5 * b * b);
  }
  vec3 zeichen(vec3 c, vec3 d, vec3 so){
    if (d.y < 0.) return c;
    if (streifen > 0.) {
      float acc = 0.;
      for (int k = 0; k < 26; k++) {
        float fk = float(k), th = h2(vec2(fk, 1.)) * 6.2832;
        vec3 n = normalize(vec3(cos(th), (h2(vec2(fk, 2.)) - .5) * 3.2, sin(th)));
        float dn = dot(d, n), age = h2(vec2(fk, 3.)), w = .0012 + .035 * age * age;
        if (abs(dn) > w * 3.5) continue;
        vec3 u = normalize(cross(vec3(0., 1., 0.), n)), b = cross(n, u);
        float phi = atan(dot(d, b), dot(d, u)), line;
        if (age < .3) {
          line = exp(-pow((dn - w * .9) / w, 2.)) + exp(-pow((dn + w * .9) / w, 2.)) * .8;
          float hinten = mod(mod(h2(vec2(fk, 4.)) * 6.28 + .003 * 40., 6.28) - 3.14 - phi + 6.28, 6.28);
          line *= smoothstep(0., .03, hinten) * (1. - smoothstep(1.2, 3., hinten));
        } else line = exp(-pow(dn / w, 2.)) * (.45 + .75 * n2(vec2(phi * 25., dn / w * 2. + fk * 7.))) * smoothstep(.15, .5, n2(vec2(phi * 3., fk * 3.3)));
        acc += line * mix(.95, .35, age);
      }
      c = mix(c, vec3(.9, .92, .96), clamp(acc, 0., 1.) * streifen * smoothstep(0., .1, d.y) * .9);
    }
    if (bogen > 0.) {
      float a = degrees(acos(clamp(dot(d, -so), -1., 1.))), u1 = (a - 40.4) / 2.3, u2 = (a - 50.2) / 3.2;
      c += (spektrum(clamp(u1, 0., 1.)) * smoothstep(0., .2, u1) * smoothstep(1., .8, u1) * .22
        + spektrum(1. - clamp(u2, 0., 1.)) * smoothstep(0., .25, u2) * smoothstep(1., .75, u2) * .07) * bogen * smoothstep(-.01, .06, d.y);
    }
    if (sterne > 0.) c += (stern(d, 260., .985) + stern(d, 110., .994) * 1.6) * vec3(.8, .88, 1.) * sterne * .55 * smoothstep(.02, .2, d.y);
    return c;
  }`;

// Regen: schräge Streifen vor dem ganzen Bild
export function regen() {
  const m = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    transparent: true, depthTest: false, depthWrite: false, uniforms: {zeit: {value: 0}, menge: {value: 0}, mass: {value: 1}},
    vertexShader: 'void main(){ gl_Position = vec4(position.xy, 0., 1.); }',
    fragmentShader: `uniform float zeit, menge, mass;
      float h(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
      float lage(vec2 p, float breit, float lang, float tempo){
        p.x += p.y * .16; float s = floor(p.x / breit); float y = p.y / lang + zeit * tempo * (.8 + .4 * h(vec2(s, 3.))) + h(vec2(s, 7.)) * 9.;
        float a = h(vec2(s, floor(y))), f = fract(y);
        return step(.72, a) * smoothstep(.0, .25, f) * smoothstep(.55, .3, f) * smoothstep(.5, .1, abs(fract(p.x / breit) - .5));
      }
      void main(){ vec2 p = gl_FragCoord.xy / mass; float a = lage(p, 3., 130., 5.) * .5 + lage(p + 91., 2., 80., 6.) * .35;
        gl_FragColor = vec4(vec3(.82, .88, .92), a * menge * .5); }`,
  }));
  m.frustumCulled = false; m.renderOrder = 9; m.visible = false;
  return m;
}

export function himmel() {
  const m = new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false,
    uniforms: {oben: {value: new THREE.Color()}, horizont: {value: new THREE.Color()}, sonne: {value: new THREE.Color()}, richtung: {value: new THREE.Vector3(0, 1, 0)}, kraft: {value: 1},
      bogen: {value: 0}, streifen: {value: 0}, sterne: {value: 0}, film: filmwerte.film, himmelbild: filmwerte.himmelbild, ueber: filmwerte.ueber},
    vertexShader: `varying vec3 d; void main(){ d = position; vec4 p = projectionMatrix * mat4(mat3(viewMatrix)) * vec4(position, 1.); gl_Position = p.xyww; }`,
    fragmentShader: `
      uniform vec3 oben, horizont, sonne, richtung; uniform float kraft, bogen, streifen, sterne; varying vec3 d;
      uniform sampler2D himmelbild; uniform vec4 ueber; ${AUSSEN}
      ${HIMMELSZEICHEN}
      void main(){ vec3 n = normalize(d); vec3 c = mix(horizont, oben, pow(clamp(n.y, 0., 1.), .55));
        float s = max(dot(n, normalize(richtung)), 0.);
        c += sonne * kraft * (pow(s, 900.) * .8 + pow(s, 12.) * .1);
        if (film > 0.) {
          // Steht am Bildrand Wald, würde er als dunkler Fleck in den Himmel laufen: dort gilt der gerechnete Himmel
          vec3 a = aussen(himmelbild, ueber), l = vec3(.3, .55, .15);
          c = mix(c, mix(mix(horizont, oben, pow(clamp(n.y, 0., 1.), .55)), a, smoothstep(.3, .62, dot(a, l) / max(dot(horizont, l), .001))), film);
        }
        c = zeichen(c, n, normalize(richtung));
        gl_FragColor = vec4(c, 1.);
        #include <colorspace_fragment>
      }`,
  });
  const k = new THREE.Mesh(new THREE.SphereGeometry(10, 32, 24), m);
  k.frustumCulled = false;
  k.renderOrder = -1;
  return k;
}
