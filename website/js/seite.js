import * as THREE from 'three';
import {json, klemm, weich, ruhig, handy} from './laden.js';
import {EN, TEXT} from './texte.js';
import {LICHT} from './licht.js';
import {Start} from './szene_start.js';
import {See} from './szene_see.js';
import {Setups} from './szene_setups.js';
import {Diorama} from './szene_diorama.js';

const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const el = (tag, attr = {}, ...kinder) => { const e = Object.assign(document.createElement(tag), attr); e.append(...kinder); return e; };
const REPO = 'https://github.com/kimpixel/wakeportGame';
const suche = new URLSearchParams(location.search);

// ---------------------------------------------------------------- Parks laden (parks/index.json, parks/ID/park.json)
const liste = await json('parks/index.json');
const parks = (await Promise.all(liste.parks.map(id => json(`parks/${id}/park.json`).then(daten => ({id, daten, ordner: `parks/${id}/`})).catch(e => (console.warn('Park fehlt:', id, e.message), null))))).filter(Boolean);
const wahl = parks.find(p => p.id === suche.get('park') && p.daten.szenarien?.length) ?? parks.find(p => p.daten.szenarien?.length) ?? parks[0];
const park = wahl.daten;
const film = v => `${wahl.ordner}video/${v}`;

// ---------------------------------------------------------------- Sprache
const DE = Object.fromEntries($$('[data-t]').map(e => [e.dataset.t, e.innerHTML]));
const DE_ALT = Object.fromEntries($$('[data-t-alt]').map(e => [e.dataset.tAlt, e.alt]));
let sprache = suche.get('lang') ?? merke('sprache') ?? (navigator.language.startsWith('de') ? 'de' : 'en');
if (sprache !== 'en') sprache = 'de';
function merke(k, v) { try { if (v !== undefined) localStorage.setItem(k, v); return localStorage.getItem(k); } catch { return null; } }
const t = x => typeof x === 'string' ? x : x?.[sprache] ?? x?.de ?? '';
const name = x => sprache === 'en' && x.name_en ? x.name_en : x.name;

function issue([titel, text]) { return `${REPO}/issues/new?title=${encodeURIComponent(titel)}&body=${encodeURIComponent(text)}`; }

// ---------------------------------------------------------------- Videos: erst laden, wenn sie gleich zu sehen sind; laufen nur im Bild
const sicht = new IntersectionObserver(es => es.forEach(e => {
  const v = e.target;
  if (!e.isIntersecting) return v.pause();
  if (!v.src) v.src = v.dataset.src;
  if (!ruhig) v.play().catch(() => {});
}), {rootMargin: '10% 25%'});
function video(id, beobachtet = true) {
  const v = el('video', {muted: true, loop: true, playsInline: true, preload: 'none', poster: film(id + '.jpg')});
  v.setAttribute('muted', '');
  v.dataset.src = film(id + '.mp4');
  v.tabIndex = -1;
  if (ruhig) v.controls = true;
  if (beobachtet) sicht.observe(v);
  return v;
}

// ---------------------------------------------------------------- Abschnitte aus den Park-Daten
const szenarien = park.szenarien ?? [], stationen = park.strand ?? [], videos = park.strand_videos ?? [], versteckt = park.versteckt ?? [];
// Tricks mit "fenster": groß vor der 3D-Szene, die ihre Kamerafahrt mitmacht; die übrigen laufen im Band darunter
const fenster = (park.tricks ?? []).filter(x => x.fenster), tricks = (park.tricks ?? []).filter(x => !x.fenster);
const setupListe = park.setups ?? [], filme = new Set(park.filme ?? []);
const weg = (id, da) => { if (!da) $(id).hidden = true; };
weg('#trickfenster', fenster.length); weg('#tricks', tricks.length);
if (fenster.length) $('#tricks h2').hidden = true; weg('#setups', setupListe.length);
// Plätze für Videos, die es im Park schon gibt (park.json „filme“); fehlende bleiben unsichtbar
for (const e of $$('section:not([hidden]) [data-film]')) if (filme.has(e.dataset.film)) e.append(video(e.dataset.film)); else e.remove();
 weg('#szenarien', szenarien.length); weg('#strand', stationen.length); weg('#strandvideos', videos.length); weg('#versteckt', versteckt.length);
