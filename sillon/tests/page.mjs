// Essai de la page avec un faux Spotify (Web API, connexion) et un faux Soloist. Données inventées.
import { chromium } from 'playwright-core'; import { WebSocketServer } from 'ws';
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import assert from 'node:assert/strict';
const ici = path.dirname(new URL(import.meta.url).pathname), appli = path.join(ici, '../appli'), polices = path.join(ici, '../../fonts'), sortie = process.env.SORTIE || '/tmp/sillon-captures';
fs.mkdirSync(sortie, { recursive: true });
const csp = fs.readFileSync(path.join(ici, '../sillon.ps1'), 'utf8').match(/Csp = "([^"]+)"/)[1];
const types = { html: 'text/html', css: 'text/css', js: 'text/javascript', svg: 'image/svg+xml', ttf: 'font/ttf', ico: 'image/x-icon' };
const local = { etat: 'absent', ws: 0, version: '1.0.0' }, ordres = [];
const srv = http.createServer((q, r) => {
  const c = q.url.split('?')[0]; const h = { 'Content-Security-Policy': csp, 'Cache-Control': 'no-store' };
  if (c.startsWith('/local')) { if (q.headers['x-sillon'] !== '1') { r.writeHead(403, h); return r.end(); } if (q.method === 'POST') ordres.push(c); r.writeHead(200, { ...h, 'Content-Type': 'application/json' }); return r.end(JSON.stringify(local)); }
  const n = c === '/' || c === '/retour' ? 'index.html' : c.slice(1), f = n.startsWith('polices/') ? path.join(polices, n.slice(8)) : path.join(appli, n);
  if (!fs.existsSync(f)) { r.writeHead(404, h); return r.end(); } r.writeHead(200, { ...h, 'Content-Type': types[f.split('.').pop()] }); r.end(fs.readFileSync(f));
}).listen(0, '127.0.0.1'); await new Promise(r => srv.on('listening', r)); const O = `http://127.0.0.1:${srv.address().port}`;

