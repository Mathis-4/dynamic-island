// Minuterie de sommeil : le son baisse doucement, la musique s'arrête, puis le volume revient à sa place pour le lendemain.
import * as sp from './spotify.js';
const E = sp.E, N = { fin: 0, titre: '', v: null, main: false }; let pose = 0;
export const active = () => !!(N.fin || N.titre);
const rendre = () => { if (N.v !== null && !N.main) sp.volume(N.v); N.v = null; };
export const arreter = () => { rendre(); Object.assign(N, { fin: 0, titre: '', main: false }); };
export const armer = min => { if (!E.piste || !E.joue) throw new sp.Souci('Lance d’abord un titre.'); arreter(); if (min) N.fin = Date.now() + min * 6e4; else N.titre = E.piste.uri; };
// Volume touché à la main pendant la baisse : on n'y touche plus, la musique s'arrêtera quand même.
export const main = () => { if (N.v !== null) N.main = true; };
const reste = () => N.fin ? N.fin - Date.now() : (E.piste?.duree || 0) - sp.position();
export const texte = () => N.titre ? 'Fin du titre' : N.fin ? Math.max(1, Math.ceil(reste() / 6e4)) + ' min' : '';
// Renvoie true au moment où la musique s'arrête.
export async function battre() {
  if (!active()) return false;
  if (!E.joue) { rendre(); if (N.fin && reste() <= 0) arreter(); return false; }
  if (N.titre) { if (!E.piste || E.piste.attend) return false; if (E.piste.uri !== N.titre) { rendre(); N.titre = E.piste.uri; N.main = false; } }
  const r = reste(), long = N.titre ? 15e3 : 45e3;
  if (r <= (N.titre ? 900 : 0)) {
    const v = N.main ? null : N.v; Object.assign(N, { fin: 0, titre: '', v: null, main: false });
    try { await sp.lecture(); } finally { if (v !== null) setTimeout(() => sp.volume(v), 700); } return true;
  }
  if (r >= long) rendre();
  else if (!N.main && E.volSu && Date.now() - pose >= (E.soloActif ? 0 : 5000)) { N.v ??= E.vol; const v = Math.round(N.v * r / long); if (v !== E.vol) { pose = Date.now(); sp.volume(v); } }
  return false;
}
