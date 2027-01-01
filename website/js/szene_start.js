import * as THREE from 'three';
import {modell, json, klemm, weich, strecke, handy, ruhig} from './laden.js';
import {wasser} from './wasser.js';
import {LICHT} from './licht.js';

// Start: ein im Spiel aufgezeichneter Raley. Beim Laden springt der Fahrer ab, danach fährt das Scrollen die Zeit.
const VON = 102, OBEN = 136, BIS = 168;       // Bilder der Aufzeichnung: Anfahrt, höchster Punkt, wieder auf dem Wasser

export class Start {
  constructor() {
    this.szene = new THREE.Scene();
    this.kamera = new THREE.PerspectiveCamera(36, 1, .1, 3000);
    const l = LICHT.hochsommer, s = this.szene;
    this.see = wasser(5000, 1.15);
    const u = this.see.material.uniforms;
    for (const k of ['oben', 'horizont', 'tief', 'hell', 'sonne']) u[k].value.set(l[k]);
    u.richtung.value.set(...l.richtung);
    u.dunst.value = l.dunst;
    s.add(this.see, new THREE.HemisphereLight('#dff2ff', '#1c7f8c', 2.2));
    const sonne = new THREE.DirectionalLight(l.sonne, 3.1);
    sonne.position.set(-3, 7, -4);
    s.add(sonne);
    this.leine = strecke(.011, '#ffd400');
    this.seil = strecke(.02, '#22313a');
    this.wagen = new THREE.Mesh(new THREE.BoxGeometry(.5, .22, .3), new THREE.MeshLambertMaterial({color: '#ff3b1f'}));
    this.bild = VON;
    this.mitte = new THREE.Vector3();
  }

  async lade() {
    await document.fonts.load('900 100px Archivo').catch(() => {});
    const [g, j] = await Promise.all([modell('modelle/raley.glb'), json('modelle/raley.json')]);
    if (!g) return;
    this.f = j.frames;
    this.fps = j.fps;
    const w = g.scene;
    w.traverse(o => { o.frustumCulled = false; if (o.material) { o.material.side = THREE.DoubleSide; if (/eyelash/i.test(o.name)) o.visible = false; } });
    this.brett(w);
    this.mixer = new THREE.AnimationMixer(w);
    this.mixer.clipAction(g.animations[0]).play();
    this.mixer.setTime(VON / this.fps);
    w.updateMatrixWorld(true);
    this.knicke = [];
    for (const name of Object.keys(this.f[0].flex)) {
      const schuh = w.getObjectByName(name);
      if (schuh) this.knick(schuh, name);
    }
    this.szene.add(w, this.leine, this.seil, this.wagen);
    this.gischt();
    this.spur();
    this.beginn = performance.now();
    this.fertig = true;
  }

  // Unterseite des Bretts: eigener Aufdruck statt der Farben aus dem Spiel
  brett(w) {
    const c = document.createElement('canvas');
    c.width = 2048; c.height = 640;
    const g = c.getContext('2d');
    g.fillStyle = '#ffd400'; g.fillRect(0, 0, 2048, 640);
    g.fillStyle = '#ff3b1f'; g.beginPath(); g.moveTo(0, 0); g.lineTo(520, 0); g.lineTo(250, 640); g.lineTo(0, 640); g.fill();
    g.beginPath(); g.moveTo(2048, 0); g.lineTo(1798, 0); g.lineTo(1528, 640); g.lineTo(2048, 640); g.fill();
    g.fillStyle = '#0b1f2a'; g.textAlign = 'center'; g.textBaseline = 'middle';
    g.fontStretch = 'ultra-expanded'; g.font = '900 215px Archivo, sans-serif'; g.letterSpacing = '-8px';
    g.fillText('OPEN', 1024, 225, 1150); g.fillText('WAKE', 1024, 430, 1150);
    const t = new THREE.CanvasTexture(c);
    t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8;
    w.traverse(m => {
      if (!/^Brett_(oben|unten)/.test(m.material?.name)) return;
      const p = m.geometry.attributes.position, n = m.geometry.attributes.normal, uv = [];
      let unten = 0;
      for (let i = 0; i < n.count; i++) unten += n.getY(i);
      m.geometry.computeBoundingBox();
      const b = m.geometry.boundingBox, a = b.min, d = b.getSize(new THREE.Vector3());
      for (let i = 0; i < p.count; i++) uv.push(unten < 0 ? (p.getZ(i) - a.z) / d.z : 1 - (p.getZ(i) - a.z) / d.z, unten < 0 ? 1 - (p.getX(i) - a.x) / d.x : (p.getX(i) - a.x) / d.x);
      m.geometry.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
      m.material = new THREE.MeshStandardMaterial({map: t, roughness: .3, side: THREE.DoubleSide});
    });
  }

