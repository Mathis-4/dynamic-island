// Essai sur tablette simulée : un faux compte et de fausses réponses de Spotify, chargés avant la page. Jamais dans l'appli livrée.
(function () {
  localStorage.setItem('sillon.client', 'a'.repeat(32)); localStorage.setItem('sillon.jeton', JSON.stringify({ access_token: 'essai', refresh_token: 'essai', fin: Date.now() + 9e8, droits: '' }));
  var vrai = window.fetch, titre = function (i) { return { id: 'essai' + i, uri: 'spotify:track:essai' + i, name: 'Titre inventé ' + i, duration_ms: 200000, artists: [{ id: 'a', uri: 'spotify:artist:a', name: 'Artiste inventé' }], album: { id: 'b', uri: 'spotify:album:b', name: 'Album inventé', images: [], total_tracks: 3 } }; };
  window.fetch = function (u, o) {
    u = String(u && u.url || u); if (u.indexOf('https://api.spotify.com/v1') !== 0) return vrai.apply(this, arguments); var c = u.slice(26), d = null;
    if (c.indexOf('/search') === 0) d = { tracks: { items: [titre(1), titre(2)] } }; else if (c === '/me/player/queue') d = { queue: [titre(3)] }; else if (c.indexOf('/me/library') === 0) d = [false]; else if (c.indexOf('/me/player?') !== 0 && !(o && o.method !== 'GET')) d = { items: [], devices: [], total: 0, next: null };
    return Promise.resolve(new Response(d ? JSON.stringify(d) : null, { status: d ? 200 : 204 }));
  };
})();
