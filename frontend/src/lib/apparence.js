/* Apparence de l'université du compte : logo, bannière et couleurs, sur tous les écrans (docs/universites.md).
   Les couleurs choisies par l'université sont gardées dans leur teinte, mais éclaircies ou foncées jusqu'à rester lisibles, de jour comme de nuit. */
import { useEffect, useLayoutEffect, useSyncExternalStore } from "react";

export const DEFAUT = { couleur_principale: "#533AFD", couleur_secondaire: "#182659", couleur_accent: "#F7C918" };
const BLANC = "#FFFFFF", NOIR = "#000000", SURFACE = "#0B2440"; // SURFACE : fond des cartes en mode nuit (css/design.css)

const rvb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const lumiere = (h) => { const [r, g, b] = rvb(h).map((x) => { const v = x / 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
export const contraste = (a, b) => { const [x, y] = [lumiere(a), lumiere(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };
/** Part k de la couleur b dans la couleur a. */
export const melange = (a, b, k) => { const B = rvb(b); return "#" + rvb(a).map((v, i) => Math.round(v + (B[i] - v) * k).toString(16).padStart(2, "0")).join("").toUpperCase(); };
/** La couleur, tirée vers « vers » juste assez pour être lisible sur ce fond. */
export function lisible(c, fond, mini, vers) {
  for (let k = 0; k <= 1; k += 0.04) { const x = melange(c, vers, k); if (contraste(x, fond) >= mini) return x; }
  return vers;
}

/** La même teinte, plus lumineuse : éclaircir une couleur sombre avec du blanc seul la rendrait grise. */
const vive = (h) => { const c = rvb(h), m = Math.max(...c, 1); return m > 205 ? h : melange(h, "#" + c.map((v) => Math.round((v * 205) / m).toString(16).padStart(2, "0")).join(""), 0.75); };

/** Blanc ou noir : la couleur de texte la plus lisible sur ce fond. */
export const encre = (h) => (contraste(BLANC, h) >= contraste(NOIR, h) ? BLANC : NOIR);
const trois = (f) => Object.keys(DEFAUT).map((k) => (/^#[0-9a-f]{6}$/i.test(f[k] || "") ? f[k] : DEFAUT[k]));
export const teintes = (f) => { const [p, s, a] = trois(f); return { "--u1": p, "--u1t": encre(p), "--u2": s, "--u2t": encre(s), "--u3": a, "--u3t": encre(a) }; };

/** Carte de membre : toujours foncée, textes clairs. */
export function teintesCarte(f) {
  const [p, s, a] = trois(f), fond = lisible(s, BLANC, 7, NOIR);
  return { "--mc-fond": fond, "--mc-rond": lisible(p, BLANC, 5, NOIR), "--mc-accent": lisible(a, fond, 5, BLANC), "--mc-doux": melange(BLANC, fond, 0.14) };
}

/** Couleurs d'action du site (boutons, liens, menus choisis) pour le jour et la nuit. */
export function palette(f) {
  if (!/^#[0-9a-f]{6}$/i.test(f.couleur_principale || "")) return null;
  const [p, s] = trois(f);
  // Un jaune ou un gris clair ne porte pas de texte blanc : la couleur secondaire prend alors les boutons, si elle est plus foncée.
  const c = contraste(p, BLANC) < 2.2 && contraste(s, BLANC) > 3 ? s : p;
  const jour = melange(c, BLANC, 0.88), nuit = melange(c, SURFACE, 0.68);
  const action = lisible(c, jour, 4.8, NOIR), v = vive(c), clair = lisible(v, nuit, 6, BLANC);
  // Bouton plein la nuit : assez foncé pour son texte blanc, assez clair pour se détacher de la carte.
  const plein = lisible(lisible(c, SURFACE, 2, BLANC), BLANC, 4.6, NOIR);
  return {
    jour: { indigo: action, "indigo-hover": melange(action, NOIR, 0.14), wash: jour, ledger: melange(c, BLANC, 0.95), lilac: melange(c, BLANC, 0.78), lavender: melange(c, BLANC, 0.6), ton: jour, surton: lisible(c, jour, 7, NOIR), "ind-blue": action, "ind-line": melange(c, BLANC, 0.78) },
    nuit: { indigo: clair, "indigo-hover": melange(clair, BLANC, 0.3), fill: plein, "fill-hover": melange(plein, NOIR, 0.12), wash: nuit, lilac: melange(c, SURFACE, 0.5), lavender: melange(c, SURFACE, 0.35), ton: nuit, surton: lisible(v, nuit, 8, BLANC), "ind-blue": clair, "ind-line": melange(c, SURFACE, 0.5) },
  };
}
const regle = (qui, o) => `${qui}{${Object.entries(o).map(([k, v]) => `--${k}:${v}`).join(";")}}`;

/* ── Fiche du compte connecté : une lecture à l'entrée, gardée pour l'affichage immédiat la fois suivante ── */
const CLE = "stepup.apparence", abonnes = new Set();
let etat = { email: "", f: null, logo: "", banniere: "" };
const poser = (x) => { etat = { ...etat, ...x }; abonnes.forEach((n) => n()); };
const oublier = (u) => u && URL.revokeObjectURL(u);

async function image(quoi, f) {
  const avant = etat[quoi], { email } = etat;
  const r = f && f[quoi] ? await window.SUApi.blob(f[quoi]) : null;
  if (etat.email !== email) return;
  if (r && !r.ok) return; // réseau coupé : l'image déjà affichée reste
  poser({ [quoi]: r ? URL.createObjectURL(r.blob) : "" }); oublier(avant);
}
export async function relireApparence() {
  const { email } = etat;
  if (!email || !window.SUApi) return;
  const r = await window.SUApi.get("/universites/apparence/");
  if (!r.ok || etat.email !== email) return;
  const f = r.data.fiche, avant = etat.f || {};
  poser({ f });
  try { localStorage.setItem(CLE, JSON.stringify({ email, f })); } catch (_) {}
  for (const q of ["logo", "banniere"]) if (!etat[q] || (f || {})[q] !== avant[q]) image(q, f);
}
function entrer(email) {
  if (etat.email === email) return;
  oublier(etat.logo); oublier(etat.banniere);
  let f = null;
  try { const x = JSON.parse(localStorage.getItem(CLE)); if (x && x.email === email) f = x.f; else localStorage.removeItem(CLE); } catch (_) {}
  poser({ email, f, logo: "", banniere: "" });
}

/** { f, logo, banniere } : f vaut null tant que le compte n'a pas d'université active. */
export const useApparence = () => useSyncExternalStore((n) => { abonnes.add(n); return () => abonnes.delete(n); }, () => etat);

/** Modules fermés par l'université du compte (backend/universites/modules.py) : leurs pages quittent le menu et l'accueil. */
const PAGES = { stage: ["/stage-academique", "/universite/codes", "/universite/cotations", "/stages/messages"], rendezvous: ["/rendez-vous"], elections: ["/elections"], sondages: ["/sondages"], points: ["/points"] };
export const moduleFerme = (chemin) => ((etat.f && etat.f.modules_fermes) || []).some((m) => (PAGES[m] || []).includes(chemin.replace(/^#/, "").split("?")[0]));

/** À poser une fois, dans la coque de l'espace connecté. « etape » change quand l'inscription ou l'université change. */
export function useCouleursUniversite(email, etape) {
  const a = useApparence();
  useLayoutEffect(() => { entrer(email || ""); }, [email]);
  useLayoutEffect(() => () => entrer(""), []);
  useEffect(() => { relireApparence(); }, [email, etape]);
  useEffect(() => { // retour sur l'onglet : un module a pu être ouvert ou fermé entre-temps (5 minutes au moins entre deux lectures)
    let lu = Date.now();
    const h = () => { if (!document.hidden && Date.now() - lu > 300000) { lu = Date.now(); relireApparence(); } };
    document.addEventListener("visibilitychange", h); return () => document.removeEventListener("visibilitychange", h);
  }, []);
  useLayoutEffect(() => {
    const h = document.documentElement, p = a.f && palette(a.f);
    if (!p) return undefined;
    const s = document.createElement("style");
    s.textContent = regle('html[data-uni][data-uni][data-read]:not([data-read="night"])', p.jour) + regle('html[data-uni][data-uni][data-read="night"][data-read]', p.nuit);
    document.head.appendChild(s); h.setAttribute("data-uni", "");
    return () => { s.remove(); h.removeAttribute("data-uni"); };
  }, [a.f && a.f.couleur_principale, a.f && a.f.couleur_secondaire]);
  return a;
}
