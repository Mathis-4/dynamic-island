// « Les demandes », côté tablette : les invités proposent un titre depuis leur téléphone, Mathis accepte, refuse, ou laisse tout passer.
// Les invités ne parlent qu'à Demandes.java, qui ne transmet que trois questions. Ici on interroge Spotify à leur place, sans rien leur donner du compte.
import * as sp from './spotify.js';
import { dessinQr } from './qr.js';
import { parolesDe } from './paroles.js';
const E = sp.E, CLE = 'sillon.demandes', DUREE = 14 * 36e5, PLACE = 3;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => '&#' + c.charCodeAt(0) + ';');
// l : { n, p (titre), nom (prénom), ip, etat: attente | envoi | file | joue | fini | non, t }
export const D = { ouvert: false, auto: false, code: '', adresse: '', l: [], n: 0, debut: 0, kara: true, notes: [] };
let redessiner = () => {}, annoncer = () => {};
// Karaoké. notes : { nom, note (null si trop court pour une note), titre, uri, d (secondes chantées), t } ; chants : ceux qui chantent en ce moment, par numéro.
const PAGE = 'https://mathis-4.github.io/dynamic-island/sillon/karaoke/', chants = new Map(); let enLigne = false, essaye = 0, nc = 0, neuve = null;
const garder = () => localStorage.setItem(CLE, JSON.stringify({ ...D, adresse: '' }));
export const nb = () => D.ouvert ? D.l.filter(x => x.etat === 'attente').length : 0;
const vivante = x => ['attente', 'envoi', 'file'].includes(x.etat);
/** Qui a proposé ce titre, s'il vient d'une demande acceptée. */
export const par = uri => { const x = uri && D.l.find(x => x.p.uri === uri && (x.etat === 'file' || x.etat === 'joue')); return x ? x.nom : ''; };
const adresse = () => D.adresse ? `${D.adresse}/${D.code}` : '';

/** Ce que la télé doit savoir : le code à montrer, qui a proposé quoi, et le décalage des paroles réglé ici. */
export function dire() {
  if (D.adresse) window.Appareil.etatDemandes(JSON.stringify({ ouvert: D.ouvert, cale: sp.cale.tout(), nb: nb(), chant: D.ouvert && D.kara ? { qui: chanteurs(), neuve, top: classement().slice(0, 5) } : undefined, par: Object.fromEntries(D.l.filter(x => x.etat === 'file' || x.etat === 'joue').map(x => [x.p.uri, x.nom])) }), nb());
}
function noter() { garder(); dire(); redessiner(); }
// La porte s'ouvre dès que Sillon est affiché, pour la télé ; les invités, eux, n'y trouvent rien tant que les demandes sont fermées.
function porte() {
  if (!D.code) D.code = Array.from(crypto.getRandomValues(new Uint8Array(4)), x => 'abcdefghjkmnpqrstuvwxyz23456789'[x % 31]).join('');
  garder(); D.adresse = window.Appareil.ouvrirPorte(D.code); dire(); return D.adresse;
}
window.reprise = () => { porte(); };
function ouvrir() {
  if (!porte()) { D.ouvert = false; throw new sp.Souci('La tablette n’est pas sur le Wi-Fi : les invités ne pourraient pas la joindre.'); }
  if (!D.ouvert) { D.debut = Date.now(); D.l = []; neuve = null; chants.clear(); } D.ouvert = true; window.Appareil.veiller(true); noter();
}
// Le code change : celui que les invités ont gardé ne mène plus nulle part.
function fermer() { window.Appareil.veiller(false); window.Appareil.fermerPorte(); Object.assign(D, { ouvert: false, adresse: '', code: '', l: [] }); neuve = null; chants.clear(); porte(); garder(); redessiner(); }

