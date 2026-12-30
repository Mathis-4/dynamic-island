// Tout ce qui parle à Spotify : connexion, Web API, et Soloist (le lecteur officiel, sur ce PC).
// Rien ne passe par un autre serveur. Les jetons restent dans cette fenêtre (localStorage).
const LS = localStorage, JETON = 'sillon.jeton', CLIENT = 'sillon.client';
const DROITS = 'user-read-playback-state user-modify-playback-state user-read-currently-playing user-library-read user-library-modify user-follow-read playlist-read-private playlist-read-collaborative playlist-modify-private playlist-modify-public user-top-read user-read-recently-played';
export const RETOUR = location.origin + '/retour';
export const NOM = 'Sillon';
const lire = k => { try { return JSON.parse(LS.getItem(k)); } catch { return null; } };
export const client = () => LS.getItem(CLIENT) || '';
export const connecte = () => !!(client() && lire(JETON)?.refresh_token);
// Les comptes reliés avant la 1.5 n'ont pas donné le droit de modifier les playlists.
export const peutRanger = () => /playlist-modify-private/.test(lire(JETON)?.droits || '');
export class Souci extends Error { constructor(m, code) { super(m); this.code = code; } }

/* ---------- Connexion (PKCE : aucun secret à garder) ---------- */
const b64 = o => btoa(String.fromCharCode(...new Uint8Array(o))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const defiDe = async v => b64(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(v))), hasard = n => b64(crypto.getRandomValues(new Uint8Array(n)));
const versSpotify = (id, etat, defi) => { location.href = 'https://accounts.spotify.com/authorize?' + new URLSearchParams({ client_id: id, response_type: 'code', redirect_uri: RETOUR, state: etat, scope: DROITS, code_challenge_method: 'S256', code_challenge: defi }); };
export async function seConnecter(id) {
  id = id.trim();
  if (!/^[0-9a-f]{32}$/i.test(id)) throw new Souci('Le Client ID fait 32 caractères, des chiffres et des lettres de a à f.');
  LS.setItem(CLIENT, id);
  const v = hasard(48), etat = hasard(16);
  sessionStorage.setItem('sillon.pkce', JSON.stringify({ v, etat }));
  await local('attends').catch(() => {}); // le programme patiente pendant la page de Spotify
  versSpotify(id, etat, await defiDe(v));
}
export async function retourConnexion() {
  if (location.pathname !== '/retour') return;
  const q = new URLSearchParams(location.search), p = JSON.parse(sessionStorage.getItem('sillon.pkce') || 'null');
  history.replaceState(null, '', '/'); sessionStorage.removeItem('sillon.pkce');
  const l = JSON.parse(sessionStorage.getItem('sillon.lien') || 'null'); sessionStorage.removeItem('sillon.lien');
  if (q.get('error')) throw new Souci('La connexion a été refusée sur la page de Spotify.');
  if (l && q.get('state') === l.etat) { await chezLui(l, 'relier', { client: client(), c: q.get('code') }); return 'Appareil relié à ton compte'; }
  if (!p || q.get('state') !== p.etat) throw new Souci('La connexion n’a pas abouti. Recommence depuis cette page.');
  await demanderJeton({ grant_type: 'authorization_code', code: q.get('code'), redirect_uri: RETOUR, code_verifier: p.v });
}
/* ---------- Relier la tablette ou la télé ----------
   L'appareil garde son secret et n'en montre que l'empreinte (le « défi »). Le PC demande à Spotify un code pour ce défi et le lui passe :
   lui seul peut le changer en connexion. Aucun jeton ne traverse le réseau de la maison. */
