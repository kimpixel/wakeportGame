/* Shader im Browser vorbereiten (wthShader), geladen von huelle.html vor der Engine.
   Grund: Godot lässt jeden Shader genau dann übersetzen, wenn er zum ersten Mal gezeichnet wird, und wartet darauf. Beim ersten Besuch
   waren das 275 Stück nacheinander, gut 2 Minuten ohne Reaktion („Seite antwortet nicht“). Der Browser kann sie aber auch
   nebeneinander im Hintergrund übersetzen (KHR_parallel_shader_compile), ohne zu blockieren und schon während des Downloads.
   Ablauf: shader.json (schreibt aufnahme.mjs bei jedem Web-Build) nennt alle Shader. vorbereiten() übersetzt sie in Godots Zeichenfläche.
   Verlangt Godot später denselben Quelltext, bekommt es das fertige Programm (p.wth). Ist es noch nicht fertig, ruht es (p.ruht): Godot
   legt zu jedem Material Grundfassungen an, die es nie zeichnet (zwei Drittel aller großen Shader), die werden so gar nicht erst übersetzt. Steht einer nicht in der Liste (andere
   Grafikkarte, seltener Fall) oder fehlt die Liste, läuft alles wie von Godot vorgesehen, nur mit kurzem Haken. */
window.wthShader = (function () {
	'use strict';
	const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
	const aus = { vorbereiten() {}, brauche() {}, offen: 0, gesamt: 0, bericht: () => 'aus' };
	if (!P) return aus;
	const gl = {};                                   // die echten Funktionen
	for (const k of Object.getOwnPropertyNames(P)) {
		const d = Object.getOwnPropertyDescriptor(P, k);
		if (typeof d.value === 'function') gl[k] = d.value;
	}
	const VERTEX = 0x8B31, FRAGMENT = 0x8B30, COMPILE_STATUS = 0x8B81, LINK_STATUS = 0x8B82, ACTIVE_UNIFORMS = 0x8B86, FLOAT = 0x1406, FERTIG = 0x91B1;

	const STUECK = 1e5;                               // ein Abschnitt in shader.json: erste Zeile * STUECK + Anzahl

	// Kennung eines Quelltexts: zweimal 32 Bit, dazu die Länge
	function kennung(s) {
		let a = 0x811c9dc5, b = 5381;
		for (let i = 0; i < s.length; i++) {
			const c = s.charCodeAt(i);
			a = Math.imul(a ^ c, 0x01000193);
			b = Math.imul(b, 33) + c | 0;
		}
		return s.length + '_' + (a >>> 0).toString(36) + '_' + (b >>> 0).toString(36);
	}

	// Messung ?kalt: jeder Shader bekommt eine neue Zeile, kein Zwischenspeicher des Browsers greift, wie beim ersten Besuch
	if (new URLSearchParams(location.search).has('kalt')) {
		const echt = gl.shaderSource, zeile = `const highp float kalt = ${Date.now() % 1e7}.0;\n`;
		gl.shaderSource = function (h, t) { echt.call(this, h, t.replace('void main()', () => zeile + 'void main()')); };
	}
	return new URLSearchParams(location.search).has('aufnahme') ? aufnahme() : spiel();

	// ---------- Spiel: vorbereiten und weiterreichen ----------
	function spiel() {
		let ctx = null, ext = null, liste = null, warte = [], vorrang = 0, laufend = [], noetig = [], gewaehlt = '', uhr = 0;
		const nach = new Map(), bekannt = new Set();  // „v|f“ → Eintrag, Kennungen aller Shader der Liste
		const zahl = { bereit: 0, nachgeladen: 0, ruht: 0 }, spaet = [], fehlt = [];  // spaet: in der Liste, aber beim Zeichnen noch nicht fertig (Zuordnung falsch?)
		const s = { vorbereiten, brauche, offen: 0, gesamt: 0, bericht, spaet, fehlt, teuer, gewaehlt: () => gewaehlt };

		function vorbereiten(canvas, l, stufe) {
			ctx = canvas.getContext('webgl2', l.attrs);
			if (!ctx) return;
			// wie die Engine: alle Erweiterungen einschalten, manche Shader setzen sie voraus
			for (const e of ctx.getSupportedExtensions() || []) if (!/lose_context|debug/.test(e)) ctx.getExtension(e);
			ext = ctx.getExtension('KHR_parallel_shader_compile');
			liste = l;
			l.kennungen.forEach(k => bekannt.add(k));
			for (const [v, f, ...wo] of l.programme) {
				const e = { v, f, wo, p: null, da: false };
				nach.set(l.kennungen[v] + '|' + l.kennungen[f], e);
			}
			try { stufe = Number(localStorage.getItem('wthStufe') ?? stufe); } catch (e) { /* ohne Speicher */ }
			ordne(-1, stufe);
			takt();
		}

		const bits = n => { let c = 0; for (; n; n &= n - 1) c++; return c; };

		// Reihenfolge: erst was das Szenario braucht (-1 = noch unbekannt: was alle brauchen), darin die aufwendigen zuerst, sonst wartet am Ende
		// alles auf einen einzigen. „strand:…“ sind dieselben Szenarien zu Fuß am Strand: die übersetzt erst, wer dorthin geht. Der Rest dieser Grafikstufe kommt erst, wenn das Spiel läuft (weiter unten in takt), er würde nur bremsen
		function ordne(szenario, stufe) {
			const m = e => e.wo[stufe] || 0, fahrt = (1 << liste.szenarien.findIndex(s => s.startsWith('strand:'))) - 1, art = szenario >= 0 && !(fahrt >> szenario & 1) ? ~fahrt : fahrt, hier = e => szenario >= 0 ? (m(e) >> szenario & 1) === 1 : (m(e) & fahrt) === fahrt;
			const alle = [...nach.values()].filter(m);
			warte = alle.filter(e => !e.p && m(e) & art).sort((a, b) => hier(b) - hier(a) || (hier(a) ? kosten(b) - kosten(a) : bits(m(b) & art) - bits(m(a) & art)));
			vorrang = warte.filter(hier).length;
			noetig = szenario >= 0 ? alle.filter(hier) : [];
			zaehle();
		}

		// Vom Spiel, sobald Szenario und Grafikstufe feststehen; danach offen/gesamt abfragen
		function brauche(szenario, stufe) {
			if (!liste) return;
			try { localStorage.setItem('wthStufe', stufe); } catch (e) { /* ohne Speicher */ }
			if (gewaehlt === (gewaehlt = szenario + '/' + stufe)) return;
			ordne(liste.szenarien.indexOf(szenario), stufe);
			if (!uhr) takt();
		}

		function zaehle() {
			s.gesamt = noetig.length;
			s.offen = noetig.filter(e => !e.da).length;
		}

		function quelle(i) {
			const aus = [];
			const t = liste.shader[i];
			for (let k = 0; k < t.length; k += 2) for (let n = 0; n < t[k + 1]; n++) {
				const s = liste.stuecke[t[k] + n], ab = Math.floor(s / STUECK);
				for (let z = ab; z < ab + s % STUECK; z++) aus.push(liste.zeilen[z]);
			}
			return aus.join('\n');
		}

		// Geschätzter Aufwand: Schleifen rollt der Übersetzer von Windows aus, das kostet weit mehr als die Länge.
		// Der Himmel (sky.gdshader, verschachtelte Wolken-Schleifen) ist gemessen mit Abstand der teuerste (messen.mjs, TEUER)
		// Ganz vorn die Shader der Engine selbst (ohne eigene Werte m_…): auf die wartet schon ihr Start
		function kosten(e) {
			if (e.kosten === undefined) {
				const t = quelle(e.f);
				if (!/\bm_(?!index\b)\w/.test(t)) return e.kosten = 1e9;
				e.kosten = t.length * (1 + (t.match(/\bfor\s*\(/g) || []).length / 4) * (t.includes('m_sun_dir') ? 10 : 1);
			}
			return e.kosten;
		}

		function starte(e) {
			const p = gl.createProgram.call(ctx);
			for (const [art, i] of [[VERTEX, e.v], [FRAGMENT, e.f]]) {
				const h = gl.createShader.call(ctx, art);
				gl.shaderSource.call(ctx, h, quelle(i));
				gl.compileShader.call(ctx, h);
				gl.attachShader.call(ctx, p, h);
				gl.deleteShader.call(ctx, h);          // verschwindet mit dem Programm
			}
			gl.linkProgram.call(ctx, p);
			e.p = p;
			e.von = performance.now();
		}

		// Höchstens so viele gleichzeitig, damit ein Wechsel der Reihenfolge noch wirkt. Ohne die Erweiterung (kein Browser sagt dann, wann
		// etwas fertig ist) eins nach dem anderen: blockiert je Shader kurz, nie alles am Stück.
		function takt() {
			uhr = 0;
			const t = performance.now(), laeuft = !window.wthLaden?.offen, plaetze = ext ? Math.max(2, (navigator.hardwareConcurrency || 4) - 1) : 1;
			laufend = laufend.filter(e => {
				e.da = e.da || gl.getProgramParameter.call(ctx, e.p, ext ? FERTIG : LINK_STATUS) !== false;
				if (e.da) e.bis = performance.now();
				return !e.da;
			});
			while (warte.length && (vorrang > 0 || laeuft && !laufend.length) && laufend.length < plaetze && performance.now() - t < 10) {
				const e = warte.shift();
				vorrang--;
				if (e.p) continue;
				starte(e);
				laufend.push(e);
			}
			zaehle();
			if (warte.length || laufend.length || !gewaehlt) uhr = setTimeout(takt, laeuft && !s.offen ? 200 : 15);
		}

		function bericht() {
			return `${zahl.bereit} vorbereitet benutzt (${spaet.length} davon zu spät), ${zahl.ruht} ruhen, ${zahl.nachgeladen} nicht in der Liste, ${[...nach.values()].filter(e => e.da).length} von ${nach.size} fertig`;
		}

		// Messung (messen.mjs): die am längsten übersetzten, mit den eigenen Einstellungen des Shaders zum Wiedererkennen
		function teuer(n) {
			return [...nach.values()].filter(e => e.von).sort((a, b) => dauer(b) - dauer(a)).slice(0, n).map(e => {
				const t = quelle(e.f);
				return `${(dauer(e) / 1000).toFixed(1)} s ab ${(e.von / 1000).toFixed(1)}${e.bis ? '' : ' (läuft noch)'} ${e.wo.join('/')} #${e.v}|${e.f} ${t.length} Zeichen ${[...new Set(t.match(/\bm_\w+/g))].slice(0, 8).join(' ')}`;
			});
		}
		const dauer = e => (e.bis || performance.now()) - e.von;

		// --- Godots Aufrufe ---
		const echt = h => { if (h.wthText !== undefined) { gl.shaderSource.call(ctx, h, h.wthText); gl.compileShader.call(ctx, h); h.wthText = undefined; } };
		P.shaderSource = function (h, text) {
			if (this !== ctx) return gl.shaderSource.call(this, h, text);
			h.wthText = text;
			h.wthKenn = kennung(text);
		};
		P.compileShader = function (h) {
			if (this !== ctx) gl.compileShader.call(this, h);
			else if (!bekannt.has(h.wthKenn)) echt(h);     // bekannte erst, wenn das Programm doch nicht vorbereitet ist
		};
		P.getShaderParameter = function (h, was) {
			return h.wthText !== undefined && was === COMPILE_STATUS ? true : gl.getShaderParameter.call(this, h, was);
		};
		P.attachShader = function (p, h) {
			(p.wthTeile = p.wthTeile || []).push(h);
			gl.attachShader.call(this, p, h);
		};
		P.transformFeedbackVaryings = function (p, ...a) {
			p.wthEigen = true;
			gl.transformFeedbackVaryings.call(this, p, ...a);
		};

		// --- Ruhende Programme ---
		// Godot fragt gleich nach dem Übersetzen nach den Uniforms, schaltet das Programm einmal ein und setzt darin Textur-Nummern und
		// Blöcke. Das wird nur gemerkt. Beim zweiten Einschalten will es zeichnen: dann wecke(). Die Namen der Uniforms kommen aus dem
		// Quelltext; steht dort einer zu viel, hat er später einfach keine Stelle
		function uniforms(e) {
			if (!e.uniforms) {
				const u = new Map();
				for (const i of [e.v, e.f]) for (const m of quelle(i).matchAll(/^\s*uniform\s+(?:(?:lowp|mediump|highp)\s+)?\w+(\[\w+\])?\s+(\w+)\s*(\[\w+\])?\s*;/gm)) {
					const feld = m[1] || m[3];                  // Größe oft eine Konstante: dann reichlich, sie dient nur zum Abzählen
					u.set(m[2], feld ? { name: m[2] + '[0]', size: Number(feld.slice(1, -1)) || 256, type: FLOAT } : { name: m[2], size: 1, type: FLOAT });
				}
				e.uniforms = [...u.values()];
			}
			return e.uniforms;
		}
		function wecke(p) {
			const r = p.ruht, e = r.e;
			p.ruht = null;
			zahl.ruht--;
			nimm(p, e);
			const z = gl.getProgramParameter.call(ctx, e.p, LINK_STATUS) ? e.p : (selbst(p), p);
			for (const [name, bindung] of r.bloecke) {
				const i = gl.getUniformBlockIndex.call(ctx, z, name);
				if (i !== 0xFFFFFFFF) gl.uniformBlockBinding.call(ctx, z, i, bindung);
			}
			gl.useProgram.call(ctx, z);
			for (const [art, ort, wert] of r.werte) gl[art].call(ctx, stelle(ort), wert);
		}
		// Platzhalter für die Stelle eines Uniforms in einem ruhenden Programm; Emscripten merkt ihn sich, darum auch später noch auflösen
		const stelle = o => o.echt === undefined ? o.echt = gl.getUniformLocation.call(ctx, o.p.wth || o.p, o.name) : o.echt;
		P.uniform1i = function (o, wert) {
			if (!o || !o.p) gl.uniform1i.call(this, o, wert);
			else if (o.p.ruht) o.p.ruht.werte.push(['uniform1i', o, wert]);
			else gl.uniform1i.call(this, stelle(o), wert);
		};
		P.uniform1iv = function (o, feld, ab, n) {
			if (!o || !o.p) return gl.uniform1iv.call(this, o, feld, ab, n);
			const wert = Int32Array.from(feld.subarray ? feld.subarray(ab || 0, n ? (ab || 0) + n : undefined) : feld);
			if (o.p.ruht) o.p.ruht.werte.push(['uniform1iv', o, wert]);
			else gl.uniform1iv.call(this, stelle(o), wert);
		};
		// Andere Werte setzt Godot nur, wenn es gleich zeichnet (Shader der Engine, ohne zweites Einschalten): auch dann wecken
		for (const k of Object.keys(gl)) if (/^uniform(\d|Matrix)/.test(k) && !/^uniform1iv?$/.test(k)) {
			const f = gl[k];
			P[k] = function (o, a, b, c, d) {
				if (o && o.p) {
					if (o.p.ruht) wecke(o.p);
					o = stelle(o);
				}
				f.call(this, o, a, b, c, d);
			};
		}
		P.getActiveUniform = function (p, i) { return p.ruht ? uniforms(p.ruht.e)[i] : gl.getActiveUniform.call(this, p.wth || p, i); };
		P.getUniformLocation = function (p, name) { return p.ruht ? { p, name } : gl.getUniformLocation.call(this, p.wth || p, name); };
		P.getUniformBlockIndex = function (p, name) { return p.ruht ? p.ruht.namen.push(name) - 1 : gl.getUniformBlockIndex.call(this, p.wth || p, name); };
		P.uniformBlockBinding = function (p, i, bindung) {
			if (p.ruht) p.ruht.bloecke.push([p.ruht.namen[i], bindung]);
			else gl.uniformBlockBinding.call(this, p.wth || p, i, bindung);
		};
		function nimm(p, e) {                            // vorbereitetes Programm übernehmen, notfalls darauf warten
			if (!e.da) spaet.push(e);
			if (!e.p) starte(e);
			if (!e.da) e.bis = performance.now();
			e.da = true;
			p.wth = e.p;
			zahl.bereit++;
		}
		function selbst(p) {                             // wie von Godot vorgesehen
			p.wth = null;
			p.wthTeile.forEach(echt);
			gl.linkProgram.call(ctx, p);
		}
		P.linkProgram = function (p) {
			if (this !== ctx) return gl.linkProgram.call(this, p);
			const t = p.wthTeile, k = t.length === 2 && !p.wthEigen && t[0].wthKenn && t[1].wthKenn;
			const e = k && (nach.get(t[0].wthKenn + '|' + t[1].wthKenn) || nach.get(t[1].wthKenn + '|' + t[0].wthKenn));
			if (!e || e.weg) {
				zahl.nachgeladen++;
				const q = t.map(h => h.wthText || gl.getShaderSource.call(ctx, h) || ''), ab = performance.now();
				fehlt.push({ ab, grund: p.wthEigen ? 'eigen' : e ? 'zweimal' : bekannt.has(t[0].wthKenn) + '/' + bekannt.has(t[1].wthKenn), q });
				return selbst(p);
			}
			e.weg = true;                                  // jedes Programm hat eigene Werte: nur einmal vergeben
			if (e.da) return nimm(p, e);
			p.ruht = { e, n: 0, namen: [], bloecke: [], werte: [] };
			zahl.ruht++;
		};
		P.getProgramParameter = function (p, was) {
			if (p.ruht) {
				if (was === LINK_STATUS) return true;
				if (was === ACTIVE_UNIFORMS) return uniforms(p.ruht.e).length;
				wecke(p);
			}
			let r = gl.getProgramParameter.call(this, p.wth || p, was);
			if (r === false && was === LINK_STATUS && p.wth) {
				selbst(p);
				r = gl.getProgramParameter.call(this, p, was);
			}
			return r;
		};
		P.useProgram = function (p) {
			if (!p || !p.ruht) gl.useProgram.call(this, p && p.wth || p);
			else if (p.ruht.n++) wecke(p);
		};
		P.deleteProgram = function (p) {
			if (p && p.ruht) { p.ruht.e.weg = false; p.ruht = null; zahl.ruht--; }      // unbenutzt zurück
			if (p && p.wth) gl.deleteProgram.call(this, p.wth);
			gl.deleteProgram.call(this, p);
		};
		for (const k of ['getProgramInfoLog', 'getActiveUniforms', 'getActiveAttrib', 'getAttribLocation', 'getUniformIndices', 'getActiveUniformBlockParameter',
			'getActiveUniformBlockName', 'getUniform', 'getFragDataLocation', 'validateProgram'])
			P[k] = function (p, ...a) {
				if (p && p.ruht) wecke(p);
				return gl[k].call(this, p && p.wth || p, ...a);
			};
		return s;
	}

	// ---------- Aufnahme (?aufnahme, nur aufnahme.mjs): nichts übersetzen und nichts zeichnen, nur mitschreiben ----------
	function aufnahme() {
		const programme = new Map();                     // „v|f“ → { v, f, wo: Set von „Szenario/Stufe“, n: wie oft gebraucht }
		let marke = '', attrs = null;
		const getContext = HTMLCanvasElement.prototype.getContext;
		HTMLCanvasElement.prototype.getContext = function (art, a) {
			const c = getContext.call(this, art, a);
			if (art === 'webgl2' && this.id === 'canvas' && c) attrs = attrs || a;
			return c;
		};
		const nichts = () => {};
		P.shaderSource = function (h, text) { h.wthText = text; };
		P.attachShader = function (p, h) { (p.wthTeile = p.wthTeile || []).push(h); };
		P.transformFeedbackVaryings = function (p) { p.wthEigen = true; };
		P.createShader = function (art) { const h = gl.createShader.call(this, art); h.wthArt = art; return h; };
		P.compileShader = P.validateProgram = P.uniformBlockBinding = nichts;
		P.getShaderParameter = () => true;
		P.getProgramParameter = (p, was) => was === LINK_STATUS ? true : 0;
		P.getProgramInfoLog = P.getShaderInfoLog = () => '';
		P.getUniformLocation = () => null;
		P.getUniformBlockIndex = () => 0xFFFFFFFF;
		P.getAttribLocation = () => -1;
		P.linkProgram = function (p) {
			if (p.wthEigen || p.wthTeile.length !== 2) return;
			const v = p.wthTeile.find(h => h.wthArt === VERTEX).wthText, f = p.wthTeile.find(h => h.wthArt === FRAGMENT).wthText, k = v + '|' + f;
			if (!programme.has(k)) programme.set(k, { v, f, wo: new Set(), n: 0 });
			p.wthEintrag = programme.get(k);
		};
		P.useProgram = function (p) { if (p && p.wthEintrag) { p.wthEintrag.wo.add(marke); p.wthEintrag.n++; } };
		for (const k of Object.keys(gl)) if (/^(draw(Arrays|Elements|Range)|beginTransformFeedback|endTransformFeedback|uniform)/.test(k) && k !== 'uniformBlockBinding') P[k] = nichts;
		return {
			vorbereiten: nichts, brauche: nichts, offen: 0, gesamt: 0, bericht: () => 'Aufnahme',
			// vom Spiel (SoftStart.aufnahme): ab jetzt dieses Szenario in dieser Grafikstufe; "" = Start, zählt überall; strand:*/Stufe = jedes am Strand
			marke(m) { marke = m; },
			fertig(szenarien) {
				const ids = szenarien.split(','), texte = [], nr = new Map();
				const nummer = t => { if (!nr.has(t)) { nr.set(t, texte.length); texte.push(t); } return nr.get(t); };
				// Nur beim Übersetzen angefasst, nie gezeichnet: Grundfassungen, die Godot zu jedem neuen Material anlegt. Die ruhen (siehe spiel)
				for (const e of programme.values()) if (e.n < 2) e.wo.clear();
				const liste = [...programme.values()].map(e => [nummer(e.v), nummer(e.f), ...[0, 1, 2].map(q =>
					ids.reduce((m, id, i) => e.wo.has('') || e.wo.has(id + '/' + q) || id.startsWith('strand:') && e.wo.has('strand:*/' + q) ? m | 1 << i : m, 0))]);
				// Die Shader unterscheiden sich nur in wenigen Zeilen: gemeinsame Zeilen einmal, je Shader Abschnitte [erste Zeile, Anzahl, …].
				// Gesucht wird eine Zeile zusammen mit ihrer Vorgängerin, sonst zerreißt jede Leerzeile den Abschnitt
				// Dasselbe noch einmal mit den Abschnitten (stuecke): die Folgen sind je Shader fast gleich, sonst wird die Liste 15 MB groß
				const kuerze = folgen => {
					const alle = [], wo = new Map();
					return [alle, folgen.map(folge => {
						const a = [];
						let vor = '', ende = -1;
						for (const z of folge) {
							let n = ende;
							if (n < 0 || alle[n] !== z) {
								n = wo.get(vor + '\n' + z);
								if (n === undefined) { n = alle.push(z) - 1; wo.set(vor + '\n' + z, n); }
							}
							if (n === ende) a[a.length - 1]++;
							else a.push(n, 1);
							ende = n + 1;
							vor = z;
						}
						return a;
					})];
				};
				const [zeilen, grob] = kuerze(texte.map(t => t.split('\n')));
				const [stuecke, shader] = kuerze(grob.map(a => a.flatMap((n, i) => i % 2 ? [] : [n * STUECK + a[i + 1]])));
				const daten = { attrs, szenarien: ids, zeilen, stuecke, shader, kennungen: texte.map(kennung), programme: liste };
				return fetch('shader.json', { method: 'POST', body: JSON.stringify(daten) });
			},
		};
	}
})();