  // Bindung knickt mit dem Schienbein, wie boot_flex.gdshaderinc im Spiel
  knick(schuh, name) {
    const u = {punkt: {value: new THREE.Vector3()}, auf: {value: new THREE.Vector3(0, 1, 0)}, dreh: {value: new THREE.Vector4(1, 0, 0, 0)}, hin: {value: new THREE.Matrix4()}, her: {value: new THREE.Matrix4()}};
    this.knicke.push([name, u]);
    schuh.traverse(m => {
      if (!m.isMesh) return;
      u.hin.value.copy(schuh.matrixWorld).invert().multiply(m.matrixWorld);
      u.her.value.copy(u.hin.value).invert();
      m.material = m.material.clone();
      m.material.onBeforeCompile = sh => {
        Object.assign(sh.uniforms, u);
        sh.vertexShader = sh.vertexShader.replace('#include <common>', `#include <common>
          uniform vec3 punkt, auf; uniform vec4 dreh; uniform mat4 hin, her;
          vec3 drehe(vec3 v, float a){ vec3 k = dreh.xyz; return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1. - cos(a)); }`)
          .replace('#include <begin_vertex>', `vec3 q = (hin * vec4(position, 1.)).xyz - punkt;
          vec3 transformed = (her * vec4(punkt + drehe(q, dreh.w * smoothstep(-.05, .06, dot(q, auf))), 1.)).xyz;`);
      };
    });
  }

