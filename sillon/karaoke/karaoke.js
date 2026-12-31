// Le karaoké, sur le téléphone de l'invité. Cette page est en ligne parce qu'un navigateur ne donne le micro qu'à une adresse sécurisée, ce que la tablette n'a pas.
// La tablette glisse le titre et ses paroles après le « # » de l'adresse (cette partie ne quitte pas le téléphone) ; la note lui revient de la même façon.
import { mesurer, noter, phrases, seuil, PAS } from './juge.js';
const $ = s => document.querySelector(s), montrer = n => { for (const x of ['avant', 'scene', 'fin']) $('#' + x).hidden = x !== n; }, IOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || navigator.maxTouchPoints > 1 && /Mac/.test(navigator.userAgent);
function lire() {
  try {
    const d = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(location.hash.slice(1).replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0))));
    // On ne revient que vers une tablette de la maison, jamais vers une autre adresse.
    if (!/^http:\/\/(10|127|192\.168|172\.(1[6-9]|2\d|3[01]))(\.\d{1,3}){2,3}:47823\/[a-z0-9]{4}\/$/.test(d.r) || !/^\d{1,9}$/.test(d.s) || !(d.d > 0) || !(d.z > 0)) return null;
    d.l = d.l.filter(x => Array.isArray(x) && typeof x[0] === 'number').map(x => [x[0], String(x[1])]); return d.l.length ? d : null;
  } catch { return null; }
}
const T = lire(), partir = x => location.replace(T.r + '#note=' + T.s + '.' + x), instant = () => (Date.now() - T.z) / 1000;
// Réglage à l'oreille, en secondes, gardé dans ce téléphone : 0,25 = les paroles arrivent un quart de seconde plus tard.
const K = 'karaoke.decalage'; let dec = 0; try { dec = Math.max(-3, Math.min(3, +localStorage.getItem(K) || 0)); } catch { /* navigation privée */ }
const regle = d => { dec = Math.max(-3, Math.min(3, dec + d)); try { localStorage.setItem(K, dec); } catch { /* vaut pour ce titre */ } decrire(); peindre(); }, decrire = () => { $('#cal').textContent = dec ? 'Paroles ' + dec.toLocaleString('fr-FR', { signDisplay: 'always' }) + ' s' : 'Paroles'; };
let ctx, flux, minuteur, dessin, veille, m = [], ph, fini = false, dernier = 0, sourd = 0;

if (T) {
  ph = phrases(T.l); $('#titre').textContent = String(T.t); $('#art').textContent = String(T.a); $('#mot').textContent = 'Quand ton navigateur demande le micro, accepte. Puis chante, le téléphone près de la bouche.'; $('#go').hidden = $('#non').hidden = false;
  $('#go').onclick = commencer; $('#non').onclick = () => partir('x'); $('#stop').onclick = () => terminer(); $('#scene').addEventListener('pointerdown', eveiller); if ($('#cal')) { $('#tot').onclick = () => regle(-.25); $('#tard').onclick = () => regle(.25); decrire(); } // une page gardée en mémoire par le téléphone peut ne pas les avoir encore $('#retour').onclick = () => partir($('#retour').dataset.x);
}
const probleme = t => { $('#mot').textContent = t; $('#go').disabled = false; $('#go').textContent = 'Réessayer'; montrer('avant'); };
async function commencer() {
  if (!navigator.mediaDevices?.getUserMedia) return probleme(IOS ? 'Ouvre cette page dans Safari : ici, le micro n’est pas accessible.' : 'Ouvre cette page dans Chrome ou Samsung Internet : ici, le micro n’est pas accessible.');
  if (instant() > T.d - 15) return probleme('Ce titre est presque fini. Reviens en arrière et choisis « Chanter » sur le suivant.');
  $('#go').disabled = true;
  // Créé pendant l'appui : l'iPhone refuse sinon de le mettre en marche.
  ctx = new (window.AudioContext || window.webkitAudioContext)(); ctx.resume();
  try { flux = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } }); } catch (e) {
    ctx.close(); return probleme(e.name !== 'NotAllowedError' ? 'Le micro ne répond pas. Ferme l’appli qui s’en sert, puis réessaie.' : IOS ? 'Le micro a été refusé. Touche « Réessayer » et accepte. Si rien ne s’affiche : Réglages, Safari, Micro.' : 'Le micro a été refusé. Touche l’icône à gauche de l’adresse, autorise le micro, puis réessaie.');
  }
  await ctx.resume(); const a = ctx.createAnalyser(); a.fftSize = 2048; a.smoothingTimeConstant = 0; ctx.createMediaStreamSource(flux).connect(a);
  const b = new Float32Array(2048); minuteur = setInterval(() => { if (document.hidden || ctx.state !== 'running') return; a.getFloatTimeDomainData(b); const x = mesurer(b, ctx.sampleRate); x.s = instant() - 1024 / ctx.sampleRate; m.push(x); }, PAS * 1000);
  $('#tete').textContent = T.t + ', ' + T.a; montrer('scene'); eveiller(); dessin = setInterval(peindre, 100); peindre();
}
// L'écran ne doit pas s'éteindre pendant qu'on chante.
// Le système peut refuser (économie d'énergie) ou reprendre cette permission : elle est redemandée tant qu'on chante, et un refus est dit.
let essaiVeille = 0, dort = false;
async function eveiller() {
  if (fini || document.hidden || veille && !veille.released) return; essaiVeille = Date.now();
  try { const v = await navigator.wakeLock.request('screen'); if (fini) v.release(); else veille = v; dort = false; } catch { dort = true; }
}
document.addEventListener('visibilitychange', () => { if (!document.hidden && !fini && !$('#scene').hidden) { eveiller(); ctx.resume(); } });

