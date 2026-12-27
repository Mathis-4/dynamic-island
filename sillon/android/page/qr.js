// Un code QR, fabriqué ici : version 3, correction M, masque 0. Il tient 42 caractères, une adresse de la maison en demande 34.
const N = 29, EXP = [], LOG = [];
for (let i = 0, x = 1; i < 255; i++) { EXP[i] = x; LOG[x] = i; x <<= 1; if (x > 255) x ^= 285; }
const mul = (a, b) => a && b ? EXP[(LOG[a] + LOG[b]) % 255] : 0;
export function qr(texte) {
  const o = [...new TextEncoder().encode(texte)]; if (o.length > 42) throw Error('trop long');
  let b = '0100' + o.length.toString(2).padStart(8, '0') + o.map(x => x.toString(2).padStart(8, '0')).join('') + '0000'; b = b.slice(0, 352); while (b.length % 8) b += '0';
  const d = b.match(/.{8}/g).map(x => parseInt(x, 2)); for (let i = 0; d.length < 44; i++) d.push(i % 2 ? 17 : 236);
  let g = [1]; for (let i = 0; i < 26; i++) { const n = g.concat(0); g.forEach((c, k) => { n[k + 1] ^= mul(c, EXP[i]); }); g = n; }
  const r = d.concat(Array(26).fill(0)); for (let i = 0; i < 44; i++) { const f = r[i]; if (f) g.forEach((c, k) => { r[i + k] ^= mul(c, f); }); }
  const bits = d.concat(r.slice(44)).map(x => x.toString(2).padStart(8, '0')).join('');
  const m = Array.from({ length: N }, () => Array(N).fill(null)), pose = (y, x, v) => { if (y >= 0 && x >= 0 && y < N && x < N) m[y][x] = v; };
  for (const [Y, X] of [[0, 0], [0, N - 7], [N - 7, 0]]) for (let y = -1; y < 8; y++) for (let x = -1; x < 8; x++) { const q = Math.max(Math.abs(y - 3), Math.abs(x - 3)); pose(Y + y, X + x, q !== 2 && q < 4 ? 1 : 0); }
  for (let y = -2; y < 3; y++) for (let x = -2; x < 3; x++) pose(22 + y, 22 + x, Math.max(Math.abs(y), Math.abs(x)) !== 1 ? 1 : 0);
  for (let i = 8; i < N - 8; i++) { pose(6, i, 1 - i % 2); pose(i, 6, 1 - i % 2); }
  const f = '101010000010010'; pose(N - 8, 8, 1); pose(8, N - 8, +f[7]);
  for (let i = 0; i < 15; i++) { const v = +f[i]; pose(8, i < 6 ? i : i < 8 ? i + 1 : N - 15 + i, v); pose(i < 7 ? N - 1 - i : i < 9 ? 15 - i : 14 - i, 8, v); }
  let k = 0; for (let x = N - 1, haut = true; x > 0; x -= 2, haut = !haut) { if (x === 6) x--; for (let i = 0; i < N; i++) { const y = haut ? N - 1 - i : i; for (const c of [x, x - 1]) if (m[y][c] === null) m[y][c] = (+bits[k++] || 0) ^ ((y + c) % 2 ? 0 : 1); } }
  return m;
}
/** Le dessin, marge comprise, noir sur blanc : c'est ce que les téléphones lisent le mieux. */
export const dessinQr = texte => `<svg class="qr" viewBox="-3 -3 ${N + 6} ${N + 6}" shape-rendering="crispEdges" role="img" aria-label="Code à scanner"><path fill="#fff" d="M-3-3h${N + 6}v${N + 6}h-${N + 6}z"/><path fill="#101218" d="${qr(texte).map((l, y) => l.map((v, x) => v ? `M${x} ${y}h1v1h-1z` : '').join('')).join('')}"/></svg>`;
