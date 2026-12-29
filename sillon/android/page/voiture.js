// L'écran voiture, sur le téléphone : la pochette et trois grandes touches ; toucher la pochette montre six playlists.
// Il reste allumé longtemps : fond noir, une image par seconde au plus, moins de questions à Spotify.
import * as sp from './spotify.js';
import { lumiere, okl } from './maree.js';
import { teinteDeImage } from './couleurs.js';
import { attendreLien } from './lien.js';
const E = sp.E, $ = s => document.querySelector(s), app = window.Appareil, LS = localStorage;
const F = { lire: '<path d="M7 4.600v14.800c0 .8.900 1.300 1.600.9l11.600-7.400c.6-.4.6-1.300 0-1.700L8.600 3.700C7.900 3.300 7 3.800 7 4.600Z"/>', pause: '<rect x="5.500" y="4" width="4.800" height="16" rx="1.400"/><rect x="13.700" y="4" width="4.800" height="16" rx="1.400"/>', av: '<path d="M5 5.300v13.400c0 .8.900 1.200 1.500.7l8.500-6.600c.5-.4.5-1.200 0-1.600L6.500 4.600C5.900 4.100 5 4.500 5 5.300Z"/><rect x="16.500" y="4.500" width="3" height="15" rx="1.200"/>', arr: '<path d="M19 5.300v13.400c0 .8-.9 1.200-1.500.7L9 12.800c-.5-.4-.5-1.200 0-1.600l8.500-6.600c.6-.5 1.500-.1 1.500.7Z"/><rect x="4.500" y="4.500" width="3" height="15" rx="1.200"/>' };
const P = { aimes: '<path d="M12 20S4 15.200 4 9.400A4.400 4.400 0 0 1 12 7a4.400 4.400 0 0 1 8 2.400C20 15.200 12 20 12 20Z"/>', dj: '<path d="M4 10v4M8 7v10M12 4v16M16 8v8M20 10v4"/>', liste: '<path d="M4 6h16M4 11h16M4 16h9M17 14v7l4-3.500z"/>' };
const ic = n => `<svg class="${F[n] ? 'p' : ''}" viewBox="0 0 24 24" aria-hidden="true">${F[n] || P[n]}</svg>`, ecrire = (e, t) => { if (e.textContent !== t) e.textContent = t; }, dodo = ms => new Promise(r => setTimeout(r, ms));
let td; const dit = (m, d = 4000) => { $('#dit').textContent = m; $('#dit').classList.add('on'); clearTimeout(td); td = setTimeout(() => $('#dit').classList.remove('on'), d); };

/* ---------- Le son sort de ce téléphone ---------- */
// Sans cela, une playlist lancée en voiture partirait sur la dernière enceinte utilisée, à la maison.
const nomIci = app.nom().toLowerCase(), tel = l => l.filter(a => /phone/i.test(a.type || '')), ceTel = l => { const t = tel(l); return t.find(a => (a.nom || '').toLowerCase() === nomIci) || t.find(a => a.actif) || t[0] || null; };
sp.preferer(ceTel);
const ailleurs = () => E.joue && E.app && !ceTel([E.app]);

