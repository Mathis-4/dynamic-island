package com.spotify.essai;

import android.app.Activity;
import android.content.Intent;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.os.Bundle;

public class Lecteur extends Activity {
  private MediaSession s;
  @Override protected void onCreate(Bundle b) {
    super.onCreate(b); s = new MediaSession(this, "essai"); s.setFlags(3);
    s.setMetadata(new MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE, "Titre inventé").putString(MediaMetadata.METADATA_KEY_ARTIST, "Artiste inventé").build());
    s.setActive(true); regler(getIntent());
  }
  @Override protected void onNewIntent(Intent i) { regler(i); }
  private void regler(Intent i) { boolean joue = !i.getBooleanExtra("pause", false); s.setPlaybackState(new PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY_PAUSE).setState(joue ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED, 0, 1f).build()); }
}
