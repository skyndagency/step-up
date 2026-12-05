/* Mise en forme (dates, nombres, échappement) et événements globaux de l'application.
   Source unique des petits utilitaires autrefois recopiés dans chaque page. */

/** Locale des dates selon la langue d'interface (chiffres latins aussi en arabe, comme le reste de l'interface). */
const LOCALES = { fr: "fr-FR", en: "en-GB", ar: "ar-u-nu-latn", zh: "zh-CN" };
export const LOC = () => LOCALES[window.SUi18n && window.SUi18n.lang] || "fr-FR";

/** Une journée en millisecondes. */
export const DAY = 864e5;
/** Horodatage d'une date ISO (NaN si vide). */
export const ts = (d) => (d ? new Date(d).getTime() : NaN);

export const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
export const pad2 = (n) => String(n).padStart(2, "0");
/** Suffixe de pluriel : pl(2) → "s". */
export const pl = (n, s = "s") => (n > 1 ? s : "");
/** Date locale AAAA-MM-JJ (sans décalage UTC). */
export const isoDate = (d) => `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
/** Date AAAA-MM-JJ dans n jours (UTC, comme les champs <input type="date"> d'origine). */
export const inDays = (n) => new Date(Date.now() + n * DAY).toISOString().slice(0, 10);

/** « 5 décembre 2026 » ; une date seule (AAAA-MM-JJ) est lue à midi local pour éviter le jour précédent. */
export const day = (s) => (s ? new Date(s.length === 10 ? s + "T12:00" : s).toLocaleDateString(LOC(), { day: "numeric", month: "long", year: "numeric" }) : "—");
/** « aujourd’hui », « hier », « il y a 3 j ». */
export const since = (d0) => { const d = Math.floor((Date.now() - new Date(d0)) / DAY); return d <= 0 ? "aujourd’hui" : d === 1 ? "hier" : `il y a ${d} j`; };

export function fmt(iso) {
  if (!iso) return "Jamais";
  const d = new Date(iso), n = new Date();
  if (d.toDateString() === n.toDateString()) return d.toLocaleTimeString(LOC(), { hour: "2-digit", minute: "2-digit" });
  if (new Date(n - DAY).toDateString() === d.toDateString()) return "Hier";
  return d.toLocaleDateString(LOC(), { day: "numeric", month: "short", year: d.getFullYear() !== n.getFullYear() ? "numeric" : undefined });
}
export const fmtLong = (iso) => (iso ? new Date(iso).toLocaleString(LOC(), { dateStyle: "long", timeStyle: "short" }) : "Jamais");

/** Ouvre la fenêtre « Nouveau message » (écoutée par la page Messages). */
export const compose = (init = {}) => window.dispatchEvent(new CustomEvent("su:compose", { detail: init }));
/** Demande aux écrans abonnés (useSUData) de se rafraîchir après une action. */
export const refresh = () => window.dispatchEvent(new Event("su:refresh"));