async function chezLui(a, quoi, x = {}) {
  let r; try { r = await fetch(`http://${a.ip}:47822/sillon/${quoi}?${new URLSearchParams({ code: a.code, ...x })}`, { cache: 'no-store', signal: AbortSignal.timeout(6000) }); }
  catch { throw new Souci('Appareil introuvable. Vérifie l’adresse, et que Sillon y est ouvert sur le même Wi-Fi.'); }
  if (r.status === 403) throw new Souci('Ce n’est pas le bon code. Regarde celui qui est affiché maintenant.');
  if (!r.ok) throw new Souci('L’appareil n’a pas répondu comme prévu. Recommence.');
  return r.text();
}
export async function lierAppareil(a) {
  const defi = await chezLui(a, 'defi'), etat = hasard(16); if (!/^[\w-]{43}$/.test(defi)) throw new Souci('L’appareil n’a pas répondu comme prévu. Recommence.');
  sessionStorage.setItem('sillon.lien', JSON.stringify({ ...a, etat })); await local('attends').catch(() => {}); versSpotify(client(), etat, defi);
}
// Côté appareil : le secret, son empreinte, puis l'échange du code reçu.
export async function preparerLien() { const v = hasard(48); return { defi: await defiDe(v), finir: async (id, code) => { if (!/^[0-9a-f]{32}$/i.test(id)) throw new Souci('Le PC n’a pas envoyé le bon identifiant.'); LS.setItem(CLIENT, id); await demanderJeton({ grant_type: 'authorization_code', code, redirect_uri: RETOUR, code_verifier: v }); } }; }
export const oublier = () => LS.removeItem(JETON);
async function demanderJeton(champs) {
  // Sans limite de temps, une demande perdue garderait le verrou du jeton, et plus rien ne passerait.
  let r; try { r = await fetch('https://accounts.spotify.com/api/token', { method: 'POST', body: new URLSearchParams({ client_id: client(), ...champs }), signal: AbortSignal.timeout(15000) }); } catch { throw new Souci('Pas de connexion à Spotify.', 'reseau'); }
  const j = await r.json().catch(() => ({}));
  if (!r.ok) {
    if (j.error === 'invalid_grant') { oublier(); throw new Souci('La connexion à Spotify a expiré. Reconnecte-toi.', 'connexion'); }
    if (j.error === 'invalid_client') throw new Souci('Spotify ne reconnaît pas ce Client ID. Vérifie-le dans les réglages.', 'connexion');
    throw new Souci('Spotify ne répond pas à la connexion pour l’instant.');
  }
  const avant = lire(JETON) || {};
  LS.setItem(JETON, JSON.stringify({ access_token: j.access_token, refresh_token: j.refresh_token || avant.refresh_token, fin: Date.now() + (j.expires_in - 90) * 1000, droits: j.scope ?? avant.droits }));
  return j.access_token;
}
// Verrou : deux fenêtres ouvertes ne doivent pas renouveler en même temps (l'ancien jeton cesse de marcher).
const jeton = perime => navigator.locks.request('sillon.jeton', async () => {
  const j = lire(JETON);
  if (!j) throw new Souci('Connecte-toi à Spotify dans les réglages.', 'connexion');
  if (j.fin > Date.now() && j.access_token !== perime) return j.access_token;
  return demanderJeton({ grant_type: 'refresh_token', refresh_token: j.refresh_token });
});

/* ---------- Web API ---------- */
const dodo = ms => new Promise(r => setTimeout(r, ms));
let quota = 0;
export async function api(methode, chemin, corps, essai = 0, perime) {
  if (quota > Date.now()) throw new Souci('Spotify a atteint la limite de demandes. Réessaie dans quelques minutes.', 'quota');
  const j = await jeton(perime);
  let r;
  try { r = await fetch('https://api.spotify.com/v1' + chemin, { method: methode, headers: { Authorization: 'Bearer ' + j, ...(corps ? { 'Content-Type': 'application/json' } : {}) }, body: corps ? JSON.stringify(corps) : undefined, signal: AbortSignal.timeout(15000) }); }
  catch { throw new Souci('Pas de connexion à Spotify.', 'reseau'); }
  if (r.status === 401 && !essai) return api(methode, chemin, corps, 1, j);
  const t = await r.text(); let d = null; try { d = JSON.parse(t); } catch { /* réponse vide */ }
  if (r.ok) return d;
  const raison = d?.reason || d?.error?.reason;
  if (r.status === 429) {
    if (raison === 'QUOTA_EXCEEDED') { quota = Date.now() + 10 * 60e3; throw new Souci('Spotify a atteint la limite de demandes. Réessaie dans quelques minutes.', 'quota'); }
    const s = +r.headers.get('Retry-After') || 2;
    if (essai < 3 && s <= 10) { await dodo(s * 1000); return api(methode, chemin, corps, essai + 1); }
    quota = Date.now() + s * 1000;
    throw new Souci('Spotify demande de ralentir. Réessaie dans un instant.', 'quota');
  }
  if (r.status === 401) { oublier(); throw new Souci('Reconnecte-toi à Spotify dans les réglages.', 'connexion'); }
  if (r.status === 403) throw new Souci(raison === 'PREMIUM_REQUIRED' ? 'Spotify réserve cette commande à Premium.' : 'Spotify refuse cette commande pour l’instant.', 403);
  if (r.status === 404) throw new Souci(raison === 'NO_ACTIVE_DEVICE' ? 'Aucun appareil ne joue. Choisis où écouter.' : 'Spotify ne trouve pas cet élément.', 404);
  throw new Souci('Spotify a répondu par une erreur (' + r.status + ').', r.status);
}

