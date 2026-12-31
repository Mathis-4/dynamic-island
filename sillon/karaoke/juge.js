// Le juge du karaoké. Il ne reçoit que des mesures prises dans le téléphone (niveau, hauteur), jamais le son lui-même.
// Il ne connaît pas la mélodie : il regarde si les phrases sont chantées, si elles partent à l'heure, et si les notes sont tenues.
export const PAS = .05, MINI = 8, MARGE = 4;

/** Une mesure : niveau en décibels, hauteur de la note en hertz (0 si aucune), et netteté de cette note de 0 à 1. */
export function mesurer(b, sr) {
  // Le niveau est pris sans les graves : c'est là que la musique de la pièce est la plus forte, et la voix n'en a pas besoin.
  let e = 0, m = 0; for (const x of b) m += x; m /= b.length; const a = Math.exp(-6.2832 * 300 / sr); let u0 = 0, u1 = 0, v1 = 0, w = 0;
  for (let i = 0; i < b.length; i++) { const x = b[i] - m; u1 = a * (u1 + x - u0); u0 = x; w = a * (w + u1 - v1); v1 = u1; if (i > 200) e += w * w; }
  const db = 10 * Math.log10(e / (b.length - 201) + 1e-10); if (db < -70) return { db, hz: 0, net: 0 };
  // Hauteur cherchée sur un son allégé (environ 12 000 points par seconde) : bien assez pour une voix, et peu de calcul pour un vieux téléphone.
  const q = Math.max(1, Math.round(sr / 12000)), n = Math.floor(b.length / q), y = new Float32Array(n), f = sr / q;
  for (let i = 0; i < n; i++) { let s = 0; for (let k = 0; k < q; k++) s += b[i * q + k] - m; y[i] = s / q; }
  const min = Math.floor(f / 900), max = Math.min(Math.floor(f / 75), n >> 1), r = new Float32Array(max + 1); let haut = 0;
  for (let d = min; d <= max; d++) { let ac = 0, en = 0; for (let i = 0; i + d < n; i++) { ac += y[i] * y[i + d]; en += y[i] * y[i] + y[i + d] * y[i + d]; } r[d] = en ? 2 * ac / en : 0; if (r[d] > haut) haut = r[d]; }
  for (let d = min + 1; d < max; d++) if (r[d] >= .9 * haut && r[d] >= r[d - 1] && r[d] >= r[d + 1]) { const c = r[d - 1] - 2 * r[d] + r[d + 1], x = c ? (r[d - 1] - r[d + 1]) / (2 * c) : 0; return { db, hz: f / (d + x), net: Math.max(0, r[d]) }; }
  return { db, hz: 0, net: 0 };
}

/** Les phrases à chanter, avec une fin estimée : la base de paroles ne donne que le début. */
export const phrases = l => l.map(([t, x], i) => { const g = (l[i + 1] ? l[i + 1][0] : t + 6) - t; return { t, f: t + Math.min(g, Math.max(.8, .5 + x.length * .075)), x }; }).filter(p => /[\p{L}\p{N}]/u.test(p.x) && p.f - p.t > .25);
const rang = (l, p) => l.length ? l.slice().sort((a, b) => a - b)[Math.floor((l.length - 1) * p)] : 0;
/** Le niveau au-dessus duquel c'est la voix : la musique de la pièce, entendue entre les phrases, plus une marge. */
export function seuil(m, ph) {
  const creux = []; let k = 0; for (const x of m) { while (k < ph.length && ph[k].f + .5 < x.s) k++; if (k >= ph.length || x.s < ph[k].t - .5) creux.push(x.db); }
  // Le second terme évite de punir qui chante aussi entre les phrases : ses propres silences donnent alors le niveau de la pièce.
  const bas = rang(m.map(x => x.db), .08) + 9; return creux.length >= 40 ? Math.min(rang(creux, .7) + MARGE, bas) : bas;
}

const bornes = x => Math.max(0, Math.min(1, x));
/** m : [{ s, db, hz, net }] dans l'ordre du temps, s en secondes du morceau. Rend null si trop peu de phrases ont été entendues. */
export function noter(m, lignes) {
  if (m.length < 100) return null; const toutes = phrases(lignes), S = seuil(m, toutes), t0 = m[0].s, t1 = m[m.length - 1].s;
  const la = m.map((x, i) => (x.db > S) + (i ? m[i - 1].db > S : 0) + (i + 1 < m.length ? m[i + 1].db > S : 0) >= 2);
  // Tableau régulier : 0 = pas mesuré, 1 = pas de voix, 2 = voix.
  const n = Math.ceil((t1 - t0) / PAS) + 1, v = new Uint8Array(n); m.forEach((x, i) => { const k = Math.round((x.s - t0) / PAS); for (const j of [k, k + 1]) if (j < n && (j === k || !v[j])) v[j] = la[i] ? 2 : 1; });
  const en = s => { const k = Math.round((s - t0) / PAS); return k >= 0 && k < n ? v[k] : 0; };
  // L'enceinte et le téléphone ont chacun leur retard : on garde le décalage, une seconde et demie au plus, où la voix colle le mieux aux phrases.
  const masque = new Int8Array(n).fill(-1); for (const p of toutes) for (let s = p.t; s < p.f; s += PAS) { const k = Math.round((s - t0) / PAS); if (k >= 0 && k < n) masque[k] = 1; }
  let ret = 0, mieux = -1e9; for (let d = -30; d <= 30; d++) { let c = 0; for (let k = 0; k < n; k++) if (v[k] === 2 && k - d >= 0 && k - d < n) c += masque[k - d]; c -= Math.abs(d) * n * .0004; if (c > mieux) { mieux = c; ret = d * PAS; } }
  let nb = 0, voix = 0, dep = 0, nd = 0;
  toutes.forEach((p, i) => {
    let vu = 0, oui = 0, tot = 0; for (let s = p.t; s < p.f; s += PAS) { const x = en(s + ret); tot++; if (x) vu++; if (x === 2) oui++; } if (vu < tot * .7) return;
    nb++; const c = bornes(oui / vu / .75); voix += c; if (i && p.t - toutes[i - 1].f < .3) return; // phrase collée à la précédente : pas de départ à juger
    nd++; let e = 9; for (let s = p.t - 1; s < p.t + 1.3; s += PAS) if (en(s + ret) === 2 && en(s + ret - PAS) === 1 && en(s + ret - 2 * PAS) !== 2) e = Math.min(e, Math.abs(s - p.t)); dep += e < 9 ? bornes(1 - (e - .2) / .6) * Math.min(1, c * 2) : c * .2;
  });
  if (nb < MINI) return null; voix /= nb; dep = nd ? dep / nd : voix * .7;
  // Notes tenues : au moins un cinquième de seconde à moins d'un demi-ton près.
  let chante = 0, tenu = 0, suite = []; const fin = () => { if (suite.length >= 4) tenu += suite.length; suite = []; };
  m.forEach((x, i) => { if (!la[i]) return fin(); chante++; const d = x.hz && x.net > .55 ? 12 * Math.log2(x.hz) : null; if (d === null) return fin(); if (suite.length && Math.abs(d - rang(suite, .5)) > .6) fin(); suite.push(d); }); fin();
  const ten = chante ? bornes(tenu / chante / .6) : 0, g = bornes(voix / .45), r = x => Math.round(100 * x);
  return { note: r((.4 * voix + .35 * dep * g + .25 * ten * g) ** 1.25), voix: r(voix), depart: r(dep * g), tenue: r(ten * g), nb, ret };
}
