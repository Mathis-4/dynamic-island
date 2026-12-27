// « Les demandes », côté tablette : les invités proposent un titre depuis leur téléphone, Mathis accepte, refuse, ou laisse tout passer.
// Les invités ne parlent qu'à Demandes.java, qui ne transmet que trois questions. Ici on interroge Spotify à leur place, sans rien leur donner du compte.
import * as sp from './spotify.js';
import { dessinQr } from './qr.js';
const E = sp.E, CLE = 'sillon.demandes', DUREE = 14 * 36e5, PLACE = 3;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => '&#' + c.charCodeAt(0) + ';');
// l : { n, p (titre), nom (prénom), ip, etat: attente | envoi | file | joue | fini | non, t }
export const D = { ouvert: false, auto: false, code: '', adresse: '', l: [], n: 0, debut: 0 };
let redessiner = () => {}, annoncer = () => {};
const garder = () => localStorage.setItem(CLE, JSON.stringify({ ...D, adresse: '' }));
export const nb = () => D.ouvert ? D.l.filter(x => x.etat === 'attente').length : 0;
const vivante = x => ['attente', 'envoi', 'file'].includes(x.etat);
/** Qui a proposé ce titre, s'il vient d'une demande acceptée. */
export const par = uri => { const x = uri && D.l.find(x => x.p.uri === uri && (x.etat === 'file' || x.etat === 'joue')); return x ? x.nom : ''; };
const adresse = () => D.adresse ? `${D.adresse}/${D.code}` : '';

/** Ce que la télé doit savoir : le code à montrer, qui a proposé quoi, et le décalage des paroles réglé ici. */
export function dire() {
  if (D.adresse) window.Appareil.etatDemandes(JSON.stringify({ ouvert: D.ouvert, cale: sp.cale.tout(), nb: nb(), par: Object.fromEntries(D.l.filter(x => x.etat === 'file' || x.etat === 'joue').map(x => [x.p.uri, x.nom])) }), nb());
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
  if (!D.ouvert) { D.debut = Date.now(); D.l = []; } D.ouvert = true; window.Appareil.veiller(true); noter();
}
// Le code change : celui que les invités ont gardé ne mène plus nulle part.
function fermer() { window.Appareil.veiller(false); window.Appareil.fermerPorte(); Object.assign(D, { ouvert: false, adresse: '', code: '', l: [] }); porte(); garder(); redessiner(); }

async function accepter(x) {
  if (x.etat !== 'attente') return; x.etat = 'envoi'; redessiner();
  try { await sp.ajouter(x.p); x.etat = 'file'; x.t = Date.now(); } catch (e) { x.etat = 'attente'; noter(); throw e; }
  noter();
}
export const actions = {
  dOuvrir: () => { ouvrir(); }, dFermer: () => { fermer(); annoncer('Les demandes sont fermées'); },
  dAuto: () => { D.auto = !D.auto; noter(); if (D.auto) return tous(); },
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
function demande(ip, uri, nom) {
  const p = trouves.get(uri); nom = nom.replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g, '').trim().slice(0, 20); if (!nom) return { souci: 'Écris ton prénom d’abord.' }; if (!p) return { souci: 'Cherche ce titre de nouveau.' };
  if (E.joue && E.piste?.uri === uri) return { souci: 'Ce titre passe en ce moment.' };
  if (D.l.some(x => vivante(x) && x.p.uri === uri)) return { souci: 'Ce titre a déjà été proposé.' };
  if (D.l.filter(x => vivante(x) && x.ip === ip).length >= PLACE) return { souci: `Tu as déjà ${PLACE} titres en attente. Tu pourras en proposer un autre quand l’un d’eux sera passé.` };
  if (D.l.filter(x => x.etat === 'attente').length >= 60) return { souci: 'Il y a déjà beaucoup de demandes. Réessaie plus tard.' };
  const x = { n: ++D.n, p, nom, ip, etat: 'attente', t: Date.now() }; D.l.push(x); if (D.l.length > 300) D.l.splice(0, D.l.findIndex(y => !vivante(y)) + 1);
  noter(); if (D.auto) accepter(x).catch(e => annoncer(e.message)); else annoncer(`${nom} propose ${p.nom}`); return suivi(ip);
}
const suivi = ip => ({ place: Math.max(0, PLACE - D.l.filter(x => vivante(x) && x.ip === ip).length), miens: D.l.filter(x => x.ip === ip).slice(-12).reverse().map(x => ({ nom: x.p.nom, artistes: x.p.artistes, etat: x.etat })) });
window.demandeInvite = async (id, quoi, ip, q, prenom) => {
  let r; try { r = !D.ouvert ? { ferme: true } : quoi === 'cherche' ? await cherche(ip, q) : quoi === 'demande' ? demande(ip, q, prenom) : suivi(ip); } catch (e) { r = { souci: 'Spotify ne répond pas pour l’instant. Réessaie dans un moment.' }; }
  window.Appareil.repondreInvite(id, JSON.stringify(r));
};

