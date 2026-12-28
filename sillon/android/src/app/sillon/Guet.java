package app.sillon;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Handler;
import android.os.PowerManager;
import android.os.SystemClock;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import java.util.ArrayList;
import java.util.List;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Sur la télé : quand de la musique y commence (Alexa lance Spotify), Sillon passe devant. Demandé par Mathis le 28/12/2026.
 * Android ne donne ce qui joue qu'à un service de ce type, autorisé une fois depuis le PC. Les notifications elles-mêmes ne sont ni lues ni gardées.
 */
public class Guet extends NotificationListenerService {
  /** Ce qui joue sur la télé, pour la page. Rien n'est écrit dans un journal ni envoyé. */
  static volatile String entendu = "{}";
  static volatile boolean devant;
  private final Handler h = new Handler();
  private final List<MediaController> suivis = new ArrayList<MediaController>();
  private MediaSessionManager lecteurs;
  private boolean enCours;
  private long fin = -60000;

  private final MediaSessionManager.OnActiveSessionsChangedListener change = new MediaSessionManager.OnActiveSessionsChangedListener() { @Override public void onActiveSessionsChanged(List<MediaController> l) { suivre(l); } };
  private final MediaController.Callback bouge = new MediaController.Callback() {
    @Override public void onPlaybackStateChanged(PlaybackState s) { examiner(); }
    @Override public void onMetadataChanged(MediaMetadata m) { examiner(); }
  };
  private final Runnable ouvrir = new Runnable() { @Override public void run() {
    if (!enCours || devant || !((PowerManager) getSystemService(POWER_SERVICE)).isInteractive()) return;
    try { startActivity(new Intent(Guet.this, Principale.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); } catch (RuntimeException e) { /* autorisation retirée */ }
  } };

  /** Après une mise à jour, Android ne rebranche pas toujours le service de lui-même. */
  static void rebrancher(Context c) { try { NotificationListenerService.class.getMethod("requestRebind", ComponentName.class).invoke(null, new ComponentName(c, Guet.class)); } catch (Exception e) { /* pas autorisé */ } }

  @Override public void onListenerConnected() {
    if (!Principale.surTele(this)) return;
    try {
      ComponentName moi = new ComponentName(this, Guet.class);
      if (lecteurs == null) { lecteurs = (MediaSessionManager) getSystemService(MEDIA_SESSION_SERVICE); lecteurs.addOnActiveSessionsChangedListener(change, moi, h); }
      suivre(lecteurs.getActiveSessions(moi));
    } catch (SecurityException e) { lecteurs = null; }
  }
  @Override public void onNotificationPosted(StatusBarNotification n) { }
  @Override public void onNotificationRemoved(StatusBarNotification n) { }
  @Override public void onDestroy() { if (lecteurs != null) lecteurs.removeOnActiveSessionsChangedListener(change); suivre(null); h.removeCallbacksAndMessages(null); super.onDestroy(); }

  private void suivre(List<MediaController> l) {
    for (MediaController c : suivis) c.unregisterCallback(bouge);
    suivis.clear(); if (l != null) for (MediaController c : l) { c.registerCallback(bouge, h); suivis.add(c); }
    examiner();
  }
  private void examiner() {
    MediaController m = null; String titre = "", artiste = "";
    for (MediaController c : suivis) {
      PlaybackState s = c.getPlaybackState(); MediaMetadata d = c.getMetadata();
      if (s == null || s.getState() != PlaybackState.STATE_PLAYING) continue;
      String t = texte(d, MediaMetadata.METADATA_KEY_TITLE, MediaMetadata.METADATA_KEY_DISPLAY_TITLE), a = texte(d, MediaMetadata.METADATA_KEY_ARTIST, MediaMetadata.METADATA_KEY_ALBUM_ARTIST);
      if (musique(c.getPackageName(), a)) { m = c; titre = t; artiste = a; break; }
    }
    try { entendu = m == null ? "{}" : new JSONObject().put("app", m.getPackageName()).put("titre", titre).put("artiste", artiste).toString(); } catch (JSONException e) { entendu = "{}"; }
    boolean joue = m != null; if (joue == enCours) return;
    enCours = joue; long t = SystemClock.elapsedRealtime(); h.removeCallbacks(ouvrir);
    // Une pause ou un changement de titre ne ramène pas Sillon : seulement un vrai début. Quitter Sillon pendant la musique est donc respecté.
    if (!joue) fin = t; else if (t - fin > 30000) h.postDelayed(ouvrir, 4000);
  }
  /** Spotify, ou le lecteur d'Alexa quand il annonce un artiste. Un film ou une série n'en annonce pas, et les autres applis ne comptent pas. */
  static boolean musique(String appli, String artiste) { return appli.contains("spotify") || appli.startsWith("com.amazon.") && !artiste.isEmpty(); }
  private static String texte(MediaMetadata d, String a, String b) { if (d == null) return ""; CharSequence t = d.getText(a); if (t == null || t.length() == 0) t = d.getText(b); return t == null ? "" : t.toString(); }
}
