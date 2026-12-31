package app.sillon;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.net.URLDecoder;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicLong;

/**
 * « Les demandes » : la petite page que les invités ouvrent sur leur téléphone, servie par la tablette sur le Wi-Fi de la maison.
 * Cinq choses possibles et rien d'autre : chercher un titre, le proposer, suivre ses demandes, chanter le titre en cours, rendre sa note. Ni la connexion à Spotify, ni les commandes de
 * lecture, ni les réglages ne passent par ici ; c'est la page de la tablette qui interroge Spotify et qui décide.
 */
final class Demandes {
  interface Suite {
    /** Une question d'un invité, à laquelle la page répond par repondre(). */
    void demande(String js);
    /** Un fichier de la page des invités. */
    InputStream fichier(String nom) throws IOException;
  }
  static final int PORT = 47823;
  static final String CRI = "sillon?", REPONSE = "sillon! ";
  private static final String CSP = "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src https://*.scdn.co https://*.spotifycdn.com; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
  private static final Map<String, String> FICHIERS = new HashMap<String, String>();
  static {
    FICHIERS.put("", "invites.html"); FICHIERS.put("invites.js", "invites.js"); FICHIERS.put("invites.css", "invites.css");
    FICHIERS.put("titre.woff2", "polices/MonaSans.woff2"); FICHIERS.put("texte.ttf", "polices/AlbertSans-Regular.ttf");
  }
  private static final class Attente { final CountDownLatch pret = new CountDownLatch(1); volatile String reponse; }

  private final ServerSocket porte;
  private final DatagramSocket cri;
  final String code;
  private final Suite suite;
  private final Map<String, Attente> attentes = new ConcurrentHashMap<String, Attente>();
  private final AtomicLong suivante = new AtomicLong();
  private final ThreadPoolExecutor bras = new ThreadPoolExecutor(12, 12, 30, TimeUnit.SECONDS, new ArrayBlockingQueue<Runnable>(40));
  private volatile String etat = "{}";

  Demandes(String code, Suite suite) throws IOException {
    this.code = code; this.suite = suite;
    porte = new ServerSocket(); porte.setReuseAddress(true); porte.bind(new InetSocketAddress(PORT));
    DatagramSocket d = null;
    try { d = new DatagramSocket(null); d.setReuseAddress(true); d.setBroadcast(true); d.bind(new InetSocketAddress(PORT)); } catch (IOException e) { /* la télé ne trouvera pas la tablette, les invités si */ }
    cri = d;
    lancer("demandes", new Runnable() { @Override public void run() { servir(); } });
    if (cri != null) lancer("demandes-tele", new Runnable() { @Override public void run() { ecouter(); } });
  }
  private static void lancer(String nom, Runnable r) { Thread t = new Thread(r, nom); t.setDaemon(true); t.start(); }
  void fermer() { try { porte.close(); } catch (IOException e) { /* déjà fermé */ } if (cri != null) cri.close(); bras.shutdownNow(); }
  /** Ce que la télé affiche : le nombre de demandes et qui a proposé quoi. */
  void etat(String json) { etat = json; }
  void repondre(String id, String json) { Attente a = attentes.remove(id); if (a != null) { a.reponse = json; a.pret.countDown(); } }

  // La télé demande « où es-tu ? » à toute la maison ; seule la tablette répond.
  private void ecouter() {
    byte[] b = new byte[64];
    while (!cri.isClosed()) try {
      DatagramPacket p = new DatagramPacket(b, b.length); cri.receive(p);
      if (!new String(b, 0, p.getLength(), "UTF-8").equals(CRI)) continue;
      byte[] r = (REPONSE + code).getBytes("UTF-8"); cri.send(new DatagramPacket(r, r.length, p.getSocketAddress()));
    } catch (IOException e) { if (cri.isClosed()) return; }
  }