// Catalogue inventé (un nom contient du HTML : il doit s'afficher comme du texte)
const teintes = ['#1B2A5E', '#C4475F', '#0E3B33', '#E5502B', '#8A5AC2', '#6d7a88', '#39B0C9', '#a9b34a'];
const svg = i => `<svg xmlns="http://www.w3.org/2000/svg" width="300" height="300"><rect width="300" height="300" fill="${teintes[i % 8]}"/><circle cx="${90 + i * 17 % 120}" cy="150" r="80" fill="#fff" opacity=".35"/></svg>`;
const im = i => [{ url: `https://i.scdn.co/image/g${i % 8}`, width: 640 }, { url: `https://i.scdn.co/image/p${i % 8}`, width: 300 }, { url: `https://i.scdn.co/image/p${i % 8}`, width: 64 }];
const noms = ['Marée haute', 'Béton rose', 'Ligne 9', 'Soleil bas', 'Papier calque', 'Volcan froid', 'Grand bain', 'Un titre vraiment très long pour voir comment la fenêtre se débrouille avec'];
const art = i => ({ id: 'ar' + i, uri: 'spotify:artist:ar' + i, name: ['Solène Varga', 'Kaïs Lumen', 'Néon Sarrasin', 'Club Mistral', 'Ida Roux', 'Puy Noir', 'Les Baigneurs', '<b>Orbe</b>'][i % 8], images: im(i), type: 'artist' });
const alb = i => ({ id: 'al' + i, uri: 'spotify:album:al' + i, name: noms[i % 8], artists: [art(i)], images: im(i), total_tracks: 12, type: 'album' });
const tr = i => ({ id: 't' + i, uri: 'spotify:track:t' + i, name: noms[i % 8] + (i > 7 ? ' ' + i : ''), duration_ms: 160000 + i * 1000, artists: [art(i)], album: alb(i % 8), type: 'track' });
const page_ = (q, n, f) => { const o = +(q.get('offset') || 0), l = +(q.get('limit') || 20); const u = new URLSearchParams(q); u.set('offset', o + l); return { items: Array.from({ length: Math.max(0, Math.min(l, n - o)) }, (_, i) => f(o + i)), total: n, next: o + l < n ? u : null }; };
const appels = [], joueur = { actif: true, joue: true, i: 0, pos: 60000 }, aimes = new Set(['spotify:track:t0']); let panne = null, jetons = 0, limite = 1;
async function spotify(route) {
  const q = route.request(), u = new URL(q.url()), c = u.pathname.replace('/v1', ''), m = q.method(), s = u.searchParams, H = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Allow-Methods': '*', 'Access-Control-Expose-Headers': 'Retry-After' };
  const rep = (status, d, x) => route.fulfill({ status, headers: { ...H, ...x }, contentType: 'application/json', body: d === undefined ? '' : JSON.stringify(d) });
  if (m === 'OPTIONS') return rep(204);
  appels.push([m, c + u.search, q.postData() ? JSON.parse(q.postData()) : null, q.headers().authorization]);
  if (panne) { const p = panne; panne = null; return rep(...p); }
  const suite = p => ({ ...p, next: p.next ? `https://api.spotify.com/v1${c}?${p.next}` : null });
  if (m !== 'GET') { if (c === '/me/library') s.get('uris').split(',').forEach(x => m === 'PUT' ? aimes.add(x) : aimes.delete(x)); if (c === '/me/player/next') { joueur.i++; joueur.pos = 0; } if (c === '/me/player/pause') joueur.joue = false; if (c === '/me/player/play') { joueur.joue = true; joueur.actif = true; const b = q.postDataJSON(); if (b?.offset?.position != null) { joueur.i = b.offset.position; joueur.pos = 0; } } return rep(204); }
  if (c === '/me/player') return joueur.actif ? rep(200, { item: tr(joueur.i), progress_ms: joueur.pos, is_playing: joueur.joue, shuffle_state: false, repeat_state: 'off', device: { id: 'dtel', name: 'Mon téléphone', type: 'Smartphone', volume_percent: 55 }, context: { uri: 'spotify:playlist:pl0' } }) : rep(204);
  if (c === '/me/player/queue') return rep(200, { queue: Array.from({ length: 20 }, (_, i) => tr(joueur.i + 1 + i)) });
  if (c === '/me/player/devices') return rep(200, { devices: [{ id: 'dtel', name: 'Mon téléphone', type: 'Smartphone', is_active: joueur.actif }, { id: 'dpc', name: 'Sillon', type: 'Computer', is_active: false }] });
  if (c === '/me/player/recently-played') return rep(200, suite({ ...page_(s, 40, i => ({ track: tr(i + 3) })), next: null }));
  if (c === '/me/tracks') return rep(200, suite(page_(s, 95, i => ({ track: tr(i) }))));
  if (c === '/me/top/tracks') return rep(200, suite(page_(s, 40, tr)));
  if (c === '/me/top/artists') return rep(200, { items: Array.from({ length: 8 }, (_, i) => art(i)) });
  if (c === '/me/playlists') return rep(200, suite(page_(s, 9, i => ({ id: 'pl' + i, uri: 'spotify:playlist:pl' + i, name: ['La légende', 'Nouvel An, l’apéro', 'Route'][i] || 'Playlist ' + i, images: im(i), items: { total: 130 } }))));
  if (c === '/me/albums') return rep(200, suite(page_(s, 6, i => ({ album: alb(i) }))));
  if (/^\/playlists\/\w+\/items$/.test(c)) return rep(200, suite(page_(s, 130, i => i === 5 ? { item: null } : { item: tr(i) })));
  if (/^\/albums\/\w+\/tracks$/.test(c)) return rep(200, suite(page_(s, 12, i => ({ ...tr(i), album: undefined }))));
  if (/^\/artists\/\w+\/albums$/.test(c)) { assert(+s.get('limit') <= 10); return rep(200, suite(page_(s, 14, i => alb(i % 8)))); }
  if (c === '/me/library/contains') { const l = s.get('uris').split(','); assert(l.length <= 40); return rep(200, l.map(x => aimes.has(x))); }
  if (c === '/search') { assert(+s.get('limit') <= 10); const vide = s.get('q') === 'zzz'; const f = g => ({ items: vide ? [] : [null, ...Array.from({ length: 9 }, (_, i) => g(i))] }); return rep(200, { tracks: f(tr), albums: f(alb), artists: f(art), playlists: f(i => ({ id: 'pl' + i, uri: 'spotify:playlist:pl' + i, name: 'Liste ' + i, images: im(i) })), best_match: { items: vide ? [] : [{ ...art(2) }] } }); }
  console.log('non prévu', m, c); return rep(404, { error: { status: 404 } });
}
const nav = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--no-sandbox'] });
const ctx = await nav.newContext({ viewport: { width: 1440, height: 860 }, locale: 'fr-FR' }), pb = [];
await ctx.route('https://**', r => r.abort());
await ctx.route('https://api.spotify.com/**', spotify);
await ctx.route('https://i.scdn.co/**', r => r.fulfill({ contentType: 'image/svg+xml', headers: { 'Access-Control-Allow-Origin': '*' }, body: svg(+r.request().url().slice(-1)) }));
let demande; await ctx.route('https://accounts.spotify.com/authorize**', r => { demande = new URL(r.request().url()).searchParams; r.fulfill({ status: 302, headers: { Location: `${demande.get('redirect_uri')}?code=CODE&state=${demande.get('state')}` } }); });
await ctx.route('https://accounts.spotify.com/api/token', r => { const b = new URLSearchParams(r.request().postData()); jetons++; if (b.get('refresh_token') === 'mort') return r.fulfill({ status: 400, headers: { 'Access-Control-Allow-Origin': '*' }, json: { error: 'invalid_grant' } }); r.fulfill({ headers: { 'Access-Control-Allow-Origin': '*' }, json: { access_token: 'A' + jetons, refresh_token: 'R' + jetons, expires_in: 3600 } }); });
const p = await ctx.newPage(); p.on('pageerror', e => pb.push(e.message)); p.on('console', m => { if (m.type() === 'error' && !/status of (4|5)\d\d/.test(m.text())) pb.push(m.text()); });
const voir = async n => { await p.waitForTimeout(600); await p.screenshot({ path: `${sortie}/${n}.png` }); };
const dernier = (m, c) => appels.filter(a => a[0] === m && a[1].startsWith(c)).at(-1);
const attendre = async (f, q) => { for (let i = 0; i < 80; i++) { if (await f()) return; await p.waitForTimeout(50); } await p.screenshot({ path: `${sortie}/echec.png` }); throw new Error('attendu : ' + q); };
const texte = s => p.locator(s).first().textContent().catch(() => '');
let n = 0; const ok = t => console.log(`ok ${++n} ${t}`);
try {
  await p.goto(O); await attendre(async () => (await texte('.reg h2')).includes('Relier'), 'écran de connexion'); await attendre(async () => (await texte('.reg')).includes('Pas encore installé'), 'état du lecteur'); await voir('1-connexion');
  assert.equal(appels.length, 0); ok('sans compte, rien n’est demandé à Spotify');
  await p.fill('#cid', 'pas bon'); await p.click('[data-a=relier]'); await attendre(async () => (await texte('#dit')).includes('32 caractères'), 'refus du Client ID'); ok('mauvais Client ID expliqué');
  await p.fill('#cid', 'a'.repeat(32)); await p.click('[data-a=relier]'); await p.waitForSelector('.reg .etat.ok, .ec'); assert.equal(demande.get('code_challenge_method'), 'S256'); assert(ordres.includes('/local/attends')); assert.equal(new URL(p.url()).pathname, '/'); ok('connexion PKCE, le code quitte l’adresse');
  await attendre(async () => (await texte('.nom h1')) === 'Marée haute', 'morceau en cours'); assert((await texte('.app')).includes('Mon téléphone')); await attendre(async () => await p.locator('[data-r=suite] .rg').count() === 20, 'file'); await voir('2-ecoute');
  assert(!(await p.evaluate(() => document.querySelector('.nom .aime').getAttribute('aria-pressed') !== 'true'))); ok('lecture sur le téléphone affichée, cœur juste');
  await p.click('.btns [data-a=lec]'); await attendre(() => dernier('PUT', '/me/player/pause'), 'pause'); await p.click('.btns [data-a=lec]'); await attendre(() => dernier('PUT', '/me/player/play'), 'lecture'); await p.click('.btns [data-a=av]'); await attendre(async () => (await texte('.nom h1')) === 'Béton rose', 'suivant'); ok('pause, lecture, suivant');
  await p.click('.nom .aime'); await attendre(() => aimes.has('spotify:track:t1'), 'aimer'); ok('aimer un titre');
  await p.locator('.carte .pos').first().fill('500'); await attendre(() => dernier('PUT', '/me/player/seek'), 'avance'); ok('avancer dans le morceau');
  await p.locator('.vo').first().fill('30'); await attendre(() => dernier('PUT', '/me/player/volume?volume_percent=30'), 'volume'); ok('volume');
  await p.hover('[data-r=suite] .rg:nth-child(5)'); await p.click('[data-r=suite] .rg:nth-child(5) .go', { position: { x: 200, y: 20 } }); await attendre(() => dernier('PUT', '/me/player/play?')?.[2]?.offset?.uri === 'spotify:track:t6', 'saut dans la file'); ok('saut dans la file, sans perdre la playlist');
  await p.keyboard.press('2'); await attendre(async () => await p.locator('[data-r=cols] .col').count() === 18, 'bibliothèque'); await p.click('text=La légende'); await attendre(async () => await p.locator('[data-r=titres] .rg').count() >= 39, 'titres'); await voir('3-bibliotheque');
  await p.evaluate(() => { const e = document.querySelector('[data-r=titres]'); e.scrollTop = 1e6; }); await attendre(async () => await p.locator('[data-r=titres] .rg').count() >= 79, 'suite de la liste'); ok('bibliothèque, liste longue chargée par morceaux');
  await p.locator('[data-r=titres] .rg').nth(6).locator('.go').click({ position: { x: 200, y: 20 } }); await attendre(() => { const b = dernier('PUT', '/me/player/play?')[2]; return b.context_uri === 'spotify:playlist:pl0' && b.offset?.position === 7; }, 'bonne place malgré un titre retiré'); ok('lecture à la bonne place malgré un titre indisponible');
  await p.click('[data-a=melCol]'); await attendre(() => dernier('PUT', '/me/player/shuffle?state=true'), 'mélanger'); ok('mélanger');
  await p.click('text=Titres aimés'); await attendre(async () => await p.locator('[data-r=titres] .rg').count() === 40, 'aimés'); await p.locator('[data-r=titres] .go').nth(2).click({ position: { x: 200, y: 20 } }); await attendre(() => dernier('PUT', '/me/player/play?')[2].uris?.[0] === 'spotify:track:t2', 'aimés par liste'); ok('titres aimés');
  await p.keyboard.press('Control+k'); await attendre(async () => await p.locator('.art button').count() === 8, 'artistes'); assert((await texte('.art')).includes('<b>Orbe</b>')); await voir('4-recherche'); await p.keyboard.type('ligne'); await attendre(async () => (await texte('.top')).includes('Néon Sarrasin'), 'meilleur résultat'); await attendre(async () => await p.locator('.res .rg').count() === 9, 'titres trouvés'); await voir('5-resultats');
  await p.click('.top [data-a=col]'); await attendre(async () => await p.locator('[data-r=titres] .col').count() >= 10, 'albums de l’artiste'); await p.locator('[data-r=titres] .col').first().click(); await attendre(async () => await p.locator('[data-r=titres] .rg').count() === 12, 'album'); ok('recherche, artiste, album ; le HTML d’un nom reste du texte');
  await p.keyboard.press('Control+k'); await p.keyboard.type('zzz'); await attendre(async () => (await texte('.vide')).includes('zzz'), 'rien trouvé'); ok('recherche vide');
  panne = [429, { error: {} }, { 'Retry-After': '1' }]; await p.keyboard.press('Escape'); await p.locator('.menu [data-v=ecoute]').click(); const a0 = appels.length; await p.click('.btns [data-a=av]'); await attendre(() => appels.slice(a0).filter(a => a[1] === '/me/player/next').length === 2, 'nouvel essai'); ok('trop de demandes : attend puis réessaie');
  await p.waitForTimeout(700); const j0 = jetons; panne = [401, { error: {} }]; await p.click('.btns [data-a=av]'); await attendre(() => jetons === j0 + 1, 'jeton renouvelé'); await attendre(() => dernier('POST', '/me/player/next')[3] === 'Bearer A' + jetons, 'réessai avec le nouveau jeton'); ok('jeton périmé renouvelé');

  // Soloist prend la main
  const recus = [], wss = new WebSocketServer({ port: 0, host: '127.0.0.1' }); await new Promise(r => wss.on('listening', r)); let w;
  const ent = i => { const t = tr(i); return { uri: t.uri, entity_type: 'track', decorations: { identity: { name: t.name }, playback: { duration_ms: t.duration_ms }, creators: [{ entity: { uri: t.artists[0].uri, entity_type: 'artist', decorations: { identity: { name: t.artists[0].name } } } }], parent: { entity: { uri: t.album.uri, entity_type: 'album', decorations: { identity: { name: t.album.name } } } }, visual_identity: { cover: [{ url: im(i)[0].url, size: 'large' }, { url: im(i)[1].url, size: 'small' }] } } }; };
  const etat = (i, status = 'playing') => ({ type: 'playback_state', status, item: ent(i), context: { uri: 'spotify:playlist:pl0' }, position: { position_ms: 30000, timestamp_ms: Date.now(), speed: status === 'playing' ? 1 : 0 }, volume: 40, is_active: true, options: { shuffle: false, repeat: 'off' } });
  const env = d => w.send(JSON.stringify(d));
  wss.on('connection', x => { w = x; env({ type: 'auth_state', logged_in: true, is_active: true, device_name: 'Sillon' }); x.on('message', m => { const d = JSON.parse(m); recus.push(d); if (d.command === 'get_state') env(etat(4)); if (d.command === 'get_queue') env({ type: 'queue_changed', previous: [], upcoming: [5, 6, 7].map(i => ({ uid: 'u' + i, source: 'context', item: ent(i) })) }); if (d.command === 'pause') env({ type: 'playback_changed', status: 'paused' }); if (d.command === 'play') env({ type: 'playback_changed', status: 'playing' }); if (d.command === 'skip_next') { env({ type: 'track_changed', item: ent(5) }); env({ type: 'position_sync', position: { position_ms: 0, timestamp_ms: Date.now(), speed: 1 } }); } }); });
  Object.assign(local, { etat: 'marche', ws: wss.address().port }); await attendre(async () => (await texte('.app')).includes('Ce PC') && (await texte('.nom h1')) === 'Papier calque', 'lecteur de ce PC'); await attendre(async () => await p.locator('[data-r=suite] .rg').count() === 3, 'file du lecteur'); ok('le lecteur de ce PC prend la main');
  const web = () => appels.filter(a => a[1].startsWith('/me/player')).length, av = web(); await p.click('.btns [data-a=lec]'); await attendre(() => recus.some(d => d.command === 'pause'), 'pause locale'); await p.click('.btns [data-a=lec]'); await p.click('.btns [data-a=av]'); await attendre(async () => (await texte('.nom h1')) === 'Volcan froid', 'suivant local'); await p.click('.btns [data-a=rep]'); await p.click('.btns [data-a=rep]'); await attendre(() => recus.filter(d => d.command.startsWith('set_repeat')).length === 4, 'répéter'); assert.deepEqual(recus.filter(d => d.command.startsWith('set_repeat')).slice(2).map(d => [d.command, d.enabled]), [['set_repeat_context', false], ['set_repeat_track', true]]); await p.locator('.vo').first().fill('70'); await attendre(() => recus.some(d => d.command === 'set_volume' && d.volume === 70), 'volume local');
  assert.equal(await p.evaluate(() => navigator.mediaSession.metadata?.title), 'Volcan froid'); await p.waitForTimeout(1500); assert.equal(web(), av); ok('commandes directes, Windows prévenu, aucune demande de lecture au web');
  env(etat(7)); await attendre(async () => (await texte('.nom h1')).startsWith('Un titre vraiment'), 'titre long'); await voir('6-titre-long');
  await p.click('[data-a=pop]'); await attendre(async () => await p.locator('.pop [data-a=app]').count() === 2, 'appareils'); await voir('7-appareils'); await p.click('.pop >> text=Mon téléphone'); await attendre(() => dernier('PUT', '/me/player')?.[2]?.device_ids?.[0] === 'dtel', 'transfert'); ok('choisir où écouter');
  await p.click('[data-a=mini]'); await p.waitForTimeout(900); const petit = ctx.pages().length; assert.equal(petit, 2); await ctx.pages()[1].waitForLoadState(); assert.equal(await ctx.pages()[1].evaluate(() => getComputedStyle(document.querySelector('.mn')).display), 'grid'); const h = await ctx.pages()[1].content(), z = await ctx.newPage(); await z.setViewportSize({ width: 430, height: 146 }); await z.setContent(h); await z.waitForTimeout(400); await z.screenshot({ path: `${sortie}/8-mini.png` }); await z.close(); ok('lecteur réduit');
  w.close(); wss.close(); Object.assign(local, { etat: 'erreur', ws: 0 }); joueur.i = 2; await attendre(async () => (await texte('.app')).includes('Mon téléphone'), 'retour au web'); ok('lecteur coupé : retour à l’autre appareil');
  await p.setViewportSize({ width: 900, height: 700 }); await voir('9-moyen'); assert.equal(await p.evaluate(() => document.documentElement.scrollWidth), 900);
  await p.evaluate(() => localStorage.setItem('sillon.jeton', JSON.stringify({ access_token: 'x', refresh_token: 'mort', fin: 0 }))); await p.reload(); await attendre(async () => (await texte('.reg')).includes('Pas encore relié'), 'reconnexion demandée'); ok('connexion expirée : retour à l’écran de connexion');
  assert.deepEqual(pb, []); ok('aucune erreur dans la page');
} catch (e) { console.error('ÉCHEC', e.message, pb); process.exitCode = 1; }
await nav.close(); srv.close(); process.exit();
