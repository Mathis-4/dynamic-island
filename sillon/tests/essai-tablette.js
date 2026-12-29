// Essai sur tablette simulée : un faux compte et de fausses réponses de Spotify, chargés avant la page. Jamais dans l'appli livrée.
(function () {
  localStorage.setItem('sillon.client', 'a'.repeat(32)); localStorage.setItem('sillon.jeton', JSON.stringify({ access_token: 'essai', refresh_token: 'essai', fin: Date.now() + 9e8, droits: '' }));
  // Sonde de la lumière : dernières valeurs dessinées, écrites dans le journal de l'appareil simulé.
  var ctx = HTMLCanvasElement.prototype.getContext, der = {}, nb = 0, g = null;
  HTMLCanvasElement.prototype.getContext = function (t) {
    var c = ctx.apply(this, arguments); if (t !== 'webgl' || !c || c === g) return c; g = c; var noms = new Map(), loc = c.getUniformLocation, u1 = c.uniform1f, dr = c.drawArrays;
    c.getUniformLocation = function (p, n) { var l = loc.call(c, p, n); noms.set(l, n); return l; }; c.uniform1f = function (l, v) { der[noms.get(l)] = +(+v).toFixed(3); u1.call(c, l, v); };
    c.drawArrays = function (a, b, n) { dr.call(c, a, b, n); if (nb++ % 20 === 0) { var x = new Uint8Array(4); c.readPixels(20, 20, 1, 1, c.RGBA, c.UNSIGNED_BYTE, x); der.pixel = Array.from(x).join(); } }; return c;
  };
  setInterval(function () { var e = document.querySelector('#gl'); console.log('SONDE ' + document.querySelectorAll('.plate').length + ' ' + JSON.stringify([nb, der, innerHeight, document.hidden, e && [e.hidden, e.width, e.height], g && [g.isContextLost(), g.getError()]])); }, 3000);
  // Le titre de l'écran voiture n'est pas lisible de l'extérieur (le bouton a son propre nom) : il est écrit dans le journal quand il change.
  var lu = ''; setInterval(function () { var e = document.querySelector('#titre'); if (e && e.textContent !== lu) { lu = e.textContent; console.log('TITRE ' + lu); } }, 200);
  var vrai = window.fetch, titre = function (i) { return { id: 'essai' + i, uri: 'spotify:track:essai' + i, name: 'Titre inventé ' + i, duration_ms: 200000, artists: [{ id: 'a', uri: 'spotify:artist:a', name: 'Artiste inventé' }], album: { id: 'b', uri: 'spotify:album:b', name: 'Album inventé', images: [], total_tracks: 3 } }; };
  window.fetch = function (u, o) {
    u = String(u && u.url || u); if (u.indexOf('https://api.spotify.com/v1') !== 0) return vrai.apply(this, arguments); var c = u.slice(26), d = null;
    if (c.indexOf('/search') === 0) d = { tracks: { items: [titre(1), titre(2)] } }; else if (c === '/me/player/queue') d = { queue: [titre(3)] }; else if (c.indexOf('/tracks/essai') === 0) d = titre(+c.slice(13)); else if (c.indexOf('/me/library') === 0) d = [false]; else if (c.indexOf('/me/player?') !== 0 && !(o && o.method !== 'GET')) d = { items: [], devices: [], total: 0, next: null };
    return Promise.resolve(new Response(d ? JSON.stringify(d) : null, { status: d ? 200 : 204 }));
  };
})();