for (const a of $$('header a[href^="#"]')) if (a.hash.length > 1 && $(a.hash)?.hidden) a.style.display = 'none';
$('#editorlink').search = location.search;          // Park und Sprache mitnehmen
if (park.spielen) $$('[data-spielen]').forEach(a => { a.href = park.spielen; });

const trickEl = tricks.map(x => { const e = {x, h: el('h3'), p: el('p')}; $('#trickband').append(el('article', {className: 'trick'}, el('div', {className: 'film'}, video(x.video)), e.h, e.p)); return e; });
const stEl = stationen.map(x => { const e = {x, h: el('h3'), p: el('p')}; e.a = el('article', {className: x.titel ? 'station' : 'station weiter'}, ...(x.titel ? [el('div', {}, e.h, e.p)] : [])); $('#stationen').append(e.a); return e; });
const svEl = videos.map(x => { const e = {x, c: el('figcaption')}; e.f = el('figure', {}, el('div', {className: 'film'}, video(x.video)), e.c); $('#strandgitter').append(e.f); return e; });

const imBau = parks.filter(p => p !== wahl);
const dioEl = [];
[...['bau'], ...imBau, 'leer'].forEach(p => {
  const e = {p, h: el('h2'), t: el('p'), d: el('div')};
  e.d.append(e.h, e.t);
  if (p === 'leer') { e.k = el('a', {className: 'knopf', target: '_blank', rel: 'noopener'}); e.d.append(e.k); }
  $('#diotext').append(e.d);
  dioEl.push(e);
});
// Wer mitbaut und Spenden annimmt (entwickler.json, trägt jeder selbst ein)
const spendenEl = (await json('entwickler.json').catch(() => ({leute: []}))).leute.filter(x => /^https:\/\//.test(x.spende)).map(x => {
  const e = {x, p: el('span'), a: el('a', {className: 'knopf dunkel', href: x.spende, target: '_blank', rel: 'noopener'})};
  $('#spendenliste').append(el('li', {}, el('b', {textContent: x.name}), e.p, e.a));
  return e;
});
$('#spenden').hidden = !spendenEl.length;
const dioMarken = TEXT.de.schichten.map(() => { const s = el('span'); $('#diomarken').append(s); return s; });

function beschrifte() {
  const T = TEXT[sprache];
  document.documentElement.lang = sprache;
  $$('[data-t]').forEach(e => { e.innerHTML = (sprache === 'en' ? EN[e.dataset.t] : null) ?? DE[e.dataset.t]; });
  $$('[data-t-alt]').forEach(e => { e.alt = (sprache === 'en' ? EN[e.dataset.tAlt] : null) ?? DE_ALT[e.dataset.tAlt]; });
  $('.sprache').lang = sprache === 'de' ? 'en' : 'de';
  $('.sprache').setAttribute('aria-label', sprache === 'de' ? 'Switch to English' : 'Auf Deutsch umschalten');
  for (const {x, h, p} of trickEl) { h.textContent = name(x); p.textContent = t(x.text); }
  for (const {x, h, p} of stEl) { h.textContent = t(x.titel); p.textContent = t(x.text); }
  for (const {x, c} of svEl) c.textContent = t(x.text);
  dioEl.forEach((e, i) => {
    const [h, p] = T.dio[i === 0 ? 0 : e.p === 'leer' ? 2 : 1], d = e.p.daten;
    const fuell = s => d ? s.replace('{name}', d.name).replace('{ort}', t(d.ort)) : s;
    e.h.textContent = fuell(h);
    e.t.textContent = d?.text ? t(d.text) : fuell(p);
    if (e.k) { e.k.textContent = T.dio_knopf; e.k.href = issue(T.issue_park); }
  });
  dioMarken.forEach((s, i) => s.replaceChildren(T.schichten[i], el('small', {textContent: T.schicht_text[i]})));
  for (const {x, p, a} of spendenEl) { p.textContent = t(x.was); a.textContent = T.spende.replace('{name}', x.name); }
  $('#mitmachen').href = issue(T.issue_mit);
  $('#nadel').href = issue(T.issue_park);
  bemale();
  $('#quellen').textContent = parks.map(p => t(p.daten.quellen)).filter(Boolean).join('. ') + '.';
  Object.values(schauen).forEach(s => s.beschrifte());
}
$('.sprache').onclick = () => { sprache = sprache === 'de' ? 'en' : 'de'; merke('sprache', sprache); beschrifte(); plane(); };

