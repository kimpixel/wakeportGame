import * as THREE from 'three';
import {uhr} from './laden.js';

// Gras und Schilf aus pflanzen.bin und pflanzen.webp (tools/website/export_web.gd --wald), jedes Büschel wie im Spiel.
// pflanzen.bin: je Büschel 14 Byte: Fuß x ×32, y ×100, z ×32 (int16), Breite und Höhe ×100 (uint16), Farbe 565 (geteilt durch 1,4),
// Drehung 0..255, Art (0 Gras, 1 Schilf, 2 trockenes Schilf = Kachel im Bild)
function stern(flaechen, kachel) {
  const p = [], uv = [], idx = [];
  for (let k = 0; k < flaechen; k++) {
    const a = k * Math.PI / flaechen, x = Math.cos(a) / 2, z = -Math.sin(a) / 2, n = p.length / 3;
    p.push(-x, 1, -z, x, 0, z, -x, 0, -z, x, 1, z);
    for (const [u, v] of [[0, 1], [1, 0], [0, 0], [1, 1]]) uv.push((kachel + .004 + u * .992) / 3, v);
    idx.push(n, n + 1, n + 2, n + 3, n + 1, n);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(p.map((_, i) => i % 3 === 1 ? 1 : 0), 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  return g.setIndex(idx);
}

// wie grass.gdshader: Fuß dunkler, Spitzen wiegen sich, in der Ferne bleibt es dicht
function halme(m) {
  m.onBeforeCompile = s => {
    s.uniforms.uhr = uhr;
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nuniform float uhr;\nvarying float vHoch;').replace('#include <project_vertex>', `
      vHoch = position.y;
      vec4 mvPosition = instanceMatrix * vec4(transformed, 1.);
      vec2 fuss = instanceMatrix[3].xz;
      float boe = sin(dot(fuss, vec2(.8, .6)) * .15 - uhr * 1.3) * .5 + .5;
      mvPosition.xz += vec2(.8, .6) * position.y * position.y * (.03 + .06 * boe + .025 * sin(uhr * 2.1 + dot(fuss, vec2(12.9, 78.2))));
      mvPosition = modelViewMatrix * mvPosition;
      gl_Position = projectionMatrix * mvPosition;`);
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying float vHoch;').replace('#include <map_fragment>', `
      vec4 blatt = texture2D(map, vMapUv);
      vec2 dx = dFdx(vMapUv) * vec2(768., 256.), dy = dFdy(vMapUv) * vec2(768., 256.);
      diffuseColor.a = blatt.a * (1. + .4 * max(0., .5 * log2(max(dot(dx, dx), dot(dy, dy)))));
      diffuseColor.rgb *= blatt.rgb * mix(.55, 1., vHoch);`)
      .replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\n normal = normalize(vNormal);');
  };
  m.customProgramCacheKey = () => 'halme';
}

const merk = new Map();
export async function pflanzen(url) {
  if (!merk.has(url)) merk.set(url, Promise.all([fetch(url).then(r => r.ok ? r.arrayBuffer() : null), new THREE.TextureLoader().loadAsync(url.replace(/\.bin$/, '.webp'))]).catch(() => [null]));
  const [buf, bild] = await merk.get(url);
  if (!buf) return null;
  bild.colorSpace = THREE.SRGBColorSpace;
  bild.anisotropy = 4;
  const v = new DataView(buf), arten = [[], [], []], gruppe = new THREE.Group();
  for (let a = 0; a < v.byteLength; a += 14) arten[v.getUint8(a + 13)].push(a);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), hoch = new THREE.Vector3(0, 1, 0), c = new THREE.Color(), ort = new THREE.Vector3(), mass = new THREE.Vector3();
  arten.forEach((liste, art) => {
    if (!liste.length) return;
    const stoff = new THREE.MeshLambertMaterial({name: 'Halme', map: bild, side: THREE.DoubleSide, alphaTest: .5, color: new THREE.Color().setScalar(1.4 ** 2.2)});
    halme(stoff);
    const o = new THREE.InstancedMesh(stern(art ? 3 : 2, art), stoff, liste.length);
    liste.forEach((a, k) => {
      const w = v.getUint16(a + 6, true) / 100, f = v.getUint16(a + 10, true);
      ort.set(v.getInt16(a, true) / 32, v.getInt16(a + 2, true) / 100, v.getInt16(a + 4, true) / 32);
      o.setMatrixAt(k, m.compose(ort, q.setFromAxisAngle(hoch, v.getUint8(a + 12) / 256 * Math.PI * 2), mass.set(w, v.getUint16(a + 8, true) / 100, w)));
      o.setColorAt(k, c.setRGB((f >> 11) / 31, (f >> 5 & 63) / 63, (f & 31) / 31, THREE.SRGBColorSpace));
    });
    o.computeBoundingSphere();
    gruppe.add(o);
  });
  return {scene: gruppe};
}