  // Tropfen beim Absprung und bei der Landung, aus der Zeit gerechnet (läuft beim Scrollen vor und zurück)
  gischt() {
    const n = handy ? 700 : 1500, p = [], v = [], z = [];
    const zufall = (() => { let s = 7; return () => (s = (s * 16807) % 2147483647) / 2147483647; })();
    const nass = this.f.map((f, i) => i).filter(i => i > 90 && this.f[i].rider[1] < .45);
    for (let i = 0; i < n; i++) {
      const wucht = zufall();
      const k = wucht < .32 ? 126 + zufall() * 5 : wucht < .62 ? 171 + zufall() * 6 : nass[Math.floor(zufall() * nass.length)];
      const a = this.f[Math.floor(k)].rider, b = this.f[Math.max(0, Math.floor(k) - 1)].rider;
      const stoss = wucht < .62 ? 1 : .5, w = zufall() * 6.283, r = Math.sqrt(zufall());
      p.push(a[0] + (zufall() - .5) * .7, .02, a[2] + (zufall() - .5) * .7);
      v.push((a[0] - b[0]) * 14 + Math.cos(w) * r * 2 * stoss, (1 + 2.8 * zufall()) * stoss, (a[2] - b[2]) * 14 + Math.sin(w) * r * 2 * stoss);
      z.push(k / this.fps);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
    g.setAttribute('tempo', new THREE.Float32BufferAttribute(v, 3));
    g.setAttribute('start', new THREE.Float32BufferAttribute(z, 1));
    this.tropfen = new THREE.Points(g, new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, uniforms: {zeit: {value: 0}, hoehe: {value: 900}},
      vertexShader: `attribute vec3 tempo; attribute float start; uniform float zeit, hoehe; varying float a;
        void main(){ float t = zeit - start; vec3 p = position + tempo * t * exp(-t * .8); p.y -= 4.9 * t * t;
          a = t < 0. || p.y < -.02 ? 0. : (1. - smoothstep(.3, 1.1, t)) * .75; vec4 q = viewMatrix * vec4(p, 1.);
          gl_PointSize = a > 0. ? (.018 + .05 * t) * hoehe / -q.z : 0.; gl_Position = projectionMatrix * q; }`,
      fragmentShader: `varying float a; void main(){ float d = length(gl_PointCoord - .5); if (a <= 0. || d > .5) discard; gl_FragColor = vec4(1., 1., 1., a * smoothstep(.5, .15, d)); }`,
    }));
    this.tropfen.frustumCulled = false;
    this.szene.add(this.tropfen);
  }

  // Spur des Bretts auf dem Wasser
  spur() {
    const p = [], z = [], q = [], idx = [];
    for (let i = 0; i < this.f.length; i++) {
      const a = this.f[Math.max(0, i - 1)].rider, b = this.f[Math.min(this.f.length - 1, i + 1)].rider, r = this.f[i].rider;
      const d = new THREE.Vector2(b[0] - a[0], b[2] - a[2]).normalize();
      for (const s of [-1, 1]) { p.push(r[0] - d.y * s, .025, r[2] + d.x * s); z.push(r[1] < .4 ? i / this.fps : 99); q.push(s); }
      if (i) { const k = i * 2; idx.push(k - 2, k, k - 1, k - 1, k, k + 1); }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
    g.setAttribute('start', new THREE.Float32BufferAttribute(z, 1));
    g.setAttribute('quer', new THREE.Float32BufferAttribute(q, 1));
    g.setIndex(idx);
    this.schaum = new THREE.Mesh(g, new THREE.ShaderMaterial({
      transparent: true, depthWrite: false, side: THREE.DoubleSide, uniforms: {zeit: {value: 0}},
      vertexShader: `attribute float start, quer; varying float s, x; varying vec2 w; void main(){ s = start; x = quer; w = position.xz; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.); }`,
      fragmentShader: `uniform float zeit; varying float s, x; varying vec2 w;
        float h(vec2 p){ p = fract(p * vec2(.1031, .103)); p += dot(p, p.yx + 33.3); return fract((p.x + p.y) * p.x); }
        float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + 1.), f.x), f.y); }
        void main(){ float t = zeit - s; if (t < 0. || t > 40.) discard; float b = .2 + t * .42; float r = abs(x);
          float a = smoothstep(b, b - .18, r) * (.35 + .65 * smoothstep(b - .45, b - .1, r)) * exp(-t * 1.1) * smoothstep(.25, .75, n(w * 9.) * .6 + n(w * 23.) * .4 + .18);
          gl_FragColor = vec4(1., 1., 1., a * .8); }`,
    }));
    this.szene.add(this.schaum);
  }

  // p = 0..1 über die Höhe des Abschnitts, zeit in s
  zeichne(p, zeit, breite, hoehe) {
    const hoch = breite < hoehe;
    let bild = OBEN + weich(p, 0, 1) * (BIS - OBEN);
    if (this.fertig && !ruhig) bild = Math.min(bild, VON + (performance.now() - this.beginn) / 1000 * 22) ;
    if (!this.fertig) bild = VON;
    this.see.material.uniforms.zeit.value = zeit;
    const k = this.kamera;
    if (this.f) {
      const i = Math.floor(bild), t = bild - i, a = this.f[i], b = this.f[Math.min(i + 1, this.f.length - 1)];
      const pkt = (n, z) => z.set(a[n][0] + (b[n][0] - a[n][0]) * t, a[n][1] + (b[n][1] - a[n][1]) * t, a[n][2] + (b[n][2] - a[n][2]) * t);
      this.mixer.setTime(bild / this.fps);
      const griff = pkt('handle', new THREE.Vector3()), wagen = pkt('carrier', new THREE.Vector3());
      pkt('rider', this.mitte);
      this.leine.setze(griff, wagen);
      this.wagen.position.copy(wagen);
      this.seil.setze(new THREE.Vector3(wagen.x + 85, wagen.y + .15, wagen.z - 50), new THREE.Vector3(wagen.x - 85, wagen.y + .15, wagen.z + 50));
      this.wagen.rotation.y = Math.atan2(50, 85);
      for (const [name, u] of this.knicke) {
        const x = a.flex[name], y = b.flex[name];
        const m = x.map((v, n) => v + (y[n] - v) * t);
        u.punkt.value.set(m[0], m[1], m[2]); u.auf.value.set(m[3], m[4], m[5]); u.dreh.value.set(m[6], m[7], m[8], m[9]);
      }
      this.tropfen.material.uniforms.zeit.value = this.schaum.material.uniforms.zeit.value = bild / this.fps;
      this.tropfen.material.uniforms.hoehe.value = hoehe / (2 * Math.tan(k.fov * Math.PI / 360));
    } else this.mitte.set(2, 1, 0);
    // Blick quer zur Leine von der freien Seite; beim Scrollen wandert die Kamera nach vorne
    const w = -1.45 - weich(p) * .35, r = hoch ? 9.6 : 7.6;
    const auge = this.mitte;
    k.position.set(auge.x + Math.sin(w) * r, 1.15 + .25 * weich(p), auge.z + Math.cos(w) * r);
    k.lookAt(auge.x, hoch ? 1.75 : 1.95, auge.z);
    k.aspect = breite / hoehe;
    k.updateProjectionMatrix();
    k.updateMatrixWorld();
    // Lage des Horizonts im Bild (für Himmel und Schriftzug)
    const v = new THREE.Vector3(0, 0, -1).applyQuaternion(k.quaternion);
    const h = v.y / Math.hypot(v.x, v.z);
    this.horizont = klemm(.5 + h / (2 * Math.tan(k.fov * Math.PI / 360)), 0, 1);
    return this;
  }
}