/* ---------- Suivi de la lecture, et écran ---------- */
export function suivre() {
  if (!D.ouvert) return; const u = E.piste?.uri; let neuf = false;
  for (const x of D.l) { if (x.etat === 'joue' && x.p.uri !== u) { x.etat = 'fini'; neuf = true; } else if (x.etat === 'file' && Date.now() - x.t > 4 * 36e5) { x.etat = 'fini'; neuf = true; } }
  const x = D.l.find(x => x.etat === 'file' && x.p.uri === u); if (x) { x.etat = 'joue'; neuf = true; } if (neuf) noter();
}
const vig = p => p.vig ? `<img class="vig" src="${esc(p.vig)}" alt="" loading="lazy">` : '<span class="vig rien"></span>';
const ligne = (x, fin) => `<div class="dem">${vig(x.p)}<div><b>${esc(x.p.nom)}</b><small>${esc(x.p.artistes)}</small><small class="de">${esc(x.nom)}</small></div>${fin}</div>`;
export function ecran() {
  if (!D.ouvert) return `<div class="dvide"><h2>Les demandes</h2><p>Tes invités proposent des titres depuis leur téléphone, sans compte ni appli. Tu acceptes ou tu refuses ici.</p><p class="doux">Il leur faut ton Wi-Fi, le même que la tablette. Un code à scanner s’affiche ici et sur la télé. Trois titres en attente au plus par personne.</p><button class="b pr" data-a="dOuvrir">Ouvrir les demandes</button></div>`;
  const a = D.l.filter(x => x.etat === 'attente' || x.etat === 'envoi'), f = D.l.filter(x => x.etat === 'file' || x.etat === 'joue');
  return `<div class="dtete">${dessinQr('http://' + adresse())}<div><p>Tes invités scannent ce code.</p><p class="doux">${esc(adresse())}</p><div class="bs"><button class="b" data-a="dAuto" role="switch" aria-checked="${D.auto}"><i class="cran"></i>Tout accepter</button><button class="b" data-a="dFermer">Fermer</button></div></div></div>`
    + a.map(x => ligne(x, `<span class="ch"><button class="b" data-a="dNon" data-v="${x.n}" ${x.etat === 'envoi' ? 'disabled' : ''}>Refuser</button><button class="b pr" data-a="dOui" data-v="${x.n}" ${x.etat === 'envoi' ? 'disabled' : ''}>Accepter</button></span>`)).join('')
    + (a.length ? '' : `<p class="attente">${D.auto ? 'Les titres proposés vont directement dans la file.' : 'Aucune demande à accepter.'}</p>`)
    + (f.length ? `<p class="suite">Dans la file</p>${f.map(x => ligne(x, `<small class="doux">${x.etat === 'joue' ? 'En ce moment' : ''}</small>`)).join('')}` : '');
}
export function demarrer(maj, dit) {
  redessiner = maj; annoncer = dit; let g = null; try { g = JSON.parse(localStorage.getItem(CLE)); } catch { /* rien de gardé */ }
  // Sillon rouvert pendant la soirée : mêmes demandes, même code à scanner. Le lendemain, tout est oublié.
  if (g?.ouvert && Date.now() - g.debut < DUREE) { Object.assign(D, g); for (const x of D.l) if (x.etat === 'envoi') x.etat = 'attente'; const relancer = n => { try { ouvrir(); } catch { if (n) setTimeout(relancer, 5000, n - 1); } }; D.ouvert = true; relancer(12); } else if (g) D.auto = !!g.auto, D.code = g.code || ''; if (!D.ouvert) porte();
  setInterval(() => { if (D.ouvert && Date.now() - D.debut > DUREE) fermer(); }, 6e4);
}
