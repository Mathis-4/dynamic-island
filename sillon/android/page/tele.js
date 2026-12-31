// L'écran de la télé : la vague, la pochette, le titre et les paroles. Il montre ce que Spotify joue, où que sorte le son.
import * as sp from './spotify.js';
import { lumiere, okl } from './maree.js';
import { parolesDe, rangDe } from './paroles.js';
import { teinteDeImage, fondDe } from './couleurs.js';
import { attendreLien } from './lien.js';
import { dessinQr } from './qr.js';
import * as an from './compte.js';
const E = sp.E, $ = s => document.querySelector(s), mn = ms => { const s = Math.floor(ms / 1000); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); };
if (!AbortSignal.timeout) AbortSignal.timeout = ms => { const c = new AbortController(); setTimeout(() => c.abort(), ms); return c.signal; };

/* ---------- Ce qui s'affiche ---------- */
let td; const dit = (m, d = 4000) => { $('#dit').textContent = m; $('#dit').classList.add('on'); clearTimeout(td); td = setTimeout(() => $('#dit').classList.remove('on'), d); };
let ta; const aide = () => { $('#aide').classList.add('on'); clearTimeout(ta); ta = setTimeout(() => $('#aide').classList.remove('on'), 6000); };
let vu = '', H = 262, C = .03, H2 = 317, C2 = .03, liee = false;
const rgb = (L, c, h) => 'rgb(' + okl(L, c, h).map(x => Math.round(Math.min(1, x) ** (1 / 2.2) * 255)).join(',') + ')';
function poser(h, c, h2, c2) { H = h; C = c; H2 = h2; C2 = c2; const b = document.body.style; b.setProperty('--doux', rgb(.87, c * .4, h)); b.setProperty('--vif', rgb(.95, c * .9, h + 14)); b.setProperty('--nuit', rgb(.22, fondDe(h, c) * .7, h)); }
function ajuste() { const t = $('#titre'), petit = document.body.classList.contains('avec'); for (let n = petit ? 46 : 92; n >= (petit ? 26 : 34); n -= 2) { t.style.fontSize = n + 'px'; if (t.scrollWidth <= t.clientWidth + 1 && t.scrollHeight <= Math.max(petit ? 84 : 215, n * 1.2)) break; } }
// Le titre suivant. Juste après un changement, la file reçue commence parfois encore par le titre en cours.
function ensuite() { const p = E.piste, q = p && (E.file || []).find(x => x.uri && x.uri !== p.uri), e = $('#suite'), cle = q ? q.uri : ''; $('#suite small').textContent = q && offerts[q.uri] ? 'Ensuite, proposé par ' + offerts[q.uri] : 'Ensuite'; if (e.dataset.u === cle) return; e.dataset.u = cle; e.hidden = !q; if (!q) return; const [, b, s] = e.firstChild.children; b.textContent = q.nom; s.textContent = q.artistes; const i = e.lastChild, v = q.vig || q.img; i.hidden = !v; if (v) i.src = v; }
// « Les demandes » : la tablette dit à la télé quel code montrer, et qui a proposé quoi.
let offerts = {}; const credit = () => { const p = E.piste; if (p) $('#qui').textContent = p.artistes + (offerts[p.uri] ? ', proposé par ' + offerts[p.uri] : '') + (voix.length ? ', chanté par ' + voix.join(', ') : ''); };
// Karaoké : qui chante, et la note dès qu'elle tombe. Une note déjà là à l'ouverture de Sillon n'est pas rejouée.
let voix = [], notee = null, tk;
function karaoke(k, on) {
  voix = on && k && Array.isArray(k.qui) ? k.qui : []; const x = on && k && k.neuve, n = x ? x.n : 0, avant = notee; if (on) notee = n; if (!n || avant === null || n === avant) return;
  const b = $('#kar'), ol = b.lastChild; b.firstChild.children[0].textContent = x.nom; b.firstChild.children[1].textContent = x.note; ol.textContent = '';
  for (const y of (k.top || []).slice(0, 3)) { const l = document.createElement('li'); if (y.nom === x.nom) l.className = 'on'; for (const t of [y.nom, y.note]) { const s = document.createElement('span'); s.textContent = t; l.append(s); } ol.append(l); }
  b.hidden = false; clearTimeout(tk); tk = setTimeout(() => { b.hidden = true; }, 12000);
}
window.demandesTele = (adresse, json) => {
  let d = {}; try { d = JSON.parse(json); } catch (e) { /* réponse abîmée */ } if (d.cale) sp.cale.garder(d.cale); const b = $('#invit'), on = !!(d.ouvert && adresse); offerts = on && d.par || {}; karaoke(d.chant, on); credit(); ensuite(); b.firstChild.innerHTML = (d.chant ? 'Propose un titre<br>ou chante' : 'Propose un titre') + ' :<br>scanne ce code,<br>sur le même Wi-Fi';
  if (on && b.dataset.a !== adresse) { b.dataset.a = adresse; b.lastChild.innerHTML = dessinQr(adresse); } b.hidden = !on; if (document.body.classList.contains('invite') !== on) { document.body.classList.toggle('invite', on); ajuste(); }
};
function montrer() {
  const ok = sp.connecte(), p = E.piste; $('#lien').hidden = ok; $('#rien').hidden = !ok || !!p; $('#jeu').hidden = !ok || !p; if (!ok) return relier(); if (!p) rien(); ensuite();
  if (!p || vu === p.uri) return; const premier = !vu; vu = p.uri; $('#titre').textContent = p.nom; credit(); $('#cov').hidden = !p.img; if (p.img) $('#cov').src = p.img; paroles(); ajuste(); if (premier) aide(); else elan = 1;
  if (p.vig) teinteDeImage(p.vig).then(t => { if (vu === p.uri) poser(...t); }); else poser(262, .03, 317, .03);
}
// Rien reçu de Spotify : on dit pourquoi, et ce que la télé joue si on le sait (Mathis n'avait que « Rien en lecture », 28/12/2026).
let entendu = {}; const ecrire = (e, t) => { if (e.textContent !== t) e.textContent = t; };
function rien() { const [h, p, q] = $('#rien').children, e = entendu; ecrire(h, e.titre || 'Rien en lecture'); ecrire(p, e.titre ? e.artiste || '' : 'Lance un titre depuis la tablette, le PC ou l’appli Spotify. Il s’affichera ici tout seul.'); ecrire(q, E.panne || (e.app ? 'La télé joue (' + e.app + '), mais Spotify n’en dit rien à Sillon pour l’instant.' : '')); }
function ecouter() { if (document.hidden || !window.Appareil || !window.Appareil.entendu) return; let e = {}; try { e = JSON.parse(window.Appareil.entendu()); } catch (x) { /* réponse abîmée */ } const neuf = e.titre !== entendu.titre || e.app !== entendu.app; entendu = e; if (neuf && sp.connecte()) { if (e.app) sp.releve(400); if (!E.piste) rien(); } }
async function relier() {
  if (liee) return; liee = true;
  try { const l = await attendreLien(() => location.reload(), m => { dit(m); liee = false; relier(); }); $('#code').textContent = l.adresse + '   ' + l.code; } catch (e) { $('#code').textContent = '…'; dit(e.message); setTimeout(() => { liee = false; relier(); }, 5000); }
}