async function accepter(x) {
  if (x.etat !== 'attente') return; x.etat = 'envoi'; redessiner();
  try { await sp.ajouter(x.p); x.etat = 'file'; x.t = Date.now(); } catch (e) { x.etat = 'attente'; noter(); throw e; }
  noter();
}
export const actions = {
  dOuvrir: () => { ouvrir(); }, dFermer: () => { fermer(); annoncer('Les demandes sont fermées'); },
  dAuto: () => { D.auto = !D.auto; noter(); if (D.auto) return tous(); },
  dKara: () => { D.kara = !D.kara; if (!D.kara) chants.clear(); else essaye = 0; pretAChanter(); noter(); },
  dZero: () => { if (!sur) { sur = setTimeout(() => { sur = 0; redessiner(); }, 4000); return redessiner(); } clearTimeout(sur); sur = 0; D.notes = []; neuve = null; noter(); annoncer('Les scores sont effacés'); },
  dOui: async n => { const x = D.l.find(x => x.n === +n); if (x) { await accepter(x); annoncer(`${x.p.nom} : ajouté à la file`); } },
  dNon: n => { const x = D.l.find(x => x.n === +n); if (x && x.etat === 'attente') { x.etat = 'non'; noter(); } },
};
async function tous() { for (const x of D.l.filter(x => x.etat === 'attente')) await accepter(x); }