/* ---------- Affichage ---------- */
let vu = '', H = 262, C = .03, ouvert = false, tf, version = '', maj = '', attente = null, muet = false;
function poser(h, c) { H = h; C = c; document.body.style.setProperty('--h', h); document.body.style.setProperty('--c', c); peindre(); }
function ajuste() { const t = $('#titre'); t.style.fontSize = ''; if (ouvert) return; for (let n = 50; n >= 32; n -= 2) { t.style.fontSize = n + 'px'; if (t.scrollHeight <= t.clientHeight + n * .5 && t.scrollWidth <= t.clientWidth + 1) break; } }
function ouvrir(oui) { if (!E.piste) oui = true; clearTimeout(tf); if (oui && E.piste) tf = setTimeout(() => ouvrir(false), 9000); if (oui === ouvert) return; ouvert = oui; document.body.classList.toggle('ouvert', oui); if (oui) stations(); ajuste(); note(); }
function note() {
  // Une seule chose à la fois, la plus utile d'abord.
  const [t, a] = attente ? ['Spotify est fermé. Touche ici pour l’ouvrir, puis reviens.', 'spotify'] : ailleurs() ? [`Joue sur ${E.app.nom}. Touche pour écouter ici.`, 'ici'] : E.panne ? [E.panne, 'relire'] : maj ? [maj, 'maj'] : version ? [`Version ${version} disponible. À l’arrêt, touche ici.`, 'maj'] : ['', ''], n = $('#note');
  ecrire(n, t); n.dataset.a = a; n.hidden = !t || ouvert && !attente && !!E.piste; $('#outils').style.visibility = n.hidden ? '' : 'hidden';
}
// D'un titre à l'autre : l'ancienne pochette part d'un côté, la nouvelle arrive de l'autre, en un quart de seconde. Si les appuis s'enchaînent, le
// mouvement se raccourcit pour suivre le doigt. Les deux suivantes et la précédente sont déjà chargées.
const pretes = new Map(); let dernier = 0, dessus = null;
const preparer = p => { if (!p?.img) return null; let i = pretes.get(p.img); if (!i) { i = new Image(); i.alt = ''; i.src = p.img; i.pret = i.decode().then(() => { i.la = true; }, () => { pretes.delete(p.img); }); pretes.set(p.img, i); if (pretes.size > 12) pretes.delete(pretes.keys().next().value); if (p.vig) teinteDeImage(p.vig); } return i; };
function changer(p, anime) {
  const z = $('#cov'), i = preparer(p), vite = Date.now() - dernier < 450, d = E.sens; dernier = Date.now(); z.hidden = !i;
  if (dessus !== i) for (const v of [...z.children]) if (v !== dessus) v.remove();
  const poserLa = () => {
    if (vu !== p.uri || dessus === i) return; const v = dessus; dessus = i; for (const a of i.getAnimations()) a.cancel(); z.append(i);
    if (!v) return; if (!anime || matchMedia('(prefers-reduced-motion:reduce)').matches) return v.remove();
    const o = { duration: vite ? 130 : 280, easing: 'cubic-bezier(.25,.8,.25,1)' }, de = (x, op) => [{ transform: `translateX(${x})`, opacity: op }, { transform: 'none', opacity: 1 }];
    if (vite) { v.remove(); i.animate(de(d * 16 + '%', .4), o); }
    else { v.animate([{ transform: 'none' }, { transform: `translateX(calc(${-d * 100}% - ${d * 24}px))` }], { ...o, fill: 'forwards' }).finished.then(() => { if (dessus !== v) v.remove(); }, () => {}); i.animate(de(`calc(${d * 100}% + ${d * 24}px)`, 1), o); }
    $('#id').animate(de(d * 28 + 'px', .2), o);
  };
  if (!i) { dessus?.remove(); dessus = null; } else if (i.la) poserLa(); else {
    // Pas encore arrivée (réseau lent) : jamais l'ancienne pochette au-dessus du nouveau titre, une place vide vaut mieux.
    const t = setTimeout(() => { if (vu === p.uri && dessus !== i) { dessus?.remove(); dessus = null; } }, 200); i.pret.then(() => { clearTimeout(t); poserLa(); });
  }
}
// Le cœur : l'état est demandé une fois par titre, quand on s'y arrête. Un appui avant la réponse aime le titre. Pas de message : il cacherait la pochette, et le cœur se remplit.
const aimes = new Map(); let ta;
function coeur() {
  const u = E.piste?.uri || '', b = $('#coeur'), oui = aimes.get(u) === true; b.hidden = !/^spotify:track:/.test(u); if (b.hidden) return; b.setAttribute('aria-pressed', oui); b.setAttribute('aria-label', oui ? 'Retirer des titres aimés' : 'Aimer ce titre');
  if (aimes.has(u) || b.dataset.u === u) return; b.dataset.u = u; clearTimeout(ta); ta = setTimeout(() => sp.api('GET', '/me/library/contains?uris=' + encodeURIComponent(u)).then(r => { if (!aimes.has(u)) aimes.set(u, !!r?.[0]); coeur(); }, () => { if (b.dataset.u === u) b.dataset.u = ''; }), 700);
}
async function aimer() {
  const u = E.piste?.uri, x = aimes.get(u) === true; if (!u) return; aimes.set(u, !x); coeur(); if (!x) $('#coeur svg').animate([{ transform: 'scale(.8)' }, { transform: 'scale(1.12)' }, { transform: 'none' }], 220);
  try { await sp.api(x ? 'DELETE' : 'PUT', '/me/library?uris=' + encodeURIComponent(u)); } catch (e) { aimes.set(u, x); coeur(); throw e; }
}
function montrer() {
  const ok = sp.connecte(), p = E.piste; $('#lien').hidden = ok; $('#jeu').hidden = !ok || !$('#choix').hidden; if (!ok) return relier();
  document.body.classList.toggle('vide', !p); const l = $('#lec'), i = E.joue ? 'pause' : 'lire'; if (l.dataset.i !== i) { l.dataset.i = i; l.innerHTML = ic(i); }
  if (!p) { ecrire($('#titre'), 'Rien en lecture'); ecrire($('#qui'), 'Choisis une playlist'); ouvrir(true); }
  else if (vu !== p.uri) { const premier = !vu; vu = p.uri; ecrire($('#titre'), p.nom); ecrire($('#qui'), p.artistes); changer(p, !premier); if (premier) ouvrir(false); ajuste(); if (p.vig) teinteDeImage(p.vig).then(t => { if (vu === p.uri) poser(t[0], t[1]); }); else poser(262, .03); }
  if (p) for (const s of [sp.dAvant(), E.file[1], E.file[0]]) preparer(s);
  if (ouvert) allumees(); coeur(); note(); peindre(); veille();
}
let liee = false; async function relier() {
  if (liee) return; liee = true;
  try { const l = await attendreLien(() => location.reload(), m => { dit(m); liee = false; relier(); }); $('#code').textContent = l.adresse + '   ' + l.code; } catch (e) { $('#code').textContent = '…'; dit(e.message); setTimeout(() => { liee = false; relier(); }, 5000); }
}

