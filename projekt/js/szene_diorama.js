import * as THREE from 'three';
import {modell, weich, klemm, kopie} from './laden.js';

// Parks als Modellplatten: erst in Schichten zerlegt, dann der Reihe nach alle Parks im Bau, zuletzt eine leere Platte
const B = 230, T = 300, ABSTAND = 560;

export class Diorama {
  constructor(parks) {
    this.szene = new THREE.Scene();
    this.szene.background = new THREE.Color('#1b7fd0');
    this.kamera = new THREE.PerspectiveCamera(30, 1, 5, 5000);
    const sonne = new THREE.DirectionalLight('#fff3da', 3.2);
    sonne.position.set(-300, 500, 250);
    this.szene.add(new THREE.HemisphereLight('#e8f6ff', '#3c7f98', 2.4), sonne);
    this.parks = parks;                 // [{id, daten, ordner}], der erste wird zerlegt
    this.platten = parks.length + 1;
    this.marken = [];
  }

  // Platte mit Wasser; alles darauf wird an ihrem Rand abgeschnitten
  platte(i, farbe = '#0e6f80') {
    const g = new THREE.Group();
    g.position.x = i * ABSTAND;
    const k = new THREE.Mesh(new THREE.BoxGeometry(B, 14, T), new THREE.MeshLambertMaterial({color: farbe}));
    k.position.y = -7.3;
    g.add(k);
    this.szene.add(g);
    const x = i * ABSTAND, e = (nx, nz, d) => new THREE.Plane(new THREE.Vector3(nx, 0, nz), d);
    g.schnitt = [e(1, 0, B / 2 - x), e(-1, 0, B / 2 + x), e(0, 1, T / 2), e(0, -1, T / 2)];
    return g;
  }

  async schicht(platte, url, mitte, dick) {
    const m = await modell(url);
    if (!m) return null;
    const o = m.scene.clone(), h = new THREE.Group();
    o.position.set(-mitte[0], 0, -mitte[1]);
    o.traverse(n => {
      if (!n.isMesh) return;
      if (/^(wasserpark|Boje_)/.test(n.material.name)) n.visible = false;      // liegen auf dem Badesee neben der Platte
      n.material = kopie(n.material);
      n.material.clippingPlanes = platte.schnitt;
      if (dick) n.material.side = THREE.DoubleSide;
    });
    h.add(o);
    platte.add(h);
    return h;
  }

  lade() { return this.laedt ??= this.baue(); }

  async baue() {
    const erst = this.parks[0], p0 = this.platte(0), mitte = erst.daten.mitte ?? [16, -112];
    const lade = k => erst.daten.modell[k] ? this.schicht(p0, erst.ordner + erst.daten.modell[k], mitte, k === 'gelaende') : null;
    const [gelaende, wald, anlage, features, strand] = await Promise.all(['gelaende', 'wald', 'anlage', 'features', 'strand'].map(lade));
    this.schichten = [[gelaende, wald], [anlage], [features], [strand]].map(x => x.filter(Boolean));
    // Schildchen: Gelände und Seil daneben, Features und Strand mittig über ihrer Schicht
    this.anker = [[-B / 2, 0, 60], [0, 12, -100], [0, 26, -10], [5, 24, 135]].map(a => new THREE.Vector3(...a));

    await Promise.all(this.parks.slice(1).map(async (park, i) => {
      const p = this.platte(i + 1), masten = (park.daten.seile ?? []).flatMap(s => s.masten);
      const m = park.daten.mitte ?? (masten.length ? ['0', '1'].map(k => (Math.min(...masten.map(v => v[k])) + Math.max(...masten.map(v => v[k]))) / 2) : [0, 0]);
      if (park.daten.modell?.gelaende) await this.schicht(p, park.ordner + park.daten.modell.gelaende, m, true);
      if (park.daten.modell?.anlage) await this.schicht(p, park.ordner + park.daten.modell.anlage, m);
      else for (const s of park.daten.seile ?? []) this.anlage(p, s, m);
    }));

    const leer = this.platte(this.platten - 1, '#2596a6');
    const rand = new THREE.LineSegments(new THREE.EdgesGeometry(new THREE.BoxGeometry(B, 90, T)), new THREE.LineDashedMaterial({color: '#ffd400', dashSize: 9, gapSize: 7}));
    rand.position.y = 45;
    rand.computeLineDistances();
    leer.add(rand);
    this.anlage(leer, {masten: [[0, 125], [0, -125]]}, [0, 0], '#ffd400');
    const t = await modell('modelle/features.glb');
    this.teile = [];
    if (t) {
      const wo = {kicker_l: [-30, 60], transition_rail: [34, 34], a_frame: [-34, -8], pool: [36, -56], port_plaza: [-32, -80], pipe_long: [28, 92]};
      for (const [name, [x, z]] of Object.entries(wo)) {
        const o = t.scene.getObjectByName(name)?.clone();
        if (!o) continue;
        const h = new THREE.Group();
        h.add(o);
        h.scale.setScalar(3.4);
        h.position.set(x, 0, z);
        leer.add(h);
        this.teile.push(h);
      }
    }
    this.fertig = true;
  }

