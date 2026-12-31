// Le juge du karaoké, essayé sur des sons fabriqués : une musique de fond avec son propre chanteur, et par-dessus un invité plus ou moins bon.
import assert from 'node:assert/strict'; import { mesurer, noter, phrases, PAS } from '../karaoke/juge.js';
const SR = 24000, FEN = 1024; let g = 1; const h = () => (g = g * 16807 % 2147483647) / 2147483647, gam = [0, 2, 4, 5, 7, 9, 11, 12], note = k => 220 * 2 ** (gam[k % 8] / 12);
// Phrases inventées, avec un creux d'instruments au milieu.
export const lignes = []; for (let t = 9, i = 0; i < 26; i++) { lignes.push([t, 'Phrase inventée numéro ' + i + (i % 3 ? ' un peu plus longue' : '')]); t += i === 12 ? 11 : 3.2 + i % 4 * .6; }
const ph = phrases(lignes), FIN = lignes.at(-1)[0] + 6;
const harm = (hz, t) => { let s = 0; for (let k = 1; k < 7; k++) s += Math.sin(6.2832 * hz * k * t) / k; return s * .4; };
/** qui : { ecart (s, régulier), flou (s, au hasard), part (phrases chantées), crie (sans arrêt), parle, niv (dB ; à 9, la voix est à peu près au niveau de la musique) } */
function jouer(o) {
  g = 7; const jeu = ph.map((p, i) => ({ t: p.t + (o.ecart || 0) + (h() - .5) * 2 * (o.flou ?? .08), d: (p.f - p.t) * .9, i, va: h() < (o.part ?? 1) })), mus = .06, A = mus * 10 ** ((o.niv ?? 14) / 20), m = [], b = new Float32Array(FEN);
  for (let s = .5; s < (o.fin || FIN); s += PAS * (1 + (h() - .5) * .3)) {
    const n0 = Math.round(s * SR), coup = (s * 2) % 1 < .12 ? 2.2 : 1;
    for (let j = 0; j < FEN; j++) {
      const t = (n0 + j) / SR; let x = mus * coup * (h() - .5) * 1.4 + mus * .5 * (Math.sin(6.2832 * 110 * t) + Math.sin(6.2832 * 165 * t));
      const c = ph.find(p => t >= p.t && t < p.f); if (c) x += mus * 1.1 * harm(note(Math.floor(t * 2)), t); // le vrai chanteur, dans l'enceinte
      if (o.crie) { if (t % 4 > .5) x += A * (h() - .5) * 1.2; } else { const v = jeu.find(p => t >= p.t && t < p.t + p.d); if (v && v.va) { const syl = Math.min(1, ((t - v.t) * 3 % 1) * 12); const u = t - v.t, k = Math.floor(u * 2.5), hz = note(v.i + k); /* phase continue : un vibrato d'un quart de ton, ou une voix parlée qui glisse sans cesse */ x += A * syl * (o.parle ? harm(1, 150 * u - 60 / 17 * Math.cos(u * 17)) : harm(1, hz * (u - .008 / 34 * Math.cos(u * 34)))); } }
      b[j] = x;
    }
    m.push({ s, ...mesurer(b, SR) });
  }
  return noter(m, lignes);
}
const cas = { bien: {}, 'bien, enceinte en retard': { ecart: .9 }, 'paroles en avance': { ecart: .4 }, 'paroles en retard': { ecart: -.4 }, 'voix faible': { niv: 8 }, moyen: { part: .7, flou: .5 }, 'au hasard': { flou: 2.5 }, parle: { parle: 1 }, 'crie sans arrêt': { crie: 1 }, muet: { part: 0 }, 'une phrase sur quatre': { part: .25 } }, r = {};
for (const k in cas) { r[k] = jouer(cas[k]); console.log(k.padEnd(26), JSON.stringify(r[k])); }
assert(r.bien.note >= 88); assert(r['bien, enceinte en retard'].note >= 82 && Math.abs(r['bien, enceinte en retard'].ret - .9) < .25); assert(r['voix faible'].note >= 70);
for (const k of ['paroles en avance', 'paroles en retard']) assert(Math.abs(r[k].note - r.bien.note) <= 5, k); // l'affichage un peu décalé ne coûte pas de points
assert(r.moyen.note < r.bien.note - 12 && r.moyen.note > 40); assert(r['au hasard'].note < r.bien.note - 20); assert(r.parle.tenue < r.bien.tenue - 30); assert(r['crie sans arrêt'].note < 68); assert(r.muet.note <= 12); assert(r['une phrase sur quatre'].note < 45);
assert.equal(jouer({ fin: 25 }), null);
// La hauteur : juste à un quart de ton près, sur toute l'étendue d'une voix
for (const hz of [90, 131, 220, 440, 700]) { const b = Float32Array.from({ length: FEN }, (_, i) => .2 * harm(hz, i / SR)), x = mesurer(b, SR); assert(Math.abs(12 * Math.log2(x.hz / hz)) < .3 && x.net > .8, hz + ' Hz lu ' + x.hz); }
console.log('ok le juge du karaoké classe les prestations dans le bon ordre');