/* ---------- Ce que demandent les téléphones ---------- */
const trouves = new Map(), cherches = new Map(); let passages = [];
const quand = new Map();
async function cherche(ip, q) {
  q = q.trim().replace(/\s+/g, ' ').slice(0, 80); if (q.length < 2) return { l: [] };
  const cle = q.toLowerCase(), c = cherches.get(cle), t = Date.now(); if (c && t - c.t < 6e5) return { l: c.l };
  // La limite de demandes de Spotify est commune à toute la soirée : les invités n'en prennent qu'une part, pour ne jamais bloquer la tablette.
  passages = passages.filter(x => t - x < 30e3); if (t - (quand.get(ip) || 0) < 1200 || passages.length >= 12) return { souci: 'Beaucoup de recherches en même temps. Réessaie dans quelques secondes.' };
  quand.set(ip, t); passages.push(t);
  const d = await sp.api('GET', '/search?' + new URLSearchParams({ q, type: 'track', limit: 10 })), l = (d.tracks?.items || []).filter(x => x && x.is_playable !== false).map(x => { const p = sp.piste(x); trouves.set(p.uri, p); return { uri: p.uri, nom: p.nom, artistes: p.artistes, img: p.vig, explicite: !!x.explicit }; });
  if (cherches.size > 200) cherches.clear(); if (trouves.size > 2000) { trouves.clear(); cherches.clear(); } cherches.set(cle, { t, l }); return { l };
}
const propre = nom => nom.replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g, '').trim().slice(0, 20);
function demande(ip, uri, nom) {
  const p = trouves.get(uri); nom = propre(nom); if (!nom) return { souci: 'Écris ton prénom d’abord.' }; if (!p) return { souci: 'Cherche ce titre de nouveau.' };
  if (E.joue && E.piste?.uri === uri) return { souci: 'Ce titre passe en ce moment.' };
  if (D.l.some(x => vivante(x) && x.p.uri === uri)) return { souci: 'Ce titre a déjà été proposé.' };
  if (D.l.filter(x => vivante(x) && x.ip === ip).length >= PLACE) return { souci: `Tu as déjà ${PLACE} titres en attente. Tu pourras en proposer un autre quand l’un d’eux sera passé.` };
  if (D.l.filter(x => x.etat === 'attente').length >= 60) return { souci: 'Il y a déjà beaucoup de demandes. Réessaie plus tard.' };
  const x = { n: ++D.n, p, nom, ip, etat: 'attente', t: Date.now() }; D.l.push(x); if (D.l.length > 300) D.l.splice(0, D.l.findIndex(y => !vivante(y)) + 1);
  noter(); if (D.auto) accepter(x).catch(e => annoncer(e.message)); else annoncer(`${nom} propose ${p.nom}`); return suivi(ip);
}
/* ---------- Karaoké ---------- */
// Le téléphone de l'invité écoute et juge, sur une page en ligne (le micro exige une adresse sécurisée). Aucun son ne vient ici : seulement une note.
const chanteurs = () => [...new Set([...chants.values()].map(x => x.nom))];
/** La meilleure note de chacun, de la plus haute à la plus basse. */
function classement() { const m = new Map(); for (const x of D.notes) { if (x.note === null) continue; const k = x.nom.toLowerCase(); if (!m.has(k) || m.get(k).note < x.note) m.set(k, x); } return [...m.values()].sort((a, b) => b.note - a.note).map(x => ({ nom: x.nom, note: x.note })); }
/** Une ligne par prénom, majuscules ou non. Une chanson reprise après un arrêt compte une fois ; son temps s'ajoute. */
function tableau() {
  const m = new Map(); for (const x of D.notes) { const k = x.nom.toLowerCase(), y = m.get(k) || { nom: x.nom, notes: [], titres: new Set(), d: 0, mieux: null }; m.set(k, y); y.d += x.d || 0; y.titres.add(x.uri || x.titre); if (x.note !== null) { y.notes.push(x.note); if (!y.mieux || x.note > y.mieux.note) y.mieux = x; } }
  return [...m.values()].map(y => ({ ...y, moyenne: y.notes.length ? Math.round(y.notes.reduce((a, b) => a + b, 0) / y.notes.length) : null })).sort((a, b) => (b.mieux?.note ?? -1) - (a.mieux?.note ?? -1) || b.d - a.d);
}
const temps = s => s < 60 ? s + ' s' : s < 3600 ? Math.floor(s / 60) + ' min ' + String(s % 60).padStart(2, '0') : Math.floor(s / 3600) + ' h ' + String(Math.floor(s % 3600 / 60)).padStart(2, '0');
let sur = 0; // « Remettre à zéro » se touche deux fois
export function scores() {
  const l = tableau(), k = chanteurs(); if (!l.length) return `<h1>Scores du karaoké</h1><p class="doux">${k.length ? esc(k.join(', ')) + (k.length > 1 ? ' chantent en ce moment.' : ' chante en ce moment.') : 'Personne n’a encore chanté.'} Chaque prénom apparaîtra ici avec ses notes et son temps au micro.</p>`;
  const total = l.reduce((a, y) => a + y.d, 0);
  return `<div class="sct"><div><h1>Scores du karaoké</h1><p class="doux">${l.length + (l.length > 1 ? ' chanteurs' : ' chanteur')} · ${temps(total)} de chant${k.length ? ' · au micro : ' + esc(k.join(', ')) : ''}</p></div><button class="b" data-a="dZero">${sur ? 'Toucher encore pour tout effacer' : 'Remettre à zéro'}</button></div>
<table><thead><tr><th scope="col"></th><th scope="col">Prénom</th><th scope="col">Meilleure note</th><th scope="col">Moyenne</th><th scope="col">Chansons</th><th scope="col">Temps au micro</th></tr></thead><tbody>${l.map((y, i) => `<tr><td>${y.mieux ? i + 1 : ''}</td><th scope="row">${esc(y.nom)}${y.mieux ? `<small>${esc(y.mieux.titre)}</small>` : ''}</th><td class="kn">${y.mieux ? y.mieux.note : '–'}</td><td>${y.moyenne ?? '–'}</td><td>${y.titres.size}</td><td>${temps(y.d)}</td></tr>`).join('')}</tbody></table>`;
}
async function joindre() { essaye = Date.now(); try { enLigne = (await fetch(PAGE, { cache: 'no-store', signal: AbortSignal.timeout(10000) })).ok; } catch { enLigne = false; } if (enLigne) redessiner(); }
/** Les paroles du titre en cours, s'il reste de quoi chanter. */
function pretAChanter() {
  if (!D.ouvert || !D.kara) return null; if (!enLigne) { if (Date.now() - essaye > 6e4) joindre(); return null; }
  const p = E.piste; if (!p || !E.joue) return null; const l = parolesDe(p, redessiner), s = sp.instant(); return l && l.filter(x => x.x && x.t > s + 8).length >= 8 ? l : null;
}
/** Ce que l'invité voit dans « Chanter » : le titre, ou pourquoi il faut attendre. null : karaoké coupé ou page du micro absente, la page ne parle alors que de proposer. */
function chantable() {
  const l = pretAChanter(), p = E.piste, nom = p && `« ${p.nom} »`; if (!D.kara || !enLigne) return null; if (l) return { nom: p.nom, artistes: p.artistes };
  const v = p && E.joue ? parolesDe(p, redessiner) : 0; return { non: v === 0 ? 'Aucune musique en ce moment. Tu pourras chanter dès qu’un titre passera.' : (v === undefined ? `Recherche des paroles de ${nom}…` : v ? `${nom} est presque fini. Prépare-toi pour le suivant : le bouton apparaîtra ici.` : `${nom} n’a pas de paroles, on ne peut pas le chanter. Le bouton apparaîtra ici dès qu’un titre en aura.`) };
}
function chante(ip, nom) {
  nom = propre(nom); if (!nom) return { souci: 'Écris ton prénom d’abord.' }; const l = pretAChanter(), p = E.piste; if (!l) return { souci: 'Ce titre ne peut plus être chanté. Attends le suivant.' };
  if (chants.size >= 20) return { souci: 'Beaucoup de monde chante déjà. Attends le prochain titre.' };
  for (const [k, x] of chants) if (x.ip === ip && x.nom === nom) chants.delete(k); const n = String(++nc % 1e3) + String(Math.floor(Math.random() * 1e5)).padStart(5, '0'); chants.set(n, { nom, ip, uri: p.uri, titre: p.nom, t: Date.now() }); noter();
  return { page: PAGE, s: n, n: nom, t: p.nom, a: p.artistes, d: p.duree / 1000, i: sp.instant(), l: l.map(x => [x.t, x.x]) };
}
function rendu(ip, q) {
  const [n, ...v] = q.split('.'), x = chants.get(n); if (!x || x.ip !== ip) return {}; chants.delete(n);
  // Le temps chanté, annoncé par le téléphone, ne peut pas dépasser le temps passé depuis « Chanter ».
  const vide = v[0] === 'x', d = Math.min(/^\d{1,4}$/.test(v[vide ? 1 : 4]) ? +v[vide ? 1 : 4] : 0, Math.round((Date.now() - x.t) / 1000)), inscrire = note => { D.notes.push({ nom: x.nom, note, titre: x.titre, uri: x.uri, d, t: Date.now() }); if (D.notes.length > 500) D.notes.shift(); };
  if (vide || v.length < 4 || v.length > 5 || !v.slice(0, 4).every(y => /^\d{1,3}$/.test(y) && +y <= 100) || Date.now() - x.t < 20e3) { if (vide && d >= 5) inscrire(null); noter(); return {}; }
  const note = +v[0]; inscrire(note); neuve = { n: Date.now(), nom: x.nom, note, titre: x.titre }; noter(); annoncer(`${x.nom} : ${note} sur 100`);
  const c = classement(), moi = c.findIndex(y => y.nom.toLowerCase() === x.nom.toLowerCase()); return { note, rang: c.filter(y => y.note > c[moi].note).length + 1, sur: c.length, top: c.slice(0, 5).map((y, i) => ({ ...y, moi: i === moi })) };
}
// Qui a fermé la page sans revenir ne chante plus une minute après la fin du titre.
function oublier() { let o = false; for (const [k, x] of chants) if (E.piste?.uri === x.uri) x.vu = Date.now(); else if (Date.now() - (x.vu || x.t) > 6e4) { chants.delete(k); o = true; } return o; }
const suivi = ip => ({ chant: chantable(),  place: Math.max(0, PLACE - D.l.filter(x => vivante(x) && x.ip === ip).length), miens: D.l.filter(x => x.ip === ip).slice(-12).reverse().map(x => ({ nom: x.p.nom, artistes: x.p.artistes, etat: x.etat })) });
window.demandeInvite = async (id, quoi, ip, q, prenom) => {
  let r; try { r = !D.ouvert ? { ferme: true } : quoi === 'cherche' ? await cherche(ip, q) : quoi === 'demande' ? demande(ip, q, prenom) : quoi === 'chante' ? chante(ip, prenom) : quoi === 'note' ? rendu(ip, q) : suivi(ip); } catch (e) { r = { souci: 'Spotify ne répond pas pour l’instant. Réessaie dans un moment.' }; }
  window.Appareil.repondreInvite(id, JSON.stringify(r));
};

