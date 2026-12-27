package app.sillon;

import android.app.PendingIntent;
import android.content.ActivityNotFoundException;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.net.Uri;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;

/** Cherche une version plus récente dans la branche « appli-android » du dépôt et la confie à Android, qui demande toujours l'accord et refuse un fichier signé par une autre clé. */
class Maj {
  interface Suite { void dispo(String version); void etat(String etat, String texte); }
  private static volatile Suite suite;
  private final Context c;
  private volatile String version = "";
  private volatile boolean occupe;
  volatile boolean attendAccord;

  Maj(Context c, Suite s) { this.c = c; suite = s; }

  static boolean plusRecente(String a, String b) {
    if (!a.matches("\\d{1,4}\\.\\d{1,2}\\.\\d{1,2}") || !b.matches("\\d{1,4}\\.\\d{1,2}\\.\\d{1,2}")) return false;
    String[] x = a.split("\\."), y = b.split("\\.");
    for (int i = 0; i < 3; i++) { int d = Integer.parseInt(x[i]) - Integer.parseInt(y[i]); if (d != 0) return d > 0; }
    return false;
  }

  void chercher() {
    new Thread(new Runnable() { @Override public void run() {
      HttpURLConnection h = null;
      try {
        h = ouvrir("version.txt");
        InputStream e = h.getInputStream(); ByteArrayOutputStream o = new ByteArrayOutputStream();
        for (int x; o.size() < 32 && (x = e.read()) >= 0; ) o.write(x);
        String v = o.toString("UTF-8").trim();
        if (plusRecente(v, c.getString(R.string.version))) { version = v; suite.dispo(v); }
      } catch (IOException e) { /* pas de réseau : on réessaiera plus tard */ } finally { if (h != null) h.disconnect(); }
    } }).start();
  }

  boolean permis() {
    try { return (Boolean) c.getPackageManager().getClass().getMethod("canRequestPackageInstalls").invoke(c.getPackageManager()); } catch (Exception e) { return true; }
  }

  void installer() {
    if (version.isEmpty() || occupe) return;
    if (!permis()) {
      attendAccord = true;
      try { c.startActivity(new Intent("android.settings.MANAGE_UNKNOWN_APP_SOURCES", Uri.parse("package:" + c.getPackageName()))); suite.etat("accord", "Autorise Sillon à installer des applis, puis reviens ici."); }
      catch (ActivityNotFoundException e) { refuse(); } catch (SecurityException e) { refuse(); }
      return;
    }
    attendAccord = false; occupe = true;
    new Thread(new Runnable() { @Override public void run() { poser(version); } }).start();
  }
  private void refuse() { suite.etat("non", "Autorise Sillon dans Paramètres > Ma Fire TV > Options pour les développeurs > Installer des applis inconnues, puis réessaie."); }

  private void poser(String v) {
    PackageInstaller p = c.getPackageManager().getPackageInstaller();
    int n = -1; HttpURLConnection h = null;
    try {
      suite.etat("va", "Téléchargement…");
      for (PackageInstaller.SessionInfo i : p.getMySessions()) try { p.abandonSession(i.getSessionId()); } catch (RuntimeException e) { /* déjà close */ }
      PackageInstaller.SessionParams q = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
      q.setAppPackageName(c.getPackageName());
      n = p.createSession(q);
      PackageInstaller.Session s = p.openSession(n);
      try {
        h = ouvrir("sillon-" + v + ".apk");
        long dit = h.getContentLength(), lu = 0;
        OutputStream o = s.openWrite("sillon.apk", 0, -1);
        try { InputStream e = h.getInputStream(); byte[] b = new byte[16384]; for (int x; (x = e.read(b)) > 0; lu += x) o.write(b, 0, x); s.fsync(o); } finally { o.close(); }
        if (lu == 0 || dit > 0 && dit != lu) throw new IOException("incomplet");
        // FLAG_MUTABLE (0x02000000) : Android y ajoute sa réponse. Le destinataire est nommé et fermé aux autres applis.
        PendingIntent r = PendingIntent.getBroadcast(c, n, new Intent(c, Retour.class), PendingIntent.FLAG_UPDATE_CURRENT | 0x02000000);
        suite.etat("va", "Confirme l’installation, puis rouvre Sillon.");
        s.commit(r.getIntentSender());
      } finally { s.close(); }
    } catch (Exception e) {
      if (n >= 0) try { p.abandonSession(n); } catch (RuntimeException x) { /* déjà close */ }
      suite.etat("non", "La mise à jour n’a pas pu être téléchargée. Réessaie.");
    } finally { occupe = false; if (h != null) h.disconnect(); }
  }

  private HttpURLConnection ouvrir(String f) throws IOException {
    HttpURLConnection h = (HttpURLConnection) new URL(c.getString(R.string.source) + f).openConnection();
    h.setConnectTimeout(10000); h.setReadTimeout(20000); h.setUseCaches(false); h.setRequestProperty("Accept-Encoding", "identity");
    if (h.getResponseCode() != 200) { h.disconnect(); throw new IOException("réponse " + h.getResponseCode()); }
    return h;
  }

  /** La réponse d'Android : d'abord « demande l'accord », puis le résultat. Après une installation réussie, l'ancienne appli est déjà arrêtée. */
  public static class Retour extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
      int e = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE); Suite s = suite;
      if (e == PackageInstaller.STATUS_PENDING_USER_ACTION) {
        Intent d = i.getParcelableExtra(Intent.EXTRA_INTENT);
        if (d != null) try { c.startActivity(d.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return; } catch (RuntimeException x) { /* dit plus bas */ }
      }
      if (e != PackageInstaller.STATUS_SUCCESS && s != null) s.etat("non", e == PackageInstaller.STATUS_FAILURE_ABORTED ? "Mise à jour annulée." : "Android a refusé la mise à jour.");
    }
  }
}