  private void servir() {
    while (!porte.isClosed()) {
      final Socket s;
      try { s = porte.accept(); } catch (IOException e) { if (porte.isClosed()) return; continue; }
      try {
        bras.execute(new Runnable() { @Override public void run() {
          try { s.setSoTimeout(4000); repondre(s); } catch (IOException e) { /* visiteur parti */ } catch (RuntimeException e) { /* demande mal écrite */ }
          fermer(s);
        } });
      } catch (RejectedExecutionException e) { fermer(s); }
    }
  }
  private static void fermer(Socket s) { try { s.close(); } catch (IOException e) { /* déjà fermé */ } }

  private void repondre(Socket s) throws IOException {
    InputStream e = s.getInputStream(); long fin = System.nanoTime() + 6000000000L;
    StringBuilder b = new StringBuilder();
    while (b.indexOf("\r\n\r\n") < 0) { int c = e.read(); if (c < 0 || b.length() > 8192 || System.nanoTime() > fin) return; b.append((char) c); }
    String[] lignes = b.toString().split("\r\n"), p = lignes[0].split(" ");
    Map<String, String> h = new HashMap<String, String>();
    for (int i = 1; i < lignes.length; i++) { int k = lignes[i].indexOf(':'); if (k > 0) h.put(lignes[i].substring(0, k).toLowerCase(java.util.Locale.ROOT), lignes[i].substring(k + 1).trim()); }
    // Adresse en chiffres seulement : un site ne peut pas se faire passer pour la tablette avec un nom à lui.
    String hote = h.get("host");
    if (p.length < 2 || hote == null || !hote.matches("[0-9.]{7,15}(:\\d+)?")) { envoyer(s, "403 Forbidden", "text/plain", new byte[0]); return; }
    String chemin = p[1].split("\\?")[0];
    if (!chemin.startsWith("/" + code + "/")) {
      if (chemin.equals("/" + code)) s.getOutputStream().write(("HTTP/1.1 302 Found\r\nLocation: /" + code + "/\r\nContent-Length: 0\r\nConnection: close\r\n\r\n").getBytes("UTF-8"));
      else envoyer(s, "404 Not Found", "text/plain", "Scanne de nouveau le code affiché.".getBytes("UTF-8"));
      return;
    }
    String quoi = chemin.substring(code.length() + 2);
    if (p[0].equals("GET") && FICHIERS.containsKey(quoi)) { envoyer(s, "200 OK", type(FICHIERS.get(quoi)), lire(suite.fichier(FICHIERS.get(quoi)))); return; }
    if (p[0].equals("GET") && quoi.equals("tele")) { envoyer(s, "200 OK", "application/json", etat.getBytes("UTF-8")); return; }
    // Le reste vient de notre page : un autre site ne peut pas ajouter cet en-tête.
    if (!p[0].equals("POST") || !"1".equals(h.get("x-sillon")) || !quoi.matches("cherche|demande|suivi|chante|note")) { envoyer(s, "404 Not Found", "text/plain", new byte[0]); return; }
    int n; try { n = Integer.parseInt(h.containsKey("content-length") ? h.get("content-length") : "0"); } catch (NumberFormatException x) { n = -1; }
    if (n < 0 || n > 2048) { envoyer(s, "413 Payload Too Large", "text/plain", new byte[0]); return; }
    byte[] corps = new byte[n]; for (int i = 0; i < n;) { int k = e.read(corps, i, n - i); if (k < 0 || System.nanoTime() > fin) return; i += k; }
    Map<String, String> x = new HashMap<String, String>();
    for (String kv : new String(corps, "UTF-8").split("&")) { int i = kv.indexOf('='); if (i > 0) x.put(kv.substring(0, i), URLDecoder.decode(kv.substring(i + 1), "UTF-8")); }
    String id = String.valueOf(suivante.incrementAndGet()); Attente a = new Attente(); attentes.put(id, a);
    try {
      suite.demande("window.demandeInvite && window.demandeInvite(" + cite(id) + "," + cite(quoi) + "," + cite(s.getInetAddress().getHostAddress()) + "," + cite(x.get("q")) + "," + cite(x.get("prenom")) + ")");
      a.pret.await(12, TimeUnit.SECONDS);
    } catch (InterruptedException i) { return; } finally { attentes.remove(id); }
    if (a.reponse == null) envoyer(s, "503 Service Unavailable", "text/plain", new byte[0]); else envoyer(s, "200 OK", "application/json", a.reponse.getBytes("UTF-8"));
  }

