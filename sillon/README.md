# Sillon

Lecteur Spotify perso pour Windows 11, au style Marée (une lumière qui avance avec le morceau, à la hauteur du volume) : écoute, DJ Maia, trouvailles, bibliothèque, recherche, lecteur réduit toujours au-dessus. Appli personnelle, non éditée par Spotify. Il faut Spotify Premium.

## Installer (ou réparer)

Dans PowerShell :

```powershell
$sha = (irm https://api.github.com/repos/Mathis-4/dynamic-island/commits/main).sha; iex ((irm "https://raw.githubusercontent.com/Mathis-4/dynamic-island/$sha/sillon/installer.ps1").TrimStart([char]0xFEFF))
```

Vérifier (doit afficher la version) :

```powershell
Get-Content "$env:LOCALAPPDATA\Sillon\app\sillon\version.txt"
```

La fenêtre s'ouvre sur les deux réglages à faire une fois : relier le compte, puis installer le lecteur de ce PC.

## Comment ça marche

- `sillon.ps1` : sert la page à une fenêtre Edge, sur ce PC seulement, et fait tourner **Soloist**, le lecteur officiel de Spotify. Tout s'arrête quand la fenêtre se ferme.
- `appli/` : la page. `spotify.js` parle à Spotify, `appli.js` dessine, `maree.js` est la lumière, `trouvailles.js` choisit les titres à redécouvrir (dates, durées, cœurs, sans IA).
- `paroles.js` : paroles calées, demandées à LRCLIB (titre, artiste et durée seulement). Le bouton « Paroles » les coupe.
- `minuterie.js` et `horloge.js` : la minuterie de sommeil, qui baisse le son avant d'arrêter la musique.
- `mini.cs` : le lecteur réduit, une petite fenêtre Windows.
- Soloist n'est pas dans ce dépôt (Spotify l'interdit) : il est téléchargé depuis Spotify, et remplacé tout seul au bout de 45 jours (chaque version expire à 90).
- Mises à jour de Sillon : cherchées au démarrage, posées à la fermeture. Si une version ne s'ouvre pas, la précédente revient.

## Tablette et télé (1.6)

La même appli Android (`sillon.apk`, dans les « Releases » de ce dépôt pour la première installation) sert aux deux :

- **Tablette** : Sillon au doigt. Elle commande la musique et choisit d'où sort le son, elle ne la joue pas. Appui long : toutes les options d'un titre. Sur Écoute, tout reste visible : commandes, volume, et à droite la file, les paroles, l'album ou les titres récents. Si l'appareil qui joue n'accepte pas que Spotify règle son volume, le réglage le dit.
- **Télé (Fire Stick sous Fire OS, Android TV)** : la vague, la pochette et les paroles de ce que Spotify joue, où que sorte le son. OK : pause. Gauche, droite : changer de titre. Haut, bas : volume. Menu : paroles.

Pour relier le compte : ouvrir l'appli, puis sur le PC Sillon > Réglages > « Relier la tablette ou la télé », et recopier l'adresse et le code affichés.

Les demandes (1.7) : sur la tablette, Écoute, « Demandes », « Ouvrir les demandes ». Un code à scanner s'affiche sur la tablette et sur la télé ; les invités, sur le même Wi-Fi, donnent leur prénom, cherchent et proposent un titre (trois en attente au plus par personne). Accepter, refuser, ou « Tout accepter ». La tablette reste joignable même quand une autre appli est devant ou que son écran est éteint. « Fermer » efface tout et change le code.

Karaoké (1.10) : quand les demandes sont ouvertes, la page des invités propose deux choix, « Proposer un titre » et « Chanter » (il faut que le titre en cours ait des paroles, sinon elle le dit). Le téléphone affiche les paroles, écoute, et donne une note sur 100 : phrases chantées, départs au bon moment, notes tenues (il ne connaît pas la mélodie). Le classement s'affiche sur la tablette et la télé. La voix reste dans le téléphone. La page du micro est servie par GitHub Pages (réglages du dépôt, « Pages », branche `main`, dossier `/`). Le bouton « Karaoké » de la tablette coupe tout. Le téléphone garde son écran allumé pendant le chant. Les scores de la soirée (1.11) sont dans « Scores », en haut de la tablette : meilleure note, moyenne, chansons et temps au micro par prénom. Ils restent quand les demandes ferment, et s'effacent 14 h après la dernière chanson ou avec « Remettre à zéro ».

