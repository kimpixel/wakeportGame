import * as THREE from 'three';
import {json, modell, weich, klemm, handy, kopie, uhr, ruhig} from './laden.js';
import {wasser, himmel, regen, filmwerte} from './wasser.js';
import {LICHT} from './licht.js';

// Catmull-Rom zwischen b und c
function kurve(ziel, a, b, c, d, t) {
  for (const k of ['x', 'y', 'z']) ziel[k] = .5 * (2 * b[k] + (c[k] - a[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t * t * t);
}

// Neben dem Film dürfen Schattenseiten nicht schwarz werden: das Spiel hellt sie mit Himmelslicht auf
// blatt: die groben Baumkronen bekommen aus der Nähe Blattbüschel und Lücken, in der Ferne bleiben sie glatt
const BLATT = `
varying vec3 vOrt;
float wuerfel(vec3 p){ p = fract(p * .3183099 + .1); p *= 17.; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float rausch(vec3 x){
  vec3 i = floor(x), f = fract(x); f = f * f * (3. - 2. * f);
  return mix(mix(mix(wuerfel(i), wuerfel(i + vec3(1,0,0)), f.x), mix(wuerfel(i + vec3(0,1,0)), wuerfel(i + vec3(1,1,0)), f.x), f.y),
    mix(mix(wuerfel(i + vec3(0,0,1)), wuerfel(i + vec3(1,0,1)), f.x), mix(wuerfel(i + vec3(0,1,1)), wuerfel(i + vec3(1,1,1)), f.x), f.y), f.z);
}`;
function hebe(m, blatt = false) {
  const vorher = m.onBeforeCompile, art = m.customProgramCacheKey();
  m.onBeforeCompile = (s, r) => {
    vorher.call(m, s, r);
    s.uniforms.hebe = filmwerte.hebe;
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nuniform vec3 hebe;').replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance += diffuseColor.rgb * hebe;');
    if (!blatt) return;
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vOrt;').replace('#include <project_vertex>', `#include <project_vertex>
      vec4 ort = vec4(transformed, 1.);
      #ifdef USE_INSTANCING
        ort = instanceMatrix * ort;
      #endif
      vOrt = (modelMatrix * ort).xyz;`);
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>' + BLATT).replace('#include <color_fragment>', `#include <color_fragment>
      float nah = 1. - smoothstep(45., 110., distance(vOrt, cameraPosition));
      if (nah > 0.) {
        float gross = rausch(vOrt * .75), klein = rausch(vOrt * 3.1), fein = rausch(vOrt * 8.5);
        if (gross * .5 + klein * .35 + fein * .3 > mix(1.2, .66, nah)) discard;
        diffuseColor.rgb *= mix(1., .35 + gross * .8 + klein * .9 + fein * .5, nah);
      }`);
  };
  m.customProgramCacheKey = () => (blatt ? 'hebe-blatt' : 'hebe') + (m.alphaTest || m.name.startsWith('Fahne_') ? art : '');
}
// Fahnen flattern: Alpha der Punktfarbe = 0,5 ± halbe Beweglichkeit, Vorzeichen je Seite des Tuchs (export_web.gd _flag)
function flattern(m) {
  m.onBeforeCompile = s => {
    s.uniforms.uhr = uhr;
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nuniform float uhr;').replace('#include <begin_vertex>', `#include <begin_vertex>
      float frei = color.a * 2. - 1., weg = abs(frei);
      vec3 stelle = (modelMatrix * vec4(position, 1.)).xyz;
      transformed += normal * frei * (sin(weg * 7. - uhr * 6. + stelle.x + stelle.y * .9) * .09 + sin(weg * 13. - uhr * 9.7 + stelle.y * 2.1) * .03) / length(modelMatrix[0].xyz);`);
  };
  m.customProgramCacheKey = () => 'fahne';
}
// Der echte See eines Parks: Flug unter dem Seil durch die Szenarien, danach die Stationen am Strand
export class See {
  constructor(park, ordner) {
    this.park = park;
    this.ordner = ordner;
    const s = this.szene = new THREE.Scene();
    s.fog = new THREE.FogExp2('#ffffff', .002);
    this.kamera = new THREE.PerspectiveCamera(50, 1, .3, 3000);
    this.see = wasser(4000, 1, true);
    this.himmel = himmel();
    this.rund = new THREE.HemisphereLight('#ffffff', '#667766', 1);
    this.sonne = new THREE.DirectionalLight('#ffffff', 1);
    this.laub = [];
    this.plastik = [];
    this.regen = regen();
    this.fahrten = {};
    s.add(this.see, this.himmel, this.regen, this.rund, this.sonne, this.sonne.target);
    if (!handy) {
      this.sonne.castShadow = true;
      this.sonne.shadow.mapSize.set(3072, 3072);
      Object.assign(this.sonne.shadow.camera, {left: -48, right: 48, top: 48, bottom: -48, near: 1, far: 260});
      this.sonne.shadow.bias = -.0006;
      this.sonne.shadow.normalBias = .05;
      this.sonne.shadow.autoUpdate = false;
    }
    this.lampen = (park.lampen ?? []).map(p => { const l = new THREE.PointLight('#ffb765', 0, 26, 1.6); l.position.set(...p); s.add(l); return l; });
    const st = park.strand ?? [];
    this.ziel = st.length ? st.reduce((v, x) => v.add(new THREE.Vector3(...x.blick)), new THREE.Vector3()).divideScalar(st.length) : new THREE.Vector3();
    this.farbe = Object.fromEntries(['oben', 'horizont', 'tief', 'hell', 'sonne', 'laub'].map(k => [k, new THREE.Color()]));
    this.richtung = new THREE.Vector3();
    this.schattenvon = new THREE.Vector3();
  }

  lade() {
    this.laedt ??= Promise.all(['gelaende', 'anlage', 'features', 'wald', 'pflanzen'].map(k => this.schicht(k)));
    return this.laedt;
  }
  // Kameraspur eines Films (video/ID.fahrt.json aus tools/website/film.mjs): [Zeit, Ort xyz, Blick xyz, Bildwinkel, Sonne xyz]
  fahrt(id) {
    if (!(id in this.fahrten)) { this.fahrten[id] = null; json(`${this.ordner}video/${id}.fahrt.json`).then(f => { this.fahrten[id] = f; }, () => {}); }
    return this.fahrten[id];
  }
  stelle(f, t) {
    const n = klemm(f.findIndex(x => x[0] > t), -1, f.length) , i = n < 0 ? f.length - 1 : Math.max(1, n), a = f[i - 1], b = f[i], m = klemm((t - a[0]) / (b[0] - a[0]));
    return a.map((x, k) => x + (b[k] - x) * m);
  }
  // Farben am Bildrand aus dem laufenden Video; Himmel und Wasser getrennt, sonst verlaufen sie am Horizont ineinander
  spiegle(v, horizont) {
    if (!this.klein) {
      this.klein = [0, 1].map(() => { const c = document.createElement('canvas'); c.width = c.height = 64; return c.getContext('2d', {willReadFrequently: true}); });
      this.klein.forEach((c, i) => {
        const x = new THREE.CanvasTexture(c.canvas);
        x.colorSpace = THREE.SRGBColorSpace; x.generateMipmaps = true; x.minFilter = THREE.LinearMipmapLinearFilter;
        filmwerte[i ? 'seebild' : 'himmelbild'].value = x;
      });
      this.probe = {oben: new THREE.Color(), horizont: new THREE.Color(), see: new THREE.Color()};
      this.probe.nah = filmwerte.vorn.value;
    }
    if (v.readyState < 2 || (performance.now() - (this.zuletzt ?? -999) < (handy ? 200 : 90))) return !!this.zuletzt;
    this.zuletzt = performance.now();
    const w = v.videoWidth, h = v.videoHeight, y = h * horizont;
    this.klein[0].drawImage(v, 0, 0, w, y - h * .012, 0, 0, 64, 64);
    this.klein[1].drawImage(v, 0, y + h * .012, w, h - y - h * .012, 0, 0, 64, 64);
    filmwerte.himmelbild.value.needsUpdate = filmwerte.seebild.value.needsUpdate = true;
    // mittlere Farbe einiger Zeilen; hell = nur die hellere Hälfte (ohne Wald), sonst nur die dunklere (ohne Gischt)
    const farbe = (c, von, zeilen, hell, ziel) => {
      const d = c.getImageData(0, von, 64, zeilen).data, p = [];
      for (let i = 0; i < d.length; i += 4) p.push([d[i], d[i + 1], d[i + 2]]);
      p.sort((a, b) => (b[0] + b[1] + b[2] - a[0] - a[1] - a[2]) * (hell ? 1 : -1));
      const n = p.length >> 1, s = [0, 0, 0];
      for (let i = 0; i < n; i++) for (let k = 0; k < 3; k++) s[k] += p[i][k] / n / 255;
      ziel.setRGB(...s, THREE.SRGBColorSpace);
    };
    farbe(this.klein[0], 0, 6, true, this.probe.oben);
    farbe(this.klein[0], 54, 8, true, this.probe.horizont);
    farbe(this.klein[1], 4, 20, false, this.probe.see);
    farbe(this.klein[1], 30, 30, false, this.probe.nah);
    return true;
  }
  ladeStrand() { return this.strand ??= Promise.all(['strand', 'zufahrt'].map(k => this.schicht(k))); }

  async schicht(k) {
    const datei = this.park.modell?.[k];
    if (!datei) return;
    const g = await modell(this.ordner + datei, (this.park.strand ?? []).flatMap(x => [[x.kamera[0], x.kamera[2]], [(x.kamera[0] + x.blick[0]) / 2, (x.kamera[2] + x.blick[2]) / 2]]));
    if (!g) return;
    const o = g.scene.clone(), eigene = new Map();
    o.traverse(m => {
      if (!m.isMesh) return;
      if (k === 'wald' || k === 'pflanzen') { m.material = kopie(m.material); this.laub.push([m.material, m.material.color.clone()]); }
      if (k === 'features') { m.material = m.material.clone(); this.plastik.push([m.material, m.material.color.clone()]); }
      if (k === 'strand' || k === 'zufahrt' || k === 'gelaende') {
        const neu = eigene.get(m.material) ?? m.material.clone();
        eigene.set(m.material, neu);
        m.material = neu;
      }
      if (m.material.name.startsWith('Fahne_')) flattern(m.material);
      if (k === 'wald' || k === 'pflanzen' || (k !== 'features' && k !== 'anlage' && m.material.isMeshStandardMaterial)) hebe(m.material, m.material.name === 'Klumpen');
      if (k === 'strand' || k === 'zufahrt') { m.castShadow = true; m.receiveShadow = true; if (m.material.map) m.material.map.anisotropy = 4; }
      if (m.material.name === 'Birnen') this.birnen(m);
      if (k === 'gelaende') m.receiveShadow = true;
    });
    this.szene.add(o);
    this.schatten = true;
  }

  // Lichterketten: Birnen glühen abends selbst, dazu ein weicher Schein je Birne
  birnen(m) {
    m.castShadow = false;
    m.material = m.material.clone();
    m.material.emissive.set('#ffb055');
    m.updateWorldMatrix(true, false);
    const pos = m.geometry.attributes.position, v = new THREE.Vector3(), orte = [];
    for (let i = 0; i < pos.count; i++) {
      v.fromBufferAttribute(pos, i).applyMatrix4(m.matrixWorld);
      if (!orte.some(o => o.distanceToSquared(v) < .04)) orte.push(v.clone());
    }
    const bild = document.createElement('canvas'), c = bild.getContext('2d');
    bild.width = bild.height = 64;
    const g = c.createRadialGradient(32, 32, 0, 32, 32, 32);
    g.addColorStop(0, 'rgba(255,214,150,1)'); g.addColorStop(.2, 'rgba(255,176,90,.45)'); g.addColorStop(1, 'rgba(255,150,60,0)');
    c.fillStyle = g; c.fillRect(0, 0, 64, 64);
    const schein = new THREE.Points(new THREE.BufferGeometry().setFromPoints(orte),
      new THREE.PointsMaterial({map: new THREE.CanvasTexture(bild), size: .8, transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending, fog: false}));
    this.szene.add(schein);
    (this.ketten ??= []).push([m.material, schein]);
  }

  // film: Farben und Sonne kommen aus dem Video (Stärke 0..1)
  licht(a, b, t, film = 0, sonne = null) {
    const x = LICHT[a] ?? LICHT.hochsommer, y = LICHT[b] ?? x, f = this.farbe, z = n => x[n] + (y[n] - x[n]) * t, c = new THREE.Color();
    for (const k in f) f[k].set(x[k]).lerp(c.set(y[k]), t);
    this.richtung.set(...x.richtung).lerp(new THREE.Vector3(...y.richtung), t).normalize();
    if (film > 0) {
      const p = this.probe;
      f.oben.lerp(p.oben, film); f.horizont.lerp(p.horizont, film);
      f.tief.lerp(c.copy(p.see).multiplyScalar(.8), film); f.hell.lerp(c.copy(p.see).multiplyScalar(1.35), film);
      this.richtung.lerp(new THREE.Vector3(...sonne), film).normalize();
    }
    filmwerte.film.value = film;
    const extra = k => (x[k] ?? 0) + ((y[k] ?? 0) - (x[k] ?? 0)) * t;
    for (const k of ['bogen', 'streifen', 'sterne']) this.himmel.material.uniforms[k].value = extra(k);
    this.regen.material.uniforms.menge.value = extra('regen');
    this.regen.visible = extra('regen') > .01;
    const schnee = extra('schnee');
    for (const m of [this.see, this.himmel]) {
      const u = m.material.uniforms;
      for (const k in u) if (f[k]) u[k].value.copy(f[k]);
      u.richtung.value.copy(this.richtung);
      u.kraft.value = klemm(z('staerke') / 2.6, .05, 1.1);
    }
    this.see.material.uniforms.dunst.value = z('dunst');
    this.szene.fog.color.copy(f.horizont);
    this.szene.fog.density = z('dunst') * (.75 + film * .5);
    this.rund.color.copy(f.horizont).lerp(f.oben, .4);
    this.rund.groundColor.copy(f.hell);
    this.rund.intensity = z('himmel') * (1.5 - film * .55);
    this.sonne.color.copy(f.sonne);
    this.sonne.intensity = z('staerke') * (1 - film * .5);          // die weißen Features sollen neben dem Video nicht überstrahlen
    this.sonne.target.position.copy(this.ziel);
    this.sonne.position.copy(this.richtung).multiplyScalar(130).add(this.ziel);
    const abend = 1 - weich(z('staerke') * z('himmel'), .3, 1.4);          // Lampen am Strand gehen an, wenn es dunkel wird
    for (const l of this.lampen) l.intensity = abend * 70;
    for (const [m, schein] of this.ketten ?? []) { const an = Math.min(1, abend * 2.5); m.emissiveIntensity = an * 4; schein.material.opacity = an; schein.visible = an > .02; }
    for (const [m, ur] of this.laub) { m.color.copy(ur).multiply(f.laub).multiplyScalar(1 + film * 1.3 * (1 - schnee * .8)); m.emissive.copy(f.horizont).multiplyScalar(schnee * .55 + film * (z('dunst') * 45 + .035)); }
    for (const [m, ur] of this.plastik) m.emissive?.copy(ur).multiply(f.horizont).multiplyScalar(film * .42);      // Schattenseiten so hell wie im Video
    filmwerte.hebe.value.copy(f.horizont).multiplyScalar(film * .38);
    if (this.sonne.castShadow && (this.schatten || this.schattenvon.distanceTo(this.richtung) > .06)) {
      this.sonne.shadow.needsUpdate = true;
      this.schattenvon.copy(this.richtung);
      this.schatten = false;
    }
  }

  // sz = Stelle in der Szenarien-Liste, st = Stelle in den Stationen (-1 = noch bei den Szenarien)
  // film = {id, t, v, rect, a, b, m}: laufendes Video, seine Lage im Bild und das Wetter darin; dann ist das Video ein Fenster in diese Szene
  zeichne(sz, st, zeit, breite, hoehe, film) {
    const k = this.kamera, liste = this.park.szenarien ?? [], n = Math.max(1, liste.length - 1), stationen = this.park.strand ?? [];
    this.see.material.uniforms.zeit.value = zeit;
    uhr.value = ruhig ? 0 : zeit;
    const flug = this.park.flug ?? {von: [-9, 7, -236], bis: [-11, 7, -52], blick: [7, 3, 45]};
    const p = klemm(sz / n), von = new THREE.Vector3(...flug.von), pos = von.lerp(new THREE.Vector3(...flug.bis), p);
    pos.x += Math.sin(p * 9) * 5;
    pos.y += Math.sin(p * 6.3) * 2.2;
    const blick = new THREE.Vector3(...flug.blick).add(new THREE.Vector3(pos.x * .6, 0, pos.z));
    const i = Math.floor(sz), t = weich(sz - i, .25, .75);
    // Bildwinkel als Steigung je Bildpunkt und Mitte des Blicks: neben dem Video dieselben wie im Video
    let je = Math.tan((breite < hoehe ? 34 : 25) * Math.PI / 180) / (hoehe / 2), mx = breite / 2, my = hoehe / 2, stark = 0, sonne = null;
    const spur = film && this.fahrt(film.id);
    let a = liste[i]?.id, b = liste[Math.min(i + 1, liste.length - 1)]?.id, m = t;
    if (spur) {
      const f = this.stelle(spur, film.t), r = film.rect, tan = Math.tan(f[7] * Math.PI / 360), e = st > -1 ? weich(Math.floor(st) < 0 ? st + 1 : 1) : 0;
      const neig = Math.asin(klemm(f[5], -1, 1)), hz = klemm(.5 + .5 * Math.tan(neig) / tan, .1, .9), misch = (x, y) => x + (y - x) * e;
      pos.set(f[1], f[2], f[3]);
      blick.set(f[4], f[5], f[6]).multiplyScalar(20).add(pos);
      sonne = f.slice(8);
      if (e < 1 && this.spiegle(film.v, hz)) stark = 1 - e;
      // Beim Weiterscrollen geht der Blick ein Stück mit dem Video mit, aber nie ins Extreme
      const vy = klemm(r.top + r.height / 2, -hoehe * .15, hoehe * 1.15);
      const rand = vy - r.top - r.height / 2;
      je = misch(tan / (r.height / 2), je); mx = misch(r.left + r.width / 2, mx); my = misch(vy, my);
      const px = this.px ?? 1, y0 = hoehe - (r.top + rand + r.height * hz);
      filmwerte.ueber.value.set(r.left * px, y0 * px, r.width * px, r.height * hz * px);
      filmwerte.unter.value.set(r.left * px, (y0 - r.height * (1 - hz)) * px, r.width * px, r.height * (1 - hz) * px);
      ({a, b, m} = film);
    }
    if (st > -1 && stationen.length) {
      const j = Math.floor(st), y = stationen[klemm(j + 1, 0, stationen.length - 1)], x = stationen[klemm(j, 0, stationen.length - 1)];
      // Wegpunkte (ohne Titel) fährt die Kamera in einem Zug durch, an Stationen mit Text hält sie an
      const zug = !y.titel || (j >= 0 && !x.titel), s = zug ? klemm(st - j) : weich(st - j, .12, .88);
      const pa = j < 0 ? pos.clone() : new THREE.Vector3(...x.kamera), ba = j < 0 ? blick.clone() : new THREE.Vector3(...x.blick);
      const pb = new THREE.Vector3(...y.kamera), bb = new THREE.Vector3(...y.blick);
      if (zug && j >= 0 && !y.bogen) {
        const nah = (n, feld, sonst) => stationen[n] ? new THREE.Vector3(...stationen[n][feld]) : sonst;
        kurve(pos, nah(j - 1, 'kamera', pa), pa, pb, nah(j + 2, 'kamera', pb), s);
        kurve(blick, nah(j - 1, 'blick', ba), ba, bb, nah(j + 2, 'blick', bb), s);
      } else {
        // weiter Flug (bogen = Höhe in m): die Kamera dreht sich unterwegs, statt über ihr Ziel zu kippen
        pos.copy(pa).lerp(pb, weich(s));
        pos.y += Math.sin(weich(s) * Math.PI) * (y.bogen ?? (j < 0 ? 4 : 1.2));
        if (y.bogen) {
          const da = ba.clone().sub(pa).normalize(), db = bb.clone().sub(pb).normalize(), r = weich(s, .1, .9);
          const wa = Math.atan2(da.x, da.z), wd = Math.atan2(Math.sin(Math.atan2(db.x, db.z) - wa), Math.cos(Math.atan2(db.x, db.z) - wa));
          const w = wa + wd * r, h = da.y + (db.y - da.y) * r - Math.sin(r * Math.PI) * .45;
          blick.set(pos.x + Math.sin(w), pos.y + h, pos.z + Math.cos(w));
        } else blick.copy(ba).lerp(bb, s);
      }
      a = j < 0 ? (m > .5 ? b : a) : x.licht;         // vom Wetter, das der Film gerade zeigt
      b = y.licht;
      m = s;
    }
    this.licht(a, b, m, stark, sonne);
    this.regen.material.uniforms.zeit.value = zeit;
    this.regen.material.uniforms.mass.value = this.px ?? 1;
    k.position.copy(pos);
    k.lookAt(blick);
    const n0 = k.near * je;
    k.updateMatrixWorld();
    k.projectionMatrix.makePerspective(-mx * n0, (breite - mx) * n0, my * n0, (my - hoehe) * n0, k.near, k.far);
    k.projectionMatrixInverse.copy(k.projectionMatrix).invert();
    return this;
  }
}