/* ---------- Mise en forme commune ---------- */
const plusGrande = l => [...(l || [])].sort((a, b) => (b.width || 0) - (a.width || 0))[0]?.url || '';
const petite = l => { const t = [...(l || [])].sort((a, b) => (a.width || 9e3) - (b.width || 9e3)); return (t.find(i => i.width >= 100) || t[0])?.url || ''; };
export const piste = (t, alb) => t && {
  uri: t.uri, nom: t.name || '', duree: t.duration_ms || 0, jouable: t.is_playable !== false && !t.is_local,
  artistes: t.artists ? t.artists.map(a => a.name).join(', ') : t.show?.name || '', qui: (t.artists || []).map(a => ({ id: a.id, uri: a.uri, name: a.name })),
  album: (t.album || t.show || alb)?.name || '', albumTotal: (t.album || alb)?.total_tracks || 0, albumUri: (t.album || alb)?.uri || '',
  img: plusGrande((t.album || alb)?.images || t.images || t.show?.images), vig: petite((t.album || alb)?.images || t.images || t.show?.images)
};
export const vignettes = { plusGrande, petite };
const imgSolo = l => {
  const rang = c => /xl|xxl|extra/i.test(c.size) ? 4 : /large/i.test(c.size) ? 3 : /default|medium/i.test(c.size) ? 2 : 1;
  const url = c => c ? c.url.replace(/^spotify:image:/, 'https://i.scdn.co/image/') : '', t = [...(l || [])].sort((a, b) => rang(b) - rang(a));
  return [url(t[0]), url(t.find(c => rang(c) <= 2) || t[0])];
};
const pisteSolo = e => {
  if (!e?.uri) return null;
  const d = e.decorations || {}, p = d.parent?.entity, [img, vig] = imgSolo(d.visual_identity?.cover || p?.decorations?.visual_identity?.cover);
  return { uri: e.uri, nom: d.identity?.name || '', duree: d.playback?.duration_ms || 0, jouable: true, artistes: (d.creators || []).map(c => c.entity?.decorations?.identity?.name).filter(Boolean).join(', ') || p?.decorations?.identity?.name || '', album: p?.decorations?.identity?.name || '', albumUri: p?.entity_type === 'album' ? p.uri : '', img, vig,
    qui: (d.creators || []).map(c => ({ uri: c.entity?.uri, id: /^spotify:artist:(\w+)$/.exec(c.entity?.uri)?.[1], name: c.entity?.decorations?.identity?.name })) };
};

/* ---------- Lecture : Soloist quand il joue, sinon l'appareil en cours ---------- */
export const E = { piste: null, joue: false, pos: 0, t: performance.now(), vol: 50, alea: false, rep: 'off', app: null, file: [], ctx: '', local: { etat: 'inconnu' }, solo: false, soloActif: false, soloLogue: false, volSu: false, fixe: false, panne: '', sens: 1 };
let avertir = () => {}, dire = () => {}, perdu = () => {};
export const surChangement = (f, g, h) => { avertir = f; dire = g; perdu = h; };
export const position = () => Math.min(E.piste?.duree || 0, E.pos + (E.joue ? performance.now() - E.t : 0));
// Paroles : une enceinte, surtout un groupe, joue après l'instant annoncé par Spotify. Le retard se règle à l'oreille, une fois par appareil.
export const cale = { tout: () => lire('sillon.cale') || {}, garder: x => LS.setItem('sillon.cale', JSON.stringify(x)), lire: () => cale.tout()[E.app?.nom] ?? (E.soloActif || !E.app ? 0 : 250), pas: d => { if (E.app) cale.garder({ ...cale.tout(), [E.app.nom]: Math.max(-3000, Math.min(10000, cale.lire() + d)) }); } };
export const instant = () => (position() - cale.lire()) / 1000;
const caler = (ms, joue = E.joue) => { E.pos = Math.max(0, ms); E.t = performance.now(); E.joue = joue; };