Décalage des paroles (1.7) : sur la tablette, Écoute, « Paroles », « Plus tôt » ou « Plus tard ». Le réglage est gardé pour chaque appareil d'écoute et repris par la télé.

Nouvel An (1.12) : le 31 décembre dès midi, un petit compte à rebours s'affiche sur la télé, la tablette et le PC (écran Écoute). Il prend tout l'écran pour la dernière minute à la télé, pour les dix dernières secondes ailleurs, puis « Bonne année ». La musique continue. Toucher l'écran, ou Retour sur la télé, le ferme.

Mises à jour (1.6.1) : l'appli regarde à l'ouverture, à chaque retour dedans, puis toutes les heures la branche `appli-android` (`version.txt` et `sillon-<version>.apk`). Bouton « Mettre à jour » sur la tablette, touche OK sur l'annonce à la télé (laissée sans réponse, elle devient un rappel en bas : touche Retour pour la rouvrir) ; Android demande toujours l'accord. Le compte reste relié.

### En voiture, sur le téléphone (1.9)

La même appli, installée sur un téléphone, montre un écran fait pour la voiture, debout. Elle se relie depuis le PC comme la tablette, ou sans lui (1.9.1) : coller le « Client ID » de Sillon, visible dans l'espace développeur de Spotify, puis se connecter. Le titre suivant s'affiche dès l'appui, même en passant vite, et un cœur ajoute le titre aux titres aimés (1.9.2). Pour que les boutons du volant soient suivis aussitôt (1.9.3) : dans Spotify sur le téléphone, réglages, « Lecture », activer « Device Broadcast Status » (état de diffusion de l'appareil). En route : la pochette, le titre et trois grandes touches (précédent, pause, suivant). Toucher la pochette montre six playlists ; l'écran revient tout seul à la pochette. « Changer mes playlists » choisit les six, « Lumière » règle la luminosité (auto, douce, basse).

Le son sort de l'appli Spotify du téléphone, jamais d'une enceinte de la maison. Si Spotify est fermé, Sillon essaie de le réveiller, puis propose de l'ouvrir. Pour consommer peu : fond noir, aucune animation, et l'écran a de nouveau le droit de s'éteindre après dix minutes de pause.

En France, un écran allumé dans le champ de vision du conducteur, sans rapport avec la conduite ou la navigation, est interdit (article R412-6-2) : placer le support en dehors et choisir sa playlist avant de partir.

### Sillon à la place de l'écran d'Alexa (1.8)

Quand de la musique commence sur le Fire TV, Sillon passe devant au bout de 4 secondes, et la musique continue. Le quitter pendant la musique est respecté : il ne revient qu'au prochain début. Le Fire TV n'a pas de réglage pour l'autoriser : à faire une fois depuis le PC.

1. Sur la télé : Paramètres, Ma Fire TV, À propos, sept appuis sur le nom de l'appareil, puis Options pour les développeurs, « Débogage ADB » activé.
2. Sur le PC, dans PowerShell :

```powershell
iex ((irm https://raw.githubusercontent.com/Mathis-4/dynamic-island/main/sillon/android/ouvrir-sur-tele.ps1).TrimStart([char]0xFEFF))
```

3. Accepter le message qui apparaît sur la télé, puis couper « Débogage ADB » : l'autorisation reste.

## Désinstaller

Fermer Sillon, puis :

```powershell
Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Sillon.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'Sillon.lnk') -ErrorAction SilentlyContinue
Remove-Item (Join-Path $env:LOCALAPPDATA 'Sillon') -Recurse -Force
```
