package app.sillon;

import android.app.Activity;
import android.app.UiModeManager;
import android.content.Intent;
import android.content.res.Configuration;
import android.net.Uri;
import android.os.Bundle;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;
import org.json.JSONObject;

/** La fenêtre de Sillon sur la tablette, sur la télé et sur le téléphone en voiture : les mêmes pages que sur le PC, rangées dans l'appli. */
public class Principale extends Activity {
  // La même adresse que sur le PC : c'est celle que Spotify connaît. Rien n'écoute dessus ici, les pages sortent de l'appli.
  static final String ORIGINE = "http://127.0.0.1:47821";
  static final String CSP = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' https://*.scdn.co https://*.spotifycdn.com; connect-src 'self' https://api.spotify.com https://accounts.spotify.com https://lrclib.net https://mathis-4.github.io; worker-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
  private WebView vue;
  private boolean tele;
  private boolean telephone;
  private volatile Lien lien;
  private Maj maj;
  private volatile Demandes demandes;
  private Demandes.Tele suivi;
  private volatile boolean garde;

  @Override protected void onCreate(Bundle etat) {
    super.onCreate(etat);
    tele = surTele(this); if (tele) Guet.rebrancher(this);
    // Un téléphone (moins de 600 points de large) montre l'écran voiture, debout ; la tablette et la télé restent couchées.
    telephone = !tele && getResources().getConfiguration().smallestScreenWidthDp < 600;
    setRequestedOrientation(telephone ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_PORTRAIT : android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
    if (telephone) getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(0xFF000000));
    getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    maj = new Maj(this, new Maj.Suite() {
      @Override public void dispo(String v) { dire("window.majDispo && window.majDispo(" + JSONObject.quote(v) + ")"); }
      @Override public void etat(String e, String t) { dire("window.majEtat && window.majEtat(" + JSONObject.quote(e) + "," + JSONObject.quote(t) + ")"); }
    });
    creer();
  }

  /** En voiture : Spotify annonce le titre aux applis du téléphone (son réglage « Device Broadcast Status »). C'est ce qui suit les boutons du volant sans attendre. */
  private final android.content.BroadcastReceiver annonces = new android.content.BroadcastReceiver() {
    @Override public void onReceive(android.content.Context c, Intent i) {
      if (isInitialStickyBroadcast() || i.getAction() == null) return; // une vieille annonce gardée par Android
      String u = i.getStringExtra("id"); if (u == null) u = ""; if (!u.isEmpty() && !u.matches("spotify:[\\w:%.+*-]{1,300}")) return;
      boolean titre = i.getAction().endsWith("metadatachanged"); long age = Math.max(0, Math.min(3000, System.currentTimeMillis() - i.getLongExtra("timeSent", System.currentTimeMillis()))); boolean joue = i.getBooleanExtra("playing", false);
      dire("window.spotifyDit && window.spotifyDit('" + (titre ? "titre" : "etat") + "'," + JSONObject.quote(u) + "," + joue + "," + (Math.max(0, i.getIntExtra("playbackPosition", 0)) + (joue ? age : 0)) + ")");
    }
  };
  private boolean ecoute;
  private void ecouter(boolean oui) {
    if (!telephone || oui == ecoute) return; ecoute = oui; if (!oui) { unregisterReceiver(annonces); return; }
    android.content.IntentFilter f = new android.content.IntentFilter("com.spotify.music.metadatachanged"); f.addAction("com.spotify.music.playbackstatechanged"); registerReceiver(annonces, f);
  }

  static boolean surTele(android.content.Context c) {
    UiModeManager mode = (UiModeManager) c.getSystemService(UI_MODE_SERVICE); android.content.pm.PackageManager p = c.getPackageManager();
    return mode.getCurrentModeType() == Configuration.UI_MODE_TYPE_TELEVISION || p.hasSystemFeature("amazon.hardware.fire_tv") || p.hasSystemFeature("android.software.leanback");
  }