// ---------------------------------------------------------------- Schau: großes Video vor der 3D-Szene (Tricks, Setups, Szenarien, versteckte)
// Ein Film oder mehrere hintereinander laufen als Schleife, Name, Text und die Leiste unten folgen ihnen. Scrollen spult nicht, ein Klick
// auf die Leiste springt dorthin, ein Klick aufs Video hält an. Mehrere Stücke können in einem Film stecken:
// stuecke = [{video, ab = Sekunde, ab der er dieses Stück zeigt, name(), art(), text(), licht}]
function schau(id, stuecke) {
  const wurzel = $(id), q = s => wurzel.querySelector(s), feld = q('.sz-video');
  if (!stuecke.length) return null;
  const filme = [...new Set(stuecke.map(s => s.video))], ort = stuecke.map(s => ({v: filme.indexOf(s.video), ab: s.ab ?? 0}));
  const videos = filme.map(f => { const v = video(f, false); v.loop = filme.length === 1; v.removeAttribute('poster'); feld.append(v); return v; });
  const knopf = stuecke.map((s, i) => {
    const b = el('button', {type: 'button'}), l = LICHT[s.licht] ?? LICHT.hochsommer;
    b.style.setProperty('--a', l.oben); b.style.setProperty('--b', l.horizont);
    b.onclick = () => springe(ort[i].v, ort[i].ab);
    q('.sz-liste').append(el('li', {}, b));
    return b;
  });
  let film = 0, jetzt = -1, sichtbar = false, halt = false, sprung = 0;
  function lade(n) { const v = videos[n]; if (v && !v.src) { v.preload = 'auto'; v.src = v.dataset.src; v.poster = v.dataset.src.replace('.mp4', '.jpg'); } }
  // Der Browser kann den Start ablehnen oder abbrechen (Video noch nicht da, Tab im Hintergrund): dann später noch einmal
  function spiele() { const v = videos[film]; if (v.paused && !v.ended && sichtbar && !halt && !ruhig) v.play().catch(() => {}); }
  function springe(n, sek) {
    const nr = ++sprung, v = videos[n];           // lädt der Film noch, gilt nur der letzte Klick
    halt = false;
    lade(n);
    const los = () => { if (nr !== sprung) return; v.currentTime = sek; zeige(n); };
    if (v.readyState) los(); else v.addEventListener('loadedmetadata', los, {once: true});
  }
  function zeige(n) {
    film = n;
    lade(n);
    videos.forEach((v, k) => { v.classList.toggle('an', k === n); if (k !== n) { v.pause(); if (v.currentTime) v.currentTime = 0; } });      // zurückgespult: beim nächsten Mal ohne altes Bild
    spiele();
    folge();
  }
  // Welches Stück zeigt der Film gerade? Der nächste Film lädt schon, damit der Schnitt ohne Pause sitzt
  function folge() {
    const v = videos[film], s = v.currentTime, i = ort.findLastIndex(o => o.v === film && o.ab <= s + .05);
    if (i < 0) return;
    waehle(i);
    const n = ort[i + 1], ende = n?.v === film ? n.ab : v.duration;
    knopf[i].style.setProperty('--p', ende > ort[i].ab ? klemm((s - ort[i].ab) / (ende - ort[i].ab)) : 0);
    if (v.duration - s < 12) lade((film + 1) % filme.length);
  }
  function waehle(i) {
    if (i === jetzt) return;
    jetzt = i;
    const s = stuecke[i], art = s.art?.() ?? '';
    q('h3').textContent = s.name();
    q('.wann').textContent = art;
    q('.wann').hidden = !art;
    q('.was').textContent = s.text();
    knopf.forEach((b, n) => n === i ? b.setAttribute('aria-current', 'true') : b.removeAttribute('aria-current'));
  }
  videos.forEach((v, n) => {
    v.addEventListener('timeupdate', () => { if (n === film) folge(); });
    v.addEventListener('canplay', () => { if (n === film) spiele(); });
    v.addEventListener('seeked', () => { if (n === film) spiele(); });
    v.addEventListener('ended', () => { if (n === film) springe((n + 1) % videos.length, 0); });
    if (!ruhig) v.addEventListener('click', () => { halt = !v.paused; if (halt) v.pause(); else v.play().catch(() => {}); });
  });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) spiele(); });
  new IntersectionObserver(es => { if (es.at(-1).isIntersecting) lade(film); }, {rootMargin: '100% 0px'}).observe(wurzel);
  new IntersectionObserver(es => { sichtbar = es.at(-1).isIntersecting; if (sichtbar) zeige(film); else videos[film].pause(); }, {threshold: .35}).observe(feld);
  return {
    folge,
    get jetzt() { return Math.max(0, jetzt); },
    beschrifte() {
      knopf.forEach((b, i) => { b.title = stuecke[i].name(); b.setAttribute('aria-label', b.title); });
      const i = this.jetzt;
      jetzt = -1;
      waehle(i);
    },
    // Was der Film gerade zeigt, für die 3D-Szene dahinter: sie steht an derselben Stelle auf dem See (Wetterwechsel dauern ca. 2,4 s)
    lage() {
      const v = videos[film], t = v.currentTime, hier = ort.map((o, i) => ({...o, i})).filter(o => o.v === film);
      const n = hier.findLast((o, k) => k === 0 || t > o.ab - 1.2), k = hier.indexOf(n), licht = o => stuecke[o.i].licht;
      return {id: filme[film], t, v, rect: feld.getBoundingClientRect(), a: licht(hier[k - 1] ?? n), b: licht(n), m: k ? weich(t, n.ab - 1.2, n.ab + 1.2) : 1};
    },
  };
}
const stueck = (x, mehr) => ({video: x.video ?? x.id, ab: x.ab, licht: x.licht ?? x.id, name: () => name(x), text: () => t(x.text), ...mehr});
const schauen = Object.fromEntries(Object.entries({
  trickfenster: fenster.flatMap(f => (f.teile ?? [f]).map(x => stueck(x, {video: f.video, licht: f.licht, art: () => f.teile ? name(f) : ''}))),
  setups: setupListe.filter(x => x.video).map(x => stueck(x, {licht: 'hochsommer', art: () => TEXT[sprache].setup_art[x.special ? 1 : 0].replace('{park}', park.name.split(' ').pop()), text: () => x.text ? t(x.text) : TEXT[sprache].setup_text})),
  szenarien: szenarien.map(x => stueck(x, {art: () => t(x.wann)})),
  versteckt: versteckt.map(x => stueck(x)),
}).map(([id, l]) => [id, schau('#' + id, l)]).filter(([, s]) => s));
const setupNr = setupListe.map((x, i) => i).filter(i => setupListe[i].video);      // Stück -> Modell

