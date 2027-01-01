import * as THREE from 'three';
import {modell, weich, klemm} from './laden.js';
import {wasser} from './wasser.js';
import {LICHT} from './licht.js';

// Feature-Setups eines Parks unter dem Seil: das alte versinkt im See, das nächste taucht auf
export class Setups {
  constructor(park, ordner) {
    this.liste = park.setups ?? [];
    this.ordner = ordner;
    this.anlage = park.modell?.anlage;
    this.flug = park.setup_flug ?? {von: [-42, 32, 8], bis: [-52, 38, -12], blick: [17, -4, -78]};
    // Handy: längs über beide Bahnen, damit sie in den Streifen zwischen Video und Text passen
    this.flugHoch = park.setup_flug_hoch ?? {von: [10, 34, 60], bis: [24, 38, 34], blick: [17, 0, -112]};
    this.gruppen = [];
    const l = LICHT.hochsommer, s = this.szene = new THREE.Scene();
    this.kamera = new THREE.PerspectiveCamera(42, 1, .5, 3000);
    this.see = wasser(4000, .7);
    const u = this.see.material.uniforms;
    for (const k of ['oben', 'horizont', 'tief', 'hell', 'sonne']) u[k].value.set(l[k]);
    u.richtung.value.set(...l.richtung);
    u.dunst.value = l.dunst;
    const sonne = new THREE.DirectionalLight(l.sonne, 2.6);
    sonne.position.set(-4, 7, 3);
    s.add(this.see, sonne, new THREE.HemisphereLight('#dff2ff', '#2a7f8c', 1.9));
  }

  lade() {
    return this.laedt ??= Promise.all([
      this.anlage && modell(this.ordner + this.anlage).then(m => m && this.szene.add(m.scene.clone())),
      ...this.liste.map(async (x, i) => {
        const m = await modell(`${this.ordner}setups/${x.id}.glb`);
        if (!m) return;
        const g = this.gruppen[i] = m.scene.clone();
        g.visible = false;
        this.szene.add(g);
      }),
    ]);
  }

  // Wechsel von Setup a nach b, t = 0..1
  zeichne(a, b, t, zeit, breite, hoehe) {
    const k = this.kamera, hoch = breite < hoehe, n = Math.max(1, this.liste.length - 1);
    this.gruppen.forEach((g, j) => {
      const da = a === b ? +(j === b) : j === a ? 1 - weich(t, 0, .5) : j === b ? weich(t, .5, 1) : 0;
      g.visible = da > 0;
      g.position.y = -4.2 * (1 - da);
    });
    this.see.material.uniforms.zeit.value = zeit;
    const p = klemm((a + (b - a) * weich(t)) / n), f = hoch ? this.flugHoch : this.flug;
    k.position.set(...f.von).lerp(new THREE.Vector3(...f.bis), p);
    k.lookAt(...f.blick);
    k.fov = hoch ? 50 : 42;
    k.aspect = breite / hoehe;
    // am Rechner steht das Video rechts, das Modell rückt nach links; am Handy etwas nach unten, oben läuft das Video
    k.setViewOffset(breite, hoehe, hoch ? 0 : breite * .2, hoch ? -hoehe * .045 : 0, breite, hoehe);
    k.updateMatrixWorld();
    return this;
  }
}