/* ---------- Paroles ---------- */
let avec = localStorage.getItem('sillon.paroles') !== 'non', de = null, rang = null;
function paroles() {
  const p = E.piste, l = p && avec ? parolesDe(p, paroles) : null, b = $('#par div'); $('#par').hidden = !l;
  if (document.body.classList.contains('avec') !== !!l) { document.body.classList.toggle('avec', !!l); ajuste(); } if (!l) { de = null; return; }
  if (de !== l) { de = l; rang = null; b.textContent = ''; for (const x of l) { const q = document.createElement('p'); q.textContent = x.x; b.append(q); } }
  const i = rangDe(l, sp.instant()); if (i === rang) return; rang = i;
  let c = i; while (c < l.length - 1 && !(l[c] && l[c].x)) c++;
  [...b.children].forEach((q, k) => { q.className = k === i ? 'on' : k < c ? 'dit' : ''; }); b.style.transform = `translateY(${Math.round(84 - b.children[c].offsetTop)}px)`;
}

/* ---------- La vague ---------- */
const M = lumiere('gl', () => { $('#gl').hidden = true; $('#plat').hidden = false; });
let av = 0, tps = 0, elan = 0, niv = 0, lieu = null, co = null, ombre = 0, ech = .6, lents = 0, vus = 0; const vers = (a, b, k) => a.map((x, i) => x + (b[i] - x) * k);
function image(t) {
  requestAnimationFrame(image); const ecart = t - av; if (ecart < 28) return; av = t; const dt = Math.min(.08, ecart / 1000); if (!M.va || document.hidden) return;
  // Le Stick a une petite carte graphique : si les images traînent, la vague est dessinée plus petite. Elle est floue par nature, ça ne se voit pas.
  if (ecart < 500) { vus++; if (ecart > 45) lents++; } if (vus === 60) { if (lents > 20 && ech > .25) ech *= .75; vus = lents = 0; }
  const ok = sp.connecte() && E.piste, D = ok ? E.piste.duree : 0, joue = ok && E.joue, k = 1 - Math.exp(-dt * 4);
  elan *= Math.exp(-dt * 1.8); tps += dt * (joue ? 1 + elan : .3);
  // Le son sort d'une autre appli ou d'une enceinte : son niveau n'est pas lisible d'ici. La surface ondule d'elle-même, sans prétendre suivre le rythme.
  // Un liseré en bas, qui avance avec le titre : la place est aux paroles (choix de Mathis le 27/12/2026).
  niv += ((joue ? .22 + .12 * Math.sin(tps * 1.7) + .08 * Math.sin(tps * 2.9) : 0) + elan * .5 - niv) * Math.min(1, dt * 6);
  const cible = D ? [sp.position() / D, .135] : [1.01, .24]; if (an.maree() >= 0) { cible[0] = 1.01; cible[1] = .135 + an.maree() * .965; } lieu = lieu ? vers(lieu, cible, k) : cible;
  ombre += ((de && an.maree() < 0 ? 1 : 0) - ombre) * (1 - Math.exp(-dt * 3));
  const c = C * (H > 75 && H < 140 ? .6 : 1), tons = [...okl(.6, Math.max(.05, c * 1.7), H), ...okl(.54, Math.max(.05, C2 * 1.8), H2), ...okl(.88, Math.max(.03, c), H + 18), ...okl(.2, fondDe(H, C) * .6, H)]; co = co ? vers(co, tons, 1 - Math.exp(-dt * 3.2)) : tons;
  M.peindre({ p: lieu[0], v: lieu[1], n: niv, t: tps, s: ombre, A: co.slice(0, 3), B: co.slice(3, 6), C: co.slice(6, 9), D: co.slice(9, 12) }, ech);
}

