package app.sillon;
/** Fait tourner le vrai Lien.java hors d'Android, pour l'essai : écrit sur la sortie ce que l'appli recevrait. */
public class Essai {
  public static void main(String[] a) throws Exception {
    new Lien(a[0], a[1], new Lien.Suite() {
      @Override public void recu(String client, String code) { System.out.println("recu " + client + " " + code); }
      @Override public void trop() { System.out.println("trop"); }
    });
    System.out.println("pret"); Thread.sleep(60000);
  }
}