/* ---------- Les six playlists ---------- */
const AIMES = { id: 'aimes', nom: 'Titres aimés' }, MAIA = { id: 'dj', nom: 'DJ Maia' }; let miennes = null, six = null, lancee = '';
try { six = JSON.parse(LS.getItem('sillon.six')); } catch (e) { /* choix abîmé : on repart des premières */ }
const image = s => { if (!s.vig) { const d = document.createElement('span'); d.className = 'v'; d.innerHTML = ic(P[s.id] ? s.id : 'liste'); return d; } const i = new Image(); i.className = 'v'; i.alt = ''; i.src = s.vig; return i; };
async function lireListes() { if (miennes) return miennes; const d = await sp.api('GET', '/me/playlists?limit=50'); return miennes = [AIMES, MAIA, ...(d?.items || []).filter(Boolean).map(p => ({ id: p.uri, nom: p.name, vig: sp.vignettes.petite(p.images) }))]; }
function stations() {
  const z = $('#stations'); z.textContent = ''; const l = six || miennes?.filter(s => s !== MAIA).slice(0, 6);
  if (!l) { const p = document.createElement('p'); p.textContent = 'Tes playlists arrivent…'; z.append(p); lireListes().then(() => { if (ouvert) stations(); }, e => { p.textContent = e.message; setTimeout(() => { if (ouvert && !miennes) stations(); }, 8000); }); return; }
  for (const s of l) { const b = document.createElement('button'), t = document.createElement('b'); b.dataset.a = 'station'; b.dataset.v = s.id; t.textContent = s.nom; b.append(image(s), t); z.append(b); } allumees();
}
const enCours = () => E.ctx === sp.DJ ? 'dj' : E.ctx && !/:collection$/.test(E.ctx) ? E.ctx : lancee === 'aimes' || /:collection$/.test(E.ctx) ? 'aimes' : '', allumees = () => { const c = enCours(); for (const b of $('#stations').querySelectorAll('button')) b.classList.toggle('on', b.dataset.v === c); };
async function lancer(id) {
  if (id === 'aimes') { // Spotify ne laisse pas lancer les titres aimés comme une liste : on en tire au sort, à trois endroits différents.
    const page = o => sp.api('GET', '/me/tracks?limit=50&offset=' + o), a = await page(0), n = a?.total || 0, l = [a]; if (n > 50) { const au = () => 50 + Math.floor(Math.random() * Math.max(1, n - 99)), x = au(), y = au(); l.push(...await Promise.all([...new Set([x, y])].map(page))); }
    const u = [...new Set(l.flatMap(d => d?.items || []).map(i => i.track || i.item).filter(t => t && !t.is_local && t.is_playable !== false).map(t => t.uri))]; for (let i = u.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [u[i], u[j]] = [u[j], u[i]]; }
    if (!u.length) throw new sp.Souci('Tu n’as pas encore de titres aimés.'); await sp.jouer({ uris: u });
  } else if (id === 'dj') { try { await sp.jouer({ context_uri: sp.DJ }); } catch (e) { if (/absent|reseau|connexion|quota/.test(e.code)) throw e; dit('Maia se lance depuis Spotify.'); app.ouvrirSpotify(sp.DJ); } }
  else await sp.jouer({ context_uri: id });
  lancee = id; allumees();
}

