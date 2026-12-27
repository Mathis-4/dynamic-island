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

/** La fenêtre de Sillon sur la tablette et sur la télé : les mêmes pages que sur le PC, rangées dans l'appli. */
public class Principale extends Activity {
  // La même adresse que sur le PC : c'est celle que Spotify connaît. Rien n'écoute dessus ici, les pages sortent de l'appli.
  static final String ORIGINE = "http://127.0.0.1:47821";
  static final String CSP = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' https://*.scdn.co https://*.spotifycdn.com; connect-src 'self' https://api.spotify.com https://accounts.spotify.com https://lrclib.net; worker-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
  private WebView vue;
  private boolean tele;
  private volatile Lien lien;
  private Maj maj;

  @Override protected void onCreate(Bundle etat) {
    super.onCreate(etat);
    UiModeManager mode = (UiModeManager) getSystemService(UI_MODE_SERVICE);
    tele = mode.getCurrentModeType() == Configuration.UI_MODE_TYPE_TELEVISION || getPackageManager().hasSystemFeature("amazon.hardware.fire_tv") || getPackageManager().hasSystemFeature("android.software.leanback");
    getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    maj = new Maj(this, new Maj.Suite() {
      @Override public void dispo(String v) { dire("window.majDispo && window.majDispo(" + JSONObject.quote(v) + ")"); }
      @Override public void etat(String e, String t) { dire("window.majEtat && window.majEtat(" + JSONObject.quote(e) + "," + JSONObject.quote(t) + ")"); }
    });
    creer();
  }

  private void creer() {
    vue = new WebView(this);
    vue.setBackgroundColor(0xFF22252E);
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
  @Override protected void onResume() { super.onResume(); vue.onResume(); vue.resumeTimers(); if (maj.attendAccord && maj.permis()) maj.installer(); }
  @Override protected void onPause() { vue.onPause(); vue.pauseTimers(); super.onPause(); }
  @Override protected void onDestroy() { fermerLien(); vue.destroy(); super.onDestroy(); }

  @Override public void onBackPressed() {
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
    @JavascriptInterface public void chercherMaj() { maj.chercher(); }
    @JavascriptInterface public void installerMaj() { runOnUiThread(new Runnable() { @Override public void run() { maj.installer(); } }); }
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
      if (u.toString().startsWith(ORIGINE + "/") || "accounts.spotify.com".equals(u.getHost()) && "https".equals(u.getScheme())) return false;
      if ("https".equals(u.getScheme())) try { startActivity(new Intent(Intent.ACTION_VIEW, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); } catch (RuntimeException e) { /* aucun navigateur */ }
      return true;
    }
    @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest q) {
      Uri u = q.getUrl();
      if (!u.toString().startsWith(ORIGINE + "/")) return null;
      String n = u.getPath().substring(1);
      if (n.isEmpty() || n.equals("retour")) n = tele ? "tele.html" : "index.html";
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
