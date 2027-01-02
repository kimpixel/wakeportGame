// Unterseite „Setup-Editor“ (zweite Ebene, verlinkt bei den Setups). Ohne three.js, damit sie sofort da ist.
import {EN} from './texte.js';

const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const json = url => fetch(url).then(r => { if (!r.ok) throw new Error(url + ' ' + r.status); return r.json(); });
const suche = new URLSearchParams(location.search), ruhig = matchMedia('(prefers-reduced-motion: reduce)').matches;
function merke(k, v) { try { if (v !== undefined) localStorage.setItem(k, v); return localStorage.getItem(k); } catch { return null; } }

// Sprache (gemerkt wie auf der Hauptseite)
const DE = Object.fromEntries($$('[data-t]').map(e => [e.dataset.t, e.innerHTML]));
let sprache = suche.get('lang') ?? merke('sprache') ?? (navigator.language.startsWith('de') ? 'de' : 'en');
if (sprache !== 'en') sprache = 'de';
function beschrifte() {
  const T = sprache === 'en' ? EN : DE;
  document.documentElement.lang = sprache;
  $$('[data-t]').forEach(e => { e.innerHTML = T[e.dataset.t] ?? DE[e.dataset.t]; });
  $('.sprache').setAttribute('aria-label', sprache === 'de' ? 'Switch to English' : 'Auf Deutsch umschalten');
  document.title = T.editor_titel + ' – openWake';
  if (suche.has('lang')) suche.set('lang', sprache);
  const frage = suche.toString();
  $$('[data-heim]').forEach(a => { a.href = 'index.html' + (frage && '?' + frage) + a.dataset.heim; });
}
$('.sprache').onclick = () => { sprache = sprache === 'de' ? 'en' : 'de'; merke('sprache', sprache); beschrifte(); };
beschrifte();

// Video und Spiel-Adresse des Parks (?park=ID, sonst der erste mit einem Editor-Video)
const {parks} = await json('parks/index.json');
const wunsch = suche.get('park');
for (const id of [...parks.filter(p => p === wunsch), ...parks.filter(p => p !== wunsch)]) {
  const park = await json(`parks/${id}/park.json`).catch(() => null);
  if (!park?.filme?.includes('editor')) continue;
  if (park.spielen) $$('[data-spielen]').forEach(a => { a.href = park.spielen; });
  const v = Object.assign(document.createElement('video'), {muted: true, loop: true, playsInline: true, controls: ruhig, poster: `parks/${id}/video/editor.jpg`, src: `parks/${id}/video/editor.mp4`});
  $('#film').append(v);
  if (!ruhig) v.play().catch(() => { v.controls = true; });
  break;
}
if (!$('#film video')) $('#film').hidden = true;
