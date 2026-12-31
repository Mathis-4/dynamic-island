import * as sp from './spotify.js';
import { lumiere, okl } from './maree.js';
import { parolesDe, rangDe } from './paroles.js';
import { TR, preparer, recomposer, chercherSouvenirs } from './trouvailles.js';
import * as nuit from './minuterie.js';
import * as an from './compte.js';
import { teinteDeImage, fondDe } from './couleurs.js';
import { attendreLien, adresseLue } from './lien.js';
const E = sp.E, $ = (s, r = document) => r.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => '&#' + c.charCodeAt(0) + ';');
// Dans l'appli Android (tablette) : pas de lecteur sur place, Sillon commande celui qu'on choisit.
const TAB = !!window.Appareil; if (TAB) { document.documentElement.classList.add('tactile'); document.querySelector('meta[name=viewport]').content = 'width=1280'; }
// « Les demandes » : seulement sur la tablette, le fichier n'existe pas sur le PC.
const DM = TAB ? await import('./demandes.js').catch(() => null) : null;
const calme = matchMedia('(prefers-reduced-motion: reduce)');
const ICI = TAB ? 'Le PC (Sillon)' : 'Ce PC';
const mn = ms => { const s = Math.floor(ms / 1000), h = Math.floor(s / 3600); return (h ? h + ':' + String(Math.floor(s / 60) % 60).padStart(2, '0') : Math.floor(s / 60)) + ':' + String(s % 60).padStart(2, '0'); };
const S = { v: 'ecoute', tab: 'file', g: 'tout', col: null, q: '', qt: 'track', pop: false, res: null, tiroir: false, mis: new Set(), maiaApres: '', pile: null, menu: null, nuit: false };
const aimes = new Map();

