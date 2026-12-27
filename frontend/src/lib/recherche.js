/* Recherche tolérante : accents, majuscules et ordre des mots ignorés ; matricule avec ou sans tirets. */
export const norm = (s) => String(s ?? "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[’]/g, "'").toLowerCase();
const compact = (s) => s.replace(/[\s\-_.]/g, "");

/** Vrai si chaque mot de la recherche se trouve dans l'un des textes, ou si le matricule correspond. */
export function trouve(q, textes, matricules = []) {
  const n = norm(q).trim();
  if (!n) return true;
  const foin = norm([...textes, ...matricules].filter(Boolean).join(" "));
  if (n.split(/\s+/).every((mot) => foin.includes(mot))) return true;
  const c = compact(n);
  return c.length >= 3 && matricules.some((m) => m && compact(norm(m)).includes(c));
}