// Soloist annonce souvent un titre avec la durée d'un autre (vu le 25/12/2026) : l'avancement et les paroles étaient faux.
// La bonne vient donc de la fiche du titre, demandée une seule fois.
const fiches = new Map();
function poserPiste(item) {
  const p = pisteSolo(item); if (!p) return;
  E.piste = p; const id = /^spotify:track:(\w+)$/.exec(p.uri)?.[1], f = fiches.get(p.uri); if (!id) return;
  if (f && f !== 'attend') return void Object.assign(p, f);
  p.attend = true; if (f) return; if (fiches.size > 500) fiches.clear(); fiches.set(p.uri, 'attend');
  api('GET', '/tracks/' + id).then(t => { fiches.set(p.uri, { duree: t.duration_ms, qui: piste(t).qui }); }, () => { fiches.delete(p.uri); }).then(() => { if (E.piste?.uri === p.uri) { Object.assign(E.piste, fiches.get(p.uri), { attend: false }); avertir(); } });
}
let ws, minuteur;
const envoi = (command, x) => { if (ws?.readyState !== 1) throw new Souci('Le lecteur de ce PC ne répond pas.'); ws.send(JSON.stringify({ type: 'command', command, ...x })); };
function ouvrirSolo(port) {
  if (ws && ws.readyState < 2) return;
  const w = ws = new WebSocket('ws://127.0.0.1:' + port);
  w.onopen = () => { E.solo = true; avertir(); };
  w.onclose = () => { if (ws !== w) return; ws = null; const a = E.soloActif; E.solo = E.soloActif = E.soloLogue = false; if (a) caler(position(), false); avertir(); releve(500); };
  w.onmessage = m => { let d; try { d = JSON.parse(m.data); } catch { return; } recu(d); };
}
function actif(oui) {
  if (oui === undefined || oui === E.soloActif) return;
  E.soloActif = oui; if (oui) E.fixe = false;
  if (oui) { clearTimeout(minuteur); E.app = { nom: NOM, local: true }; envoi('get_state'); envoi('get_queue', { limit: 40 }); } else { E.app = null; releve(600); }
}
function recu(d) {
  if (d.type === 'auth_state') { E.soloLogue = d.logged_in; actif(!!d.is_active); }
  if (d.type === 'device_changed') actif(!!d.is_active);
  if (d.type === 'playback_state') actif(d.is_active);
  if (d.type === 'error') return dire(Date.now() - djDemande < 8000 ? 'Le lecteur de ce PC n’a pas réussi à lancer Maia.' : 'Le lecteur de ce PC a refusé la commande.');
  if (!E.soloActif) return avertir();
  const pos = p => { if (p) { const v = p.speed ?? 0; caler(p.position_ms + (v ? Math.max(0, Date.now() - p.timestamp_ms) * v : 0), v > 0 || E.joue); } };
  const options = o => { if (o) { E.alea = !!o.shuffle; E.rep = o.repeat || 'off'; } };
  switch (d.type) {
    case 'playback_state': poserPiste(d.item); E.ctx = d.context?.uri || ''; pos(d.position); caler(E.pos, d.status === 'playing'); if (d.volume != null) { E.vol = Math.round(d.volume); E.volSu = true; } options(d.options); break;
    case 'track_changed': poserPiste(d.item); if (d.position) pos(d.position); else caler(0); break;
    case 'context_changed': E.ctx = d.context?.uri || ''; break;
    case 'playback_changed': caler(position(), d.status === 'playing'); break;
    case 'position_sync': pos(d.position); break;
    case 'volume_changed': E.vol = Math.round(d.volume); E.volSu = true; break;
    case 'options_changed': options(d.options); break;
    case 'queue_changed': E.file = (d.upcoming || []).map(q => ({ ...pisteSolo(q.item), source: q.source })).filter(q => q.uri); break;
  }
  avertir();
}