/* ---------- Icônes ---------- */
const P = { ecoute: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.6"/><path d="M12 6.2a5.8 5.8 0 0 1 5.8 5.8"/>', biblio: '<path d="M5 4v16M10 4v16M14.5 4.6l4.6 15"/>', cherche: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>', mini: '<rect x="3" y="4.5" width="18" height="15" rx="3"/><rect x="11.5" y="12" width="6.5" height="4.5" rx="1.2" fill="currentColor"/>', regl: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>', aime: '<path d="M12 20S4 15.2 4 9.4A4.4 4.4 0 0 1 12 7a4.4 4.4 0 0 1 8 2.4C20 15.2 12 20 12 20Z"/>', alea: '<path d="M3 7h3.5c5 0 6 10 11 10H21M18 14l3 3-3 3M3 17h3.5c1.6 0 2.7-1 3.6-2.4M13.5 9.4C14.5 8 15.7 7 17.5 7H21M18 4l3 3-3 3"/>', rep: '<path d="M4 12V9.5A3.500 3.500 0 0 1 7.500 6H20M17 3l3 3-3 3M20 12v2.500a3.500 3.500 0 0 1-3.500 3.500H4M7 21l-3-3 3-3"/>', plus: '<path d="M4 7h11M4 12h7M4 17h7M17 12v8M13 16h8"/>', ouvrir: '<path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/>', pc: '<rect x="3" y="5" width="18" height="11" rx="2"/><path d="M8 20h8"/>', tel: '<rect x="7" y="3" width="10" height="18" rx="2.5"/><path d="M11 18h2"/>', ench: '<rect x="6" y="3" width="12" height="18" rx="3"/><circle cx="12" cy="14" r="3"/><path d="M12 7h.01"/>' };
Object.assign(P, { retour: '<path d="M20 12H5M11 5.500 4.500 12l6.500 6.500"/>', moins: '<path d="M5 12h14"/>', plusv: '<path d="M5 12h14M12 5v14"/>', paroles: '<path d="M5 6h14M5 11h9M5 16h12M5 21h6"/>', file: '<path d="M4 6h16M4 11h16M4 16h9M17 14v7l4-3.5z"/>', autre: '<path d="M4 12a8 8 0 0 1 14-5.3L20 9M20 4v5h-5M20 12a8 8 0 0 1-14 5.3L4 15M4 20v-5h5"/>', ferme: '<path d="M6 6l12 12M18 6L6 18"/>', lune: '<path d="M20 14.500A8.500 8.500 0 0 1 9.500 4a8.500 8.500 0 1 0 10.500 10.500Z"/>', mix: '<circle cx="6" cy="12" r="2.500"/><path d="M8.500 12H12c3 0 3-6 6-6h2M12 12c3 0 3 6 6 6h2M12 12h8"/>', dossier: '<path d="M4 6h11M4 11h11M4 16h6M17 13v8M13 17h8"/>', son: '<path d="M4 9.500v5h3.500L12 18.500v-13L7.500 9.500ZM15.500 9a4 4 0 0 1 0 6M18 6.500a8 8 0 0 1 0 11"/>' });
const F = { lire: '<path d="M7 4.6v14.8c0 .8.9 1.3 1.6.9l11.6-7.4c.6-.4.6-1.3 0-1.7L8.600 3.700C7.900 3.300 7 3.800 7 4.600Z"/>', pause: '<rect x="5.500" y="4" width="4.800" height="16" rx="1.400"/><rect x="13.700" y="4" width="4.800" height="16" rx="1.400"/>', avant: '<path d="M5 5.300v13.400c0 .8.900 1.200 1.500.7l8.500-6.600c.5-.4.5-1.200 0-1.600L6.500 4.600C5.900 4.100 5 4.500 5 5.300Z"/><rect x="16.500" y="4.500" width="3" height="15" rx="1.200"/>', arr: '<path d="M19 5.300v13.400c0 .8-.9 1.200-1.500.7L9 12.800c-.5-.4-.5-1.200 0-1.600l8.500-6.600c.6-.5 1.500-.1 1.500.7Z"/><rect x="4.500" y="4.500" width="3" height="15" rx="1.200"/>' };
const ic = n => `<svg class="i ${F[n] ? 'p' : ''}" viewBox="0 0 24 24" aria-hidden="true">${F[n] || P[n]}</svg>`;
const bt = (a, n, l, cl = 'rond', x = '') => `<button class="${cl}" data-a="${a}" aria-label="${l}" title="${l}" ${x}>${ic(n)}</button>`;
const cov = (u, cl) => u ? `<img class="${cl}" src="${esc(u)}" alt="" loading="lazy">` : `<span class="${cl} rien">${cl === 'cov' ? ic('ecoute') : ''}</span>`;
const vigCol = c => { const u = c.vig || c.l?.find(p => p?.vig)?.vig; return u ? cov(u, 'vig') : `<span class="vig rien">${ic({ aimes: 'aime', mois: 'son', recents: 'autre' }[c.id] || 'file')}</span>`; };
const icApp = a => !a || a.local || /computer/i.test(a.type || '') ? 'pc' : /phone|tablet/i.test(a.type || '') ? 'tel' : 'ench';

/* ---------- Bibliothèque : gardée en mémoire le temps de la fenêtre ---------- */
const B = { listes: null, albums: null };
const speciales = [['aimes', 'Titres aimés', '/me/tracks?limit=40'], ['mois', 'Mes titres du mois', '/me/top/tracks?time_range=short_term&limit=40'], ['recents', 'Écoutés récemment', '/me/player/recently-played?limit=40']]
  .map(([id, nom, url]) => ({ id, nom, url, genre: 'pl', sous: id === 'aimes' ? '' : id === 'mois' ? 'Le plus écouté sur 4 semaines' : 'Historique' }));
const deListe = p => ({ a: p.owner?.id, commune: p.collaborative, id: p.uri, uri: p.uri, nom: p.name, genre: 'pl', sous: '', total: (p.items || p.tracks)?.total, img: sp.vignettes.plusGrande(p.images), vig: sp.vignettes.petite(p.images), url: `/playlists/${p.id}/items?limit=40&additional_types=track,episode` });
const deAlbum = a => ({ id: a.uri, uri: a.uri, nom: a.name, genre: 'al', sous: (a.artists || []).map(x => x.name).join(', '), total: a.total_tracks, img: sp.vignettes.plusGrande(a.images), vig: sp.vignettes.petite(a.images), url: `/albums/${a.id}/tracks?limit=40`, album: a });
const deArtiste = a => ({ id: a.uri, uri: a.uri, nom: a.name, genre: 'ar', sous: 'Artiste', img: sp.vignettes.plusGrande(a.images), vig: sp.vignettes.petite(a.images), art: a.id, rayons: {} });
const cols = new Map(speciales.map(c => [c.id, c]));
const garder = c => { const x = cols.get(c.id); if (!x) cols.set(c.id, c); else { x.a ||= c.a; x.commune ||= c.commune; if (!x.img && c.img) { x.img = c.img; x.vig = c.vig; } } return x || c; };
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
    const rep = await sp.api('GET', c.suite || c.url), d = rep.tracks || rep, n = c.l.length;
    const neuf = (d.items || []).map(x => c.albums ? garder(deAlbum(x)) : sp.piste('item' in x ? x.item : 'track' in x ? x.track : x, c.album)).map((p, i) => p && { ...p, n: n + i, ctx: d.items[i].context?.uri });
    c.l.push(...neuf); if (d.total != null) c.total = d.total;
    c.suite = !c.une && d.next && d.next.replace('https://api.spotify.com/v1', ''); c.fini = !c.suite; c.erreur = '';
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
const rang = (p, liste, i) => p ? `<div class="rg ${p.uri === E.piste?.uri ? 'on' : ''} ${p.jouable ? '' : 'non'}" data-l="${liste}:${i}">${cov(p.vig, 'vig')}<div><b title="${esc(p.nom)}">${esc(p.nom)}</b><small class="qui" title="${esc(p.artistes)}">${noms(p.qui, p.artistes)}</small></div>${p.jouable ? `<button class="go" data-a="jouer" data-v="${liste}:${i}" aria-label="Lire ${esc(p.nom)}, ${esc(p.artistes)}"></button><span class="act">${coeur(p.uri, 'aime')}${bt('ajouter', 'plus', 'Ajouter à la file', '', `data-v="${liste}:${i}"`)}</span>` : '<span></span>'}<small class="dur">${mn(p.duree)}</small></div>` : '';
// Chercher et trier dans la liste ouverte : tout se fait ici, une fois la liste entière chargée.
const TRIS = [['', 'Ordre de la liste'], ['nom', 'Par titre'], ['artistes', 'Par artiste'], ['duree', 'Par durée']], simple = s => String(s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
function visibles(c) {
  const mots = simple(S.cherche).split(/\s+/).filter(Boolean), l = (c.l || []).filter(p => p && mots.every(m => simple(p.nom + ' ' + p.artistes + ' ' + p.album).includes(m)));
  return S.tri ? l.sort((a, b) => S.tri === 'duree' ? a.duree - b.duree : a[S.tri].localeCompare(b[S.tri], 'fr', { sensitivity: 'base', numeric: true })) : l;
}
async function toutCharger() { const c = S.col; while (c === S.col && (S.cherche || S.tri) && !c.fini) { if (c.enCours) await new Promise(f => setTimeout(f, 150)); else await charger(c); } }
const lireTri = i => { const l = visibles(S.col).slice(i).filter(p => p.jouable).map(p => p.uri).slice(0, 100); if (!l.length) throw new sp.Souci('Aucun titre à lire ici.'); return sp.jouer({ uris: l }, false); };
const rangs = (nom, l, k = -1) => { listes[nom] = l; return l.map((p, i) => (i === k ? '<p class="suite">Choisi par Spotify pour continuer</p>' : '') + rang(p, nom, i)).join(''); };
const attente = c => c.erreur ? `<p class="attente">${esc(c.erreur)}</p>` : c.fini ? '' : `<p class="attente" data-suite="${c.l?.length || 0}">Chargement…</p>`;
// L'avancement : toute la largeur de la fenêtre se clique et se glisse.
const tour = () => `<div class="tour"><div class="plat" hidden><i></i></div><div class="vise" hidden><span></span></div><div class="li"><p><span class="tps"></span><span class="t1"></span></p></div><input type="range" class="pos" min="0" max="1000" aria-label="Position dans le morceau"></div>`;
const vol = () => `<label class="vol" title="Volume (molette ou glisser)"><i></i>${ic('son')}<span class="vv"></span><input type="range" class="vo" min="0" max="100" aria-label="Volume"></label>`;
const niveauVol = () => `<div class="hv" title="Volume (glisser, ou molette)"><p><b class="vv"></b><i></i><small>Volume</small></p><input type="range" class="vo" min="0" max="100" aria-label="Volume"></div>`;
const jeu = cl => bt('arr', 'arr', 'Titre précédent', cl) + bt('lec', E.joue ? 'pause' : 'lire', E.joue ? 'Pause' : 'Lecture', cl + ' pl') + bt('av', 'avant', 'Titre suivant', cl);

// Maia joue quand le lecteur de ce PC suit la « playlist » du DJ.
const maia = () => E.soloActif && E.ctx === sp.DJ;
const squelettes = {
  // Tablette : une télécommande. Rien ne se cache, la file reste à droite et la lumière devient la barre de lecture (choix de Mathis le 27/12/2026).
  ecoute: () => TAB ? `<div class="ec tab">${tour()}<section><div class="haut" data-r="haut"></div><div class="jeu"><div class="cmd" data-r="btns"></div><div class="volg">${bt('vMoins', 'moins', 'Moins fort')}${vol()}${bt('vPlus', 'plusv', 'Plus fort')}</div></div><p class="ph" aria-hidden="true"></p></section><section class="carte"><div class="seg" data-r="onglets"></div><div class="liste" data-r="cote"></div><div data-r="cale" style="display:contents"></div><div class="par" hidden><div></div></div></section></div>` : `<div class="ec">${tour()}<div class="haut" data-r="haut"></div><div class="par" hidden><div></div></div><div class="bas"><div class="cmd" data-r="btns"></div><div class="ap"><p class="doux">Après ce titre</p><div class="suites" role="group" aria-label="Après ce titre" data-r="suites"></div></div></div>${niveauVol()}</div>`,
  maia: () => `<div class="maia"><div data-r="mhaut"></div><section class="mchoix" data-r="mchoix"></section><div class="mbas" data-r="mbas"></div></div>`,
  idees: () => `<div class="tr" data-r="idees"></div>`, scores: () => `<section class="carte scores" data-r="scores"></section>`,
  biblio: () => `<div class="bib"><section class="carte"><div class="seg" data-r="filtres"></div><div class="liste" data-r="cols"></div></section><section class="carte"><div data-r="tete" style="flex:none"></div><div class="tri" id="tri"><label class="champ">${ic('cherche')}<input id="fl" type="search" placeholder="Chercher dans cette liste" autocomplete="off" spellcheck="false" aria-label="Chercher dans cette liste"></label><select id="ordre" aria-label="Trier">${TRIS.map(([k, t]) => `<option value="${k}">${t}</option>`).join('')}</select></div><div class="liste" data-r="titres"></div></section></div>`,
  artiste: () => `<div class="res arti"><section class="carte"><div data-r="artete"></div><div class="liste" data-r="artitres"></div></section><section class="carte"><div class="seg" data-r="rayons"></div><div class="liste" data-r="disques"></div></section></div>`,
  cherche: () => `<div class="rech"><label class="champ">${ic('cherche')}<input id="q" type="text" placeholder="Un titre, un artiste, un album" autocomplete="off" spellcheck="false" value="${esc(S.q)}" aria-label="Rechercher"></label><div data-r="res" style="display:grid;min-height:0"></div></div>`,
  regl: () => `<div class="reg" data-r="regl"></div>`
};
const tuile = (a, p, titre, sinon, mis, v = '') => `<button class="su" data-a="${a}" ${v && `data-v="${v}"`} aria-pressed="${!!mis}" ${p ? '' : 'disabled'}>${cov(p?.vig, 'vig')}<span><small>${titre}</small><b title="${esc(p?.nom)}">${esc(p?.nom || sinon)}</b></span></button>`;
// Un titre du même disque que tu n'as jamais aimé.
const faceDe = p => { if (!p?.albumUri) return null; const c = cols.get(p.albumUri); return c?.l?.find(x => x?.jouable && x.uri !== p.uri && (S.mis.has(x.uri) || x.uri !== E.file[0]?.uri && aimes.get(x.uri) === false)) || null; };
const souvenirDe = p => { const l = (TR.souvenirs || []).filter(x => x.uri !== p?.uri); return l.length ? l[Math.floor(new Date().getMinutes() / 10) % l.length] : null; };
const heure = d => `${d.getHours()} h ${String(d.getMinutes()).padStart(2, '0')}`;
const calage = () => `<div class="cale"><button class="b" data-a="caleTot">Plus tôt</button><span class="doux">${sp.cale.lire() ? 'Décalage ' + (sp.cale.lire() / 1000).toLocaleString('fr-FR', { signDisplay: 'always' }) + ' s' : 'Sans décalage'}</span><button class="b" data-a="caleTard">Plus tard</button></div>`;
const morceaux = {
  haut: () => { const p = E.piste; if (!p) return `${cov('', 'cov')}<div class="id"><h1 id="gt">Rien en lecture</h1><p class="qui">${TAB ? 'Choisis un titre dans la Bibliothèque.' : 'Lance Maia, ou choisis un titre dans la Bibliothèque.'}</p><div class="gestes">${TAB ? `<button class="b pr" data-a="v" data-v="biblio">${ic('biblio')}Bibliothèque</button>` : `<button class="b pr" data-a="maia">${ic('lire')}Lancer Maia</button>`}${TAB ? '' : `<button class="b" data-a="tiroir">${ic('file')}Écoutés récemment</button>`}</div></div>`;
    return `${p.img ? `<img class="cov" src="${esc(p.img)}" alt="Pochette de ${esc(p.album)}">` : cov('', 'cov')}<div class="id"><h1 id="gt" title="${esc(p.nom)}">${esc(p.nom)}</h1><p class="qui" title="${esc(p.artistes)}">${maia() ? 'Choisi par DJ Maia : ' : ''}${noms(p.qui, p.artistes)}</p>${p.album && p.album !== p.nom && p.album !== p.artistes ? `<p class="qui alb" title="${esc(p.album)}">Album : ${p.albumUri ? `<button data-a="album">${esc(p.album)}</button>` : esc(p.album)}</p>` : ''}${DM?.par(p.uri) ? `<p class="qui alb">Proposé par ${esc(DM.par(p.uri))}</p>` : ''}<div class="gestes">${coeur(p.uri)}${TAB ? `<button class="b" data-a="rangeTitre">${ic('dossier')}Ranger</button>` : sansParoles ? `<button class="b" data-a="ouvrir" title="Pas de paroles calées pour ce titre : l’ouvrir dans Spotify">${ic('paroles')}Paroles dans Spotify</button>` : `<button class="b" data-a="paroles" aria-pressed="${avecParoles}">${ic('paroles')}Paroles</button>`}${TAB ? '' : `<button class="b" data-a="tiroir" aria-pressed="${S.tiroir}">${ic('file')}File d’attente</button>`}</div></div>`; },
  suites: () => { const p = E.piste, f = faceDe(p), so = souvenirDe(p), c = p?.albumUri && cols.get(p.albumUri);
    return tuile('tiroir', E.file[0], 'File d’attente', p ? 'Rien ensuite' : 'Rien pour l’instant') + tuile('glisser', f, 'Face cachée', !p ? 'Rien en lecture' : !c?.fini ? 'Je regarde le disque…' : 'Rien d’autre ici', f && S.mis.has(f.uri), 'face') + tuile('glisser', so, 'Retrouvailles', TR.souvenirs ? 'Pas encore de souvenirs' : 'Je cherche…', so && S.mis.has(so.uri), 'souvenir')
      + (TAB ? '' : `<button class="su" data-a="maiaApres" aria-pressed="${!!S.maiaApres}" ${maia() ? 'disabled' : ''}><span class="goutte"><i></i></span><span><small>${maia() ? 'Aux commandes' : 'Passer la main'}</small><b>DJ Maia</b></span></button>`); },
  mhaut: () => `<h1>DJ Maia</h1><p class="dit">${maia() ? 'Maia choisit et enchaîne. Laisse tourner, ou passe au titre suivant.' : E.soloLogue ? 'Le DJ de Spotify, avec sa voix et ses choix pour toi.' : 'Le DJ de Spotify, avec sa voix. Il lui faut le lecteur de ce PC, à installer une fois dans les réglages.'}</p>`,
  mchoix: () => { const l = choixMaia(); return l.length ? `<h2>Ses derniers choix</h2>${rangs('maia', l)}` : ''; },
  mbas: () => { const p = E.piste; return maia() ? `<div class="mt">${cov(p?.img, 'cov')}<div><h2 title="${esc(p?.nom)}">${esc(p?.nom || 'Maia arrive…')}</h2><p class="doux qui">${noms(p?.qui, p?.artistes)}</p></div></div><div class="mg">${p ? coeur(p.uri) : ''}${bt('lec', E.joue ? 'pause' : 'lire', E.joue ? 'Pause' : 'Lecture', 'pl')}<button class="b" data-a="av">${ic('avant')}Titre suivant</button><button class="b" data-a="parler">${ic('tel')}Changer d’ambiance</button></div>` : `<div>${E.soloLogue ? `<button class="b pr gros" data-a="maia">${ic('lire')}Lancer Maia</button>` : `<button class="b pr gros" data-a="v" data-v="regl">${ic('regl')}Installer le lecteur</button>`}</div>`; },
  idees: () => {
    if (!TR.vivier) return `<section class="carte pile"><h2>Trouvailles</h2><p>${esc(TR.erreur || 'Je parcours tes titres aimés…')}</p>${TR.erreur ? '<div class="regle"><button class="b" data-a="reprendre">Réessayer</button></div>' : ''}</section>`;
    const c = TR.compo, ec = Math.round((TR.min * 6e4 - c.s) / 1000), d = TR.disques[TR.n % (TR.disques.length || 1)], a = d && albumDe(d); if (a && !a.l) charger(a);
    const t = (a?.l || []).filter(Boolean); listes.face = t; const long = Math.max(1, ...t.map(p => p.duree)), gris = t.filter(p => aimes.get(p.uri) === false).length;
    return `<section class="carte pile"><div class="l1"><div><h2>Pile à l’heure</h2><p>Dis quand tu dois partir. Tes titres sont assemblés pour que le dernier finisse juste à temps, puis la musique s’arrête.</p></div><div class="heure"><small>${!c.r.length ? 'Pas assez de titres aimés' : ec <= 1 ? 'Fin à la seconde près' : ec < 60 ? 'Fin ' + ec + ' secondes avant' : 'Fin un peu avant'}</small><span id="hf">${heure(new Date(Date.now() + TR.min * 6e4))}</span></div></div>
<div class="bande ${c.r.length > 14 ? 'serre' : ''}" role="group" aria-label="${c.r.length} titres mis bout à bout">${c.r.map((p, i) => `<span data-t="${i}" data-u="${esc(p.vig)}" style="width:${(p.duree / c.s * 100).toFixed(2)}%" title="${esc(p.nom + ', ' + p.artistes)}">${cov(p.img, 'vig')}<b>${esc(p.nom)}</b><small>${esc(p.artistes)}</small></span>`).join('')}</div>
<div class="regle"><label class="gl"><span>Dans <b id="dm">${TR.min} min</b></span><input class="r" type="range" id="min" min="10" max="90" step="5" value="${TR.min}" style="--l:${(TR.min - 10) / .8}%"></label><button class="b" data-a="recompo">${ic('autre')}Autres titres</button><button class="b pr" data-a="lancePile" ${c.r.length ? '' : 'disabled'}>${ic('lire')}Lancer</button></div></section>
<section class="carte"><div class="tl"><h2>Face cachée</h2>${TR.disques.length > 1 ? `<button class="b" data-a="disque">${ic('autre')}Un autre disque</button>` : ''}</div>${a ? `<p>En clair, ce que tu aimes sur « ${esc(a.nom)} ». En sombre, ${gris ? 'ce que tu as laissé de côté' : 'le reste du disque'}.</p><div class="fl">${cov(a.img, 'cov')}<div class="barres" data-quoi="${esc(a.id)}">${t.map((p, i) => `<button class="ba ${aimes.get(p.uri) ? 'oui' : ''}" data-a="jouer" data-v="face:${i}" ${p.jouable ? '' : 'disabled'} title="${esc(p.nom)}"><b>${esc(p.nom)}</b><span class="lg"><i style="width:${(p.duree / long * 100).toFixed(1)}%"></i></span><small class="dur">${mn(p.duree)}</small></button>`).join('') || `<p class="doux">${esc(a.erreur || 'Chargement…')}</p>`}</div></div>` : '<p>Aime un titre d’un album pour voir ce que tu as laissé de côté.</p>'}</section>
<section class="carte"><h2>Retrouvailles</h2><p>${esc(TR.quand || 'Je remonte dans tes titres aimés…')}</p><div class="souv">${rangs('souv', TR.souvenirs || [])}</div></section>`;
  },
  tiroir: () => S.tiroir && S.v === 'ecoute' ? `<aside class="tiroir" aria-label="File d’attente"><div class="tl"><div class="seg">${[['file', 'À suivre'], ['album', 'L’album'], ['recents', 'Récents']].map(([k, n]) => `<button data-a="tab" data-v="${k}" aria-pressed="${ongletVu() === k}">${n}</button>`).join('')}</div>${bt('tiroir', 'ferme', 'Fermer')}</div><div class="liste">${suiteDe()}</div></aside>` : '',
  btns: () => { const r = { off: 'Répéter', context: 'Répéter la liste', track: 'Répéter ce titre' }[E.rep]; return bt('alea', 'alea', 'Lecture aléatoire', 'rond', `aria-pressed="${E.alea}"`) + jeu('rond') + `<button class="rond" data-a="rep" aria-label="${r}" title="${r}" aria-pressed="${E.rep !== 'off'}">${ic('rep')}${E.rep === 'track' ? '<em>1</em>' : ''}</button>`; },
  app: () => { const n = E.app ? E.app.local ? ICI : E.app.nom : 'Où écouter'; return `<button class="app" data-a="pop" title="Où écouter">${ic(icApp(E.app))}<span>${esc(n)}</span></button>`; },
  filtres: () => [['tout', 'Tout'], ['pl', 'Playlists'], ['al', 'Albums']].map(([k, n]) => `<button data-a="g" data-v="${k}" aria-pressed="${S.g === k}">${n}</button>`).join(''),
  cols: () => { const l = [...(S.g !== 'al' ? [...speciales, ...(B.listes || [])] : []), ...(S.g !== 'pl' ? B.albums || [] : [])]; return l.map(c => `<button class="col" data-a="col" data-v="${esc(c.id)}" aria-current="${c === S.col}">${vigCol(c)}<span><b>${esc(c.nom)}</b><small>${esc(c.genre === 'al' ? 'Album · ' + c.sous : c.total != null ? c.total + (c.total > 1 ? ' titres' : ' titre') : c.sous || 'Playlist')}</small></span></button>`).join('') + (B.listes && B.albums ? '' : B.enCours ? '<p class="attente">Chargement…</p>' : ''); },
  tete: () => { const c = S.col; if (!c) return ''; const im = c.img || c.l?.find(p => p?.img)?.img; return `<div class="tete">${cov(im, 'cov')}<div><h2 title="${esc(c.nom)}">${esc(c.nom)}</h2><p>${[c.genre === 'al' ? noms(c.album.artists, c.sous) : esc(c.sous), c.genre === 'al' && (c.album.release_date || '').slice(0, 4), c.total != null && c.total + (c.total > 1 ? ' titres' : ' titre')].filter(Boolean).join(' · ')}</p><div class="bs"><button class="b pr" data-a="lireCol">${ic('lire')}Lire</button><button class="b" data-a="melCol">${ic('alea')}Mélanger</button>${c.genre === 'al' ? `<button class="b" data-a="albumFile" data-v="${esc(c.id)}">${ic('plus')}Ajouter à la file</button>` : ''}</div></div></div>`; },
  titres: () => { const c = S.col; if (!c) return ''; return rangs('col', visibles(c)) + (S.cherche && c.fini && c.l.length && !listes.col.length ? '<p class="attente">Aucun titre ne correspond.</p>' : '') + (c.fini && !c.erreur && !c.l.length ? '<p class="attente">C’est vide pour l’instant.</p>' : attente(c)); },
  retour: () => passees.length ? bt('retour', 'retour', 'Revenir à la page précédente (Alt + flèche gauche)') : '',
  artete: () => { const c = S.ar; return `<div class="tete">${cov(c.img, 'cov')}<div><h2 title="${esc(c.nom)}">${esc(c.nom)}</h2><div class="bs"><button class="b pr" data-a="lireArtiste">${ic('lire')}Lire</button></div></div></div>`; },
  artitres: () => { const x = rayon(S.ar, 'titres'); return rangs('artiste', (x.l || []).filter(p => p?.qui.some(a => a.id === S.ar.art))) + (x.fini && !x.erreur && !listes.artiste.length ? '<p class="attente">Aucun titre trouvé.</p>' : attente(x)); },
  rayons: () => RAYONS.map(([k, n]) => `<button data-a="rayon" data-v="${k}" aria-pressed="${rayonVu(S.ar) === k}">${n}</button>`).join(''),
  disques: () => { const x = rayon(S.ar, rayonVu(S.ar)); return `<div class="disques">${disques(x).map(a => `<button data-a="col" data-v="${esc(a.id)}" title="${esc(a.nom)}">${cov(a.img, 'cov')}<b>${esc(a.nom)}</b><small>${esc(quel(a))}</small></button>`).join('')}</div>${vide(x) ? '<p class="attente">Rien ici pour cet artiste.</p>' : attente(x)}`; },
  res: () => resultats(),
  bou: () => { const p = E.piste; return p ? `${cov(p.vig, 'vig')}<span><b title="${esc(p.nom)}">${esc(p.nom)}</b><small>${esc(p.artistes)}</small></span>` : `${cov('', 'vig')}<span><b>Rien en lecture</b><small>Choisis un titre</small></span>`; },
  bbt: () => jeu('rond'),
  montre: () => { const d = new Date(); return `${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; },
  regl: () => reglages(), scores: () => DM.scores(),
  onglets: () => [['file', 'À suivre'], ['paroles', 'Paroles'], ['album', 'L’album'], ['recents', 'Récents'], ...(DM ? [['demandes', 'Demandes']] : [])].map(([k, n]) => `<button data-a="tab" data-v="${k}" aria-pressed="${ongletVu() === k}">${n}${k === 'demandes' && DM.nb() ? ` <b class="nb">${DM.nb()}</b>` : ''}</button>`).join(''),
  cote: () => ongletVu() === 'demandes' ? DM.ecran() : ongletVu() === 'paroles' ? sansParoles ? `<p class="attente">Pas de paroles calées pour ce titre.</p>` : '' : suiteDe(),
  cale: () => ongletVu() === 'paroles' && !sansParoles && E.app ? calage() : '',
  neuf: () => neuve && !S.neufTard ? `<div class="neuf" role="status"><p><b>Nouvelle version disponible</b> <span class="doux">${esc(neuve)}</span></p><button class="b pr" data-a="majAppli">Mettre à jour</button><button class="b" data-a="neufTard">Plus tard</button></div>` : '',
  pop: () => S.pop ? `<div class="pop" role="group" aria-label="Où écouter"><h3>Où écouter</h3>${S.pop === true ? '<p>Recherche des appareils…</p>' : S.pop.map(a => `<button data-a="app" data-v="${esc(a.id)}" aria-pressed="${E.app ? E.app.local ? a.local : a.nom === E.app.nom : a.actif}">${ic(icApp(a))}${esc(a.local ? ICI : a.nom)}</button>`).join('') || '<p>Aucun appareil trouvé. Ouvre Spotify quelque part' + (TAB ? '' : ', ou installe le lecteur de ce PC') + '.</p>'}${!TAB && avecParoles && E.app && !E.soloActif ? `<p>Paroles sur ${esc(E.app.nom)}</p>${calage()}` : ''}<button data-a="v" data-v="regl">${ic('regl')}Réglages</button></div>` : '',
  lune: () => nuit.active() ? `<button class="app" data-a="nuit" title="Minuterie de sommeil" aria-pressed="true">${ic('lune')}<span>${nuit.texte()}</span></button>` : bt('nuit', 'lune', 'Minuterie de sommeil'),
  nuit: () => S.nuit ? `<div class="pop" role="group" aria-label="Minuterie de sommeil"><h3>Arrêter la musique</h3>${[[15, 'Dans 15 min'], [30, 'Dans 30 min'], [45, 'Dans 45 min'], [60, 'Dans 1 h'], [0, 'À la fin du titre']].map(([m, t]) => `<button data-a="dormir" data-v="${m}">${ic('lune')}${t}</button>`).join('')}${nuit.active() ? `<button data-a="dormir" data-v="non">${ic('ferme')}Annuler la minuterie</button>` : '<p>Le son baisse doucement avant l’arrêt.</p>'}</div>` : '',
  menu: () => S.menu ? `<div class="fond" data-a="clore"></div><div class="menu" role="group" aria-label="Actions">${contenuMenu(S.menu)}</div>` : ''
};
/* ---------- Clic droit sur un titre ou un album ---------- */
const ligne = (a, i, t, v = '') => `<button data-a="${a}" data-v="${esc(v)}">${ic(i)}<span>${esc(t)}</span></button>`;
const versArtistes = l => (l || []).filter(a => a.id && a.name).slice(0, 4).map(a => ligne('col', 'ecoute', a.name, garder(deArtiste(a)).id)).join('');
let moi = '';
const miennes = () => (B.listes || []).filter(c => c.commune || moi && c.a === moi);
function contenuMenu({ p, c, etape }) {
  if (c) {
    const ouvert = S.v === 'biblio' && S.col === c || S.v === 'artiste' && S.ar === c, voirC = ouvert ? '' : ligne('col', c.genre === 'ar' ? 'ecoute' : 'biblio', { al: 'Voir l’album', ar: 'Voir sa discographie', pl: 'Voir les titres' }[c.genre], c.id);
    return `<h3>${esc(c.nom)}</h3>${ligne('mLire', 'lire', 'Lire', c.id)}${c.genre === 'pl' ? ligne('mMel', 'alea', 'Mélanger', c.id) : ''}${c.genre === 'al' ? ligne('albumFile', 'plus', 'Ajouter l’album à la file', c.id) : ''}${voirC}${c.genre === 'al' ? versArtistes(c.album.artists) : ''}`;
  }
  if (etape === 'neuf') return `<h3>Nouvelle playlist</h3><label class="champ"><input id="npl" type="text" maxlength="100" placeholder="Son nom" autocomplete="off" aria-label="Nom de la playlist"></label>${ligne('creer', 'dossier', 'Créer et y ranger le titre')}`;
  if (etape === 'liste') return `<h3>Ajouter à une playlist</h3>${sp.peutRanger() ? `${ligne('mNeuf', 'dossier', 'Nouvelle playlist')}<div class="defile">${miennes().map(x => `<button data-a="ranger" data-v="${esc(x.id)}">${vigCol(x)}<span>${esc(x.nom)}</span></button>`).join('')}</div>${B.listes && moi ? '' : `<p>${esc(S.menu.erreur || 'Chargement…')}</p>`}` : `<p>Spotify demande ton accord pour que Sillon modifie tes playlists. C’est à faire une seule fois.</p>${ligne('accord', 'ouvrir', 'Donner mon accord')}`}`;
  return `<h3>${esc(p.nom)}</h3>${p.jouable ? ligne('mFile', 'plus', 'Ajouter à la file') + (TAB ? '' : ligne('mMix', 'mix', 'Mix de ce titre')) : ''}${ligne('mListe', 'dossier', 'Ajouter à une playlist')}${ligne('mAime', 'aime', aimes.get(p.uri) ? 'Retirer des titres aimés' : 'Ajouter aux titres aimés')}${p.albumUri ? ligne('mAlbum', 'biblio', 'Voir l’album') : ''}${versArtistes(p.qui)}`;
}
// Le menu s'ouvre sous la souris, et reste toujours entier dans la fenêtre.
function placer() { const m = $('.menu'); if (!m) return; m.style.left = Math.max(8, Math.min(S.menu.x, innerWidth - m.offsetWidth - 8)) + 'px'; m.style.top = Math.max(8, Math.min(S.menu.y, innerHeight - m.offsetHeight - 8)) + 'px'; }
// Ce que montre l'endroit cliqué : un titre, ou une collection (album, playlist, artiste). Partout où il y a de la musique.
function vise(t) {
  const pres = s => t.closest(s), l = pres('.rg')?.dataset.l || pres('[data-a=jouer]')?.dataset.v;
  if (l) { const [n, i] = trouver(l); return listes[n][i]; }
  if (pres('[data-t]')) return TR.compo.r[pres('[data-t]').dataset.t];
  const s = pres('.su'); if (s) return s.dataset.a === 'tiroir' ? E.file[0] : s.dataset.a === 'glisser' ? (s.dataset.v === 'face' ? faceDe : souvenirDe)(E.piste) : null;
  if (pres('[data-a=col]')) return cols.get(pres('[data-a=col]').dataset.v);
  if (pres('.haut [data-a=album]')) return albumDe(E.piste);
  if (pres('.res .top')) return S.res?.top; if (pres('[data-r=tete]')) return S.col; if (pres('[data-r=artete]')) return S.ar;
  if (pres('.fl')) { const d = TR.disques[TR.n % (TR.disques.length || 1)]; return d && albumDe(d); }
  return pres('.ec,.pied') || pres('.maia') && maia() ? E.piste : null;
}
function menuSur(x, X, Y) {
  if (!x || !x.genre && !x.uri.startsWith('spotify:track:')) return;
  S.pop = S.nuit = false; S.menu = { ...(x.genre ? { c: x } : { p: x }), x: X, y: Y, de: document.activeElement }; if (!x.genre) savoirAimes([x]); dessiner(); $('.menu button').focus({ preventScroll: true });
}
function ouvrirMenu(e) {
  if (TAB) return void (e.target.closest('input') || e.preventDefault());
  const t = e.target; if (t.closest('.fond,.menu')) { if (!t.closest('input')) e.preventDefault(); if (t.closest('.fond')) act.clore(); return; } if (t.matches('input:not([type=range])')) return;
  e.preventDefault(); menuSur(vise(t), e.clientX, e.clientY);
}
const suiteDe = () => {
  const t = ongletVu(); if (t === 'file') return rangs('file', E.file.slice(0, 40), E.file.findIndex(q => q.source === 'autoplay')) || '<p class="attente">Rien après ce titre. Ajoute-en depuis la Bibliothèque.</p>';
  if (t === 'album' && !E.piste?.albumUri) return '<p class="attente">Pas d’album pour ce morceau.</p>';
  const c = t === 'album' ? albumDe(E.piste) : cols.get('recents'); if (!c.l) charger(c); return rangs('onglet', c.l || []) + attente(c);
};
const ongletVu = () => (S.tab === 'file' || S.tab === 'paroles') && !E.piste ? 'recents' : S.tab;
const albumDe = p => { const id = p.albumUri.split(':')[2]; return garder({ id: p.albumUri, uri: p.albumUri, nom: p.album, genre: 'al', sous: p.artistes, img: p.img, vig: p.vig, url: `/albums/${id}/tracks?limit=40`, album: { name: p.album, uri: p.albumUri, artists: p.qui, images: [{ url: p.img, width: 640 }, { url: p.vig, width: 100 }] } }); };

/* ---------- Artiste : ses titres et sa discographie, un rayon à la fois ---------- */
const RAYONS = [['album', 'Albums'], ['single', 'Singles et EP'], ['compilation', 'Compilations'], ['appears_on', 'Apparaît sur']];
// Spotify ne donne plus les titres populaires d'un artiste : sa recherche en propose dix.
const rayon = (c, k) => c.rayons[k] ||= k === 'titres' ? { une: true, url: '/search?' + new URLSearchParams({ q: `artist:"${c.nom.replace(/"/g, '')}"`, type: 'track', limit: 10 }) } : { albums: true, url: `/artists/${c.art}/albums?include_groups=${k}&limit=10` };
const vide = x => x.fini && !x.erreur && !x.l.length;
const rayonVu = c => S.rayon || (vide(rayon(c, 'album')) ? 'single' : 'album');
const ouvrirRayon = (c, k) => { const x = rayon(c, k); if (x.erreur) delete c.rayons[k]; if (x.erreur || !x.l) return charger(rayon(c, k)); };
async function ouvrirArtiste(c) {
  vue(() => { S.v = 'artiste'; S.ar = c; S.rayon = ''; });
  ouvrirRayon(c, 'titres'); if (!c.img) sp.api('GET', '/artists/' + c.art).then(a => { garder(deArtiste(a)); maj(); }).catch(() => {});
  await ouvrirRayon(c, 'album'); if (S.ar === c && rayonVu(c) === 'single') ouvrirRayon(c, 'single');
}
const disques = x => { const deja = new Set(); return (x.l || []).filter(a => { const k = simple(a.nom) + a.total + (a.album.release_date || '').slice(0, 4); return !deja.has(k) && deja.add(k); }).sort((a, b) => (b.album.release_date || '').localeCompare(a.album.release_date || '')); };
const quel = a => [(a.album.release_date || '').slice(0, 4), a.album.album_type === 'single' ? a.total > 3 ? 'EP' : 'Single' : a.total && a.total + (a.total > 1 ? ' titres' : ' titre')].filter(Boolean).join(' · ');
const noms = (l, sinon) => l?.length && l.every(a => a.id && a.name) ? l.map(a => `<button data-a="col" data-v="${esc(garder(deArtiste(a)).id)}" title="Voir ${esc(a.name)}">${esc(a.name)}</button>`).join(', ') : esc(sinon);

/* ---------- Recherche ---------- */
let td, nq = 0;
function chercher() { clearTimeout(td); const q = S.q.trim(), n = ++nq; if (!q) { S.res = null; return maj(); }
  td = setTimeout(async () => { try { const d = await sp.api('GET', '/search?' + new URLSearchParams({ q, type: 'track,album,artist,playlist', limit: 10, best_match: 'true' })); if (n !== nq) return; const t = (d.tracks?.items || []).filter(Boolean).map(x => sp.piste(x)); S.res = { q, track: t, album: (d.albums?.items || []).filter(Boolean).map(a => garder(deAlbum(a))), artist: (d.artists?.items || []).filter(Boolean).map(a => garder(deArtiste(a))), playlist: (d.playlists?.items || []).filter(Boolean).map(p => garder(deListe(p))) }; const m = d.best_match?.items?.[0]; S.res.top = m?.type === 'artist' ? garder(deArtiste(m)) : m?.type === 'album' ? garder(deAlbum(m)) : m?.type === 'playlist' ? garder(deListe(m)) : m?.type === 'track' ? sp.piste(m) : t[0]; savoirAimes(t); } catch (e) { if (n === nq) { S.res = { q, erreur: e.message }; if (e.code === 'connexion') souci(e); } } maj(); }, 380); }
function resultats() {
  const r = S.res;
  if (!r) { const a = B.artistes; if (!a) { artistes(); return '<section class="carte"><p class="attente">Chargement…</p></section>'; } return `<section class="carte"><h2>Tes artistes du mois</h2>${a.length ? `<div class="art">${a.map(x => `<button data-a="col" data-v="${esc(x.id)}">${cov(x.img, 'cov')}<span><b>${esc(x.nom)}</b></span></button>`).join('')}</div>` : '<p class="attente">Spotify n’a pas encore assez d’écoutes pour les afficher.</p>'}</section>`; }
  if (r.erreur) return `<section class="carte"><p class="vide">${esc(r.erreur)}</p></section>`;
  const l = r[S.qt], t = r.top; if (!['track', 'album', 'artist', 'playlist'].some(k => r[k].length)) return `<section class="carte"><p class="vide">Rien trouvé pour « ${esc(r.q)} ».</p></section>`;
  listes.top = [t]; const estPiste = t && !t.genre;
  return `<div class="res"><section class="carte top"><p class="doux">Meilleur résultat</p>${t ? `${cov(t.img, 'cov')}<div><h2 style="font-size:32px">${esc(t.nom)}</h2><p class="doux qui">${estPiste ? noms(t.qui, t.artistes) : t.genre === 'al' ? noms(t.album.artists, t.sous) : esc(t.sous || 'Playlist')}</p></div><div class="bs">${estPiste ? `<button class="b pr" data-a="jouer" data-v="top:0">${ic('lire')}Lire</button>${t.albumUri ? '<button class="b" data-a="albumTop">Voir l’album</button>' : ''}` : `<button class="b pr" data-a="col" data-v="${esc(t.id)}">${t.genre === 'ar' ? 'Voir sa discographie' : 'Ouvrir'}</button>`}</div>` : ''}</section><section class="carte"><div class="seg">${[['track', 'Titres'], ['album', 'Albums'], ['artist', 'Artistes'], ['playlist', 'Playlists']].map(([k, n]) => `<button data-a="qt" data-v="${k}" aria-pressed="${S.qt === k}">${n}</button>`).join('')}</div><div class="liste">${S.qt === 'track' ? rangs('res', l) : l.map(c => `<button class="col" data-a="col" data-v="${esc(c.id)}">${cov(c.vig, 'vig')}<span><b>${esc(c.nom)}</b><small>${esc(c.sous || 'Playlist')}</small></span></button>`).join('')}${l.length ? '' : '<p class="attente">Rien de ce type.</p>'}</div></section></div>`;
}
async function artistes() { if (artistes.va) return; artistes.va = true; try { B.artistes = ((await sp.api('GET', '/me/top/artists?time_range=short_term&limit=8')).items || []).map(a => garder(deArtiste(a))); } catch (e) { S.res = { q: '', erreur: e.message }; if (e.code === 'connexion') souci(e); } artistes.va = false; maj(); }

/* ---------- Réglages et première connexion ---------- */
const solos = { inconnu: ['', 'Vérification…'], coupe: ['mal', 'Le programme Sillon est arrêté. Relance-le depuis le Bureau.'], absent: ['', 'Pas encore installé'], telecharge: ['', 'Téléchargement depuis Spotify…'], cle: ['', 'Installé, il manque ta clé'], demarre: ['', 'Démarrage…'], marche: ['ok', 'En marche'], expire: ['mal', 'Version expirée, une mise à jour est nécessaire'], erreur: ['mal', 'Le lecteur s’arrête tout seul. Vérifie ta clé.'], echec: ['mal', 'Le téléchargement a échoué'] };
const lien = (u, t) => `<a href="${u}" target="_blank" rel="noreferrer">${t}</a>`;
function reglages() {
  if (TAB) return reglagesTab();
  const ok = sp.connecte(), e = E.local.etat, [cl, tx] = solos[e] || solos.inconnu;
  return `<section class="carte"><h2>1. Relier ton compte</h2><p class="etat ${ok ? 'ok' : ''}">${ok ? 'Compte relié' : 'Pas encore relié'}</p>${ok ? '<p class="doux">Spotify redemande la connexion tous les 180 jours.</p>' : `<ol><li>Ouvre ${lien('https://developer.spotify.com/dashboard', 'le tableau de bord Spotify')} et crée une application nommée Sillon.</li><li>Dans « Redirect URIs », colle <code id="ret">${esc(sp.RETOUR)}</code></li><li>Coche « Web API » et enregistre.</li><li>Copie le « Client ID » ici.</li></ol>`}<label>Client ID<input id="cid" autocomplete="off" spellcheck="false" value="${esc(sp.client())}"></label><div class="bs"><button class="b pr" data-a="relier">${ok ? 'Reconnecter' : 'Relier à Spotify'}</button>${ok ? '' : '<button class="b" data-a="copier">Copier l’adresse</button>'}</div></section>
<section class="carte"><h2>2. Écouter sur ce PC</h2><p class="etat ${e === 'marche' && !E.soloLogue ? '' : cl}">${e === 'marche' ? E.soloLogue ? 'En marche et relié' : 'En marche, à relier depuis ton téléphone' : tx}</p><p class="doux">C’est le lecteur officiel de Spotify, sans fenêtre. Sans lui, Sillon commande l’appli Spotify déjà ouverte.</p><ol><li>Installe le lecteur (il vient directement de Spotify).</li><li>Crée une clé sur ${lien('https://developer.spotify.com/dashboard/soloist', 'la page Soloist')}, puis colle-la dans la fenêtre noire qui s’ouvre. Elle ne s’affiche pas, c’est normal.</li><li>Sur ton téléphone, même Wi-Fi : ouvre Spotify, touche l’icône des appareils et choisis « Sillon ».</li></ol><div class="bs"><button class="b ${['absent', 'expire', 'echec'].includes(e) ? 'pr' : ''}" data-a="ordre" data-v="installer" ${['telecharge', 'coupe', 'inconnu'].includes(e) ? 'disabled' : ''}>${['absent', 'echec', 'inconnu', 'coupe', 'telecharge'].includes(e) ? 'Installer le lecteur' : 'Mettre à jour'}</button><button class="b ${['cle', 'erreur'].includes(e) ? 'pr' : ''}" data-a="ordre" data-v="cle" ${['absent', 'telecharge', 'coupe', 'inconnu', 'echec'].includes(e) ? 'disabled' : ''}>Saisir la clé</button></div></section>
<section class="carte large"><h2>Relier la tablette ou la télé</h2><p class="doux">Ouvre l’appli Sillon là-bas, sur le même Wi-Fi que ce PC. Elle affiche une adresse et un code : recopie les deux ici.</p><div class="bs lien"><input id="adr" inputmode="numeric" autocomplete="off" spellcheck="false" placeholder="192.168.1.20 1234" aria-label="Adresse et code affichés"><button class="b ${ok ? 'pr' : ''}" data-a="lierAppareil" ${ok ? '' : 'disabled'}>Relier</button></div></section>
<section class="carte large"><h2>Raccourcis</h2><p>Espace : lecture ou pause · Flèches gauche et droite : reculer ou avancer de 10 s · Alt + flèche gauche : page précédente · Molette sur Écoute : volume · 1, 2, 3, 4 : écrans · A : aimer le titre · S : couper le son · C : chercher · M : lecteur réduit · Clic droit sur un titre ou un album : toutes ses options</p><p class="doux">Sillon ${esc(E.local.version || '')}, appli personnelle, non éditée par Spotify.</p></section>`;
}

// Tablette : le compte se relie depuis le PC, par un code. Rien à taper ici.
let relais = null;
async function ouvrirLien() { if (relais) return; relais = { attente: true }; try { relais = await attendreLien(() => location.replace('/'), m => { relais = null; dit(m); ouvrirLien(); }); } catch (e) { relais = { erreur: e.message }; } maj(); }
function reglagesTab() {
  const ok = sp.connecte(); if (!ok) ouvrirLien();
  return `<section class="carte large"><h2>${ok ? 'Compte relié' : 'Relier ton compte'}</h2>${ok ? '<p class="doux">Spotify redemande la connexion tous les 180 jours.</p><div class="bs"><button class="b" data-a="delier">Relier de nouveau</button></div>' : `<p>Sur ton PC, ouvre Sillon, puis Réglages, « Relier la tablette ou la télé », et recopie ceci :</p><p class="code">${esc(relais?.adresse ? relais.adresse + '  ' + relais.code : relais?.erreur || '…')}</p><p class="doux">Le PC et cet appareil doivent être sur le même Wi-Fi.</p>`}</section>
<section class="carte large"><h2>Où sort le son</h2><p>La tablette commande la musique, elle ne la joue pas. Choisis l’enceinte, la télé ou le PC avec le bouton « Où écouter », en haut à droite.</p><p>Appui long sur un titre ou un album : toutes ses options.</p><p class="doux">Sillon ${esc(window.Appareil.version())}, appli personnelle, non éditée par Spotify.</p>${neuve ? `<div class="bs"><button class="b pr" data-a="majAppli">Installer la version ${esc(neuve)}</button></div>` : ''}</section>`;
}

/* ---------- Dessin ---------- */
// Pages déjà vues, pour le bouton « Revenir » : chacune avec ce qu'elle montrait et où elle était descendue.
const passees = [], cleVue = x => x.v + (x.v === 'biblio' ? x.col?.id : x.v === 'artiste' ? x.ar?.id : ''), photo = () => ({ v: S.v, col: S.col, ar: S.ar, rayon: S.rayon, bas: [...document.querySelectorAll('#vue [data-r]')].filter(e => e.scrollTop).map(e => [e.dataset.r, e.scrollTop]) });
const retenir = a => { if (cleVue(a) !== cleVue(S)) { passees.push(a); if (passees.length > 30) passees.shift(); } };
function revenir() { const a = passees.pop(); if (!a) return; Object.assign(S, { v: a.v, col: a.col, ar: a.ar, rayon: a.rayon }); S.pop = S.nuit = false; S.menu = null; batir(); queueMicrotask(() => { for (const [r, y] of a.bas) { const e = $(`#vue [data-r=${r}]`); if (e) e.scrollTop = y; } }); }
function vue(f) { const a = photo(); f?.(); retenir(a); S.pop = S.nuit = false; S.menu = null; batir(); }
let bati = '', neuve = ''; // neuve : version plus récente trouvée par l'appli Android
function batir() {
  $('header').innerHTML = `<div class="marque"><svg viewBox="0 0 26 24" aria-hidden="true"><path fill="currentColor" opacity=".55" d="M0 13c5-3 8 2 12.500.3 1.700-.7 2.600-1 3.500-1V24H0Z"/><path fill="currentColor" d="M16 1h2.500v23H16z"/></svg>Sillon <small class="doux">avec Spotify</small><span data-r="retour" style="display:contents"></span></div><nav aria-label="Écrans">${[['ecoute', 'Écoute'], ...(TAB ? [['cherche', 'Recherche']] : []), ['maia', 'DJ Maia'], ['idees', 'Trouvailles'], ['biblio', 'Bibliothèque'], ...(DM ? [['scores', 'Scores']] : [])].filter(([k]) => !TAB || k !== 'maia').map(([k, t]) => `<button data-a="v" data-v="${k}" aria-current="${S.v === k}">${t}</button>`).join('')}</nav><div class="outils">${TAB ? '' : bt('v', 'cherche', 'Rechercher (Ctrl K)', 'rond', `data-v="cherche" aria-pressed="${S.v === 'cherche' || S.v === 'artiste'}"`)}${S.v === 'ecoute' ? '' : vol()}${S.v === 'ecoute' ? `<span class="rebours">${an.petit()}</span>` : ''}${TAB ? '<time class="montre" data-r="montre"></time>' : ''}<span data-r="app" style="display:contents"></span><span data-r="lune" style="display:contents"></span>${TAB ? '' : bt('mini', 'mini', 'Lecteur réduit')}${bt('v', 'regl', 'Réglages', 'rond', `data-v="regl" aria-pressed="${S.v === 'regl'}"`)}</div>`;
  const v = $('#vue'), pied = $('.pied'); v.className = 'v-' + S.v; v.innerHTML = squelettes[S.v]();
  if (bati !== S.v) { v.style.animation = 'none'; v.offsetWidth; v.style.animation = ''; bati = S.v; }
  pied.hidden = S.v === 'ecoute' || S.v === 'maia'; pied.innerHTML = pied.hidden ? '' : `${tour()}<button class="ou" data-a="v" data-v="ecoute" title="Ouvrir Écoute" data-r="bou"></button><div class="cmd" data-r="bbt"></div>`;
  if (S.v !== 'ecoute') S.tiroir = false;
  if (S.v === 'biblio') { S.cherche = S.tri = ''; S.col ||= speciales[0]; if (!S.col.l) charger(S.col); if (!B.listes || !B.albums) chargerBiblio(); }
  if (S.v === 'idees') act.reprendre();
  if (S.v === 'maia' && sp.connecte() && !cols.get('recents').l) charger(cols.get('recents'));
  maj();
}
const vus = new WeakMap(); let prevu = 0;
function maj() { if (prevu) return; prevu = 1; queueMicrotask(() => { prevu = 0; dessiner(); }); }
function dessiner() {
  document.querySelectorAll('[data-r]').forEach(e => {
    const n = e.dataset.r, h = morceaux[n](); if (vus.get(e) === h) return;
    const f = document.activeElement, dedans = f && e.contains(f), a = dedans && f.dataset.a, v = dedans && f.dataset.v, cid = dedans && f.id === 'cid' ? f.value : null, haut = e.scrollTop, avant = e.dataset.quoi, quoi = n === 'titres' ? S.col?.id : n === 'cote' ? ongletVu() : n === 'disques' ? S.ar.id + rayonVu(S.ar) : '', dl = [...e.querySelectorAll('.liste,.barres,.souv')].map(x => x.scrollTop), cle = n === 'tiroir' ? ongletVu() + (ongletVu() === 'file' ? E.piste?.uri : '') : n === 'idees' ? String(TR.n) : ''; const pareil = e.dataset.cle === cle; e.dataset.cle = cle;
    const saisie = $('#cid', e)?.value, adr = $('#adr', e)?.value; e.innerHTML = h; if (adr) $('#adr', e).value = adr; vus.set(e, h); e.dataset.quoi = quoi; e.scrollTop = avant === quoi ? haut : 0; if (pareil) e.querySelectorAll('.liste,.barres,.souv').forEach((x, i) => { x.scrollTop = dl[i] || 0; });
    if (saisie) $('#cid', e).value = saisie;
    if (cid !== null) $('#cid', e)?.focus(); else if (a) [...e.querySelectorAll('[data-a]')].find(x => x.dataset.a === a && x.dataset.v === v)?.focus({ preventScroll: true });
  });
  placer(); document.querySelectorAll('[data-suite]').forEach(e => voir.observe(e));
  volumes(); changement(); petits(); peindre(); teinte(); media(); niveau(); majMini(); reveil = 60;
  if (E.piste && !aimes.has(E.piste.uri)) savoirAimes([E.piste]);
}
const voir = new IntersectionObserver(l => l.forEach(x => { if (!x.isIntersecting) return; voir.unobserve(x.target); const c = S.v === 'biblio' ? S.col : S.v === 'artiste' ? rayon(S.ar, rayonVu(S.ar)) : S.tab === 'album' && E.piste?.albumUri ? albumDe(E.piste) : cols.get('recents'); if (c && !c.fini) charger(c); }), { rootMargin: '400px', scrollMargin: '400px' });
const volumes = () => { document.querySelectorAll('.ec .li').forEach(e => e.style.setProperty('--cr', E.vol / 100 * HAUT)); document.querySelectorAll('.vol').forEach(e => e.style.setProperty('--l', E.vol + '%')); document.querySelectorAll('.vv').forEach(e => { e.textContent = e.closest('.hv') ? E.volSu ? E.vol : '–' : E.fixe ? 'Sur l’enceinte' : E.volSu ? E.vol + ' %' : 'Inconnu'; }); document.querySelectorAll('.vol').forEach(e => { e.classList.toggle('fixe', E.fixe || !E.volSu); $('input', e).disabled = !!E.fixe; e.parentNode.querySelectorAll('[data-a=vMoins],[data-a=vPlus]').forEach(b => { b.disabled = !!E.fixe; }); e.title = E.fixe ? 'Cet appareil ne laisse pas Spotify régler son volume' : E.volSu ? 'Volume' : 'Spotify ne connaît pas le volume de cet appareil : règle-le une fois ici'; }); document.querySelectorAll('.hv').forEach(e => e.style.setProperty('--v', E.vol / 100)); document.querySelectorAll('.plat').forEach(e => e.style.setProperty('--v', S.v === 'ecoute' ? TAB ? BARRE / innerHeight : E.vol / 100 * HAUT : 1)); document.querySelectorAll('.vo').forEach(e => { e.value = E.vol; }); };

let teinteDe = null, H = 262, C = .03, H2 = 317, C2 = .03;
// Part de la fenêtre que la lumière remplit à plein volume.
const HAUT = .86, BARRE = 104; // BARRE : sur la tablette, hauteur en pixels de la lumière sur Écoute
function poser(h, c, h2 = h + 55, c2 = c) { H = h; C = c; H2 = h2; C2 = c2; const a = $('#app'); a.style.setProperty('--h', h.toFixed(1)); a.style.setProperty('--c', fondDe(h, c).toFixed(3)); plats(); reveil = 60; majMini(); }
function teinte() { const u = E.piste?.vig || ''; if (u === teinteDe) return; teinteDe = u; if (!u) return poser(262, .03); teinteDeImage(u).then(t => { if (u === teinteDe) poser(...t); }); }

/* ---------- La marée ---------- */
const M = lumiere('gl', () => { $('#gl').hidden = true; plats(); });
let dernier = '', elan = 0, niv = 0, tps = 0, reveil = 90, lieu = null, co = null, ombre = 0, glisse = 0, av = 0, peint = 0;
// Ce que Maia vient de passer : les titres vus ici, sinon ceux que l'historique de Spotify dit venir d'elle. Gardé le temps de la fenêtre.
const passes = [];
function choixMaia() {
  const u = new Set([E.piste?.uri]), l = [...passes, ...(cols.get('recents').l || []).filter(p => p?.ctx === sp.DJ)];
  return l.filter(p => !u.has(p.uri) && u.add(p.uri)).slice(0, 12);
}
const uriTitre = () => E.piste?.uri || 'sillon';
// Nouveau titre : une vague passe, et ce qui était prévu « après ce titre » se fait.
function changement() {
  const u = uriTitre(), g = $('#gt');
  if (g && g.dataset.vu !== '1') { ajuste(); g.dataset.vu = '1'; if (dernier !== u && dernier) g.classList.add('arrive'); }
  if (dernier === u) return;
  elan = dernier && !calme.matches ? 1 : 0;
  if (maia() && E.piste?.uri.startsWith('spotify:track:')) { passes.unshift(E.piste); passes.length = Math.min(passes.length, 20); }
  if (dernier && E.piste) apres(dernier, u); dernier = u; plats();
}
function apres(avant, u) {
  S.mis.delete(u);
  if (S.maiaApres && S.maiaApres !== u) { S.maiaApres = ''; faire('maia'); }
  if (S.pile) { const fin = S.pile.at(-1); if (avant === fin && u !== fin) { S.pile = null; if (E.joue) sp.lecture().then(() => dit('C’est l’heure.')).catch(souci); } else if (!S.pile.includes(u)) S.pile = null; }
}
// Le titre prend la plus grande taille qui tient dans son espace.
function ajuste() {
  const g = $('#gt'); if (!g) return; const b = g.parentNode, W = b.clientWidth; if (!W) return; g.classList.remove('arrive');
  const reste = Math.max(60, parseFloat(getComputedStyle(b).minHeight) - [...b.querySelectorAll('.qui')].reduce((x, e) => x + e.offsetHeight, 0) - b.querySelector('.gestes').offsetHeight - 32);
  for (let t = innerWidth <= 560 ? 44 : TAB ? 60 : Math.min(104, innerHeight * .115); t >= 26; t -= 2) { g.style.setProperty('--gt', t + 'px'); if (g.scrollWidth <= W + 1 && g.scrollHeight <= Math.max(reste, t * 1.15)) break; }
}
// Lumière sans relief, si la carte graphique ne suit pas.
function plats() { $('#app').classList.toggle('plate', $('#gl').hidden); document.querySelectorAll('.plat').forEach(e => { e.hidden = !$('#gl').hidden; }); }
const teintees = new WeakSet();
function petits() { document.querySelectorAll('.bande [data-u]').forEach(e => { if (teintees.has(e)) return; teintees.add(e); teinteDeImage(e.dataset.u).then(([h, c]) => { e.style.setProperty('--g', h.toFixed(0)); e.style.setProperty('--k', fondDe(h, c).toFixed(3)); }); }); }

/* ---------- Le son fait onduler la surface ---------- */
// Le programme envoie le niveau de la sortie de Windows, seulement quand ce PC joue et que la fenêtre est visible.
let flux = null, brut = 0, crete = .2, repos = 0;
async function niveau() {
  const veut = E.soloActif && E.joue && !document.hidden && !calme.matches;
  if (!veut) { flux?.abort(); return; }
  if (flux || repos > Date.now()) return;
  const f = flux = new AbortController();
  try { const r = await fetch('/local/niveau', { headers: { 'X-Sillon': '1' }, signal: f.signal, cache: 'no-store' }); if (r.ok) for (const l = r.body.getReader(); ;) { const { done, value } = await l.read(); if (done) break; if (value.length) brut = value[value.length - 1] / 255; } } catch { /* fenêtre cachée, pause ou programme arrêté */ }
  brut = 0; flux = null; repos = Date.now() + (f.signal.aborted ? 0 : 5000);
}
document.addEventListener('visibilitychange', () => { niveau(); reveil = 60; });
// 0 à 1, ramené à l'échelle du moment : la surface vit autant à bas volume. Sur un autre appareil : une respiration calme.
function vibration(dt) {
  if (!E.joue || calme.matches) return 0; if (!E.soloActif || !flux) return .16 + .08 * Math.sin(tps * 1.7);
  crete = Math.max(.04, brut, crete - dt * .05); return Math.min(1, (brut / crete) ** 1.7);
}

/* ---------- Paroles ---------- */
let avecParoles = localStorage.getItem('sillon.paroles') !== 'non', sansParoles = false, parDe = null, parVu = '';
function paroles() {
  const e = $('.par'), p = E.piste; if (!e) return; const l = p && (avecParoles || TAB) ? parolesDe(p, maj) : undefined, ec = e.parentNode, ph = $('.ph');
  if (ph) { const t = l?.[rangDe(l, sp.instant())]?.x || ''; ph.hidden = S.tab === 'paroles'; if (ph.textContent !== t) ph.textContent = t; }
  e.hidden = !l || !!ph && S.tab !== 'paroles'; if (ec.classList.contains('avec') !== !!l) { ec.classList.toggle('avec', !!l); ajuste(); }
  if ((avecParoles || TAB) && l === null !== sansParoles) { sansParoles = l === null; maj(); }
  if (!l) return; const b = e.firstChild, neuf = parDe !== l || !b.firstChild;
  if (neuf) { parDe = l; parVu = null; b.replaceChildren(...l.map((x, k) => { const q = document.createElement('p'); q.textContent = x.x; q.dataset.a = 'phrase'; q.dataset.v = k; q.title = 'Aller à ce moment'; return q; })); }
  const i = rangDe(l, sp.instant()), cle = i + ' ' + e.clientHeight + ' ' + e.clientWidth; if (parVu === cle) return; parVu = cle;
  // La phrase en cours reste à la même hauteur, les autres défilent. Pendant un passage sans paroles : la prochaine attend, sans être allumée.
  let c = i; while (c < l.length - 1 && !l[c]?.x) c++; const q = b.children[c]; b.classList.toggle('net', neuf);
  [...b.children].forEach((x, k) => { x.className = k === i ? 'on' : k < c ? 'dit' : ''; }); b.style.translate = `0 ${Math.round(e.clientHeight * .27 - q.offsetTop)}px`;
}
function peindre() {
  paroles();
  const D = E.piste?.duree || 0, pos = sp.position(), p = D ? pos / D : 0;
  document.querySelectorAll('.tour').forEach(o => {
    const [t, f, i, l] = ['.tps', '.t1', '.pos', '.li'].map(x => o.querySelector(x)), a = D ? mn(pos) : '', b = D ? 'sur ' + mn(D) : '';
    if (t.textContent !== a) t.textContent = a; if (f.textContent !== b) f.textContent = b; l.hidden = !D; l.classList.toggle('g', p > .72); o.parentNode.classList.toggle('fin', o.clientWidth * (1 - p) < 110); o.style.setProperty('--p', (p * 100).toFixed(3) + '%'); o.style.setProperty('--x', Math.round(p * o.clientWidth) + 'px');
    if (!glisse) { const v = String(Math.round(p * 1000)); if (i.value !== v) { i.value = v; i.setAttribute('aria-valuetext', mn(pos)); } }
  });
}
const vers = (a, b, k) => a.map((x, i) => x + (b[i] - x) * k);
// Dessin en continu seulement quand quelque chose bouge et que la fenêtre se voit, 30 images par seconde hors geste (batterie).
function image(t) {
  requestAnimationFrame(image); const dt = Math.min(.05, (t - av) / 1000); if (dt < (glisse || reveil > 30 ? .012 : .028)) return; av = t;
  if (E.joue) peindre(); if (!M.va || document.hidden || !innerHeight) return; // taille pas encore connue (Android, au lancement) : diviser par zéro noircirait l'écran pour de bon
  const doux = !calme.matches, k = doux ? 1 - Math.exp(-dt * 7) : 1; niv += (Math.min(1, vibration(dt) + elan * .6) - niv) * Math.min(1, dt * 18); elan *= Math.exp(-dt * 1.8); if (elan < .01) elan = 0;
  if (doux) tps += dt * (E.joue ? 1 + elan : .3);
  if (E.joue && doux || elan) reveil = Math.max(reveil, 30); if (reveil < 0 && (!TAB || t - peint < 2000)) return; reveil = Math.max(-1, reveil - 1); peint = t; // Android jette parfois l'image d'une page immobile : la tablette la redessine toutes les 2 s
  // Écoute : largeur = avancement, hauteur = volume. Maia : la lumière prend tout. Ailleurs : elle devient la barre du bas.
  const D = E.piste?.duree, p = D ? sp.position() / D : 0, pied = $('.pied'), cible = S.v === 'maia' ? [1.01, maia() ? .56 : .34] : S.v === 'ecoute' ? D ? [p, TAB ? BARRE / innerHeight : E.vol / 100 * HAUT] : [1.01, TAB ? BARRE / innerHeight : .2] : [p, pied.offsetHeight / innerHeight]; if (an.maree() >= 0) { cible[0] = 1.01; cible[1] = .13 + an.maree() * .97; }
  if (!lieu || !lieu.every(Number.isFinite)) lieu = cible; else { const g = glisse ? 1 : k; lieu = vers(lieu, cible, k); if (Math.abs(cible[0] - lieu[0]) < .004 || g === 1) lieu[0] = cible[0]; if (Math.abs(cible[0] - lieu[0]) > .001 || Math.abs(cible[1] - lieu[1]) > .002) reveil = Math.max(reveil, 45); }
  const om = !TAB && an.maree() < 0 && S.v === 'ecoute' && $('.par')?.clientHeight ? 1 : 0; ombre += (om - ombre) * (doux ? 1 - Math.exp(-dt * 3) : 1); if (Math.abs(om - ombre) > .01) reveil = Math.max(reveil, 45);
  const kaki = H > 75 && H < 140 ? .6 : 1, c = C * kaki, tons = [...okl(.6, Math.max(.05, c * 1.7), H), ...okl(.54, Math.max(.05, C2 * 1.8), H2), ...okl(.88, Math.max(.03, c), H + 18), ...okl(.2, fondDe(H, C) * .6, H)];
  co = co ? vers(co, tons, doux ? 1 - Math.exp(-dt * 3.2) : 1) : tons; if (Math.abs(co[0] - tons[0]) + Math.abs(co[2] - tons[2]) > .004) reveil = Math.max(reveil, 45);
  M.peindre({ p: lieu[0], v: lieu[1], n: niv, t: tps, s: ombre, A: co.slice(0, 3), B: co.slice(3, 6), C: co.slice(6, 9), D: co.slice(9, 12) }, Math.min(1, Math.sqrt(1.4e6 / (innerWidth * innerHeight))));
}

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
// Une vraie petite fenêtre Windows, dessinée par le programme (mini.cs) : une fenêtre d'Edge garderait sa barre d'adresse.
// La page lui dit ce qui joue ; elle renvoie un ordre par ligne tant que la demande reste ouverte.
let petite = null, vuMini = '', posMini = 0, le = 0;
const hex = c => c.map(x => Math.round(Math.min(1, x) ** (1 / 2.2) * 255).toString(16).padStart(2, '0')).join('');
function etatMini() {
  const p = E.piste, kaki = H > 75 && H < 140 ? .6 : 1, c = C * kaki;
  return Object.entries({ titre: p?.nom, artistes: p?.artistes, img: p?.img, duree: p?.duree || 0, joue: E.joue ? 1 : 0, aime: p && aimes.get(p.uri) ? 1 : 0, nuit: hex(okl(.27, fondDe(H, C) * .7, H)), a: hex(okl(.56, Math.max(.05, c * 1.6), H)), b: hex(okl(.47, Math.max(.05, C2 * 1.6), H2)), clair: hex(okl(.88, Math.max(.03, c), H + 18)) }).map(([k, v]) => k + '=' + encodeURIComponent(v ?? '')).join('&');
}
const versMini = (e, x) => { vuMini = e; posMini = sp.position(); le = Date.now(); return fetch(`/local/mini?${e}&pos=${Math.round(posMini)}`, { headers: { 'X-Sillon': '1' }, cache: 'no-store', ...x }); };
function majMini() {
  if (!petite) return; const e = etatMini(), prevu = posMini + (E.joue ? Date.now() - le : 0);
  if (e !== vuMini || Math.abs(sp.position() - prevu) > 1200) versMini(e, { method: 'POST' }).catch(() => {});
}
async function reduire() {
  if (petite) { petite.abort(); return; }
  const f = petite = new AbortController();
  try {
    const r = await versMini(etatMini(), { signal: f.signal }); if (!r.ok) throw new sp.Souci('Le lecteur réduit n’a pas pu s’ouvrir. Ferme Sillon et rouvre-le.');
    dit('Tu peux maintenant réduire cette fenêtre.'); const texte = new TextDecoder(); let reste = '';
    for (const l = r.body.getReader(); ;) {
      const { done, value } = await l.read(); if (done) break; const o = (reste + texte.decode(value, { stream: true })).split('\n'); reste = o.pop();
      for (const x of o) { if (x === 'grand' || x === 'ferme') f.abort(); else if (x.startsWith('va:')) sp.aller(+x.slice(3)).then(majMini).catch(souci); else if (x === 'aime') { if (E.piste) faire('aime', E.piste.uri); } else if (x === 'mix') { if (E.piste) faire('mixer', E.piste); } else if (['arr', 'lec', 'av'].includes(x)) faire(x);
        // Ces trois-là ont besoin de la grande fenêtre, que le programme vient de ramener devant.
        else if (['liste', 'album', 'artiste'].includes(x)) { f.abort(); const p = E.piste, a = p?.qui?.find(q => q.id && q.name); if (x === 'liste') { menuSur(p, innerWidth / 2 - 145, innerHeight / 4); if (S.menu) faire('mListe'); } else if (x === 'album' && p?.albumUri) faire('album'); else if (x === 'artiste' && a) faire('col', garder(deArtiste(a)).id); } }
    }
  } catch (e) { if (!f.signal.aborted) souci(e); } finally { petite = null; }
}

/* ---------- Actions ---------- */
let td2; function dit(m) { const e = $('#dit'); if (!e) return; e.textContent = m; e.classList.add('on'); clearTimeout(td2); td2 = setTimeout(() => e.classList.remove('on'), 3200); }
function souci(e) { if (!(e instanceof sp.Souci)) console.error(e); if (e.code === 'connexion' && S.v !== 'regl') vue(() => { S.v = 'regl'; }); setTimeout(() => dit(e instanceof sp.Souci ? e.message : 'Quelque chose n’a pas marché. Réessaie.'), 60); }
const cranDe = d => { nuit.main(); sp.cran(d); volumes(); reveil = 60; };
const decaler = d => { sp.cale.pas(d); parVu = ''; DM?.dire(); maj(); };
const trouver = v => { const i = v.lastIndexOf(':'); return [v.slice(0, i), +v.slice(i + 1)]; };
const lireCol = (c, i = 0, mel = false) => {
  if (c.uri) return sp.jouer({ context_uri: c.uri, ...(i && !mel ? { offset: { position: c.l[i].n } } : {}) }, mel);
  const l = (c.l || []).slice(i).filter(p => p?.jouable).map(p => p.uri); if (!l.length) throw new sp.Souci('Cette liste est vide.'); return sp.jouer({ uris: l.slice(0, 100) }, mel);
};
const act = {
  caleTot: () => decaler(-250), caleTard: () => decaler(250),
  vMoins: () => cranDe(-5), vPlus: () => cranDe(5),
  rangeTitre: () => { const b = $('[data-a=rangeTitre]').getBoundingClientRect(); menuSur(E.piste, b.left, b.bottom + 8); return act.mListe(); },
  majAppli: () => window.Appareil.installerMaj(), neufTard: () => { S.neufTard = true; maj(); },
  v: k => vue(() => { S.v = k; }), retour: revenir, tiroir: () => { S.tiroir = !S.tiroir; S.pop = S.nuit = false; maj(); },
  maia: () => { sp.lancerDJ(); if (S.v !== 'maia' && S.v !== 'ecoute') vue(() => { S.v = 'maia'; }); dit('Maia arrive…'); },
  maiaApres: () => { if (S.maiaApres) { S.maiaApres = ''; return maj(); } if (!E.soloLogue) throw new sp.Souci('Maia a besoin du lecteur de ce PC. Installe-le dans les réglages.'); if (!E.piste || !E.joue) return act.maia(); S.maiaApres = E.piste.uri; maj(); dit('Maia prendra la suite à la fin du titre'); },
  parler: () => dit('Pour changer d’ambiance ou lui parler, ouvre le DJ dans Spotify sur ton téléphone.'),
  glisser: async v => { const p = (v === 'face' ? faceDe : souvenirDe)(E.piste); if (!p || S.mis.has(p.uri)) return; S.mis.add(p.uri); maj(); try { await sp.ajouter(p); dit(p.nom + ' passera juste après'); } catch (e) { S.mis.delete(p.uri); maj(); throw e; } },
  reprendre: async () => { try { const x = preparer(); maj(); await x; savoirAimes([...TR.vivier || []].slice(0, 40)); } finally { maj(); } },
  recompo: () => { recomposer(); maj(); }, disque: () => { TR.n++; maj(); },
  lancePile: async () => { const u = TR.compo.r.map(p => p.uri); if (E.rep !== 'off') { E.rep = 'track'; await sp.repeter(); } await sp.jouer({ uris: u }, false); S.pile = u; vue(() => { S.v = 'ecoute'; }); dit('Fin prévue à ' + heure(new Date(Date.now() + TR.compo.s))); }, mini: reduire, lec: () => sp.lecture(), av: () => sp.suivant(), arr: () => sp.precedent(), alea: () => sp.aleatoire(), rep: () => sp.repeter(),
  tab: k => { S.tab = k; maj(); }, g: k => { S.g = k; maj(); }, qt: k => { S.qt = k; maj(); },
  col: id => { const c = cols.get(id); if (c.genre === 'ar') { ouvrirArtiste(c); return; } const f = () => { S.col = c; S.cherche = S.tri = ''; if (!c.l) charger(c); }; if (S.v === 'biblio') { const a = photo(); f(); retenir(a); $('#fl').value = $('#ordre').value = ''; maj(); } else vue(() => { S.v = 'biblio'; f(); }); },
  album: () => act.col(albumDe(E.piste).id), albumTop: () => act.col(albumDe(S.res.top).id),
  rayon: k => { S.rayon = k; ouvrirRayon(S.ar, k); maj(); }, lireArtiste: () => sp.jouer({ context_uri: S.ar.uri }),
  lireCol: () => S.tri || S.cherche ? lireTri(0) : lireCol(S.col), melCol: () => lireCol(S.col, 0, true),
  jouer: async v => {
    const [n, i] = trouver(v), p = listes[n][i]; if (n === 'file') return sp.sauter(i);
    if (n === 'maia') { await sp.jouer({ uris: [p.uri] }, false); if (E.soloLogue) { S.maiaApres = p.uri; dit('Maia reprendra après ce titre'); } return; }
    if (n === 'col') return S.tri ? lireTri(i) : lireCol(S.col, S.col.l.indexOf(p));
    if (n === 'artiste') return sp.jouer({ uris: listes.artiste.slice(i).filter(x => x.jouable).map(x => x.uri) }, false);
    if (n === 'face') return lireCol(albumDe(TR.disques[TR.n % TR.disques.length]), i);
    if (n === 'onglet') return ongletVu() === 'album' ? lireCol(albumDe(E.piste), i) : lireCol(cols.get('recents'), i);
    return sp.jouer(p.albumUri ? { context_uri: p.albumUri, offset: { uri: p.uri } } : { uris: [p.uri] });
  },
  clore: () => { const m = S.menu; S.menu = null; maj(); m?.de?.focus?.({ preventScroll: true }); return m?.p; },
  mFile: async () => { const p = act.clore(); await sp.ajouter(p); dit(p.nom + ' : ajouté à la file'); }, mAime: () => act.aime(act.clore().uri), mAlbum: () => act.col(albumDe(S.menu.p).id),
  mMix: () => act.mixer(act.clore()),
  mixer: p => {
    sp.mixer(p.uri); dit('Mix de ' + p.nom); if (S.v === 'ecoute') { S.tiroir = true; S.tab = 'file'; }
    setTimeout(() => { if (E.piste?.uri === p.uri && !E.file.some(q => q.source === 'autoplay')) dit('Spotify n’a pas encore annoncé la suite. Elle se décide parfois à la fin du titre.'); }, 12000);
  },
  mListe: async () => { const m = S.menu; m.etape = 'liste'; maj(); if (!sp.peutRanger()) return; try { moi ||= (await sp.api('GET', '/me')).id; if (!B.listes) await chargerBiblio(); if (!B.listes) m.erreur = 'Tes playlists n’ont pas pu être lues. Réessaie dans un instant.'; } catch (e) { m.erreur = e.message; } maj(); },
  mNeuf: () => { S.menu.etape = 'neuf'; dessiner(); $('#npl').focus(); }, accord: () => sp.seConnecter(sp.client()),
  ranger: async (id, p = act.clore()) => {
    const c = cols.get(id); if (c.l?.some(x => x?.uri === p.uri)) throw new sp.Souci(`${p.nom} est déjà dans ${c.nom}`);
    await sp.api('POST', `/playlists/${id.split(':')[2]}/items`, { uris: [p.uri] }); Object.assign(c, { l: null, suite: '', fini: false, total: (c.total || 0) + 1 }); if (S.v === 'biblio' && S.col === c) charger(c); maj(); dit(`${p.nom} : rangé dans ${c.nom}`);
  },
  creer: async () => { const nom = $('#npl').value.trim(); if (!nom) return $('#npl').focus(); const p = act.clore(), c = garder(deListe(await sp.api('POST', '/me/playlists', { name: nom, public: false }))); c.total = 0; B.listes?.unshift(c); await act.ranger(c.id, p); },
  mLire: async (id, mel = false) => { if (S.menu) act.clore(); const c = cols.get(id); if (!c.uri && !c.l) await charger(c); return lireCol(c, 0, mel); }, mMel: id => act.mLire(id, true),
  albumFile: async id => {
    const c = cols.get(id); if (S.menu) act.clore(); if (c.enFile) return; c.enFile = true; dit('J’ajoute ' + c.nom + ' à la file…');
    try { if (c.erreur) Object.assign(c, { l: null, suite: '', fini: false }); while (!c.fini) { if (c.enCours) await new Promise(f => setTimeout(f, 150)); else await charger(c); } if (c.erreur) throw new sp.Souci(c.erreur); const l = c.l.filter(p => p?.jouable); await sp.ajouterTout(l); dit(`${c.nom} : ${l.length} titre${l.length > 1 ? 's ajoutés' : ' ajouté'} à la file`); } finally { c.enFile = false; }
  },
  phrase: k => sp.aller(parDe[k].t * 1000),
  nuit: () => { S.nuit = !S.nuit; S.pop = false; maj(); }, dormir: m => { S.nuit = false; maj(); if (m === 'non') { nuit.arreter(); return dit('Minuterie annulée'); } nuit.armer(+m); dit(+m ? `La musique s’arrêtera à ${heure(new Date(Date.now() + m * 6e4))}` : 'La musique s’arrêtera à la fin du titre'); },
  muet: () => { nuit.main(); if (E.vol || !E.volSu) { if (E.volSu) avantMuet = E.vol; sp.volume(0); } else sp.volume(avantMuet); volumes(); reveil = 60; dit(E.vol ? 'Son rétabli' : 'Son coupé'); },
  ajouter: async v => { const [n, i] = trouver(v), p = listes[n][i]; await sp.ajouter(p); dit(p.nom + ' : ajouté à la file'); },
  aime: async u => { const x = !!aimes.get(u); aimes.set(u, !x); maj(); try { await sp.api(x ? 'DELETE' : 'PUT', '/me/library?uris=' + encodeURIComponent(u)); const c = cols.get('aimes'); if (c !== S.col || S.v !== 'biblio') Object.assign(c, { l: null, suite: '', fini: false }); dit(x ? 'Retiré des titres aimés' : 'Ajouté aux titres aimés'); } catch (e) { aimes.set(u, x); maj(); throw e; } },
  pop: async () => { S.nuit = false; if (S.pop) { S.pop = false; return maj(); } S.pop = true; maj(); try { const l = await sp.appareils(); if (S.pop) S.pop = l; } catch (e) { S.pop = false; maj(); throw e; } maj(); },
  app: async id => { const a = Array.isArray(S.pop) && S.pop.find(x => x.id === id); S.pop = false; maj(); await sp.transferer(id, a ? a.nom : ''); },
  paroles: () => { avecParoles = !avecParoles; localStorage.setItem('sillon.paroles', avecParoles ? 'oui' : 'non'); maj(); },
  ouvrir: () => { const [, t, id] = (E.piste?.uri || '').split(':'); window.open('https://open.spotify.com/' + (id ? t + '/' + id : ''), '_blank', 'noreferrer'); },
  lierAppareil: async () => { const a = adresseLue($('#adr').value); if (!a) throw new sp.Souci('Recopie l’adresse et le code, par exemple 192.168.1.20 1234.'); dit('Je cherche l’appareil…'); await sp.lierAppareil(a); },
  delier: () => { sp.oublier(); maj(); },
  relier: () => sp.seConnecter($('#cid').value), copier: async () => { await navigator.clipboard.writeText(sp.RETOUR); dit('Adresse copiée'); },
  ordre: async o => { E.local = await sp.local(o); maj(); if (o === 'cle') dit('Colle ta clé dans la fenêtre noire, puis Entrée.'); }
};
let avantMuet = 40; const faire = async (a, v) => { try { await act[a](v); } catch (e) { souci(e); } };
// Position et volume se glissent ici, pas par la glissière d'Edge : si le relâchement du bouton se perd (fenêtre qui s'ouvre, glisser
// d'un texte, changement de fenêtre), la sienne pouvait rester accrochée à la souris. Ici, sans bouton enfoncé, rien ne bouge.
let prise = null;
function tirer(e) {
  const { i } = prise, b = i.getBoundingClientRect(), part = i.closest('.hv') ? 1 - (e.clientY - b.top) / b.height : (e.clientX - b.left) / b.width, v = String(Math.round(Math.max(0, Math.min(1, part)) * i.max));
  if (i.value !== v || !prise.vu) { prise.vu = true; i.value = v; i.dispatchEvent(new Event('input', { bubbles: true })); }
}
function lacher() { if (!prise) return; const { i, id } = prise; prise = null; glisse = 0; try { i.releasePointerCapture(id); } catch { /* déjà rendu */ } if (i.isConnected) i.dispatchEvent(new Event('change', { bubbles: true })); }
const aTirer = e => e.target.matches?.('.pos,.vo');
addEventListener('mousedown', e => { if (aTirer(e)) e.preventDefault(); });
addEventListener('touchstart', e => { if (aTirer(e)) e.preventDefault(); }, { passive: false }); // au doigt aussi : sans ça, la position partait deux fois
addEventListener('pointerdown', e => { lacher(); if (e.button || !e.isPrimary || avale || !aTirer(e)) return; const i = e.target; i.focus({ preventScroll: true }); prise = { i, id: e.pointerId }; try { i.setPointerCapture(e.pointerId); } catch { /* souris déjà relâchée */ } tirer(e); });
addEventListener('pointermove', e => { if (!prise || e.pointerId !== prise.id) return; if (e.buttons & 1 && prise.i.isConnected) tirer(e); else lacher(); });
for (const t of ['pointerup', 'pointercancel', 'lostpointercapture', 'blur', 'contextmenu']) addEventListener(t, lacher);
addEventListener('dragstart', e => e.preventDefault());
let finVise; // le temps visé suit la souris, et s'efface quand elle s'arrête
function ecouter(d) {
  d.addEventListener('click', e => { const b = e.target.closest('[data-a]'); if (b) return faire(b.dataset.a, b.dataset.v); if ((S.pop || S.nuit) && !e.target.closest('.pop')) { S.pop = S.nuit = false; maj(); } });
  d.addEventListener('contextmenu', ouvrirMenu); d.addEventListener('mouseup', e => { if (e.button === 3) { e.preventDefault(); revenir(); } }); // bouton « précédent » de la souris
  d.addEventListener('input', e => { const i = e.target; if (i.classList.contains('pos')) { glisse = 1; E.pos = i.value / 1000 * (E.piste?.duree || 0); E.t = performance.now(); reveil = 30; peindre(); } else if (i.classList.contains('vo')) { nuit.main(); sp.volume(+i.value); volumes(); reveil = 60; } else if (i.id === 'q') { S.q = i.value; chercher(); } else if (i.id === 'fl') { S.cherche = i.value; toutCharger(); maj(); } else if (i.id === 'min') { TR.min = +i.value; i.style.setProperty('--l', (TR.min - 10) / .8 + '%'); $('#dm').textContent = TR.min + ' min'; $('#hf').textContent = heure(new Date(Date.now() + TR.min * 6e4)); } });
  d.addEventListener('change', async e => { if (e.target.id === 'ordre') { S.tri = e.target.value; toutCharger(); return maj(); } if (e.target.id === 'min') { recomposer(); maj(); queueMicrotask(() => $('#min')?.focus()); return; } if (e.target.classList.contains('pos')) { glisse = 0; if (E.piste) try { await sp.aller(e.target.value / 1000 * E.piste.duree); } catch (x) { souci(x); } } });
  d.addEventListener('wheel', e => { if (e.target.closest('.vol,.hv') || S.v === 'ecoute' && d === document && !e.target.closest('.tiroir,.pop,.fond,.menu') && document.documentElement.scrollHeight <= innerHeight + 1) { e.preventDefault(); nuit.main(); sp.cran(-Math.sign(e.deltaY) * 4); volumes(); reveil = 60; } }, { passive: false });
  d.addEventListener('pointermove', e => { const t = e.target.classList?.contains('pos') && E.piste ? e.target.parentNode : null; d.querySelectorAll('.vise').forEach(x => { x.hidden = x.parentNode !== t || !!glisse; }); if (!t) return; const b = t.getBoundingClientRect(), p = Math.max(0, Math.min(1, (e.clientX - b.left) / b.width)), x = t.querySelector('.vise'); x.style.left = Math.max(34, Math.min(b.width - 34, e.clientX - b.left)) + 'px'; x.style.top = e.clientY - b.top + 'px'; x.firstChild.textContent = mn(p * E.piste.duree); clearTimeout(finVise); finVise = setTimeout(() => { x.hidden = true; }, 1500); });
  d.addEventListener('keydown', e => {
    const aide = () => { e.preventDefault(); if (S.v !== 'cherche') vue(() => { S.v = 'cherche'; }); $('#q').focus(); $('#q').select(); };
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') return aide();
    if (e.altKey && e.key === 'ArrowLeft') { e.preventDefault(); return revenir(); }
    if (S.menu) { // flèches pour choisir, Échap pour fermer ; les autres raccourcis attendent
      if (e.key === 'Escape') { e.preventDefault(); act.clore(); } else if (e.key === 'Enter' && e.target.id === 'npl') faire('creer'); else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); const l = [...document.querySelectorAll('.menu button')], i = l.indexOf(document.activeElement); l[(i + (e.key === 'ArrowDown' ? 1 : -1) + l.length) % l.length]?.focus(); } return;
    }
    if (e.key === 'Escape' && an.fermer()) return;
    if (e.key === 'Escape' && (S.pop || S.tiroir || S.nuit)) { S.pop = S.tiroir = S.nuit = false; return maj(); }
    if (e.ctrlKey || e.metaKey || e.altKey || e.repeat && !e.key.startsWith('Arrow') || e.target.matches('input:not([type=range])')) return;
    if (e.key === ' ' && !e.target.closest('button,a')) { e.preventDefault(); faire('lec'); } else if (e.key.toLowerCase() === 'm') faire('mini'); else if (e.key.toLowerCase() === 'c') aide(); else if (e.key.toLowerCase() === 's') faire('muet'); else if (e.key.toLowerCase() === 'a') { if (E.piste) faire('aime', E.piste.uri); }
    else if (E.piste && !e.target.matches('input:not(.pos)') && (e.key === 'ArrowRight' || e.key === 'ArrowLeft')) { e.preventDefault(); sp.aller(Math.max(0, Math.min(E.piste.duree - 1000, sp.position() + (e.key === 'ArrowRight' ? 1e4 : -1e4)))).catch?.(souci); }
    else if (['1', '2', '3', '4'].includes(e.key)) faire('v', ['ecoute', TAB ? 'ecoute' : 'maia', 'idees', 'biblio'][e.key - 1]);
  });
}
// Au doigt, l'appui long remplace le clic droit. Le clic qui suit le relâchement est ignoré.
// Deux images d'attente avant d'ouvrir : si l'appareil rame, le mouvement du doigt a le temps d'arriver et d'annuler.
let long = 0, longX = 0, longY = 0, longue = false, appui = 0;
const finAppui = () => { appui++; clearTimeout(long); };
if (TAB) {
  addEventListener('pointerdown', e => { longue = false; finAppui(); if (!e.isPrimary || aTirer(e) || e.target.closest('.menu,.fond,input')) return; longX = e.clientX; longY = e.clientY; const t = e.target, n = ++appui; long = setTimeout(() => requestAnimationFrame(() => requestAnimationFrame(() => { if (n !== appui || !t.isConnected || S.menu) return; const x = vise(t); if (!x) return; longue = true; menuSur(x, longX, longY); })), 480); });
  addEventListener('pointermove', e => { if (Math.abs(e.clientX - longX) + Math.abs(e.clientY - longY) > 12) finAppui(); });
  for (const t of ['pointerup', 'pointercancel']) addEventListener(t, finAppui);
  addEventListener('click', e => { if (longue) { longue = false; e.stopPropagation(); e.preventDefault(); } }, true);
  // Bouton retour : ferme ce qui est ouvert, puis revient à Écoute, puis laisse l'appli en fond.
  window.retourAppareil = () => { if (an.fermer()) return true; if (S.menu) act.clore(); else if (S.pop || S.nuit || S.tiroir) { S.pop = S.nuit = S.tiroir = false; maj(); } else if (S.v !== 'ecoute' && sp.connecte()) act.v('ecoute'); else return false; return true; };
}
// Écran calme : sans un geste pendant 25 s, sur Écoute ou Maia, il reste la pochette, le titre et la lumière. Le premier geste ramène tout.
let geste = Date.now(), sx = 0, sy = 0, avale = false;
const seul = () => !TAB && (S.v === 'ecoute' || S.v === 'maia') && E.joue && !S.pop && !S.nuit && !S.menu && !S.tiroir && !document.hidden && Date.now() - geste > 25000;
function bouge(e) { if (e.type === 'pointermove') { if (Math.abs(e.screenX - sx) + Math.abs(e.screenY - sy) < 3) return; sx = e.screenX; sy = e.screenY; } geste = Date.now(); if (dormait) { veiller(); avale = e.type === 'pointerdown'; } }
let dormait = false; const veiller = () => { if (seul() !== dormait) { dormait = !dormait; $('#app').classList.toggle('veille', dormait); } };
for (const t of ['pointermove', 'pointerdown', 'keydown', 'wheel']) addEventListener(t, bouge, { capture: true, passive: true });
addEventListener('click', e => { if (avale) { avale = false; e.stopPropagation(); e.preventDefault(); } }, true);
ecouter(document); addEventListener('resize', () => { ajuste(); peindre(); reveil = 60; });
document.fonts?.load('600 100px "Mona Sans"').then(() => { ajuste(); parVu = ''; reveil = 60; }).catch(() => {});
// L'heure, en haut de la tablette : redessinée juste après chaque changement de minute.
if (TAB) { const minute = () => { maj(); setTimeout(minute, 60050 - Date.now() % 60000); }; setTimeout(minute, 60050 - Date.now() % 60000); }
if (DM) { Object.assign(act, DM.actions); DM.demarrer(maj, dit); }
sp.surChangement(DM ? () => { DM.suivre(); maj(); } : maj, dit, souci);
let erreur, lie; try { lie = await sp.retourConnexion(); } catch (e) { erreur = e; }
if (!sp.connecte()) S.v = 'regl';
an.demarrer(10, 20, x => { const e = $('.rebours'); if (e && e.textContent !== x) e.textContent = x; if (an.maree() >= 0) reveil = Math.max(reveil, 60); }, () => { reveil = 60; });
batir(); poser(262, .03); if (erreur) souci(erreur); if (lie) dit(lie);
// Écran Écoute : le reste du disque et les souvenirs, une seule fois chacun, et seulement si on regarde.
setInterval(() => {
  veiller(); if (document.hidden || !sp.connecte()) return;
  if (S.maiaApres && E.joue && E.piste && E.piste.duree - sp.position() < 900) { S.maiaApres = ''; faire('maia'); }
  if (S.v === 'idees' && $('#hf') && TR.compo) $('#hf').textContent = heure(new Date(Date.now() + TR.min * 6e4));
  if (S.v !== 'ecoute' || !E.piste) return;
  if (E.piste.albumUri) { const c = albumDe(E.piste); if (!c.l && !c.enCours) charger(c); }
  if (!TR.souvenirs && !TR.cherche && !(TR.pause > Date.now())) chercherSouvenirs().then(maj).catch(() => { TR.pause = Date.now() + 6e5; });
}, 500);
let lune = ''; new Worker('horloge.js').onmessage = async () => { try { if (await nuit.battre()) { S.maiaApres = ''; dit('Bonne nuit.'); } } catch (e) { souci(e); } const t = nuit.texte(); if (t !== lune) { lune = t; maj(); } };
if (TAB && window.Appareil.chercherMaj) {
  window.majDispo = v => { if (v !== neuve) { neuve = v; S.neufTard = false; S.v === 'regl' ? batir() : maj(); } }; window.majEtat = (e, t) => dit(t);
  let vu = 0; const chercher = () => { vu = Date.now(); window.Appareil.chercherMaj(); }; chercher(); setInterval(chercher, 36e5); window.revenu = () => { if (Date.now() - vu > 20000) chercher(); };
}
if (!TAB) sp.veiller(); sp.releve(300); requestAnimationFrame(image);