// ---------------------------------------------------------------- Marken: der eigene Name auf dem Board (bleibt im Browser)
function bemale() {
  const T = TEXT[sprache], name = $('#markenname').value.trim(), schrift = $('#brettname');
  schrift.textContent = name || T.brett;
  schrift.style.fontSize = '150px';
  const breit = schrift.getComputedTextLength();
  if (breit > 760) schrift.style.fontSize = 150 * 760 / breit + 'px';
  $('#markenissue').href = issue([T.issue_marke[0] + name, T.issue_marke[1]]);
}
$('#markenname').addEventListener('input', bemale);
document.fonts.ready.then(bemale);

// ---------------------------------------------------------------- Weltkarte: die Nadel setzt man selbst
const karte = $('#weltkarte'), nadel = $('#nadel');
// x, y = Anteil im Kartenbild; am Handy ist das Bild breiter als der Ausschnitt
function setze(x, y) {
  const b = karte.querySelector('img');
  x = (b.offsetLeft + x * b.offsetWidth) / karte.clientWidth;
  nadel.style.left = x * 100 + '%'; nadel.style.top = y * 100 + '%';
  nadel.classList.toggle('links', x * karte.clientWidth > karte.clientWidth - 200);
  nadel.classList.remove('faellt'); void nadel.offsetWidth; nadel.classList.add('faellt');
}
let selbst = false;
const plaetze = [[.24, .57], [.33, .34], [.56, .3], [.3, .52], [.66, .44], [.6, .73], [.36, .14]];
let platz = 0;
karte.addEventListener('click', e => {
  if (e.target.closest('#nadel')) return;
  const r = karte.querySelector('img').getBoundingClientRect();
  selbst = true;
  setze((e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height);
});
if (!ruhig) setInterval(() => { const r = karte.getBoundingClientRect(); if (!selbst && !nadel.matches(':hover, :focus') && r.top < innerHeight && r.bottom > 0) setze(...plaetze[platz++ % plaetze.length]); }, 2600);

// ---------------------------------------------------------------- Bühne
const leinwand = $('#buehne');
let bild = null;
try { bild = new THREE.WebGLRenderer({canvas: leinwand, antialias: true, alpha: true, powerPreference: 'high-performance'}); }
catch { document.documentElement.classList.add('ohne3d'); }
let B = 1, H = 1, geplant = false;
const start = new Start(), see = new See(park, wahl.ordner), auf = new Setups(park, wahl.ordner), dio = new Diorama([wahl, ...imBau]);
if (bild) {
  bild.localClippingEnabled = true;
  bild.shadowMap.enabled = !handy;
  bild.shadowMap.type = THREE.PCFShadowMap;
}
const oben = e => e.getBoundingClientRect().top + scrollY;
function groesse() {
  B = leinwand.clientWidth; H = leinwand.clientHeight;
  bild?.setPixelRatio(Math.min(devicePixelRatio, handy ? 1.5 : 1.75));
  bild?.setSize(B, H, false);
  plane();
}
const abschnitte = ['#start', '#trickfenster', '#setups', '#szenarien', '#versteckt', '#strand', '#parks'].map($).filter(e => !e.hidden);

// Laden, bevor der Abschnitt ins Bild kommt
const bald = new IntersectionObserver(es => es.forEach(e => {
  if (!e.isIntersecting || !bild) return;
  if (e.target.dataset.szene === 'see') see.lade().then(plane);
  if (e.target.id === 'strand' || (e.target.dataset.szene === 'see' && !handy)) see.ladeStrand().then(plane);
  if (e.target.id === 'setups') auf.lade().then(plane);
  if (e.target.id === 'parks') dio.lade().then(plane);
}), {rootMargin: '150% 0px'});
abschnitte.forEach(a => bald.observe(a));
if (bild) start.lade().then(plane);

function teil(e) { const r = e.getBoundingClientRect(); return klemm(-r.top / Math.max(1, r.height - innerHeight)); }
const uhr = performance.now();
let szStelle = 0, aufVon = 0, aufNach = 0, aufSeit = -9;
// Gleicher Ort = gleiche Szene ohne Blende dazwischen. Der Strand beginnt dort, wo der letzte Film davor fährt
const vorStrand = schauen.versteckt ? 'versteckt' : 'szenarien', platzVon = a => a.id === 'strand' ? vorStrand : a.id;
let kopfVoll = null;

function zeichne() {
  geplant = false;
  const zeit = (performance.now() - uhr) / 1000;
  // Kopfzeile, Parallaxe
  const voll = scrollY > innerHeight * .5;
  if (voll !== kopfVoll) $('.kopf').classList.toggle('voll', kopfVoll = voll);
  if (tricks.length) {
    const s = $('#tricks'), band = $('#trickband');
    band.style.transform = `translate3d(${-teil(s) * Math.max(0, band.scrollWidth - B)}px,0,0)`;
  }
  if (!ruhig && !handy) svEl.forEach((e, i) => { const r = e.f.parentElement.getBoundingClientRect(); e.f.style.transform = `translate3d(0,${(r.top + r.height / 2 - H / 2) * (i % 2 ? .1 : -.03)}px,0)`; });

  // sichtbarer 3D-Abschnitt = der mit dem größten Anteil im Bild
  let an = null, gross = 0, zweit = 0;
  for (const a of abschnitte) {
    const r = a.getBoundingClientRect(), d = Math.min(r.bottom, innerHeight) - Math.max(r.top, 0);
    if (d > gross) { if (an && platzVon(an) !== platzVon(a)) zweit = Math.max(0, gross); gross = d; an = a; }
    else if (d > zweit && an && platzVon(an) !== platzVon(a)) zweit = d;
  }
  // Stoßen zwei verschiedene Szenen aneinander, blendet das Bild am Übergang kurz aus statt umzuspringen
  leinwand.style.opacity = zweit > 0 ? klemm((gross - zweit) / innerHeight * 2.2) : 1;
  $('#himmel').classList.toggle('blende', zweit > 0);
  $('#start h1').style.visibility = an?.id === 'start' ? 'visible' : 'hidden';
  if (!an) return;
  let s = null;
  if (an.id === 'start') {
    s = start.zeichne(teil(an), zeit, B, H);
    const w = document.documentElement.style;
    w.setProperty('--horizont', (s.horizont * 100).toFixed(2) + '%');
    w.setProperty('--horizont-px', (s.horizont * H).toFixed(1) + 'px');
  } else if (an.id === 'setups') {
    schauen.setups?.folge();
    const ziel = schauen.setups ? setupNr[schauen.setups.jetzt] : 0;
    if (ziel !== aufNach && zeit - aufSeit > 1.6) { aufVon = aufNach; aufNach = ziel; aufSeit = zeit; }
    s = auf.zeichne(aufVon, aufNach, ruhig ? 1 : klemm((zeit - aufSeit) / 1.6), zeit, B, H);
    document.documentElement.style.setProperty('--horizont', '30%');
  } else if (an.id === 'trickfenster' || an.id === 'versteckt') {
    schauen[an.id].folge();
    see.px = bild?.getPixelRatio() ?? 1;
    s = see.zeichne(0, -1, zeit, B, H, schauen[an.id].lage());
  } else if (an.dataset.szene === 'see') {
    // Himmel und See im Hintergrund ziehen dem Film nach; bei einem Sprung im Film springen auch sie
    const ziel = schauen.szenarien?.jetzt ?? 0, weit = ziel - szStelle;
    szStelle = ruhig || Math.abs(weit) > 1.01 ? ziel : szStelle + Math.sign(weit) * Math.min(Math.abs(weit), .012);
    const stelle = szStelle;
    let st = -1;
    if (an.id === 'strand' && stEl.length) {
      // Stelle zwischen den Mitten der Stationen; davor zählt die Höhe der ersten
      const m = stEl.map(e => { const r = e.a.getBoundingClientRect(); return r.top + r.height / 2; }), hier = innerHeight / 2;
      const n = m.findLastIndex(y => y <= hier);
      st = n < 0 ? Math.max(-1, (hier - m[0]) / (m[0] - $('#stationen').getBoundingClientRect().top) / 1.2) : n + (n < m.length - 1 ? (hier - m[n]) / (m[n + 1] - m[n]) : 0);
    }
    see.px = bild?.getPixelRatio() ?? 1;
    s = see.zeichne(stelle, st, zeit, B, H, schauen[an.id === 'strand' ? vorStrand : 'szenarien']?.lage());
  } else {
    s = dio.zeichne(teil(an), zeit, B, H);
    const n = dio.platteJetzt;
    dioEl.forEach((e, i) => e.d.classList.toggle('an', i === n));
    dio.marken.forEach(([x, y, a, drueber], i) => {
      const m = dioMarken[i], b = m.offsetWidth, h = m.offsetHeight;
      m.style.opacity = a;
      m.style.transform = `translate(${klemm(drueber ? x - b / 2 : x, 8, B - b - 8)}px,${klemm(drueber ? y - h : y - h / 2, 70, H - h - 20)}px)`;
    });
  }
  bild?.render(s.szene, s.kamera);
  if (!ruhig && !document.hidden) plane();
}
function plane() { if (!geplant) { geplant = true; requestAnimationFrame(zeichne); } }
addEventListener('scroll', plane, {passive: true});
addEventListener('resize', groesse);
document.addEventListener('visibilitychange', plane);

// Menüpunkt des sichtbaren Abschnitts markieren
const menue = {trickfenster: 'trickfenster', gefuehl: 'trickfenster', modi: 'modi', setups: 'setups', betreiber: 'vision', szenarien: 'szenarien', versteckt: 'szenarien', strand: 'strand', strandvideos: 'strand', vision: 'vision', karte: 'vision', parks: 'vision', marken: 'entwickler', entwickler: 'entwickler'};
const wo = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) $$('.kopf nav a').forEach(a => a.hash === '#' + menue[e.target.id] ? a.setAttribute('aria-current', 'true') : a.removeAttribute('aria-current')); }), {rootMargin: '-50% 0px -50% 0px'});
$$('main > section').forEach(s => wo.observe(s));

beschrifte();
groesse();
if (location.hash) $(location.hash)?.scrollIntoView({behavior: 'instant'});
window.seite = {start, see, auf, dio, bild};       // für Tests in der Konsole
