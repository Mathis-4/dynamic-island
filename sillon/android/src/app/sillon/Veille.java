package app.sillon;

import android.app.Notification;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.net.wifi.WifiManager;
import android.os.IBinder;
import android.os.PowerManager;

/** Tant que les demandes sont ouvertes : garde la tablette joignable, même écran éteint ou une autre appli devant. */
public class Veille extends Service {
  private PowerManager.WakeLock eveil; private WifiManager.WifiLock wifi; private WifiManager.MulticastLock tele;

  static void regler(Context c, int nb) {
    Intent i = new Intent(c, Veille.class).putExtra("nb", nb);
    // Appelée par son nom : la bibliothèque d'Ubuntu est plus ancienne que cette méthode (Android 8).
    try { Context.class.getMethod("startForegroundService", Intent.class).invoke(c, i); } catch (Exception e) { /* refusé en arrière-plan : les demandes marchent tant que l'appli est devant */ }
  }
  static void arreter(Context c) { c.stopService(new Intent(c, Veille.class)); }

  @Override public int onStartCommand(Intent i, int d, int n) {
    startForeground(7, avis(i == null ? 0 : i.getIntExtra("nb", 0)));
    if (eveil == null) try {
      eveil = ((PowerManager) getSystemService(POWER_SERVICE)).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sillon:demandes"); eveil.acquire(12 * 3600 * 1000L);
      WifiManager w = (WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE);
      wifi = w.createWifiLock(3 /* pleine vitesse, écran éteint compris */, "sillon"); wifi.acquire(); tele = w.createMulticastLock("sillon"); tele.acquire();
    } catch (RuntimeException e) { /* sans Wi-Fi, rien à garder */ }
    return START_NOT_STICKY;
  }
  @SuppressWarnings("deprecation")
  private Notification avis(int nb) {
    Notification.Builder b = new Notification.Builder(this);
    try {
      Class<?> k = Class.forName("android.app.NotificationChannel"); Object canal = k.getConstructor(String.class, CharSequence.class, int.class).newInstance("demandes", "Les demandes", 2);
      NotificationManager.class.getMethod("createNotificationChannel", k).invoke(getSystemService(NOTIFICATION_SERVICE), canal); b = Notification.Builder.class.getConstructor(Context.class, String.class).newInstance(this, "demandes");
    } catch (Exception e) { /* ancien Android */ }
    Intent ouvrir = new Intent(this, Principale.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    return b.setSmallIcon(R.drawable.avis).setContentTitle(nb == 0 ? "Les demandes sont ouvertes" : nb == 1 ? "1 titre à accepter" : nb + " titres à accepter").setContentText("Touche pour ouvrir Sillon").setOngoing(true).setContentIntent(PendingIntent.getActivity(this, 0, ouvrir, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT)).build();
  }
  @Override public void onDestroy() {
    try { if (eveil != null && eveil.isHeld()) eveil.release(); if (wifi != null && wifi.isHeld()) wifi.release(); if (tele != null && tele.isHeld()) tele.release(); } catch (RuntimeException e) { /* déjà rendus */ }
    super.onDestroy();
  }
  // Sillon balayé de la liste des applis : la page n'existe plus, la porte se ferme avec elle.
  @Override public void onTaskRemoved(Intent i) { stopSelf(); }
  @Override public IBinder onBind(Intent i) { return null; }
}
