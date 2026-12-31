// Compte à rebours du Nouvel An (demandé par Mathis le 31/12/2026). Minuit est celui de Paris, même si la télé est réglée sur un autre fuseau.
const H = 36e5, DEBUT = 12 * H, minuit = a => Date.UTC(a, 0, 1) - H; // en hiver, Paris a une heure d'avance sur le temps universel
let grand = 60, fete = 60, surTour = () => {}, surFin = () => {}, boite, ferme = '', plein = '', part = 0, texte = '';
const deux = n => String(n).padStart(2, '0');
/** Où on en est à l'instant t : année visée, secondes restantes, et « compte », « grand », « fete » ou rien. */
export function etat(t = Date.now(), g = grand, f = fete) {
  const a = new Date(t + H).getUTCFullYear(); if (t - minuit(a) < f * 1000) return { an: a, s: 0, phase: 'fete' };
  const r = minuit(a + 1) - t, s = Math.ceil(r / 1000); return { an: a + 1, s, phase: s <= g ? 'grand' : r <= DEBUT ? 'compte' : '' };
}
export const lire = s => s >= 3600 ? `${Math.floor(s / 3600)}:${deux(Math.floor(s / 60) % 60)}:${deux(s % 60)}` : `${Math.floor(s / 60)}:${deux(s % 60)}`;
/** Le petit compte, à écrire dans l'écran ; vide hors du 31 décembre. */
export const petit = () => texte;
/** Pendant le grand compte : hauteur de la lumière, de 0 à 1 (elle monte et remplit l'écran à minuit). Sinon -1. */
export const maree = () => plein ? part : -1;
export function fermer() { if (!plein) return false; ferme = plein; tour(false); return true; }
function tour(encore = true) {
  const t = Date.now(), e = etat(t), p = e.phase === 'grand' || e.phase === 'fete' ? e.phase : ''; if (!p) ferme = '';
  const avant = plein; plein = p === ferme ? '' : p; part = p === 'fete' ? 1.1 : Math.max(0, 1 - e.s / grand);
  boite.hidden = !plein; document.documentElement.classList.toggle('grand-an', !!plein); boite.className = p;
  if (plein) { boite.firstChild.textContent = p === 'fete' ? 'Bonne année' : e.an + ' dans'; boite.lastChild.textContent = p === 'fete' ? e.an : e.s; }
  texte = e.phase === 'compte' ? `${e.an} dans ${lire(e.s)}` : ''; surTour(texte); if (avant && !plein) surFin();
  // Juste après le changement de seconde, pour que tous les écrans comptent ensemble.
  if (encore) setTimeout(tour, 1000 - Date.now() % 1000 + 5);
}
/** g : le grand compte commence à g secondes ; f : « Bonne année » reste f secondes ; toucher l'écran le ferme. */
export function demarrer(g, f, chaque, fin) {
  grand = g; fete = f; surTour = chaque; if (fin) surFin = fin; boite = document.createElement('div'); boite.id = 'an'; boite.setAttribute('role', 'status'); boite.append(document.createElement('p'), document.createElement('b')); document.body.append(boite);
  boite.addEventListener('click', e => { e.stopPropagation(); fermer(); }); tour();
}
