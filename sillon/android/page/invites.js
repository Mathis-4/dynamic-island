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
    if (r.chant !== undefined) chanter(r.chant); if (!r.miens) return; var b = $('#miens div'); b.textContent = ''; $('#miens').hidden = !r.miens.length;
    r.miens.forEach(function (x) { b.appendChild(ligne(x, el('em', ETATS[x.etat] || '', x.etat === 'file' || x.etat === 'joue' ? 'oui' : ''))); });
  }
  function prenom() { var v = $('#qui').value.trim(); if (!v) { dit('Écris ton prénom d’abord.'); $('#qui').focus(); } else try { localStorage.setItem('prenom', v); } catch (e) { /* navigation privée */ } return v; }
  // Karaoké : le micro n'est donné qu'à une page sécurisée. Le téléphone y part avec le titre et ses paroles, puis revient ici avec sa note.
  var kar = $('#kar'), kb = kar.querySelector('button'), dep = false;
  // Deux choses à faire ici, à ne pas confondre : on choisit en arrivant, puis on passe de l'une à l'autre en haut. Karaoké coupé : seulement la première.
  var possible = false, vue = '', choisi = false;
  function aller(v) {
    vue = v; document.body.setAttribute('data-v', v); $('h1').textContent = v === 'chanter' ? 'Chante' : v === 'proposer' ? 'Propose un titre' : 'Que veux-tu faire ?'; $('#choix').hidden = v !== 'choix'; $('nav').hidden = v === 'choix' || !possible; $('#f').hidden = v === 'choix';
    [].forEach.call(document.querySelectorAll('nav button'), function (b) { b.setAttribute('aria-pressed', String(b.getAttribute('data-v') === v)); });
  }
  [].forEach.call(document.querySelectorAll('#choix button, nav button'), function (b) { b.addEventListener('click', function () { choisi = true; dit(''); aller(b.getAttribute('data-v')); window.scrollTo(0, 0); }); });
  // Qui écrit déjà n'est pas ramené au choix de départ.
  $('#f').addEventListener('input', function () { choisi = true; });
  function chanter(c) {
    if (possible !== !!c || !vue) { possible = !!c; aller(!c ? 'proposer' : choisi ? vue : 'choix'); }
    var non = $('#pas'); non.hidden = !(c && c.non); if (c && c.non) non.textContent = c.non; c = c && !c.non ? c : null;
    kar.hidden = !c; if (!c) return; kar.querySelector('b').textContent = c.nom; kar.querySelector('small').textContent = c.artistes; if (!dep) { kb.disabled = false; kb.textContent = 'Chanter ce titre'; } }
  kb.addEventListener('click', function () {
    var n = prenom(); if (!n) { window.scrollTo(0, $('#qui').offsetTop); return; } dep = kb.disabled = true; kb.textContent = 'Un instant…';
    // L'aller (réveil du Wi-Fi, passage par la tablette) est bien plus long que le retour : couper le trajet en deux mettait les paroles en avance.
    demander('chante', { prenom: n }).then(function (r) {
      if (r.souci) throw Error('souci:' + r.souci); var t = Date.now(), d = { v: 2, n: r.n, t: r.t, a: r.a, d: r.d, s: r.s, l: r.l, z: Math.round(t - r.i * 1000), r: location.origin + location.pathname };
      location.replace(r.page + '#' + btoa(unescape(encodeURIComponent(JSON.stringify(d)))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, ''));
    }).catch(function (e) { dep = kb.disabled = false; kb.textContent = 'Chanter ce titre'; if (/^souci:/.test(e.message)) dit(e.message.slice(6)); else panne(e); });
  });
  function rendre() {
    var h = /^#note=(\d{1,9}(?:\.\d{1,3}){4}(?:\.\d{1,4})?|\d{1,9}\.x(?:\.\d{1,4})?)$/.exec(location.hash); if (!h) return; possible = choisi = true; aller('chanter'); try { history.replaceState(null, '', location.pathname); } catch (e) { /* tant pis */ }
    var v = h[1].split('.'), s = $('#score'), ol = s.querySelector('ol'); if (v[1] !== 'x') { s.hidden = false; s.querySelector('p').textContent = 'Ta note'; s.querySelector('strong').textContent = v[1]; s.querySelector('small').textContent = 'Phrases chantées ' + v[2] + ', départs ' + v[3] + ', notes tenues ' + v[4]; }
    demander('note', { q: h[1] }).then(function (r) {
      if (!r.top) return; s.querySelector('p').textContent = r.rang === 1 ? 'Ta note : première place' : 'Ta note : place ' + r.rang + ' sur ' + r.sur;
      r.top.forEach(function (x) { var l = el('li', '', x.moi ? 'moi' : ''); l.appendChild(el('span', x.nom)); l.appendChild(el('span', String(x.note))); ol.appendChild(l); });
    }).catch(function () { if (v[1] !== 'x') dit('Ta note n’a pas pu rejoindre le classement : la tablette ne répond pas.'); });
  }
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
  function suivre() { clearTimeout(td); td = setTimeout(suivre, 6000); if (!document.hidden) demander('suivi').then(miens).catch(function (e) { if (e.message === 'ferme') panne(e); else if (!vue) { aller('proposer'); panne(e); } }); }
  document.addEventListener('visibilitychange', function () { if (!document.hidden) suivre(); }); rendre(); suivre();
})();