  /** Un texte d'invité, écrit de façon à ne jamais pouvoir devenir du code dans la page. */
  static String cite(String t) {
    StringBuilder b = new StringBuilder("\""); if (t == null) t = "";
    for (int i = 0; i < t.length() && i < 200; i++) { char c = t.charAt(i); if (Character.isLetterOrDigit(c) && c < 128 || c == ' ') b.append(c); else b.append(String.format("\\u%04x", (int) c)); }
    return b.append('"').toString();
  }
  private static String type(String n) { return n.endsWith(".html") ? "text/html; charset=utf-8" : n.endsWith(".js") ? "text/javascript; charset=utf-8" : n.endsWith(".css") ? "text/css; charset=utf-8" : n.endsWith(".woff2") ? "font/woff2" : "font/ttf"; }
  static byte[] lire(InputStream e) throws IOException { try { ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[16384]; for (int n; (n = e.read(b)) > 0;) o.write(b, 0, n); return o.toByteArray(); } finally { e.close(); } }
  private static void envoyer(Socket s, String etat, String type, byte[] c) throws IOException {
    boolean police = type.startsWith("font/");
    s.getOutputStream().write(("HTTP/1.1 " + etat + "\r\nContent-Type: " + type + "\r\nContent-Length: " + c.length + "\r\nContent-Security-Policy: " + CSP + "\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nCache-Control: " + (police ? "max-age=86400" : "no-store") + "\r\nConnection: close\r\n\r\n").getBytes("UTF-8"));
    s.getOutputStream().write(c); s.getOutputStream().flush();
  }

  /** Côté télé : trouve la tablette dans la maison, puis relit ce qu'elle affiche toutes les 4 s. */
  static final class Tele {
    interface Vu { void etat(String adresse, String json); }
    private volatile boolean fini; private final Vu vu; private final int port;
    Tele(Vu vu) { this(vu, PORT); }
    Tele(Vu vu, int port) { this.vu = vu; this.port = port; lancer("demandes-suivi", new Runnable() { @Override public void run() { suivre(); } }); }
    void arreter() { fini = true; }
    private void suivre() {
      String ou = null; int rates = 0; boolean montre = false;
      while (!fini) {
        try {
          if (ou == null) ou = trouver();
          if (ou != null) { String j = demander(ou); rates = 0; if (fini) return; montre = true; vu.etat("http://" + ou, j); }
        } catch (IOException e) { if (++rates >= 3) { rates = 0; ou = null; if (montre && !fini) { montre = false; vu.etat("", "{}"); } } }
        try { Thread.sleep(ou == null ? 8000 : 4000); } catch (InterruptedException e) { return; }
      }
    }
    private String trouver() throws IOException {
      DatagramSocket d = new DatagramSocket();
      try {
        d.setBroadcast(true); d.setSoTimeout(1500); byte[] q = CRI.getBytes("UTF-8");
        for (InetAddress a : Lien.diffusions()) try { d.send(new DatagramPacket(q, q.length, a, port)); } catch (IOException e) { /* réseau sans diffusion */ }
        byte[] b = new byte[64]; DatagramPacket p = new DatagramPacket(b, b.length);
        try { d.receive(p); } catch (SocketTimeoutException e) { return null; }
        String r = new String(b, 0, p.getLength(), "UTF-8");
        return r.matches(REPONSE + "[a-z0-9]{4}") ? p.getAddress().getHostAddress() + ":" + port + "/" + r.substring(REPONSE.length()) : null;
      } finally { d.close(); }
    }
    private static String demander(String ou) throws IOException {
      java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL("http://" + ou + "/tele").openConnection();
      c.setConnectTimeout(3000); c.setReadTimeout(3000); c.setUseCaches(false); c.setInstanceFollowRedirects(false);
      try { if (c.getResponseCode() != 200 || c.getContentLength() > 60000) throw new IOException("réponse"); return new String(lire(c.getInputStream()), "UTF-8"); } finally { c.disconnect(); }
    }
  }
}
