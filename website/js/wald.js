import * as THREE from 'three';
import {handy, modell} from './laden.js';

// Wald aus wald.bin und kronen.glb (tools/website/export_web.gd --wald): dieselben Bäume und Kronen wie im Spiel.
// wald.bin: Zahl der Kronenarten, je Art Mitte, Radius, halbe Höhe der Hülle ×1000 (int16); danach je Baum 14 Byte:
// Krone x ×32, y ×100, z ×32 (int16), Radius und Höhe ×100 (uint16), Farbe 565, Drehung 0..255, Art
// kronen.glb: je Art K0_nah, K0_fern, K0_weit, Flächen Laub_huelle (dunkler Kern) und Laub_karten/Nadel_… (Blattkarten)
// Drei Stufen wie im Spiel: bis NAH m um Fahrspur und Kamerapunkte volle Kronen, bis `nah` K0_fern, dahinter K0_weit; am Handy eine Stufe
// gröber. Fehlt kronen.glb (andere Parks), stehen einfache Klumpen da
const NAH = 48;
const KACHEL = 250;

function klumpen() {
  const g = new THREE.IcosahedronGeometry(1, 0), p = g.attributes.position, c = [];
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i), r = 1 + .16 * Math.sin(x * 5.1 + z * 3.3) * Math.cos(y * 4.7 + x * 2.1), l = .75 + .25 * y + .08 * Math.sin(i * 7.7);
    p.setXYZ(i, x * r, y * r, z * r);
    c.push(l, l, l);
  }
  g.setAttribute('color', new THREE.Float32BufferAttribute(c, 3));
  g.computeVertexNormals();
  return g;
}

// Blattbild wie foliage.gdshader: Alpha-Schnitt, der auch in der Ferne dicht bleibt; Normalen zeigen immer vom Kronenkern weg
function laub(m, karten) {
  m.onBeforeCompile = s => {
    s.fragmentShader = s.fragmentShader.replace('#include <map_fragment>', `
      vec4 blatt = texture2D(map, vMapUv);
      vec2 dx = dFdx(vMapUv) * 512., dy = dFdy(vMapUv) * 512.;
      diffuseColor.a = blatt.a * (1. + .3 * max(0., .5 * log2(max(dot(dx, dx), dot(dy, dy)))));
      ${karten ? `diffuseColor.a *= smoothstep(.1, .36, abs(dot(normalize(cross(dFdx(vViewPosition), dFdy(vViewPosition))), normalize(vViewPosition))));
      diffuseColor.rgb *= blatt.rgb * (.35 + blatt.g * 1.75);` : `diffuseColor.rgb *= mix(.3, 1.6 * blatt.g, blatt.a) * (gl_FrontFacing ? 1. : .6);`}`)
      .replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\n normal = normalize(vNormal);');
  };
  m.customProgramCacheKey = () => karten ? 'karten' : 'huelle';
}