const ecrire = (s, t) => { const e = $(s); if (e.textContent !== t) e.textContent = t; };
let S = 0, prochain = 0;
function peindre() {
  const s = instant() - dec; if (s > Math.min(T.d, ph.length ? ph[ph.length - 1].f + 3 : T.d)) return terminer();
  let i = -1; while (i + 1 < ph.length && ph[i + 1].t <= s) i++;
  const p = ph[i], q = ph[i + 1], creux = !p || s > p.f + .6 && q && q.t - s > 3; ecrire('#ici', creux ? q ? 'Dans ' + Math.ceil(q.t - s) + ' s' : '' : p.x); $('#ici').className = creux ? 'attend' : p.x.length > 60 ? 'long' : ''; ecrire('#apres', q ? q.x : '');
  if (s > prochain && m.length > 20) { S = seuil(m, ph.map(x => ({ ...x, t: x.t + dec, f: x.f + dec }))); prochain = s + 1; }
  const n = m.length ? Math.max(...m.slice(-3).map(x => x.db)) - S : -20, on = m.length > 60 && n > 0; if (on) dernier = s; $('#lum').style.transform = `scaleY(${Math.max(.08, Math.min(1, .3 + n / 25)).toFixed(3)})`;
  if (Date.now() - essaiVeille > 5000) eveiller(); if ($('#eveil')) $('#eveil').hidden = !dort;
  // Micro coupé par le téléphone : aucune mesure ne bouge.
  if (m.length && m[m.length - 1].db < -90) sourd++; else sourd = 0;
  ecrire('#ouie', sourd > 30 ? 'Le micro ne reçoit aucun son.' : creux ? 'Prépare-toi' : s - dernier < 1.2 ? 'On t’entend' : m.length > 60 ? 'Plus fort, ou plus près du téléphone' : '');
}
const phrase = n => n >= 90 ? 'La pièce entière t’a entendu, et au bon moment.' : n >= 75 ? 'Très solide, presque rien n’a manqué.' : n >= 55 ? 'Bien tenu, avec quelques phrases en route.' : n >= 35 ? 'Il en manque un peu, mais l’envie est là.' : 'Le micro t’a à peine entendu. Rapproche-toi la prochaine fois.';
function terminer() {
  if (fini) return; fini = true; clearInterval(minuteur); clearInterval(dessin); flux.getTracks().forEach(t => t.stop()); ctx.close(); veille?.release?.(); $('#lum').style.transform = 'scaleY(.3)';
  // Une tablette d'avant la 1.11 refuserait une note suivie du temps chanté.
  const r = noter(m, T.l.map(([t, x]) => [t + dec, x])), duree = T.v >= 2 && m.length ? '.' + Math.round(Math.min(T.d, m[m.length - 1].s - m[0].s)) : ''; m = []; montrer('fin'); $('#qui').textContent = String(T.n); $('#note').textContent = r ? r.note : ''; $('#dit').textContent = r ? phrase(r.note) : 'C’est trop court pour une note : il faut chanter au moins huit phrases.';
  const x = (r ? [r.note, r.voix, r.depart, r.tenue].join('.') : 'x') + duree, b = $('#retour'); b.dataset.x = x; b.textContent = r ? 'Voir le classement' : 'Revenir'; b.hidden = false; if (r) setTimeout(() => partir(x), 3500);
}
