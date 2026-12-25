// Paroles calées sur le morceau, prises sur LRCLIB (base libre, sans compte). Seuls le titre, l'artiste et la durée partent.
const vues = new Map();
export const lire = lrc => {
  const l = [];
  for (const x of String(lrc || '').split('\n')) { const m = x.trim().match(/^((?:\[\d+:\d+(?:\.\d+)?\]\s*)+)(.*)$/); if (m) for (const [, a, b] of m[1].matchAll(/(\d+):(\d+(?:\.\d+)?)/g)) l.push({ t: a * 60 + +b, x: m[2].replace(/<\d+:\d+(?:\.\d+)?>/g, '').trim() }); }
  return l.length > 1 ? l.sort((a, b) => a.t - b.t) : null;
};
async function demander(chemin, o) {
  const r = await fetch(`https://lrclib.net/api/${chemin}?${new URLSearchParams(o)}`, { signal: AbortSignal.timeout(10000) });
  if (r.status === 404) return null; if (!r.ok) throw Error('LRCLIB ' + r.status); return r.json();
}
async function chercher(p) {
  const d = p.duree / 1000, exact = await demander('get', { track_name: p.nom, artist_name: p.artistes, duration: Math.round(d) });
  if (exact?.syncedLyrics) return lire(exact.syncedLyrics);
  // Second essai : premier artiste, titre sans « (feat. …) » ni « - Remastered … », durée à 3 s près.
  const l = await demander('search', { track_name: p.nom.replace(/\s+-\s+.*$|\s*[([](feat|ft|with|avec)\b.*?[)\]]/gi, ''), artist_name: p.artistes.split(',')[0].trim() });
  const bon = (l || []).filter(x => x.syncedLyrics && Math.abs(x.duration - d) <= 3).sort((a, b) => Math.abs(a.duration - d) - Math.abs(b.duration - d))[0];
  return bon ? lire(bon.syncedLyrics) : null;
}
// undefined : pas encore de réponse ; null : ce titre n'en a pas ; sinon ses phrases. « pret » est appelé à l'arrivée de la réponse.
export function parolesDe(p, pret) {
  if (!p?.uri.startsWith('spotify:track:') || !p.nom || !p.duree) return null;
  if (p.attend) return undefined; const cle = p.uri + Math.round(p.duree / 1000);
  let v = vues.get(cle); if (!v) { if (vues.size > 200) vues.clear(); vues.set(cle, v = { essais: 0, apres: 0 }); }
  if (v.l === undefined && !v.enCours && v.essais < 3 && Date.now() >= v.apres) {
    v.enCours = true; v.essais++;
    chercher(p).then(l => { v.l = l; pret(); }, () => { v.apres = Date.now() + 2e4; }).finally(() => { v.enCours = false; });
  }
  return v.l;
}
// La phrase du moment (vide pendant un passage sans paroles) et la suivante.
export function phrases(l, s) {
  let i = -1; while (i + 1 < l.length && l[i + 1].t <= s + .25) i++;
  let j = i + 1; const a = l[i]?.x || ''; while (j < l.length && !l[j].x && !a) j++;
  return [a, l[j]?.x || ''];
}
