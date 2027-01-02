import * as THREE from 'three';
import {GLTFLoader} from '../vendor/three/loaders/GLTFLoader.js';
import {MeshoptDecoder} from '../vendor/three/libs/meshopt_decoder.module.js';

const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);
const merk = new Map();

// 3D-Modell laden (jede Datei nur einmal); fehlt sie, geht es ohne weiter
export function modell(url, frei) {
  if (url.endsWith('pflanzen.bin')) return import('./pflanzen.js').then(p => p.pflanzen(url));
  if (url.endsWith('.bin')) return import('./wald.js').then(w => w.wald(url, frei));
  if (!merk.has(url)) merk.set(url, loader.loadAsync(url).catch(e => { console.warn('Modell fehlt:', url, e.message); return null; }));
  return merk.get(url);
}
export const json = url => fetch(url).then(r => { if (!r.ok) throw new Error(url + ' ' + r.status); return r.json(); });
// Material kopieren samt eigenem Shader-Zusatz (three lässt ihn bei clone() weg)
export const kopie = m => { const k = m.clone(); k.onBeforeCompile = m.onBeforeCompile; k.customProgramCacheKey = m.customProgramCacheKey; return k; };
export const uhr = {value: 0};      // Sekunden für alles, was sich im Wind bewegt (Gras, Fahnen)
export const klemm = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const weich = (x, a = 0, b = 1) => { const t = klemm((x - a) / (b - a)); return t * t * (3 - 2 * t); };
export const handy = matchMedia('(max-width: 800px), (pointer: coarse)').matches;
export const ruhig = matchMedia('(prefers-reduced-motion: reduce)').matches;

// Zylinder von a nach b (Seile, Leine)
export function strecke(dick, farbe) {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(dick, dick, 1, 6), new THREE.MeshBasicMaterial({color: farbe}));
  const d = new THREE.Vector3(), hoch = new THREE.Vector3(0, 1, 0);
  m.frustumCulled = false;
  m.setze = (a, b) => { d.subVectors(b, a); m.scale.set(1, d.length(), 1); m.position.addVectors(a, b).multiplyScalar(.5); m.quaternion.setFromUnitVectors(hoch, d.normalize()); return m; };
  return m;
}