  // Masten und Seil aus der Liste in park.json (zwei Masten oder Rundanlage)
  anlage(platte, s, m, farbe = '#ff3b1f') {
    const mat = new THREE.MeshLambertMaterial({color: farbe}), H = 13;
    const v = s.masten.map(([x, z]) => new THREE.Vector3(x - m[0], 0, z - m[1]));
    for (const p of v) {
      const o = new THREE.Mesh(new THREE.CylinderGeometry(.8, 1.2, H, 8), mat);
      o.position.copy(p).setY(H / 2);
      platte.add(o);
    }
    v.forEach((p, i) => {
      if (i === v.length - 1 && !s.rund) return;
      const q = v[(i + 1) % v.length], d = new THREE.Vector3().subVectors(q, p);
      const o = new THREE.Mesh(new THREE.CylinderGeometry(.45, .45, d.length(), 6), mat);
      o.position.addVectors(p, q).multiplyScalar(.5).setY(H);
      o.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.normalize());
      platte.add(o);
    });
  }

  // p = 0..1; erste Hälfte zerlegen und wieder zusammensetzen, dann von Platte zu Platte
  zeichne(p, zeit, breite, hoehe) {
    const weg = this.platten - 1, hoch = breite < hoehe;
    const auf = weich(p, .03, .2) * (1 - weich(p, .4, .5));
    const x = klemm((p - .46) / .4) * weg, i = Math.min(Math.floor(x), weg), lage = i + weich(x - i, .2, .8);
    this.platteJetzt = p < .46 ? 0 : Math.round(lage);
    this.zerlegt = auf;
    const hub = [0, 78, 126, 178];
    this.schichten?.forEach((s, k) => s.forEach(o => { o.position.y = hub[k] * auf * (hoch ? 1.1 : 1); }));
    const f = klemm((p - .8) / .14);
    this.teile?.forEach((o, k) => { const t = klemm(f * 2.2 - k * .24); o.visible = t > 0; o.position.y = 120 * (1 - t) ** 2; o.rotation.y = (1 - t) * 2; });
    const k = this.kamera, r = hoch ? 1150 : 760, w = .72 + Math.sin(p * 5) * .22;
    const mx = lage * ABSTAND, my = 60 * auf;
    k.position.set(mx + Math.sin(w) * r, 380 + my * .4, Math.cos(w) * r);
    k.lookAt(mx, my, 0);
    k.aspect = breite / hoehe;
    // Platte rechts neben den Text schieben (hochkant darüber)
    const v = hoch ? [0, .13] : [-.17, .02];
    k.setViewOffset(breite, hoehe, breite * v[0], hoehe * v[1], breite, hoehe);
    k.updateMatrixWorld();
    if (this.anker && this.schichten) this.marken = this.anker.map((a, n) => {
      const q = a.clone(); q.y += hub[n] * auf * (hoch ? 1.1 : 1);
      q.project(k);
      return [(q.x + 1) / 2 * breite, (1 - q.y) / 2 * hoehe, this.schichten[n].length ? weich(auf, .5, .95) : 0, n > 1];
    });
    return this;
  }
}
