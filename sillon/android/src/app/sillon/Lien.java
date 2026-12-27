package app.sillon;

import java.io.IOException;
import java.io.InputStream;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URLDecoder;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

/**
 * Relie l'appareil au compte, depuis Sillon sur le PC. Ouvert seulement tant que l'écran « Relier ton compte » est affiché.
 * Il ne donne que l'empreinte du secret, et ne reçoit qu'un code que lui seul peut utiliser : rien de lisible ne sert à un autre.
 */
final class Lien {
  interface Suite { void recu(String client, String code); void trop(); }
  static final int PORT = 47822;
  private final ServerSocket porte;
  private final String defi, code;
  private final Suite suite;
  private int essais;

  Lien(String defi, String code, Suite suite) throws IOException {
    this.defi = defi; this.code = code; this.suite = suite;
    porte = new ServerSocket();
    porte.setReuseAddress(true);
    porte.bind(new java.net.InetSocketAddress(PORT));
    Thread t = new Thread(new Runnable() { @Override public void run() { servir(); } }, "lien");
    t.setDaemon(true);
    t.start();
  }
  void fermer() { try { porte.close(); } catch (IOException e) { /* déjà fermé */ } }

  private void servir() {
    while (!porte.isClosed()) {
      Socket s;
      try { s = porte.accept(); } catch (IOException e) { return; }
      try { s.setSoTimeout(3000); repondre(s); } catch (IOException e) { /* visiteur parti */ } catch (RuntimeException e) { /* demande mal écrite */ }
      try { s.close(); } catch (IOException e) { /* déjà fermé */ }
    }
  }

  private void repondre(Socket s) throws IOException {
    InputStream e = s.getInputStream();
    StringBuilder b = new StringBuilder();
    while (b.length() < 8192 && b.indexOf("\r\n\r\n") < 0) { int c = e.read(); if (c < 0) return; b.append((char) c); }
    String[] lignes = b.toString().split("\r\n");
    String[] p = lignes[0].split(" ");
    String origine = "";
    for (String l : lignes) if (l.toLowerCase(java.util.Locale.ROOT).startsWith("origin:")) origine = l.substring(7).trim();
    // Seule la page de Sillon sur le PC peut parler ici, pas un site ouvert dans un navigateur de la maison.
    if (p.length < 2 || !origine.equals(Principale.ORIGINE)) { envoyer(s, "403 Forbidden", ""); return; }
    if (p[0].equals("OPTIONS")) { envoyer(s, "204 No Content", ""); return; }
    int q = p[1].indexOf('?');
    String chemin = q < 0 ? p[1] : p[1].substring(0, q);
    Map<String, String> x = new HashMap<String, String>();
    if (q >= 0) for (String kv : p[1].substring(q + 1).split("&")) { int i = kv.indexOf('='); if (i > 0) x.put(kv.substring(0, i), URLDecoder.decode(kv.substring(i + 1), "UTF-8")); }
    if (!p[0].equals("GET")) { envoyer(s, "405 Method Not Allowed", ""); return; }
    if (!code.equals(x.get("code"))) {
      envoyer(s, "403 Forbidden", "");
      if (++essais >= 8) { fermer(); suite.trop(); }
      return;
    }
    if (chemin.equals("/sillon/defi")) { envoyer(s, "200 OK", defi); return; }
    String client = x.get("client"), c = x.get("c");
    if (chemin.equals("/sillon/relier") && client != null && client.matches("[0-9a-fA-F]{32}") && c != null && c.matches("[\\w.~-]{10,2000}")) { envoyer(s, "200 OK", "ok"); fermer(); suite.recu(client, c); return; }
    envoyer(s, "404 Not Found", "");
  }

  private static void envoyer(Socket s, String etat, String corps) throws IOException {
    byte[] c = corps.getBytes("UTF-8");
    s.getOutputStream().write(("HTTP/1.1 " + etat + "\r\nContent-Type: text/plain\r\nContent-Length: " + c.length + "\r\nAccess-Control-Allow-Origin: " + Principale.ORIGINE + "\r\nAccess-Control-Allow-Private-Network: true\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n").getBytes("UTF-8"));
    s.getOutputStream().write(c);
    s.getOutputStream().flush();
  }

  /** Où crier pour être entendu de toute la maison. */
  static java.util.List<InetAddress> diffusions() throws IOException {
    java.util.List<InetAddress> l = new java.util.ArrayList<InetAddress>(); l.add(InetAddress.getByName("255.255.255.255"));
    for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) { if (!n.isUp() || n.isLoopback()) continue; for (java.net.InterfaceAddress a : n.getInterfaceAddresses()) if (a.getBroadcast() != null) l.add(a.getBroadcast()); }
    return l;
  }

  /** L'adresse de l'appareil sur le réseau de la maison (Wi-Fi ou câble), vide sans réseau. */
  static String adresse() {
    String autre = "";
    try {
      for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) {
        if (!n.isUp() || n.isLoopback() || n.isPointToPoint()) continue;
        for (InetAddress a : Collections.list(n.getInetAddresses())) if (a instanceof Inet4Address && a.isSiteLocalAddress()) { if (n.getName().startsWith("wlan") || n.getName().startsWith("eth")) return a.getHostAddress(); autre = a.getHostAddress(); }
      }
    } catch (IOException e) { /* pas de réseau */ }
    return autre;
  }
}