const merk = new Map();
// Kronen, die einer Kamera der Seite im Weg stehen, bleiben weg (frei = [[x, z], …])
export async function wald(url, frei = [], nah = 170) {
  if (!merk.has(url)) merk.set(url, fetch(url).then(r => r.ok ? r.arrayBuffer() : null));
  const [buf, glb] = await Promise.all([merk.get(url), modell(url.replace(/[^/]*$/, 'kronen.glb'))]);
  if (!buf) return null;
  const v = new DataView(buf), arten = v.getUint16(0, true), ab = 2 + arten * 6, n = (v.byteLength - ab) / 14, gruppe = new THREE.Group();
  const topf = {}, stoffe = {};
  for (let i = 0; i < n; i++) {
    const a = ab + i * 14, x = v.getInt16(a, true) / 32, z = v.getInt16(a + 4, true) / 32, r = v.getUint16(a + 6, true) / 100;
    const weg = Math.min(...frei.map(f => Math.hypot(f[0] - x, f[1] - z)));
    if (weg < r + .8) continue;
    const stufe = !glb ? '' : handy ? (weg < NAH ? 'fern' : 'weit') : weg < NAH || Math.hypot(Math.max(0, Math.abs(x) - 15), Math.max(0, Math.abs(z + 45) - 45)) < NAH ? 'nah' : Math.hypot(x, z + 100) < nah ? 'fern' : 'weit';
    const kachel = `|${Math.floor(x / KACHEL)}|${Math.floor(z / KACHEL)}`;      // in Kacheln: was hinter der Kamera liegt, kostet nichts
    (topf[(stufe ? `K${v.getUint8(a + 13)}_${stufe}` : 'klumpen') + (stufe === 'nah' ? '' : kachel)] ??= []).push(a);
    if (stufe === 'nah' || (handy && stufe === 'fern')) (topf.stamm ??= []).push(a);
  }
  const eins = new THREE.Matrix4(), m = new THREE.Matrix4(), q = new THREE.Quaternion(), hoch = new THREE.Vector3(0, 1, 0), c = new THREE.Color(), ort = new THREE.Vector3(), mass = new THREE.Vector3();
  for (const [fach, liste] of Object.entries(topf)) {
    const name = fach.split('|')[0];
    const netze = [];
    if (name === 'klumpen') netze.push([klumpen(), new THREE.MeshLambertMaterial({name: 'Klumpen', vertexColors: true, flatShading: true}), eins]);
    else if (name === 'stamm') netze.push([new THREE.CylinderGeometry(.14, .24, 14, 6, 1, true).translate(0, -7, 0), new THREE.MeshLambertMaterial({name: 'Stamm', color: '#4a4136'}), eins]);
    else glb.scene.getObjectByName(name)?.traverse(o => {
      if (!o.isMesh) return;
      const karten = o.material.name.includes('karten');
      // Farbe je Punkt ist im Export durch 1,6 geteilt (Platz über 1); Nadeln heller wie im Spiel
      const s = stoffe[o.uuid] ??= new THREE.MeshLambertMaterial({name: o.material.name, map: o.material.map, vertexColors: true, side: THREE.DoubleSide, alphaTest: .5, color: new THREE.Color().setScalar(1.6 * (o.material.name.startsWith('Nadel') ? 1.9 : 1))});
      laub(s, karten);
      o.updateWorldMatrix(true, false);      // gepackte Netze: der Maßstab steckt im Knoten
      netze.push([o.geometry, s, o.matrixWorld]);
    });
    for (const [g, s, lage] of netze) {
      const o = new THREE.InstancedMesh(g, s, liste.length);
      liste.forEach((a, k) => {
        const art = 2 + v.getUint8(a + 13) * 6, r = v.getUint16(a + 6, true) / 100, h = v.getUint16(a + 8, true) / 100, f = v.getUint16(a + 10, true);
        ort.set(v.getInt16(a, true) / 32, v.getInt16(a + 2, true) / 100, v.getInt16(a + 4, true) / 32);
        if (name === 'stamm') mass.set(1, 0, 1).multiplyScalar(Math.min(1, Math.max(.2, r / 3))).setY(1);
        else if (name === 'klumpen') {      // Hülle etwas nach unten verlängert: Stämme gibt es dort nicht
          const kh = v.getInt16(art + 4, true) / 1000 * h * 1.25;
          ort.y += v.getInt16(art, true) / 1000 * h - kh * .2;
          mass.set(1, 0, 1).multiplyScalar(v.getInt16(art + 2, true) / 1000 * r * 1.1).setY(kh * 1.05);
        } else mass.set(r, h, r);
        o.setMatrixAt(k, m.compose(ort, q.setFromAxisAngle(hoch, v.getUint8(a + 12) / 256 * Math.PI * 2), mass).multiply(lage));
        if (name !== 'stamm') o.setColorAt(k, c.setRGB((f >> 11) / 31, (f >> 5 & 63) / 63, (f & 31) / 31, THREE.SRGBColorSpace));
      });
      o.computeBoundingSphere();
      gruppe.add(o);
    }
  }
  return {scene: gruppe};
}