/* ---------- Choisir les six (à l'arrêt) ---------- */
let pris = [];
async function choisir() {
  clearTimeout(tf); const l = await lireListes(); pris = (six || l.filter(s => s !== MAIA).slice(0, 6)).map(s => s.id).filter(i => l.some(s => s.id === i)); $('#choix').hidden = false; $('#jeu').hidden = true; const z = $('#liste'); z.textContent = '';
  for (const s of l) { const b = document.createElement('button'), t = document.createElement('b'); b.dataset.a = 'prendre'; b.dataset.v = s.id; t.textContent = s.nom; b.append(image(s), t, document.createElement('i')); z.append(b); } z.scrollTop = 0; cocher();
}
function cocher() { for (const b of $('#liste').children) { const n = pris.indexOf(b.dataset.v); b.setAttribute('aria-pressed', n >= 0); b.lastChild.textContent = n >= 0 ? n + 1 : ''; } $('#compte').textContent = pris.length < 6 ? `Dans l’ordre où tu les touches. ${pris.length} sur 6.` : 'Six choisies. Touches-en une pour la retirer.'; }
const fermerChoix = () => { $('#choix').hidden = true; montrer(); ouvrir(true); stations(); };

/* ---------- La vague : l'avancement, sans animation ---------- */
const M = lumiere('gl', () => { $('#gl').hidden = true; }); let peint = '';
function peindre() {
  if (!M.va || document.hidden) return; const p = E.piste, x = p && p.duree ? sp.position() / p.duree : 0, cle = [Math.round(x * innerWidth), H, C, vu, innerHeight].join(); if (cle === peint) return; peint = cle;
  const c = Math.max(.05, C * 1.7), t = [...vu].reduce((a, k) => (a * 31 + k.charCodeAt(0)) % 997, 7) / 9;
  M.peindre({ p: p ? x : -.2, v: .4, n: .3, t, s: 0, A: okl(.5, c, H), B: okl(.4, c, H + 34), C: okl(.8, Math.max(.03, C * .9), H), D: [0, 0, 0] }, Math.min(1.5, devicePixelRatio || 1));
}
let bouge = 0, arret = Date.now(), eveille = true;
// En pause depuis dix minutes, l'écran a de nouveau le droit de s'éteindre : le téléphone a sans doute été oublié là.
function veille() { if (E.joue) arret = Date.now(); const v = !sp.connecte() || Date.now() - arret < 6e5; if (v !== eveille) { eveille = v; app.eveiller(v); } }
function seconde() {
  const d = new Date(); ecrire($('#heure'), d.getHours() + ':' + String(d.getMinutes()).padStart(2, '0')); if (!sp.connecte()) return; peindre(); veille();
  // Tout glisse de quelques points chaque minute, pour ne pas marquer l'écran.
  if (d.getMinutes() !== bouge) { bouge = d.getMinutes(); $('#tout').style.transform = `translate(${[0, 2, 3, 2, 0, -2, -3, -2][bouge % 8]}px,${[0, 1, 2, 3, 2, 1][bouge % 6]}px)`; }
}

/* ---------- Lumière de l'écran ---------- */
const LUM = [['Lumière auto', -1], ['Lumière douce', .35], ['Lumière basse', .12]]; let lum = (+LS.getItem('sillon.lumiere') || 0) % 3; const eclairer = () => { $('#outils [data-a=lumiere]').textContent = LUM[lum][0]; app.luminosite(LUM[lum][1]); };