/* ---------- Suivi de la lecture, et écran ---------- */
export function suivre() {
  if (!D.ouvert) return; const u = E.piste?.uri; let neuf = oublier(); pretAChanter();
  for (const x of D.l) { if (x.etat === 'joue' && x.p.uri !== u) { x.etat = 'fini'; neuf = true; } else if (x.etat === 'file' && Date.now() - x.t > 4 * 36e5) { x.etat = 'fini'; neuf = true; } }
  const x = D.l.find(x => x.etat === 'file' && x.p.uri === u); if (x) { x.etat = 'joue'; neuf = true; } if (neuf) noter();
}
const vig = p => p.vig ? `<img class="vig" src="${esc(p.vig)}" alt="" loading="lazy">` : '<span class="vig rien"></span>';
const ligne = (x, fin) => `<div class="dem">${vig(x.p)}<div><b>${esc(x.p.nom)}</b><small>${esc(x.p.artistes)}</small><small class="de">${esc(x.nom)}</small></div>${fin}</div>`;
export function ecran() {
  if (!D.ouvert) return `<div class="dvide"><h2>Les demandes</h2><p>Tes invités proposent des titres depuis leur téléphone, sans compte ni appli. Tu acceptes ou tu refuses ici.</p><p class="doux">Il leur faut ton Wi-Fi, le même que la tablette. Un code à scanner s’affiche ici et sur la télé. Trois titres en attente au plus par personne.</p><button class="b pr" data-a="dOuvrir">Ouvrir les demandes</button></div>`;
  const a = D.l.filter(x => x.etat === 'attente' || x.etat === 'envoi'), f = D.l.filter(x => x.etat === 'file' || x.etat === 'joue');
  const c = classement(), k = chanteurs(), kd = !D.kara ? '' : k.length ? k.join(', ') + (k.length > 1 ? ' chantent' : ' chante') : !enLigne ? 'La page du micro n’est pas encore en ligne' : pretAChanter() ? 'Ce titre peut être chanté' : 'Pas ce titre : pas de paroles, ou presque fini';
  return `<div class="dtete">${dessinQr('http://' + adresse())}<div><p>Tes invités scannent ce code.</p><p class="doux">${esc(adresse())}</p><div class="bs"><button class="b" data-a="dAuto" role="switch" aria-checked="${D.auto}"><i class="cran"></i>Tout accepter</button><button class="b" data-a="dFermer">Fermer</button></div></div></div><div class="dkara"><button class="b" data-a="dKara" role="switch" aria-checked="${D.kara}"><i class="cran"></i>Karaoké</button><small>${esc(kd)}</small>${D.notes.length ? '<button class="b vs" data-a="v" data-v="scores">Scores</button>' : ''}</div>`
    + a.map(x => ligne(x, `<span class="ch"><button class="b" data-a="dNon" data-v="${x.n}" ${x.etat === 'envoi' ? 'disabled' : ''}>Refuser</button><button class="b pr" data-a="dOui" data-v="${x.n}" ${x.etat === 'envoi' ? 'disabled' : ''}>Accepter</button></span>`)).join('')
    + (a.length ? '' : `<p class="attente">${D.auto ? 'Les titres proposés vont directement dans la file.' : 'Aucune demande à accepter.'}</p>`)
    + (f.length ? `<p class="suite">Dans la file</p>${f.map(x => ligne(x, `<small class="doux">${x.etat === 'joue' ? 'En ce moment' : ''}</small>`)).join('')}` : '')
    + (c.length ? `<p class="suite">Classement du karaoké</p>${c.map((x, i) => `<div class="dem"><div><b>${i + 1}. ${esc(x.nom)}</b></div><b class="kn">${x.note}</b></div>`).join('')}` : '');
}
// Les scores survivent à la fermeture des demandes, et s'effacent tout seuls 14 h après la dernière chanson.
function perimer() { if (D.notes.length && Date.now() - (D.notes.at(-1).t || D.debut) > DUREE) { D.notes = []; garder(); redessiner(); } }
export function demarrer(maj, dit) {
  redessiner = maj; annoncer = dit; let g = null; try { g = JSON.parse(localStorage.getItem(CLE)); } catch { /* rien de gardé */ }
  // Sillon rouvert pendant la soirée : mêmes demandes, même code à scanner. Le lendemain, tout est oublié.
  if (g?.ouvert && Date.now() - g.debut < DUREE) { Object.assign(D, g); for (const x of D.l) if (x.etat === 'envoi') x.etat = 'attente'; const relancer = n => { try { ouvrir(); } catch { if (n) setTimeout(relancer, 5000, n - 1); } }; D.ouvert = true; relancer(12); } else if (g) D.auto = !!g.auto, D.kara = g.kara !== false, D.code = g.code || '', D.notes = g.notes || []; perimer(); if (!D.ouvert) porte(); if (D.kara) joindre();
  setInterval(() => { if (D.ouvert && Date.now() - D.debut > DUREE) fermer(); perimer(); }, 6e4);
}
