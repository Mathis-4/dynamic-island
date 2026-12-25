import * as sp from './spotify.js';
const E = sp.E, $ = (s, r = document) => r.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => '&#' + c.charCodeAt(0) + ';');
const calme = matchMedia('(prefers-reduced-motion: reduce)');
const mn = ms => { const s = Math.floor(ms / 1000), h = Math.floor(s / 3600); return (h ? h + ':' + String(Math.floor(s / 60) % 60).padStart(2, '0') : Math.floor(s / 60)) + ':' + String(s % 60).padStart(2, '0'); };
const S = { v: 'ecoute', tab: 'file', g: 'tout', col: null, q: '', qt: 'track', pop: false, res: null };
const aimes = new Map();
let pip = null;

/* ---------- Icônes ---------- */
const P = { ecoute: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.6"/><path d="M12 6.2a5.8 5.8 0 0 1 5.8 5.8"/>', biblio: '<path d="M5 4v16M10 4v16M14.5 4.6l4.6 15"/>', cherche: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>', mini: '<rect x="3" y="4.5" width="18" height="15" rx="3"/><rect x="11.5" y="12" width="6.5" height="4.5" rx="1.2" fill="currentColor"/>', regl: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>', aime: '<path d="M12 20S4 15.2 4 9.4A4.4 4.4 0 0 1 12 7a4.4 4.4 0 0 1 8 2.4C20 15.2 12 20 12 20Z"/>', alea: '<path d="M3 7h3.5c5 0 6 10 11 10H21M18 14l3 3-3 3M3 17h3.5c1.6 0 2.7-1 3.6-2.4M13.5 9.4C14.5 8 15.7 7 17.5 7H21M18 4l3 3-3 3"/>', rep: '<path d="M4 12V9.5A3.500 3.500 0 0 1 7.500 6H20M17 3l3 3-3 3M20 12v2.500a3.500 3.500 0 0 1-3.500 3.500H4M7 21l-3-3 3-3"/>', plus: '<path d="M4 7h11M4 12h7M4 17h7M17 12v8M13 16h8"/>', ouvrir: '<path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/>', pc: '<rect x="3" y="5" width="18" height="11" rx="2"/><path d="M8 20h8"/>', tel: '<rect x="7" y="3" width="10" height="18" rx="2.5"/><path d="M11 18h2"/>', ench: '<rect x="6" y="3" width="12" height="18" rx="3"/><circle cx="12" cy="14" r="3"/><path d="M12 7h.01"/>' };
const F = { lire: '<path d="M7 4.6v14.8c0 .8.9 1.3 1.6.9l11.6-7.4c.6-.4.6-1.3 0-1.7L8.600 3.700C7.900 3.300 7 3.800 7 4.600Z"/>', pause: '<rect x="5.500" y="4" width="4.800" height="16" rx="1.400"/><rect x="13.700" y="4" width="4.800" height="16" rx="1.400"/>', avant: '<path d="M5 5.300v13.400c0 .8.900 1.200 1.500.7l8.500-6.600c.5-.4.5-1.200 0-1.600L6.500 4.600C5.900 4.100 5 4.500 5 5.300Z"/><rect x="16.500" y="4.500" width="3" height="15" rx="1.200"/>', arr: '<path d="M19 5.300v13.400c0 .8-.9 1.200-1.500.7L9 12.800c-.5-.4-.5-1.200 0-1.600l8.500-6.600c.6-.5 1.500-.1 1.500.7Z"/><rect x="4.500" y="4.500" width="3" height="15" rx="1.200"/>' };
const ic = n => `<svg class="i ${F[n] ? 'p' : ''}" viewBox="0 0 24 24" aria-hidden="true">${F[n] || P[n]}</svg>`;
const bt = (a, n, l, cl = 'rond', x = '') => `<button class="${cl}" data-a="${a}" aria-label="${l}" title="${l}" ${x}>${ic(n)}</button>`;
const cov = (u, cl) => u ? `<img class="${cl}" src="${esc(u)}" alt="" loading="lazy">` : `<span class="${cl} rien">${cl === 'cov' ? ic('ecoute') : ''}</span>`;
const icApp = a => !a || a.local || /computer/i.test(a.type || '') ? 'pc' : /phone|tablet/i.test(a.type || '') ? 'tel' : 'ench';

/* ---------- Bibliothèque : gardée en mémoire le temps de la fenêtre ---------- */
const B = { listes: null, albums: null };
const speciales = [['aimes', 'Titres aimés', '/me/tracks?limit=40'], ['mois', 'Mes titres du mois', '/me/top/tracks?time_range=short_term&limit=40'], ['recents', 'Écoutés récemment', '/me/player/recently-played?limit=40']]
  .map(([id, nom, url]) => ({ id, nom, url, genre: 'pl', sous: id === 'aimes' ? '' : id === 'mois' ? 'Le plus écouté sur 4 semaines' : 'Historique' }));
const deListe = p => ({ id: p.uri, uri: p.uri, nom: p.name, genre: 'pl', sous: '', total: (p.items || p.tracks)?.total, img: sp.vignettes.plusGrande(p.images), vig: sp.vignettes.petite(p.images), url: `/playlists/${p.id}/items?limit=40&additional_types=track,episode` });
const deAlbum = a => ({ id: a.uri, uri: a.uri, nom: a.name, genre: 'al', sous: (a.artists || []).map(x => x.name).join(', '), total: a.total_tracks, img: sp.vignettes.plusGrande(a.images), vig: sp.vignettes.petite(a.images), url: `/albums/${a.id}/tracks?limit=40`, album: a });
const deArtiste = a => ({ id: a.uri, uri: a.uri, nom: a.name, genre: 'ar', sous: 'Artiste', img: sp.vignettes.plusGrande(a.images), vig: sp.vignettes.petite(a.images), url: `/artists/${a.id}/albums?include_groups=album,single&limit=10`, albums: true });
const cols = new Map(speciales.map(c => [c.id, c]));
const garder = c => { if (!cols.has(c.id)) cols.set(c.id, c); return cols.get(c.id); };
async function toutes(url, f) { const l = []; let u = url; for (let i = 0; u && i < 10; i++) { const d = await sp.api('GET', u); l.push(...(d.items || []).filter(Boolean).map(f)); u = d.next && d.next.replace('https://api.spotify.com/v1', ''); } return l; }
async function chargerBiblio() {
  if (B.enCours) return; B.enCours = true;
  const un = async (k, u, f) => { if (!B[k]) { B[k] = (await toutes(u, f)).map(garder); maj(); } };
  await Promise.all([un('listes', '/me/playlists?limit=50', deListe), un('albums', '/me/albums?limit=50', x => deAlbum(x.album))].map(p => p.catch(souci)));
  B.enCours = false;
}
async function charger(c) {
  if (c.enCours || c.fini) return; c.enCours = true; c.l ||= [];
  try {
    const d = await sp.api('GET', c.suite || c.url), n = c.l.length;
    const neuf = (d.items || []).map(x => c.albums ? garder(deAlbum(x)) : sp.piste('item' in x ? x.item : 'track' in x ? x.track : x, c.album)).map((p, i) => p && { ...p, n: n + i });
    c.l.push(...neuf); if (d.total != null && !c.albums) c.total = d.total;
    c.suite = d.next && d.next.replace('https://api.spotify.com/v1', ''); c.fini = !c.suite; c.erreur = '';
    if (!c.albums) savoirAimes(neuf);
  } catch (e) { c.fini = true; c.erreur = e.message; if (e.code === 'connexion') souci(e); }
  c.enCours = false; maj();
}
async function savoirAimes(l) {
  const u = [...new Set(l.filter(p => p && p.jouable && !aimes.has(p.uri) && !p.uri.startsWith('spotify:local')).map(p => p.uri))];
  for (let i = 0; i < u.length; i += 40) { const b = u.slice(i, i + 40); b.forEach(x => aimes.set(x, false)); try { (await sp.api('GET', '/me/library/contains?uris=' + encodeURIComponent(b.join(',')))).forEach((v, k) => aimes.set(b[k], v)); maj(); } catch (e) { b.forEach(x => aimes.delete(x)); if (e.code === 'connexion') souci(e); return; } }
}

/* ---------- Morceaux d'écran ---------- */
const coeur = (u, cl = 'rond aime') => bt('aime', 'aime', aimes.get(u) ? 'Retirer des titres aimés' : 'Ajouter aux titres aimés', cl, `data-v="${esc(u)}" aria-pressed="${!!aimes.get(u)}"`);
const listes = {};
const rang = (p, liste, i, al) => p ? `<div class="rg ${al ? 'al' : ''} ${p.uri === E.piste?.uri ? 'on' : ''} ${p.jouable ? '' : 'non'}">${cov(p.vig, 'vig')}<div><b title="${esc(p.nom)}">${esc(p.nom)}</b><small title="${esc(p.artistes)}">${esc(p.artistes)}</small></div>${al ? `<small class="alb" title="${esc(p.album)}">${esc(p.album)}</small>` : ''}${p.jouable ? `<button class="go" data-a="jouer" data-v="${liste}:${i}" aria-label="Lire ${esc(p.nom)}, ${esc(p.artistes)}"></button><span class="act">${coeur(p.uri, 'aime')}${bt('ajouter', 'plus', 'Ajouter à la file', '', `data-v="${liste}:${i}"`)}</span>` : '<span></span>'}<small class="dur">${mn(p.duree)}</small></div>` : '';
const rangs = (nom, l, al) => { listes[nom] = l; return l.map((p, i) => rang(p, nom, i, al)).join(''); };
const attente = c => c.erreur ? `<p class="attente">${esc(c.erreur)}</p>` : c.fini ? '' : '<p class="attente" data-suite>Chargement…</p>';
const wave = () => `<div class="wave"><svg aria-hidden="true"><path class="r" fill="none" stroke-linecap="round"/><path class="f" fill="none" stroke-linecap="round" stroke-linejoin="round"/><rect class="m" rx="2.5"/></svg><input type="range" class="pos" min="0" max="1000" aria-label="Position dans le morceau"></div>`;
const vol = () => `<div class="vol" title="Molette ou glisser"><i></i><span>Volume</span><span class="vv"></span><div class="enc" aria-hidden="true"><span>Volume</span><span class="vv"></span></div><input type="range" class="vo" min="0" max="100" aria-label="Volume"></div>`;
const jeu = cl => bt('arr', 'arr', 'Titre précédent', cl) + bt('lec', E.joue ? 'pause' : 'lire', E.joue ? 'Pause' : 'Lecture', cl + ' pl') + bt('av', 'avant', 'Titre suivant', cl);

const squelettes = {
  ecoute: () => `<div class="ec"><div class="gauche" data-r="gauche"></div><div class="droite"><section class="carte" aria-label="Lecture">${wave()}<div class="tps"><span class="t0"></span><span class="t1"></span></div><div class="btns" data-r="btns"></div></section><section class="carte file"><div class="seg" data-r="onglets"></div><div class="liste" data-r="suite"></div></section><div class="pied">${vol()}<span data-r="app" style="display:contents"></span></div></div></div>`,
  biblio: () => `<div class="bib"><section class="carte"><div class="seg" data-r="filtres"></div><div class="liste" data-r="cols"></div></section><section class="carte"><div data-r="tete" style="flex:none"></div><div class="liste" data-r="titres"></div></section></div>`,
  cherche: () => `<div class="rech"><label class="champ">${ic('cherche')}<input id="q" type="text" placeholder="Un titre, un artiste, un album" autocomplete="off" spellcheck="false" value="${esc(S.q)}" aria-label="Rechercher"></label><div data-r="res" style="display:grid;min-height:0"></div></div>`,
  regl: () => `<div class="reg" data-r="regl"></div>`
};
const barre = () => `<section class="bar" aria-label="Lecture"><button class="ou" data-a="v" data-v="ecoute" title="Ouvrir Écoute" data-r="bou"></button><div class="bt" data-r="bbt"></div><div class="prog"><span class="t0"></span>${wave()}<span class="t1"></span></div>${vol()}</section>`;
const morceaux = {
  gauche: () => { const p = E.piste; return p ? `<div class="scene">${p.img ? `<img class="cov" src="${esc(p.img)}" alt="Pochette de ${esc(p.album)}" style="view-transition-name:pochette">` : cov('', 'cov')}</div><div class="nom"><div><h1 title="${esc(p.nom)}">${esc(p.nom)}</h1><p title="${esc(p.artistes + ' · ' + p.album)}">${esc(p.artistes)}${p.album && p.album !== p.artistes ? ' · ' + (p.albumUri ? `<button data-a="album">${esc(p.album)}</button>` : esc(p.album)) : ''}</p></div>${coeur(p.uri)}</div>` : `<div class="scene">${cov('', 'cov')}</div><div class="nom"><div><h1>Rien en lecture</h1><p>Choisis un titre à droite, ou dans la Bibliothèque.</p></div></div>`; },
  btns: () => { const r = { off: 'Répéter', context: 'Répéter la liste', track: 'Répéter ce titre' }[E.rep]; return bt('alea', 'alea', 'Lecture aléatoire', 'pt', `aria-pressed="${E.alea}"`) + jeu('') + `<button class="pt" data-a="rep" aria-label="${r}" title="${r}" aria-pressed="${E.rep !== 'off'}">${ic('rep')}${E.rep === 'track' ? '<em>1</em>' : ''}</button>`; },
  onglets: () => [['file', 'À suivre'], ['album', 'L’album'], ['recents', 'Récents']].map(([k, n]) => `<button data-a="tab" data-v="${k}" aria-pressed="${ongletVu() === k}">${n}</button>`).join(''),
  suite: () => {
    const t = ongletVu(); if (t === 'file') return rangs('file', E.file.slice(0, 40)) || '<p class="attente">Rien après ce titre. Ajoute-en depuis la Bibliothèque.</p>';
    if (t === 'album' && !E.piste?.albumUri) return '<p class="attente">Pas d’album pour ce morceau.</p>';
    const c = t === 'album' ? albumDe(E.piste) : cols.get('recents'); if (!c.l) charger(c); return rangs('onglet', c.l || []) + attente(c);
  },
  app: () => `<button class="app" data-a="pop">${ic(icApp(E.app))}${esc(E.app ? E.app.local ? 'Ce PC' : E.app.nom : 'Où écouter')}</button>`,
  filtres: () => [['tout', 'Tout'], ['pl', 'Playlists'], ['al', 'Albums']].map(([k, n]) => `<button data-a="g" data-v="${k}" aria-pressed="${S.g === k}">${n}</button>`).join(''),
  cols: () => { const l = [...(S.g !== 'al' ? [...speciales, ...(B.listes || [])] : []), ...(S.g !== 'pl' ? B.albums || [] : [])]; return l.map(c => `<button class="col" data-a="col" data-v="${esc(c.id)}" aria-current="${c === S.col}">${cov(c.vig || c.l?.find(p => p?.vig)?.vig, 'vig')}<span><b>${esc(c.nom)}</b><small>${esc(c.genre === 'al' ? 'Album · ' + c.sous : c.total != null ? c.total + ' titres' : c.sous || 'Playlist')}</small></span></button>`).join('') + (B.listes && B.albums ? '' : B.enCours ? '<p class="attente">Chargement…</p>' : ''); },
  tete: () => { const c = S.col; if (!c) return ''; const im = c.img || c.l?.find(p => p?.img)?.img; return `<div class="tete">${cov(im, 'cov')}<div><h2 title="${esc(c.nom)}">${esc(c.nom)}</h2><p>${esc([c.sous, !c.albums && c.total != null && c.total + (c.total > 1 ? ' titres' : ' titre')].filter(Boolean).join(' · '))}</p><div class="bs"><button class="b pr" data-a="lireCol">${ic('lire')}Lire</button>${c.albums ? '' : `<button class="b" data-a="melCol">${ic('alea')}Mélanger</button>`}</div></div></div>`; },
  titres: () => { const c = S.col; if (!c) return ''; return (c.albums ? (c.l || []).map(a => `<button class="col" data-a="col" data-v="${esc(a.id)}">${cov(a.vig, 'vig')}<span><b>${esc(a.nom)}</b><small>${esc(a.sous)}</small></span></button>`).join('') : rangs('col', c.l || [], 1)) + (c.fini && !c.erreur && !c.l.length ? '<p class="attente">C’est vide pour l’instant.</p>' : attente(c)); },
  res: () => resultats(),
  bou: () => { const p = E.piste; return p ? `${p.vig ? `<img class="vig" src="${esc(p.vig)}" alt="" style="view-transition-name:pochette">` : cov('', 'vig')}<span><b title="${esc(p.nom)}">${esc(p.nom)}</b><small>${esc(p.artistes)}</small></span>` : `${cov('', 'vig')}<span><b>Rien en lecture</b><small>Choisis un titre</small></span>`; },
  bbt: () => (E.piste ? coeur(E.piste.uri, 'rond aime sec') : '') + jeu('rond').replace('class="rond"', 'class="rond sec"'),
  regl: () => reglages(),
  pop: () => S.pop ? `<div class="pop" role="group" aria-label="Où écouter"><h3>Où écouter</h3>${S.pop === true ? '<p>Recherche des appareils…</p>' : S.pop.map(a => `<button data-a="app" data-v="${esc(a.id)}" aria-pressed="${E.app ? E.app.local ? a.local : a.nom === E.app.nom : a.actif}">${ic(icApp(a))}${esc(a.local ? 'Ce PC' : a.nom)}</button>`).join('') || '<p>Aucun appareil trouvé. Ouvre Spotify quelque part, ou installe le lecteur de ce PC.</p>'}<button data-a="v" data-v="regl">${ic('regl')}Réglages</button></div>` : ''
};
const ongletVu = () => S.tab === 'file' && !E.piste ? 'recents' : S.tab;
const albumDe = p => { const id = p.albumUri.split(':')[2]; return garder({ id: p.albumUri, uri: p.albumUri, nom: p.album, genre: 'al', sous: p.artistes, img: p.img, vig: p.vig, url: `/albums/${id}/tracks?limit=40`, album: { name: p.album, uri: p.albumUri, images: [{ url: p.img, width: 640 }, { url: p.vig, width: 100 }] } }); };

/* ---------- Recherche ---------- */
let td, nq = 0;
function chercher() { clearTimeout(td); const q = S.q.trim(), n = ++nq; if (!q) { S.res = null; return maj(); }
  td = setTimeout(async () => { try { const d = await sp.api('GET', '/search?' + new URLSearchParams({ q, type: 'track,album,artist,playlist', limit: 10, best_match: 'true' })); if (n !== nq) return; const t = (d.tracks?.items || []).filter(Boolean).map(x => sp.piste(x)); S.res = { q, track: t, album: (d.albums?.items || []).filter(Boolean).map(a => garder(deAlbum(a))), artist: (d.artists?.items || []).filter(Boolean).map(a => garder(deArtiste(a))), playlist: (d.playlists?.items || []).filter(Boolean).map(p => garder(deListe(p))) }; const m = d.best_match?.items?.[0]; S.res.top = m?.type === 'artist' ? garder(deArtiste(m)) : m?.type === 'album' ? garder(deAlbum(m)) : m?.type === 'playlist' ? garder(deListe(m)) : m?.type === 'track' ? sp.piste(m) : t[0]; savoirAimes(t); } catch (e) { if (n === nq) { S.res = { q, erreur: e.message }; if (e.code === 'connexion') souci(e); } } maj(); }, 380); }
function resultats() {
  const r = S.res;
  if (!r) { const a = B.artistes; if (!a) { artistes(); return '<section class="carte"><p class="attente">Chargement…</p></section>'; } return `<section class="carte"><h2>Tes artistes du mois</h2>${a.length ? `<div class="art">${a.map(x => `<button data-a="col" data-v="${esc(x.id)}">${cov(x.img, 'cov')}<span><b>${esc(x.nom)}</b></span></button>`).join('')}</div>` : '<p class="attente">Spotify n’a pas encore assez d’écoutes pour les afficher.</p>'}</section>`; }
  if (r.erreur) return `<section class="carte"><p class="vide">${esc(r.erreur)}</p></section>`;
  const l = r[S.qt], t = r.top; if (!['track', 'album', 'artist', 'playlist'].some(k => r[k].length)) return `<section class="carte"><p class="vide">Rien trouvé pour « ${esc(r.q)} ».</p></section>`;
  listes.top = [t]; const estPiste = t && !t.url;
  return `<div class="res"><section class="carte top"><p class="doux">Meilleur résultat</p>${t ? `${cov(t.img, 'cov')}<div><h2 style="font-size:32px">${esc(t.nom)}</h2><p class="doux">${esc(estPiste ? t.artistes : t.sous || 'Playlist')}</p></div><div class="bs">${estPiste ? `<button class="b pr" data-a="jouer" data-v="top:0">${ic('lire')}Lire</button>${t.albumUri ? '<button class="b" data-a="albumTop">Voir l’album</button>' : ''}` : `<button class="b pr" data-a="col" data-v="${esc(t.id)}">Ouvrir</button>`}</div>` : ''}</section><section class="carte"><div class="seg">${[['track', 'Titres'], ['album', 'Albums'], ['artist', 'Artistes'], ['playlist', 'Playlists']].map(([k, n]) => `<button data-a="qt" data-v="${k}" aria-pressed="${S.qt === k}">${n}</button>`).join('')}</div><div class="liste">${S.qt === 'track' ? rangs('res', l, 1) : l.map(c => `<button class="col" data-a="col" data-v="${esc(c.id)}">${cov(c.vig, 'vig')}<span><b>${esc(c.nom)}</b><small>${esc(c.sous || 'Playlist')}</small></span></button>`).join('')}${l.length ? '' : '<p class="attente">Rien de ce type.</p>'}</div></section></div>`;
}
async function artistes() { if (artistes.va) return; artistes.va = true; try { B.artistes = ((await sp.api('GET', '/me/top/artists?time_range=short_term&limit=8')).items || []).map(a => garder(deArtiste(a))); } catch (e) { S.res = { q: '', erreur: e.message }; if (e.code === 'connexion') souci(e); } artistes.va = false; maj(); }

/* ---------- Réglages et première connexion ---------- */
const solos = { inconnu: ['', 'Vérification…'], coupe: ['mal', 'Le programme Sillon est arrêté. Relance-le depuis le Bureau.'], absent: ['', 'Pas encore installé'], telecharge: ['', 'Téléchargement depuis Spotify…'], cle: ['', 'Installé, il manque ta clé'], demarre: ['', 'Démarrage…'], marche: ['ok', 'En marche'], expire: ['mal', 'Version expirée, une mise à jour est nécessaire'], erreur: ['mal', 'Le lecteur s’arrête tout seul. Vérifie ta clé.'], echec: ['mal', 'Le téléchargement a échoué'] };
const lien = (u, t) => `<a href="${u}" target="_blank" rel="noreferrer">${t}</a>`;
function reglages() {
  const ok = sp.connecte(), e = E.local.etat, [cl, tx] = solos[e] || solos.inconnu;
  return `<section class="carte"><h2>1. Relier ton compte</h2><p class="etat ${ok ? 'ok' : ''}">${ok ? 'Compte relié' : 'Pas encore relié'}</p>${ok ? '<p class="doux">Spotify redemande la connexion tous les 180 jours.</p>' : `<ol><li>Ouvre ${lien('https://developer.spotify.com/dashboard', 'le tableau de bord Spotify')} et crée une application nommée Sillon.</li><li>Dans « Redirect URIs », colle <code id="ret">${esc(sp.RETOUR)}</code></li><li>Coche « Web API » et enregistre.</li><li>Copie le « Client ID » ici.</li></ol>`}<label>Client ID<input id="cid" autocomplete="off" spellcheck="false" value="${esc(sp.client())}"></label><div class="bs"><button class="b pr" data-a="relier">${ok ? 'Reconnecter' : 'Relier à Spotify'}</button>${ok ? '' : '<button class="b" data-a="copier">Copier l’adresse</button>'}</div></section>
<section class="carte"><h2>2. Écouter sur ce PC</h2><p class="etat ${e === 'marche' && !E.soloLogue ? '' : cl}">${e === 'marche' ? E.soloLogue ? 'En marche et relié' : 'En marche, à relier depuis ton téléphone' : tx}</p><p class="doux">C’est le lecteur officiel de Spotify, sans fenêtre. Sans lui, Sillon commande l’appli Spotify déjà ouverte.</p><ol><li>Installe le lecteur (il vient directement de Spotify).</li><li>Crée une clé sur ${lien('https://developer.spotify.com/dashboard/soloist', 'la page Soloist')}, puis colle-la dans la fenêtre noire qui s’ouvre. Elle ne s’affiche pas, c’est normal.</li><li>Sur ton téléphone, même Wi-Fi : ouvre Spotify, touche l’icône des appareils et choisis « Sillon ».</li></ol><div class="bs"><button class="b ${['absent', 'expire', 'echec'].includes(e) ? 'pr' : ''}" data-a="ordre" data-v="installer" ${['telecharge', 'coupe', 'inconnu'].includes(e) ? 'disabled' : ''}>${['absent', 'echec', 'inconnu', 'coupe', 'telecharge'].includes(e) ? 'Installer le lecteur' : 'Mettre à jour'}</button><button class="b ${['cle', 'erreur'].includes(e) ? 'pr' : ''}" data-a="ordre" data-v="cle" ${['absent', 'telecharge', 'coupe', 'inconnu', 'echec'].includes(e) ? 'disabled' : ''}>Saisir la clé</button></div></section>
<section class="carte large"><h2>Raccourcis</h2><p>Espace : lecture ou pause · Flèches gauche et droite : reculer ou avancer de 10 s · 1, 2, 3 : écrans · M : lecteur réduit · Ctrl K : chercher</p><p class="doux">Sillon ${esc(E.local.version || '')}, appli personnelle, non éditée par Spotify.</p></section>`;
}

/* ---------- Dessin ---------- */
function vue(f) { const g = () => { f?.(); S.pop = false; batir(); }; if (document.startViewTransition && !calme.matches && !document.hidden) document.startViewTransition(g).ready.catch(() => {}); else g(); }
function batir() {
  const n = [['ecoute', 'Écoute'], ['biblio', 'Bibliothèque'], ['cherche', 'Recherche'], ['regl', 'Réglages']];
  $('#app').innerHTML = `<header class="titre"><img src="logo.svg" width="22" height="22" alt="">Sillon <span class="doux" style="font-weight:400">avec Spotify</span><div class="fen"><button data-a="ouvrir" title="Ouvrir ce morceau dans Spotify">${ic('ouvrir')}Ouvrir dans Spotify</button><button data-a="mini">${ic('mini')}Réduire</button></div></header><nav class="menu" aria-label="Écrans">${n.map(([k, t]) => bt('v', k, t, '', `data-v="${k}" aria-current="${S.v === k}"`)).join('')}</nav><main id="vue" class="${S.v === 'ecoute' ? '' : 'barre'}">${squelettes[S.v]()}${S.v === 'ecoute' ? '' : barre()}</main><div data-r="pop"></div><div id="dit" role="status"></div>`;
  if (S.v === 'biblio') { S.col ||= speciales[0]; if (!S.col.l) charger(S.col); if (!B.listes || !B.albums) chargerBiblio(); }
  maj();
}
const vus = new WeakMap(); let prevu = 0;
function maj() { if (prevu) return; prevu = 1; queueMicrotask(() => { prevu = 0; dessiner(); }); }
function dessiner() {
  for (const d of [document, pip?.document]) d?.querySelectorAll('[data-r]').forEach(e => {
    const n = e.dataset.r, h = morceaux[n](); if (vus.get(e) === h) return;
    const f = d.activeElement, dedans = f && e.contains(f), a = dedans && f.dataset.a, v = dedans && f.dataset.v, cid = dedans && f.id === 'cid' ? f.value : null, haut = e.scrollTop, avant = e.dataset.quoi, quoi = n === 'titres' ? S.col?.id : n === 'suite' ? ongletVu() + (ongletVu() === 'file' ? E.piste?.uri : '') : '';
    const saisie = $('#cid', e)?.value; e.innerHTML = h; vus.set(e, h); e.dataset.quoi = quoi; e.scrollTop = avant === quoi ? haut : 0;
    if (saisie) $('#cid', e).value = saisie;
    if (cid !== null) $('#cid', e)?.focus(); else if (a) [...e.querySelectorAll('[data-a]')].find(x => x.dataset.a === a && x.dataset.v === v)?.focus({ preventScroll: true });
  });
  document.querySelectorAll('[data-suite]').forEach(e => voir.observe(e));
  volumes(); peindre(true); teinte(); media();
  if (E.piste && !aimes.has(E.piste.uri)) savoirAimes([E.piste]);
}
const voir = new IntersectionObserver(l => l.forEach(x => { if (!x.isIntersecting) return; voir.unobserve(x.target); const c = S.v === 'biblio' ? S.col : S.tab === 'album' && E.piste?.albumUri ? albumDe(E.piste) : cols.get('recents'); if (c && !c.fini) charger(c); }), { rootMargin: '400px', scrollMargin: '400px' });
const volumes = () => { for (const d of [document, pip?.document]) { d?.querySelectorAll('.vol').forEach(e => e.style.setProperty('--l', E.vol + '%')); d?.querySelectorAll('.vv').forEach(e => e.textContent = E.vol + ' %'); d?.querySelectorAll('.vo').forEach(e => { e.value = E.vol; }); } };

// Couleur : la teinte dominante de la pochette, adoucie (métal, pas fluo).
let teinteDe = '';
function teinte() {
  const u = E.piste?.vig || ''; if (u === teinteDe) return; teinteDe = u; if (!u) return poser(262, .03);
  const i = new Image(); i.crossOrigin = 'anonymous'; i.onerror = () => poser(262, .03);
  i.onload = () => { if (u !== teinteDe) return; const c = document.createElement('canvas'), n = c.width = c.height = 28, x = c.getContext('2d', { willReadFrequently: true }); x.drawImage(i, 0, 0, n, n); let d; try { d = x.getImageData(0, 0, n, n).data; } catch { return poser(262, .03); }
    const lin = v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4, b = Array.from({ length: 24 }, () => [0, 0, 0]); let s = 0;
    for (let k = 0; k < d.length; k += 4) { const R = lin(d[k]), G = lin(d[k + 1]), V = lin(d[k + 2]), l = Math.cbrt(.4122214708 * R + .5363325363 * G + .0514459929 * V), m = Math.cbrt(.2119034982 * R + .6806995451 * G + .1073969566 * V), z = Math.cbrt(.0883024619 * R + .2817188376 * G + .6299787005 * V), A = 1.9779984951 * l - 2.428592205 * m + .4505937099 * z, Z = .0259040371 * l + .7827717662 * m - .808675766 * z, C = Math.hypot(A, Z); s += C; const q = b[Math.floor(((Math.atan2(Z, A) / Math.PI + 1) * 12)) % 24]; q[0] += C * C; q[1] += A * C; q[2] += Z * C; }
    const m = b.reduce((a, q) => q[0] > a[0] ? q : a); poser((Math.atan2(m[2], m[1]) * 180 / Math.PI + 360) % 360, Math.max(.008, Math.min(.085, s / (n * n) * .75))); };
  i.src = u;
}
let H = 262, C = .03;
// Les jaunes-verts foncés virent au kaki : ils sont presque ramenés au graphite.
const poser = (h, c) => { c *= h > 75 && h < 140 ? .5 : 1; H = h; C = c; for (const d of [document, pip?.document]) { const a = d && $('#app', d); if (a) { a.style.setProperty('--h', h.toFixed(1)); a.style.setProperty('--c', c.toFixed(3)); } } };

let ph = 0, amp = 0, av = 0, glisse = 0;
function peindre(tout) {
  const D = E.piste?.duree || 0, pos = sp.position(), p = D ? pos / D : 0;
  for (const d of [document, pip?.document]) { if (!d) continue;
    d.querySelectorAll('.wave').forEach(w => { const s = w.firstChild, W = w.clientWidth, h = w.clientHeight, y = h / 2, x = Math.max(4, p * W), A = calme.matches ? 0 : h * .15 * amp; let q = `M2 ${y}`;
      if (A > .1) for (let i = 2; i <= x - 7; i += 3) q += `L${i} ${(y + Math.sin(i / 9 - ph) * A * Math.min(1, (i - 2) / 14, (x - i) / 14)).toFixed(1)}`; else q += `L${Math.max(2, x - 7)} ${y}`;
      const [r, f, m] = s.children; f.setAttribute('d', q); r.setAttribute('d', x + 9 < W ? `M${x + 9} ${y}H${W - 2}` : ''); m.setAttribute('x', x - 2.5); m.setAttribute('y', y - h * .36); m.setAttribute('width', 5); m.setAttribute('height', h * .72); });
    d.querySelectorAll('.t0').forEach(e => { const t = mn(pos); if (e.textContent !== t) e.textContent = t; }); d.querySelectorAll('.t1').forEach(e => { const t = D ? '-' + mn(D - pos) : ''; if (e.textContent !== t) e.textContent = t; });
    if (!glisse) d.querySelectorAll('.pos').forEach(e => { const v = String(Math.round(p * 1000)); if (e.value !== v) { e.value = v; e.setAttribute('aria-valuetext', mn(pos)); } }); }
}
// Animation seulement quand la musique joue et que quelque chose est visible (économie de batterie).
function image(t) { const dt = Math.min(.1, (t - av) / 1000); if (dt > .03) { av = t; const but = E.joue ? 1 : 0; if (E.joue || Math.abs(but - amp) > .01) { amp += (but - amp) * .18; if (Math.abs(but - amp) < .01) amp = but; ph += dt * 3.2; peindre(); } } (pip || window).requestAnimationFrame(image); }

/* ---------- Windows voit la musique (touches du clavier, pilule) ---------- */
// Soloist ne se déclare pas à Windows : la fenêtre le fait à sa place, avec un son muet.
let muet, vuMedia = '';
function sonMuet() { const n = 8000 * 10, b = new DataView(new ArrayBuffer(44 + n)), t = (o, s) => [...s].forEach((c, i) => b.setUint8(o + i, c.charCodeAt(0))); t(0, 'RIFF'); b.setUint32(4, 36 + n, true); t(8, 'WAVEfmt '); b.setUint32(16, 16, true); b.setUint16(20, 1, true); b.setUint16(22, 1, true); b.setUint32(24, 8000, true); b.setUint32(28, 8000, true); b.setUint16(32, 1, true); b.setUint16(34, 8, true); t(36, 'data'); b.setUint32(40, n, true); for (let i = 44; i < 44 + n; i++) b.setUint8(i, 128); const a = new Audio(URL.createObjectURL(new Blob([b], { type: 'audio/wav' }))); a.loop = true; return a; }
function media() {
  const ms = navigator.mediaSession; if (!ms) return;
  if (!E.soloActif || !E.piste) { muet?.pause(); if (vuMedia) { ms.metadata = null; ms.playbackState = 'none'; vuMedia = ''; } return; }
  muet ||= sonMuet(); if (E.joue && muet.paused) muet.play().catch(() => {}); else if (!E.joue) muet.pause();
  ms.playbackState = E.joue ? 'playing' : 'paused';
  if (vuMedia !== E.piste.uri + E.piste.nom) { vuMedia = E.piste.uri + E.piste.nom; ms.metadata = new MediaMetadata({ title: E.piste.nom, artist: E.piste.artistes, album: E.piste.album, artwork: E.piste.img ? [{ src: E.piste.img, sizes: '640x640' }] : [] }); }
  try { ms.setPositionState({ duration: Math.max(1, E.piste.duree / 1000), position: sp.position() / 1000, playbackRate: 1 }); } catch { /* durée inconnue */ }
}
for (const [a, f] of [['play', () => E.joue || act.lec()], ['pause', () => E.joue && act.lec()], ['nexttrack', () => act.av()], ['previoustrack', () => act.arr()], ['seekto', d => sp.aller(d.seekTime * 1000)]]) navigator.mediaSession?.setActionHandler(a, async d => { try { await f(d); } catch (e) { souci(e); } });

/* ---------- Lecteur réduit, toujours au-dessus ---------- */
async function reduire() {
  if (pip) { pip.close(); return; }
  if (!window.documentPictureInPicture) return dit('Le lecteur réduit demande une version récente d’Edge.');
  const w = await documentPictureInPicture.requestWindow({ width: 430, height: 146 }); pip = w;
  w.document.documentElement.lang = 'fr'; w.document.title = 'Sillon';
  const l = w.document.createElement('style'); l.textContent = (await (await fetch('/style.css')).text()).replace(/url\(polices/g, `url(${location.origin}/polices`); w.document.head.append(l); w.document.body.className = 'pip';
  w.document.body.innerHTML = `<div id="app"><section class="mn" aria-label="Lecteur réduit"><div data-r="mcov"></div><div><div data-r="mnom"></div>${wave()}<div class="bt" data-r="mbt"></div></div></section></div>`;
  ecouter(w.document); w.addEventListener('pagehide', () => { pip = null; requestAnimationFrame(image); });
  teinteDe = ''; dessiner(); dit('Tu peux maintenant réduire cette fenêtre.');
}
Object.assign(morceaux, {
  mcov: () => cov(E.piste?.img, 'cov'),
  mnom: () => `<b title="${esc(E.piste?.nom)}">${esc(E.piste?.nom || 'Rien en lecture')}</b><small>${esc(E.piste?.artistes || 'Choisis un titre')}</small>`,
  mbt: () => jeu('rond').replaceAll('rond  pl', 'rond').replaceAll('rond pl', 'rond') + (E.piste ? coeur(E.piste.uri, 'rond aime der') : '')
});

/* ---------- Actions ---------- */
let td2; function dit(m) { const e = $('#dit'); if (!e) return; e.textContent = m; e.classList.add('on'); clearTimeout(td2); td2 = setTimeout(() => e.classList.remove('on'), 3200); }
function souci(e) { if (!(e instanceof sp.Souci)) console.error(e); if (e.code === 'connexion' && S.v !== 'regl') vue(() => { S.v = 'regl'; }); setTimeout(() => dit(e instanceof sp.Souci ? e.message : 'Quelque chose n’a pas marché. Réessaie.'), 60); }
const trouver = v => { const i = v.lastIndexOf(':'); return [v.slice(0, i), +v.slice(i + 1)]; };
const lireCol = (c, i = 0, mel = false) => {
  if (c.uri) return sp.jouer({ context_uri: c.uri, ...(i && !mel ? { offset: { position: c.l[i].n } } : {}) }, c.albums ? undefined : mel);
  const l = (c.l || []).slice(i).filter(p => p?.jouable).map(p => p.uri); if (!l.length) throw new sp.Souci('Cette liste est vide.'); return sp.jouer({ uris: l.slice(0, 100) }, mel);
};
const act = {
  v: k => vue(() => { S.v = k; }), mini: reduire, lec: () => sp.lecture(), av: () => sp.suivant(), arr: () => sp.precedent(), alea: () => sp.aleatoire(), rep: () => sp.repeter(),
  tab: k => { S.tab = k; maj(); }, g: k => { S.g = k; maj(); }, qt: k => { S.qt = k; maj(); },
  col: id => { const c = cols.get(id); const f = () => { S.col = c; if (!c.l) charger(c); }; if (S.v === 'biblio') { f(); maj(); } else vue(() => { S.v = 'biblio'; f(); }); },
  album: () => act.col(albumDe(E.piste).id), albumTop: () => act.col(albumDe(S.res.top).id),
  lireCol: () => lireCol(S.col), melCol: () => lireCol(S.col, 0, true),
  jouer: v => {
    const [n, i] = trouver(v), p = listes[n][i]; if (n === 'file') return sp.sauter(i);
    if (n === 'col') return lireCol(S.col, i);
    if (n === 'onglet') return ongletVu() === 'album' ? lireCol(albumDe(E.piste), i) : lireCol(cols.get('recents'), i);
    return sp.jouer(p.albumUri ? { context_uri: p.albumUri, offset: { uri: p.uri } } : { uris: [p.uri] });
  },
  ajouter: async v => { const [n, i] = trouver(v), p = listes[n][i]; await sp.ajouter(p); dit(p.nom + ' : ajouté à la file'); },
  aime: async u => { const x = !!aimes.get(u); aimes.set(u, !x); maj(); try { await sp.api(x ? 'DELETE' : 'PUT', '/me/library?uris=' + encodeURIComponent(u)); const c = cols.get('aimes'); if (c !== S.col || S.v !== 'biblio') Object.assign(c, { l: null, suite: '', fini: false }); dit(x ? 'Retiré des titres aimés' : 'Ajouté aux titres aimés'); } catch (e) { aimes.set(u, x); maj(); throw e; } },
  pop: async () => { if (S.pop) { S.pop = false; return maj(); } S.pop = true; maj(); try { const l = await sp.appareils(); if (S.pop) S.pop = l; } catch (e) { S.pop = false; maj(); throw e; } maj(); },
  app: async id => { S.pop = false; maj(); await sp.transferer(id); },
  ouvrir: () => { const [, t, id] = (E.piste?.uri || '').split(':'); window.open('https://open.spotify.com/' + (id ? t + '/' + id : ''), '_blank', 'noreferrer'); },
  relier: () => sp.seConnecter($('#cid').value), copier: async () => { await navigator.clipboard.writeText(sp.RETOUR); dit('Adresse copiée'); },
  ordre: async o => { E.local = await sp.local(o); maj(); if (o === 'cle') dit('Colle ta clé dans la fenêtre noire, puis Entrée.'); }
};
const faire = async (a, v) => { try { await act[a](v); } catch (e) { souci(e); } };
function ecouter(d) {
  d.addEventListener('click', e => { const b = e.target.closest('[data-a]'); if (b) return faire(b.dataset.a, b.dataset.v); if (S.pop && !e.target.closest('.pop')) { S.pop = false; maj(); } });
  d.addEventListener('input', e => { const i = e.target; if (i.classList.contains('pos')) { glisse = 1; E.pos = i.value / 1000 * (E.piste?.duree || 0); E.t = performance.now(); peindre(); } else if (i.classList.contains('vo')) { sp.volume(+i.value); volumes(); } else if (i.id === 'q') { S.q = i.value; chercher(); } });
  d.addEventListener('change', async e => { if (e.target.classList.contains('pos')) { glisse = 0; if (E.piste) try { await sp.aller(e.target.value / 1000 * E.piste.duree); } catch (x) { souci(x); } } });
  d.addEventListener('wheel', e => { if (e.target.closest('.vol')) { e.preventDefault(); sp.volume(E.vol - Math.sign(e.deltaY) * 4); volumes(); } }, { passive: false });
  d.addEventListener('keydown', e => {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); if (S.v !== 'cherche') { S.v = 'cherche'; S.pop = false; batir(); } $('#q').focus(); return $('#q').select(); }
    if (e.key === 'Escape' && S.pop) { S.pop = false; return maj(); }
    if (e.ctrlKey || e.metaKey || e.altKey || e.repeat && !e.key.startsWith('Arrow') || e.target.matches('input')) return;
    if (e.key === ' ' && !e.target.closest('button,a')) { e.preventDefault(); faire('lec'); } else if (e.key.toLowerCase() === 'm') faire('mini');
    else if (E.piste && (e.key === 'ArrowRight' || e.key === 'ArrowLeft')) { e.preventDefault(); sp.aller(Math.max(0, Math.min(E.piste.duree - 1000, sp.position() + (e.key === 'ArrowRight' ? 1e4 : -1e4)))).catch?.(souci); }
    else if (['1', '2', '3'].includes(e.key)) faire('v', ['ecoute', 'biblio', 'cherche'][e.key - 1]);
  });
}
ecouter(document); addEventListener('resize', () => peindre());
sp.surChangement(maj, dit);
let erreur; try { await sp.retourConnexion(); } catch (e) { erreur = e; }
if (!sp.connecte()) S.v = 'regl';
batir(); poser(262, .03); if (erreur) souci(erreur);
sp.veiller(); sp.releve(300); requestAnimationFrame(image);