/* ---------- Commandes ---------- */
// Pas de réseau ou Spotify endormi : la touche de lecture d'Android marche quand même, comme celle du volant.
const touche = n => { app.touche(n); if (n === 'lec') { E.joue = !E.joue; } sp.releve(2500); montrer(); };
async function commande(n) { try { await { lec: sp.lecture, av: sp.suivant, arr: sp.precedent }[n](); } catch (e) { if (e.code === 'absent' && n === 'lec') return reveiller(() => sp.lecture()); if (!/absent|reseau/.test(e.code) && e.code !== 404) throw e; touche(n); } }
// Spotify n'est pas annoncé sur ce téléphone : on le réveille, on attend qu'il apparaisse, sinon on propose de l'ouvrir.
async function reveiller(f) {
  if (muet) return; muet = true; dit('Réveil de Spotify…', 9000);
  try { app.touche('jouer'); for (let i = 0; i < 6; i++) { await dodo(1200); if (ceTel(await sp.appareils())) { attente = null; $('#dit').classList.remove('on'); return await f(); } } attente = f; $('#dit').classList.remove('on'); ouvrir(true); } finally { muet = false; note(); }
}
const avecSpotify = async f => { try { await f(); } catch (e) { if (e.code !== 'absent') throw e; await reveiller(f); } };
const A = {
  lec: () => commande('lec'), av: () => commande('av'), arr: () => commande('arr'), aime: aimer,
  station: v => avecSpotify(() => lancer(v)).then(() => { if (!attente) ouvrir(false); }), choisir, lumiere: () => { lum = (lum + 1) % 3; LS.setItem('sillon.lumiere', lum); eclairer(); ouvrir(true); },
  prendre: v => { const i = pris.indexOf(v); if (i >= 0) pris.splice(i, 1); else if (pris.length < 6) pris.push(v); else return dit('Six au plus : retires-en une d’abord.'); cocher(); },
  fini: () => { if (!pris.length) return dit('Choisis au moins une playlist.'); six = pris.map(i => miennes.find(s => s.id === i)); LS.setItem('sillon.six', JSON.stringify(six)); fermerChoix(); },
  connexion: () => sp.seConnecter($('#cid').value), spotify: () => app.ouvrirSpotify(''), ici: () => avecSpotify(async () => { const t = ceTel(await sp.appareils()); if (!t) throw new sp.Souci('', 'absent'); await sp.transferer(t.id); }), relire: () => sp.releve(100), maj: () => app.installerMaj()
};
addEventListener('click', async e => {
  const b = e.target.closest('button'); if (!b) return; app.toc(); if (b.id === 'tete') return ouvrir(!ouvert); if (ouvert && b.closest('#cmd')) ouvrir(true);
  try { await A[b.dataset.a]?.(b.dataset.v); } catch (x) { dit(x instanceof sp.Souci ? x.message : 'Quelque chose n’a pas marché. Réessaie.'); if (x.code === 'connexion') montrer(); }
});
// Ce que Spotify annonce sur ce téléphone, par exemple après un bouton du volant.
window.spotifyDit = (quoi, uri, joue, pos) => { if (quoi === 'titre') sp.annonce(uri); else sp.annonceEtat(uri, joue, pos); };
window.retourAppareil = () => { if (!$('#choix').hidden) { fermerChoix(); return true; } if (ouvert && E.piste) { ouvrir(false); return true; } return false; };

/* ---------- Nouvelle version, retour dans l'appli ---------- */
let cherche = 0; const chercher = () => { cherche = Date.now(); app.chercherMaj(); };
window.majDispo = v => { version = v; $('#lien [data-a=maj]').hidden = false; note(); }; window.majEtat = (e, t) => { maj = e === 'non' ? '' : t; dit(t, e === 'non' ? 9000 : 6000); note(); };
window.revenu = () => { eclairer(); if (Date.now() - cherche > 6e5) chercher(); const f = attente; if (f) { attente = null; note(); reveiller(f).catch(e => dit(e.message)); } };

$('#coeur').innerHTML = ic('aimes'); for (const b of document.querySelectorAll('#cmd [data-a]')) if (F[b.dataset.a]) b.innerHTML = ic(b.dataset.a);
// Retour de la page de connexion de Spotify, ouverte depuis ce téléphone.
let rate; try { await sp.retourConnexion(); } catch (e) { rate = e; } $('#cid').value = sp.client(); if (rate) dit(rate instanceof sp.Souci ? rate.message : 'La connexion n’a pas abouti. Recommence.', 9000);
sp.surChangement(montrer, dit, montrer); eclairer(); seconde(); montrer(); sp.releve(300); setInterval(seconde, 1000); if (sp.connecte()) lireListes().catch(() => {}); chercher(); setInterval(chercher, 36e5);
document.addEventListener('visibilitychange', () => { peint = ''; peindre(); }); addEventListener('resize', () => { ajuste(); peindre(); }); if (document.fonts) document.fonts.load('600 50px "Mona Sans"').then(ajuste, () => {});