/* ---------- Télécommande ---------- */
const faire = async f => { try { await f(); } catch (e) { dit(e instanceof sp.Souci ? e.message : 'Quelque chose n’a pas marché. Réessaie.'); if (e.code === 'connexion') montrer(); } };
const son = d => { if (E.fixe) return dit('Règle le volume sur l’enceinte : elle ne laisse pas Spotify le faire'); sp.cran(d); dit('Volume ' + E.vol + ' %'); };
const ordres = { plus: () => son(5), moins: () => son(-5), lec: () => sp.lecture(), av: () => sp.suivant(), arr: () => sp.precedent(), paroles: () => { avec = !avec; localStorage.setItem('sillon.paroles', avec ? 'oui' : 'non'); paroles(); if (!avec) dit('Paroles coupées'); else if (!de) dit('Pas de paroles calées pour ce titre'); } };
const touches = { Enter: 'lec', ' ': 'lec', ArrowRight: 'av', ArrowLeft: 'arr', ArrowDown: 'moins', ArrowUp: 'plus', ContextMenu: 'paroles', m: 'paroles' };
window.toucheTele = n => { if (n === 'lec' && !$('#neuf').hidden) { cacher(false); window.Appareil.installerMaj(); return; } aide(); if (sp.connecte() && E.piste && ordres[n]) faire(ordres[n]); };
addEventListener('keydown', e => { if (e.key in touches) { e.preventDefault(); if (!e.repeat || /plus|moins/.test(touches[e.key])) window.toucheTele(touches[e.key]); } });

/* ---------- Nouvelle version ---------- */
// L'annonce revient à chaque ouverture ou retour dans Sillon ; laissée sans réponse, elle devient un rappel discret. Mathis ne l'avait pas vue (27/12/2026).
let neuve = '', tn, cherche = 0, pose = 0;
const cacher = rappel => { clearTimeout(tn); $('#neuf').hidden = true; $('#rappel').hidden = !rappel; }; const annoncer = () => { clearTimeout(tn); $('#rappel').hidden = true; $('#neuf').hidden = false; tn = setTimeout(() => cacher(true), 30000); };
const chercher = () => { cherche = Date.now(); if (window.Appareil && window.Appareil.chercherMaj) window.Appareil.chercherMaj(); };
window.majDispo = v => { if (v === neuve) return; neuve = v; $('#neuf span').textContent = v; $('#rappel').textContent = 'Version ' + v + ' disponible : touche Retour'; annoncer(); };
window.revenu = () => { if (Date.now() - cherche < 20000 || Date.now() - pose < 120000) return; neuve = ''; chercher(); };
// Retour : rouvre l'annonce depuis le rappel, puis la ferme jusqu'au prochain retour dans Sillon.
window.retourTele = () => { if ($('#neuf').hidden && an.fermer()) return true; if (!$('#neuf').hidden) { cacher(false); return true; } if (!$('#rappel').hidden) { annoncer(); return true; } return false; };
window.majEtat = (e, t) => { pose = e === 'non' ? 0 : Date.now(); if (e === 'non') $('#rappel').hidden = !neuve; dit(t, e === 'non' ? 12000 : 30000); };

sp.surChangement(montrer, dit, montrer);
poser(262, .03, 317, .03); montrer(); sp.releve(300); requestAnimationFrame(image); an.demarrer(60, 60, x => { const [d, h] = x.split(' dans '), r = $('#rebours'); r.hidden = !x || !$('#lien').hidden; r.firstChild.textContent = x && d + ' dans'; r.lastChild.textContent = h || ''; }); chercher(); setInterval(chercher, 36e5); ecouter(); setInterval(ecouter, 2000);
if (document.fonts) document.fonts.load('600 90px "Mona Sans"').then(ajuste, () => {});
setInterval(() => { if (!E.piste || $('#jeu').hidden) return; const pos = sp.position(), a = mn(pos); if ($('#temps b').textContent !== a) { $('#temps b').textContent = a; $('#temps span').textContent = 'sur ' + mn(E.piste.duree); } paroles(); }, 200);
