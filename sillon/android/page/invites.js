// La page des invités, sur leur téléphone. Tout s'écrit avec textContent : rien de ce qui arrive ne peut devenir du code.
(function () {
  var $ = function (s) { return document.querySelector(s); }, td, occupe = false;
  var el = function (n, t, c) { var e = document.createElement(n); if (t) e.textContent = t; if (c) e.className = c; return e; };
  try { $('#qui').value = localStorage.getItem('prenom') || ''; } catch (e) { /* navigation privée */ }
  function dit(t, bon) { var e = $('#dit'); e.textContent = t; e.className = bon ? 'bon' : ''; e.hidden = !t; }
  function demander(quoi, x) {
    var c = window.AbortController ? new AbortController() : null, t = setTimeout(function () { if (c) c.abort(); }, 15000);
    return fetch(quoi, { method: 'POST', headers: { 'X-Sillon': '1', 'Content-Type': 'application/x-www-form-urlencoded' }, body: Object.keys(x || {}).map(function (k) { return k + '=' + encodeURIComponent(x[k]); }).join('&'), signal: c ? c.signal : undefined })
      .then(function (r) { clearTimeout(t); if (!r.ok) throw Error(r.status); return r.json(); })
      .then(function (r) { if (r.ferme) throw Error('ferme'); return r; });
  }
  var panne = function (e) { dit(e.message === 'ferme' ? 'Les demandes sont fermées pour l’instant.' : 'La tablette ne répond pas. Vérifie que tu es bien sur le Wi-Fi de la maison, puis réessaie.'); };
  function ligne(p, fin) {
    var l = el('div', '', 'l'), i, t = el('p');
    if (p.uri) { i = el('a'); i.href = 'https://open.spotify.com/track/' + p.uri.split(':')[2]; i.target = '_blank'; i.rel = 'noreferrer'; i.setAttribute('aria-label', 'Ouvrir ' + p.nom + ' dans Spotify'); var m = el('img', '', 'v'); m.alt = ''; if (/^https:\/\/[\w.-]+\.(scdn\.co|spotifycdn\.com)\//.test(p.img)) m.src = p.img; i.appendChild(m); l.appendChild(i); }
    t.appendChild(el('b', p.nom)); t.appendChild(el('small', p.artistes + (p.explicite ? ' (explicite)' : ''))); l.appendChild(t); l.appendChild(fin); return l;
  }
  var ETATS = { attente: 'En attente', envoi: 'En attente', file: 'Accepté', joue: 'En ce moment', fini: 'Passé', non: 'Pas cette fois' };
  function miens(r) {
    if (!r.miens) return; var b = $('#miens div'); b.textContent = ''; $('#miens').hidden = !r.miens.length;
    r.miens.forEach(function (x) { b.appendChild(ligne(x, el('em', ETATS[x.etat] || '', x.etat === 'file' || x.etat === 'joue' ? 'oui' : ''))); });
  }
  function prenom() { var v = $('#qui').value.trim(); if (!v) { dit('Écris ton prénom d’abord.'); $('#qui').focus(); } else try { localStorage.setItem('prenom', v); } catch (e) { /* navigation privée */ } return v; }
  $('#f').addEventListener('submit', function (e) {
    e.preventDefault(); if (!prenom()) return; var q = $('#q').value.trim(); if (q.length < 2) { $('#q').focus(); return; } if (occupe) return; occupe = true; $('#q').blur(); dit('Recherche…');
    demander('cherche', { q: q }).then(function (r) {
      var b = $('#res'); if (r.souci) return dit(r.souci); b.textContent = ''; dit(r.l.length ? '' : 'Rien trouvé. Essaie avec le nom de l’artiste.');
      r.l.forEach(function (p) {
        var k = el('button', 'Proposer'); k.type = 'button'; k.setAttribute('aria-label', 'Proposer ' + p.nom);
        k.addEventListener('click', function () { var n = prenom(); if (!n) return; k.disabled = true; demander('demande', { q: p.uri, prenom: n }).then(function (r) { if (r.souci) { k.disabled = false; dit(r.souci); } else { k.textContent = 'Proposé'; dit('C’est envoyé : ' + p.nom, true); miens(r); } window.scrollTo(0, 0); }).catch(function (e) { k.disabled = false; panne(e); window.scrollTo(0, 0); }); });
        b.appendChild(ligne(p, k));
      });
    }).catch(panne).then(function () { occupe = false; });
  });
  function suivre() { clearTimeout(td); td = setTimeout(suivre, 12000); if (!document.hidden) demander('suivi').then(miens).catch(function (e) { if (e.message === 'ferme') panne(e); }); }
  document.addEventListener('visibilitychange', function () { if (!document.hidden) suivre(); }); suivre();
})();
