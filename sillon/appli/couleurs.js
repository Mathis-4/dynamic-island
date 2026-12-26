// Couleurs : les deux teintes les plus présentes de la pochette, adoucies (jamais fluo). Une pochette d'une seule couleur, ou grise, n'en donne qu'une.
const teintes = new Map();
export const teinteDeImage = u => { if (!teintes.has(u)) { if (teintes.size > 800) teintes.clear(); teintes.set(u, new Promise(ok => {
  const i = new Image(), non = () => ok([262, .03, 317, .03]); i.crossOrigin = 'anonymous'; i.onerror = non;
  i.onload = () => { const c = document.createElement('canvas'), n = c.width = c.height = 28, x = c.getContext('2d', { willReadFrequently: true }); x.drawImage(i, 0, 0, n, n); let d; try { d = x.getImageData(0, 0, n, n).data; } catch { return non(); }
    const lin = v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4, b = Array.from({ length: 24 }, () => [0, 0, 0, 0]);
    for (let k = 0; k < d.length; k += 4) { const R = lin(d[k]), G = lin(d[k + 1]), V = lin(d[k + 2]), l = Math.cbrt(.4122214708 * R + .5363325363 * G + .0514459929 * V), m = Math.cbrt(.2119034982 * R + .6806995451 * G + .1073969566 * V), z = Math.cbrt(.0883024619 * R + .2817188376 * G + .6299787005 * V), A = 1.9779984951 * l - 2.428592205 * m + .4505937099 * z, Z = .0259040371 * l + .7827717662 * m - .808675766 * z, C = Math.hypot(A, Z), q = b[Math.floor(((Math.atan2(Z, A) / Math.PI + 1) * 12)) % 24]; q[0] += C * C; q[1] += A * C; q[2] += Z * C; if (C > .035) q[3]++; }
    // Chaque teinte compte avec ses deux voisines. Une petite tache vive ne colore pas tout : la force dépend aussi de la place prise.
    const g = b.map((q, k) => [b[(k + 23) % 24], q, b[(k + 1) % 24]].reduce((a, x) => a.map((v, j) => v + x[j]), [0, 0, 0, 0])), fort = k => g[k][0], ecart = (j, k) => Math.min((j - k + 24) % 24, (k - j + 24) % 24), rang = [...g.keys()].sort((j, k) => fort(k) - fort(j));
    let j = rang[0], k = rang.find(x => ecart(x, j) > 3 && fort(x) > fort(j) * .1 && g[x][3] > n * n * .04) ?? -1; const terne = x => x >= 17 && x <= 20; if (k >= 0 && terne(j) && !terne(k) && fort(k) > fort(j) * .3) [j, k] = [k, j];
    const ton = ([, u, v]) => { const h = (Math.atan2(v, u) * 180 / Math.PI + 360) % 360; return h > 72 && h < 112 ? 68 : h; }, force = q => Math.max(.008, Math.min(.07, Math.sqrt(Math.hypot(q[1], q[2]) / Math.max(1, q[3])) * Math.min(1, 2.2 * Math.sqrt(q[3]) / n))); // le jaune foncé vire au kaki : on le tire vers l'ambre
    const h = ton(g[j]), f = force(g[j]); ok(k >= 0 ? [h, f, ton(g[k]), force(g[k])] : [h, f, h > 30 && h < 125 ? h - 30 : h + 40, f]); };
  i.src = u; })); } return teintes.get(u); };
// Foncés, les orangés virent au marron et les jaunes-verts au kaki : le fond est presque ramené au graphite.
export const fondDe = (h, c) => Math.min(.062, c) * (h > 25 && h < 140 ? .36 : 1);