  private void creer() {
    vue = new WebView(this);
    vue.setBackgroundColor(telephone ? 0xFF000000 : 0xFF22252E);
    WebSettings r = vue.getSettings();
    r.setJavaScriptEnabled(true);
    r.setDomStorageEnabled(true);
    r.setUseWideViewPort(true);
    r.setLoadWithOverviewMode(true);
    r.setTextZoom(100);
    r.setAllowFileAccess(false);
    r.setAllowContentAccess(false);
    vue.setWebViewClient(new Pages());
    vue.addJavascriptInterface(new Pont(), "Appareil");
    setContentView(vue);
    vue.requestFocus();
    vue.loadUrl(ORIGINE + "/");
  }

  @Override public void onWindowFocusChanged(boolean devant) {
    super.onWindowFocusChanged(devant);
    if (devant) getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
  }
  @Override protected void onResume() { super.onResume(); Guet.devant = true; ecouter(true); vue.onResume(); vue.resumeTimers(); if (maj.attendAccord && maj.permis()) maj.installer(); dire("window.revenu && window.revenu()"); suivre(); if (!tele && demandes == null) dire("window.reprise && window.reprise()"); }
  // Demandes ouvertes : la page continue de répondre aux invités, même quand une autre appli est devant.
  @Override protected void onPause() { Guet.devant = false; ecouter(false); if (suivi != null) { suivi.arreter(); suivi = null; } if (!garde) { fermerDemandes(); vue.onPause(); vue.pauseTimers(); } super.onPause(); }
  private void suivre() {
    if (tele && suivi == null) suivi = new Demandes.Tele(new Demandes.Tele.Vu() { @Override public void etat(String a, String j) { dire("window.demandesTele && window.demandesTele(" + JSONObject.quote(a) + "," + JSONObject.quote(j) + ")"); } });
  }
  private void fermerDemandes() { Demandes d = demandes; demandes = null; if (d != null) d.fermer(); Veille.arreter(this); }
  @Override protected void onDestroy() { fermerLien(); fermerDemandes(); vue.destroy(); super.onDestroy(); }

  @Override public void onBackPressed() {
    // Sur la page de connexion de Spotify, Retour ramène à Sillon.
    String ou = vue.getUrl(); if (ou != null && !ou.startsWith(ORIGINE)) { vue.loadUrl(ORIGINE + "/"); return; }
    final String retour = tele ? "retourTele" : "retourAppareil";
    vue.evaluateJavascript("window." + retour + " ? window." + retour + "() : false", new android.webkit.ValueCallback<String>() {
      @Override public void onReceiveValue(String v) { if ("true".equals(v)) return; if (tele) finish(); else moveTaskToBack(true); }
    });
  }

  // Touches de lecture de la télécommande : envoyées à ce qui joue, même quand le son sort d'une enceinte.
  @Override public boolean dispatchKeyEvent(KeyEvent e) {
    if (tele) {
      String o = null;
      switch (e.getKeyCode()) {
        case KeyEvent.KEYCODE_DPAD_CENTER: case KeyEvent.KEYCODE_ENTER: case KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE: case KeyEvent.KEYCODE_MEDIA_PLAY: case KeyEvent.KEYCODE_MEDIA_PAUSE: o = "lec"; break;
        case KeyEvent.KEYCODE_DPAD_RIGHT: case KeyEvent.KEYCODE_MEDIA_NEXT: case KeyEvent.KEYCODE_MEDIA_FAST_FORWARD: o = "av"; break;
        case KeyEvent.KEYCODE_DPAD_LEFT: case KeyEvent.KEYCODE_MEDIA_PREVIOUS: case KeyEvent.KEYCODE_MEDIA_REWIND: o = "arr"; break;
        case KeyEvent.KEYCODE_DPAD_DOWN: o = "moins"; break;
        case KeyEvent.KEYCODE_MENU: o = "paroles"; break;
        case KeyEvent.KEYCODE_DPAD_UP: o = "plus"; break;
        default: break;
      }
      if (o != null) { if (e.getAction() == KeyEvent.ACTION_DOWN && (e.getRepeatCount() == 0 || o.equals("plus") || o.equals("moins"))) dire("window.toucheTele && window.toucheTele('" + o + "')"); return true; }
    }
    return super.dispatchKeyEvent(e);
  }

