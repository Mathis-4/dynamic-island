// Tablette et télé : afficher une adresse et un code, puis attendre que le PC envoie le feu vert de Spotify.
import { preparerLien } from './spotify.js';
export const adresseLue = t => { const m = /^\D*((?:10|172|192)(?:\.\d{1,3}){3})\D+(\d{4})\D*$/.exec(t); return m && /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(m[1]) && m[1].split('.').every(n => n < 256) ? { ip: m[1], code: m[2] } : null; };
export async function attendreLien(fait, rate) {
  const { defi, finir } = await preparerLien(), code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 10000).padStart(4, '0');
  window.recuLien = async (id, c) => { try { await finir(id, c); fait(); } catch (e) { rate(e.message); } };
  window.lienFerme = () => rate('Trop d’essais avec un mauvais code. En voici un nouveau.');
  const adresse = window.Appareil.attendre(defi, code);
  if (!adresse) throw Error('Pas de Wi-Fi. Connecte cet appareil au même réseau que le PC, puis rouvre Sillon.');
  return { adresse, code };
}