// Certains appareils jouent en annonçant un volume de 0 (vu par Mathis le 27/12/2026 sur la télé et la tablette). Un 0 n'est cru que
// d'un appareil qui a déjà annoncé autre chose ; sinon on montre le dernier volume envoyé d'ici, ou qu'on ne le connaît pas.
const parlants = new Set(), envoyes = new Map(), cherches = new Set(), refus = new Set();
let regle = 0;
function lireVolume(a) {
  // Juste après un réglage d'ici, Spotify répond encore l'ancien volume : il ferait revenir le curseur en arrière.
  if (!a) return; const id = a.id || a.name, v = a.volume_percent; E.fixe = a.supports_volume === false || refus.has(id); if (Date.now() - regle < 2500) return;
  if (v > 0) { parlants.add(id); E.vol = v; E.volSu = true; return; }
  if (v === 0 && parlants.has(id)) { E.vol = 0; E.volSu = true; return; }
  if (envoyes.has(id)) { E.vol = envoyes.get(id); E.volSu = true; } else E.volSu = false;
  // La liste des appareils donne parfois le volume que l'état de lecture n'a pas : demandée une fois par appareil.
  if (cherches.has(id)) return; cherches.add(id);
  api('GET', '/me/player/devices').then(d => { const x = d?.devices?.find(q => (q.id || q.name) === id); if (x?.volume_percent > 0 && !envoyes.has(id) && !E.soloActif && (E.app?.id || E.app?.nom) === id) { E.vol = x.volume_percent; E.volSu = true; envoyes.set(id, E.vol); avertir(); } }, () => {});
}

// Sans Soloist : on relit l'état de temps en temps, le moins possible (la limite de demandes n'est pas publiée).
let derniere = '', vides = 0;
// En voiture, le titre suivant s'affiche dès l'appui, sans attendre Spotify : la file dit lequel. Les ordres partent un par un, dans l'ordre des appuis,
// et une réponse qui parle encore d'un titre déjà passé est ignorée. Si Spotify joue finalement autre chose, c'est lui qui a raison.
let coups = 0, partis = 0, chaine = Promise.resolve(), attendu = null; const passes = [];
export const dAvant = () => passes.at(-1);
function devancer(sens) {
  coups++; E.sens = sens; const de = E.piste, p = sens > 0 ? E.file.shift() : passes.pop(); if (!de || !p) { attendu = null; return; }
  if (sens > 0) { passes.push(de); if (passes.length > 30) passes.shift(); } else E.file.unshift(de);
  attendu ||= { vieux: new Set() }; attendu.doigt = true; attendu.vieux.add(de.uri); attendu.vieux.delete(p.uri); attendu.uri = p.uri; attendu.t = Date.now(); E.piste = p; caler(0, true); avertir();
}
function sauterVers(sens) {
  devancer(sens); partis++; clearTimeout(minuteur);
  const r = chaine.then(() => api('POST', sens > 0 ? '/me/player/next' : '/me/player/previous')); chaine = r.catch(() => { attendu = null; });
  return r.finally(() => { if (--partis) return; if (attendu) attendu.t = Date.now(); releve(700); });
}
export function releve(dans = 0) { clearTimeout(minuteur); minuteur = setTimeout(relever, dans); }
// Boutons du volant : ils commandent Spotify sans passer par Sillon. L'appli Spotify du téléphone annonce alors elle-même le titre (« Device Broadcast Status »,
// à activer dans ses réglages), et l'affichage suit aussitôt. Une annonce ne sert qu'à l'affichage ; Spotify est relu juste après.
let annonces = 0, tj;
export async function annonce(uri) {
  if (partis || E.soloActif || !connecte()) return; const id = /^spotify:track:(\w+)$/.exec(uri)?.[1]; if (!id) return releve(300);
  if (E.piste?.uri === uri || attendu?.doigt && attendu.vieux.has(uri) && Date.now() - attendu.t < 2500) return; // déjà affiché, ou un titre traversé par des appuis à l'écran
  const a = ++annonces, k = E.file.findIndex(p => p.uri === uri), arriere = k !== 0 && passes.at(-1)?.uri === uri; let p;
  if (arriere) { p = passes.pop(); if (E.piste) E.file.unshift(E.piste); } else if (k >= 0) { p = E.file[k]; E.file.splice(0, k + 1); }
  else { const c0 = coups; try { p = piste(await api('GET', '/tracks/' + id)); } catch { return releve(200); } if (a !== annonces || c0 !== coups || !p?.uri) return; p.uri = uri; }
  coups++; const de = E.piste; E.sens = arriere ? -1 : 1; if (de && !arriere) { passes.push(de); if (passes.length > 30) passes.shift(); }
  const vieux = attendu?.vieux || new Set(); if (de) vieux.add(de.uri); vieux.delete(uri); attendu = { vieux, uri, t: Date.now() }; E.piste = p; caler(0, true); avertir(); releve(1200);
}
// Une pause annoncée attend un instant : Spotify en annonce une très brève entre deux titres.
export function annonceEtat(uri, joue, pos) {
  if (partis || E.soloActif || !E.piste || uri && uri !== E.piste.uri) return; clearTimeout(tj); const f = () => { coups++; caler(pos, joue); avertir(); releve(1500); }; if (joue) f(); else tj = setTimeout(f, 350);
}
async function relever() {
  if (E.soloActif || !connecte()) return;
  let suite = 20e3; const c0 = coups;
  try {
    let d = await api('GET', '/me/player?additional_types=track,episode');
    // Spotify répond parfois « rien » alors qu'un titre joue : l'autre question est posée les premières fois.
    if (!d?.item && vides < 4 && !E.soloActif) { const c = await api('GET', '/me/player/currently-playing?additional_types=track,episode').catch(() => null); if (c?.item && c.is_playing) d = c; }
    E.panne = '';
    if (E.soloActif || partis) return; // des ordres partent encore : le dernier relira
    if (c0 !== coups) return releve(700);
    if (attendu && d?.item && d.item.uri !== attendu.uri && attendu.vieux.has(d.item.uri) && Date.now() - attendu.t < 4000) return releve(700);
    attendu = null;
    if (d?.item) {
      vides = 0;
      if (prefere && E.piste && E.piste.uri !== d.item.uri && E.piste.nom !== d.item.name) { E.sens = passes.at(-1)?.uri === d.item.uri ? -1 : 1; if (E.sens < 0) passes.pop(); else { passes.push(E.piste); if (passes.length > 30) passes.shift(); } }
      E.piste = piste(d.item); caler(d.progress_ms || 0, d.is_playing); lireVolume(d.device); E.alea = !!d.shuffle_state; E.rep = d.repeat_state || 'off'; E.ctx = d.context?.uri || '';
      E.app = d.device && { id: d.device.id, nom: d.device.name, type: d.device.type, local: d.device.name === NOM };
      // La file est aussi relue de temps en temps : un titre a pu être ajouté depuis un autre appareil.
      if (derniere !== E.piste.uri || !prefere && !document.hidden && Date.now() - fileLue > 15e3) { derniere = E.piste.uri; lireFile(); }
      suite = !E.joue ? 20e3 : Math.min(document.hidden ? 30e3 : prefere ? 10e3 : 8e3, E.piste.duree - E.pos + 700);
    } else { caler(position(), false); E.app = null; if (vides++ < 12) suite = 5e3; }
    avertir();
  } catch (e) { suite = e.code === 'quota' ? Math.max(5e3, quota - Date.now() + 500) : E.piste ? 30e3 : 8e3; E.panne = e instanceof Souci ? e.message : 'Spotify ne répond pas.'; avertir(); if (e.code === 'connexion') perdu(e); }
  releve(Math.max(1000, suite));
}
let fileLue = 0;
async function lireFile() { fileLue = Date.now(); const c0 = coups; try { const d = await api('GET', '/me/player/queue'); if (c0 !== coups) { derniere = ''; return; } if (!E.soloActif) { E.file = (d?.queue || []).map(t => piste(t)); avertir(); } } catch { /* la file reste celle d'avant */ } }
document.addEventListener('visibilitychange', () => { if (!document.hidden && !E.soloActif) { vides = 0; releve(200); } });

