package app.sillon;
import java.io.*;
/** Fait tourner le vrai Demandes.java hors d'Android. « page » : sert les invités ; « tele » : cherche la tablette. Un ordre par ligne sur l'entrée. */
public class EssaiDemandes {
  public static void main(final String[] a) throws Exception {
    if (a[0].equals("tele")) { new Demandes.Tele(new Demandes.Tele.Vu() { @Override public void etat(String ou, String j) { System.out.println("etat\t" + ou + "\t" + j); } }); System.in.read(); return; }
    Demandes d = new Demandes(a[1], new Demandes.Suite() {
      @Override public void demande(String js) { synchronized (System.out) { System.out.println("demande\t" + js); } }
      @Override public InputStream fichier(String n) throws IOException { return new FileInputStream(n.startsWith("polices/") ? a[3] + "/" + n.substring(8) : a[2] + "/" + n); }
    });
    System.out.println("pret"); BufferedReader r = new BufferedReader(new InputStreamReader(System.in, "UTF-8"));
    for (String l; (l = r.readLine()) != null;) { String[] p = l.split("\t", 3); if (p[0].equals("rep")) d.repondre(p[1], p[2]); if (p[0].equals("etat")) d.etat(p[2]); if (p[0].equals("fermer")) { d.fermer(); return; } }
  }
}
