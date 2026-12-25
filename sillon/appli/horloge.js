// Un battement toutes les demi-secondes. À part, car Edge ralentit les minuteries d'une fenêtre cachée.
setInterval(() => postMessage(0), 500);