/* ---------- Le petit programme sur ce PC ---------- */
export const local = async (ordre, x) => { const r = await fetch('/local' + (ordre ? '/' + ordre : ''), { method: ordre ? 'POST' : 'GET', headers: { 'X-Sillon': '1', 'X-Joue': E.soloActif && E.joue ? '1' : '0' }, cache: 'no-store', ...x }); if (!r.ok) throw new Souci('Le programme Sillon ne répond pas.'); return r.json(); };
export async function veiller() {
  try { const l = await local(), a = E.local.etat; E.local = l; if (l.ws) ouvrirSolo(l.ws); if (a !== l.etat) avertir(); } catch { if (E.local.etat !== 'coupe') { E.local = { etat: 'coupe' }; avertir(); } }
  setTimeout(veiller, E.solo ? 10e3 : 3e3);
}
addEventListener('pagehide', () => { local('fin', { keepalive: true }).catch(() => {}); });

/* ---------- Commandes ---------- */
export const appareils = async () => ((await api('GET', '/me/player/devices'))?.devices || []).filter(a => !a.is_restricted).map(a => ({ id: a.id, nom: a.name, type: a.type, actif: a.is_active, local: a.name === NOM }));
// En voiture, le son sort toujours du téléphone, jamais de la dernière enceinte utilisée. « f » le reconnaît dans une liste d'appareils.
let envois = 0; // un choix plus récent (autre enceinte, pause, nouveau titre) arrête les relances du précédent
let prefere = null; export const preferer = f => { prefere = f; };
async function cible() {
  if (prefere) { const a = E.app?.id && prefere([E.app]) || prefere(await appareils()); if (!a) throw new Souci('Spotify n’est pas ouvert sur ce téléphone.', 'absent'); return a.id; }
  if (E.app?.id && !E.soloActif) return E.app.id;
  const l = await appareils(), a = E.soloActif ? l.find(x => x.local) : l.find(x => x.actif) || l.find(x => x.local) || l[0];
  if (!a) throw new Souci('Aucun lecteur trouvé. Ouvre Spotify quelque part, ou installe le lecteur de ce PC dans les réglages.');
  return a.id;
}
const web = async (m, c, b) => { const r = await api(m, '/me/player' + c, b); if (!E.soloActif) releve(500); return r; };
export const lecture = async () => {
  envois++;
  const j = !E.joue;
  if (E.soloActif) { envoi(j ? 'play' : 'pause'); caler(position(), j); return avertir(); }
  if (j && (prefere || !E.app)) return web('PUT', '/play?device_id=' + encodeURIComponent(await cible()));
  await web('PUT', j ? '/play' : '/pause'); caler(position(), j); avertir();
};
export const suivant = () => E.soloActif ? envoi('skip_next') : prefere ? sauterVers(1) : web('POST', '/next');
export const precedent = () => position() > 3000 ? aller(0) : E.soloActif ? envoi('skip_prev') : prefere ? sauterVers(-1) : web('POST', '/previous');
export const aller = async ms => { ms = Math.round(ms); caler(ms); avertir(); return E.soloActif ? envoi('seek', { position_ms: ms }) : web('PUT', '/seek?position_ms=' + ms); };
// Un cran de plus ou de moins. Volume inconnu : on part d'un niveau modéré.
export const cran = d => volume(E.volSu ? E.vol + d : d > 0 ? 25 : 15);
let tv; export const volume = v => { const id = E.app?.id || E.app?.nom; regle = Date.now(); E.vol = Math.max(0, Math.min(100, Math.round(v))); E.volSu = true; if (!E.soloActif && id) envoyes.set(id, E.vol); clearTimeout(tv); tv = setTimeout(() => Promise.resolve().then(() => E.soloActif ? envoi('set_volume', { volume: E.vol }) : web('PUT', '/volume?volume_percent=' + E.vol)).catch(e => { if (e.code === 403 && !E.soloActif) { dire('Cet appareil ne laisse pas Spotify régler son volume.'); refus.add(id); envoyes.delete(id); regle = 0; releve(300); } else dire(e.message); }), 160); };
export const aleatoire = async () => { E.alea = !E.alea; avertir(); return E.soloActif ? envoi('set_shuffle', { enabled: E.alea }) : web('PUT', '/shuffle?state=' + E.alea); };
export const repeter = async () => {
  E.rep = { off: 'context', context: 'track', track: 'off' }[E.rep]; avertir();
  if (!E.soloActif) return web('PUT', '/repeat?state=' + E.rep);
  if (E.rep === 'track') { envoi('set_repeat_context', { enabled: false }); envoi('set_repeat_track', { enabled: true }); }
  else { envoi('set_repeat_track', { enabled: false }); envoi('set_repeat_context', { enabled: E.rep === 'context' }); }
};
export const ajouter = async p => { if (E.soloActif) envoi('add_to_queue', { uri: p.uri }); else { await web('POST', '/queue?uri=' + encodeURIComponent(p.uri)); setTimeout(lireFile, 700); } };
export const ajouterTout = async l => { for (const p of l) if (E.soloActif) { envoi('add_to_queue', { uri: p.uri }); await dodo(60); } else await api('POST', '/me/player/queue?uri=' + encodeURIComponent(p.uri)); if (!E.soloActif) setTimeout(lireFile, 700); };
// Mix : le titre seul, sans liste. Quand il finit, c'est Spotify qui enchaîne avec sa propre sélection.
export const mixer = uri => {
  if (!E.solo || !E.soloLogue) throw new Souci('Le mix a besoin du lecteur de ce PC. Installe-le dans les réglages.');
  const ici = E.soloActif && E.piste?.uri === uri ? position() : 0; if (!E.soloActif) envoi('activate');
  if (E.rep !== 'off') { envoi('set_repeat_track', { enabled: false }); envoi('set_repeat_context', { enabled: false }); }
  envoi('play', { uri }); if (ici > 3000) setTimeout(() => { if (E.soloActif && E.piste?.uri === uri) aller(ici); }, 400);
};
// quoi : { context_uri, offset } ou { uris }
export const jouer = async (quoi, melange) => {
  envois++;
  let id;
  try { id = await cible(); } catch (e) {
    if (!E.solo || !E.soloLogue || e.code) throw e;
    envoi('activate'); envoi('play', { uri: quoi.context_uri || quoi.uris[0] }); return;
  }
  if (melange !== undefined && melange !== E.alea) { await api('PUT', '/me/player/shuffle?state=' + melange + '&device_id=' + encodeURIComponent(id)).catch(() => {}); E.alea = melange; }
  await web('PUT', '/play?device_id=' + encodeURIComponent(id), quoi);
};
// DJ Maia : le DJ de Spotify est une « playlist » sans liste, que seul le lecteur officiel sait jouer.
export const DJ = 'spotify:playlist:37i9dQZF1EYkqdzj48dyYq';
export const lancerDJ = () => {
  if (!E.solo || !E.soloLogue) throw new Souci('Maia a besoin du lecteur de ce PC. Installe-le dans les réglages.', 'dj');
  if (!E.soloActif) envoi('activate');
  envoi('play', { uri: DJ }); djDemande = Date.now();
};
let djDemande = 0;
export const sauter = async n => {
  const p = E.file[n];
  if (n && E.ctx && !E.alea && p.source !== 'queue' && p.source !== 'autoplay') { try { return await jouer({ context_uri: E.ctx, offset: { uri: p.uri } }); } catch (e) { if (e.code !== 404 && e.code !== 400 && e.code !== 403) throw e; } }
  for (let i = 0; i <= Math.min(n, 20); i++) { await suivant(); if (i < n) await dodo(180); }
};
// Changer d'enceinte. Spotify répond « d'accord » même quand une enceinte Alexa, surtout un groupe, ne prend pas la musique ou la lâche aussitôt (vu par
// Mathis le 30/12/2026). On relit donc où ça joue. Si rien n'a bougé, on lance le titre directement sur l'enceinte, au même endroit, avec sa liste ou
// son album : les Echo ignorent un titre envoyé seul. Si elle ne répond toujours pas, on le dit.
export const transferer = async (id, nom) => {
  const moi = ++envois, p = E.piste, depuis = Date.now(), pos = position(), joue = E.joue, avant = E.app?.nom, liste = /^spotify:(playlist|album):/.test(E.ctx) && E.ctx !== DJ ? E.ctx : p?.albumUri;
  let code = 'sans erreur'; const tenter = async f => { try { await f(); } catch (e) { if (typeof e.code !== 'number') throw e; code = e.code; if (!nom || !joue) throw e; } };
  regle = 0; await tenter(() => api('PUT', '/me/player', { device_ids: [id], play: joue })); releve(900);
  if (!nom || !joue || !p) return;
  // Vu chez Mathis : l'enceinte se connecte quelques secondes, puis lâche. Elle n'est crue que si elle tient trois lectures de suite, soit six secondes.
  const tient = async () => {
    for (let i = 0, bon = 0; i < 5; i++) {
      await dodo(i ? 2500 : 1500); if (moi !== envois) return true;
      const d = await api('GET', '/me/player').catch(() => null), a = d?.device;
      bon = a && d.is_playing && (a.id === id || a.name === nom || (avant && a.name !== avant && a.name !== NOM)) ? bon + 1 : 0;
      if (bon === 3) return true;
      if (!bon && i > 1) return false;
    }
  };
  if (await tient()) return releve(100);
  dire(`« ${nom} » tarde à répondre, je réessaie…`);
  await tenter(() => api('PUT', '/me/player/play?device_id=' + encodeURIComponent(id), { ...(liste ? { context_uri: liste, offset: { uri: p.uri } } : { uris: [p.uri] }), position_ms: Math.round(Math.min(pos + Date.now() - depuis, Math.max(0, p.duree - 1000))) }));
  if (await tient()) return releve(100);
  releve(100); throw new Souci(`« ${nom} » n’a pas gardé la musique (réponse de Spotify : ${code}). Dis « Alexa, mets Spotify sur ${nom} », puis rechoisis l’enceinte ici.`);
};
