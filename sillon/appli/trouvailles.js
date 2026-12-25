// Trouvailles : trois façons de retomber sur sa musique. Des règles simples (dates, durées, cœurs),
// aucune IA, rien n'est gardé après la fermeture.
import * as sp from './spotify.js';
export const TR = { min: 30, vivier: null, compo: null, disques: [], n: 0, souvenirs: null, quand: '', erreur: '', va: false };
const LOT = 40, JOUR = 864e5, pages = new Map();
let total = 0;
async function lot(n) {
  if (!pages.has(n)) {
    const d = await sp.api('GET', `/me/tracks?limit=${LOT}&offset=${n * LOT}`); total = d.total || 0;
    pages.set(n, (d.items || []).map(x => ({ p: sp.piste(x.item || x.track), le: Date.parse(x.added_at) })).filter(x => x.p));
  }
  return pages.get(n);
}
const melange = l => { l = [...l]; for (let i = l.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [l[i], l[j]] = [l[j], l[i]]; } return l; };

// Des titres de la liste dont la somme des durées approche la cible sans la dépasser.
export function composer(l, cible) {
  let mieux = { s: 0, r: [] };
  for (let e = 0; e < 600 && cible - mieux.s > 1500; e++) {
    let s = 0; const r = [];
    for (const p of melange(l)) if (s + p.duree <= cible) { r.push(p); s += p.duree; }
    if (s > mieux.s) mieux = { s, r };
  }
  return mieux;
}
export const recomposer = () => { TR.compo = composer(TR.vivier || [], TR.min * 6e4); };

// Titres aimés : du plus récent au plus ancien. On cherche la bonne page par moitiés, sans tout lire.
export async function chercherSouvenirs(maintenant = Date.now()) {
  if (TR.souvenirs || TR.cherche) return; TR.cherche = true;
  try {
    await lot(0); const fin = Math.max(0, Math.ceil(total / LOT) - 1), vieux = (await lot(fin)).at(-1)?.le ?? maintenant;
    for (const ans of [3, 2, 1]) {
      const d = new Date(maintenant); d.setFullYear(d.getFullYear() - ans); const but = d.getTime(); if (vieux > but + 10 * JOUR) continue;
      let a = 0, b = fin; while (a < b) { const m = (a + b) >> 1; if ((await lot(m)).at(-1)?.le > but) a = m + 1; else b = m; }
      const l = [...(a ? await lot(a - 1) : []), ...await lot(a)].filter(x => x.p.jouable).sort((x, y) => Math.abs(x.le - but) - Math.abs(y.le - but)).slice(0, 6);
      if (!l.length) continue;
      const proche = Math.abs(l[0].le - but) < 8 * JOUR, mois = new Date(l[0].le).toLocaleDateString('fr-FR', { month: 'long', year: 'numeric' });
      TR.quand = proche ? `Ce que tu aimais à la même période, il y a ${ans} an${ans > 1 ? 's' : ''}.` : `Ce que tu aimais en ${mois}.`; TR.souvenirs = l.map(x => x.p); return;
    }
    TR.quand = 'Les tout premiers titres que tu as aimés.'; TR.souvenirs = (await lot(fin)).filter(x => x.p.jouable).slice(-6).reverse().map(x => x.p);
  } finally { TR.cherche = false; }
}
export async function preparer() {
  if (TR.vivier || TR.va) return; TR.va = true; TR.erreur = '';
  try {
    await lot(0); const fin = Math.ceil(total / LOT); const autres = melange(Array.from({ length: Math.max(0, fin - 1) }, (_, i) => i + 1)).slice(0, 2);
    for (const n of autres) await lot(n);
    let l = [...new Map([0, ...autres].flatMap(n => pages.get(n)).filter(x => x.p.jouable && x.p.duree).map(x => [x.p.uri, x.p])).values()];
    if (l.length < 12) l = l.concat((await sp.api('GET', '/me/top/tracks?limit=40')).items.map(t => sp.piste(t)).filter(p => p.jouable && !l.some(x => x.uri === p.uri)));
    TR.vivier = l; TR.disques = melange([...new Map(l.filter(p => p.albumUri && p.albumTotal >= 4 && p.albumTotal <= 24).map(p => [p.albumUri, p])).values()]);
    recomposer(); await chercherSouvenirs();
  } catch (e) { TR.erreur = e.message; throw e; } finally { TR.va = false; }
}