  private void dire(final String js) { runOnUiThread(new Runnable() { @Override public void run() { if (!isDestroyed()) vue.evaluateJavascript(js, null); } }); }
  private void fermerLien() { Lien l = lien; lien = null; if (l != null) l.fermer(); }

  /** Ce que la page peut demander à l'appli. Rien d'autre que nos pages ne s'ouvre ici, sauf la connexion de Spotify. */
  class Pont {
    @JavascriptInterface public String version() { return getString(R.string.version); }
    /** Ce qui joue sur la télé même, si le PC a autorisé Sillon à le savoir. */
    @JavascriptInterface public String entendu() { return Guet.entendu; }
    /** En voiture : le nom de ce téléphone, tel que Spotify l'annonce d'ordinaire. */
    @JavascriptInterface public String nom() { String n = android.provider.Settings.Global.getString(getContentResolver(), "device_name"); return n == null || n.isEmpty() ? android.os.Build.MODEL : n; }
    /** Luminosité de cette fenêtre seulement ; -1 rend la main à Android. */
    @JavascriptInterface public void luminosite(final float v) { runOnUiThread(new Runnable() { @Override public void run() { WindowManager.LayoutParams a = getWindow().getAttributes(); a.screenBrightness = v < 0 ? -1f : Math.max(.05f, Math.min(1f, v)); getWindow().setAttributes(a); } }); }
    @JavascriptInterface public void eveiller(final boolean oui) { runOnUiThread(new Runnable() { @Override public void run() { if (oui) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); } }); }
    @JavascriptInterface public void toc() { runOnUiThread(new Runnable() { @Override public void run() { vue.performHapticFeedback(android.view.HapticFeedbackConstants.VIRTUAL_KEY); } }); }
    /** Les touches de lecture d'Android, comme celles du volant : elles vont à la dernière appli de musique, même sans réseau. */
    @JavascriptInterface public void touche(String t) {
      int k = t.equals("jouer") ? KeyEvent.KEYCODE_MEDIA_PLAY : t.equals("av") ? KeyEvent.KEYCODE_MEDIA_NEXT : t.equals("arr") ? KeyEvent.KEYCODE_MEDIA_PREVIOUS : KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE;
      android.media.AudioManager a = (android.media.AudioManager) getSystemService(AUDIO_SERVICE); a.dispatchMediaKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, k)); a.dispatchMediaKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, k));
    }
    @JavascriptInterface public void ouvrirSpotify(String uri) {
      Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(uri.matches("spotify:playlist:\\w+") ? uri : "spotify:")).setPackage("com.spotify.music").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
      try { startActivity(i); } catch (RuntimeException e) { dire("window.majEtat && window.majEtat('non','Spotify n’est pas installé sur ce téléphone.')"); }
    }
    @JavascriptInterface public void chercherMaj() { maj.chercher(); }
    @JavascriptInterface public void installerMaj() { runOnUiThread(new Runnable() { @Override public void run() { maj.installer(); } }); }
    /** Ouvre la porte que cherchent la télé et les invités. Rend l'adresse de la tablette, ou rien si elle n'est pas sur un réseau. */
    @JavascriptInterface public String ouvrirPorte(String code) {
      String ip = Lien.adresse();
      if (tele || !code.matches("[a-z0-9]{4}") || ip.isEmpty()) return "";
      if (demandes != null && !demandes.code.equals(code)) { demandes.fermer(); demandes = null; }
      if (demandes == null) try {
        demandes = new Demandes(code, new Demandes.Suite() {
          @Override public void demande(String js) { dire(js); }
          @Override public InputStream fichier(String nom) throws IOException { return getAssets().open("appli/" + nom); }
        });
      } catch (IOException e) { return ""; }
      return ip + ":" + Demandes.PORT;
    }
    @JavascriptInterface public void fermerPorte() { Principale.this.fermerDemandes(); }
    /** Demandes ouvertes : la tablette reste joignable même quand une autre appli est devant. */
    @JavascriptInterface public void veiller(boolean oui) {
      garde = oui; avant = 0; if (!oui) { Veille.arreter(Principale.this); return; }
      Veille.regler(Principale.this, 0);
      if (android.os.Build.VERSION.SDK_INT >= 33) runOnUiThread(new Runnable() { @Override public void run() { requestPermissions(new String[] { "android.permission.POST_NOTIFICATIONS" }, 1); } });
    }
    @JavascriptInterface public void repondreInvite(String id, String json) { Demandes d = demandes; if (d != null) d.repondre(id, json); }
    @JavascriptInterface public void etatDemandes(String json, int nb) { Demandes d = demandes; if (d != null) { d.etat(json); if (garde && nb != avant) Veille.regler(Principale.this, avant = nb); } }
    private int avant;
    @JavascriptInterface public String attendre(String defi, String code) {
      fermerLien();
      if (!defi.matches("[\\w-]{43}") || !code.matches("\\d{4}")) return "";
      String ip = Lien.adresse();
      if (ip.isEmpty()) return "";
      try {
        lien = new Lien(defi, code, new Lien.Suite() {
          @Override public void recu(String client, String c) { dire("window.recuLien && window.recuLien(" + JSONObject.quote(client) + "," + JSONObject.quote(c) + ")"); }
          @Override public void trop() { dire("window.lienFerme && window.lienFerme()"); }
        });
      } catch (IOException e) { return ""; }
      return ip;
    }
  }

  class Pages extends WebViewClient {
    public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest q) {
      Uri u = q.getUrl();
      // Spotify renvoie ici après la connexion. Android ne nous demande pas les pages atteintes par un renvoi : on la rouvre nous-mêmes.
      if (u.toString().startsWith(ORIGINE + "/retour")) { v.loadUrl(u.toString()); return true; }
      if (u.toString().startsWith(ORIGINE + "/") || "accounts.spotify.com".equals(u.getHost()) && "https".equals(u.getScheme())) return false;
      if ("https".equals(u.getScheme())) try { startActivity(new Intent(Intent.ACTION_VIEW, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); } catch (RuntimeException e) { /* aucun navigateur */ }
      return true;
    }
    @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest q) {
      Uri u = q.getUrl();
      if (!u.toString().startsWith(ORIGINE + "/")) return null;
      String n = u.getPath().substring(1);
      if (n.isEmpty() || n.equals("retour")) n = tele ? "tele.html" : telephone ? "voiture.html" : "index.html";
      try {
        if (!n.matches("(polices/)?[\\w-]+\\.\\w+")) throw new IOException(n);
        return reponse(200, "OK", type(n), getAssets().open("appli/" + n));
      } catch (IOException e) { return reponse(404, "Not Found", "text/plain", new ByteArrayInputStream(new byte[0])); }
    }
    // Le moteur web peut être arrêté par Android quand la mémoire manque : on rouvre la page au lieu de tomber.
    public boolean onRenderProcessGone(WebView v, android.webkit.RenderProcessGoneDetail d) { if (v == vue) { v.destroy(); creer(); } return true; }
  }

  private static String type(String n) {
    String x = n.substring(n.lastIndexOf('.') + 1);
    return x.equals("html") ? "text/html" : x.equals("js") ? "text/javascript" : x.equals("css") ? "text/css" : x.equals("svg") ? "image/svg+xml" : x.equals("woff2") ? "font/woff2" : x.equals("ttf") ? "font/ttf" : "application/octet-stream";
  }
  private static WebResourceResponse reponse(int code, String texte, String type, InputStream corps) {
    Map<String, String> h = new HashMap<String, String>();
    h.put("Content-Security-Policy", CSP); h.put("Cache-Control", "no-store"); h.put("X-Content-Type-Options", "nosniff"); h.put("Referrer-Policy", "no-referrer");
    return new WebResourceResponse(type, "utf-8", code, texte, h, corps);
  }
}
