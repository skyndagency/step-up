import React from "react";
import { flushSync } from "react-dom";
import { createRoot } from "react-dom/client";
import { CVSheet } from "./lib/cvcore.jsx";

/* Page publique d'un CV (cv.html, servie sur /cv/{slug}) : même rendu que l'éditeur, via le composant React CVSheet. */
(async () => {
  const SU = await window.SU.ready(), root = document.getElementById("root");
  const slug = (location.pathname.match(/\/cv\/([a-z0-9-]+)/) || [])[1] || new URLSearchParams(location.search).get("slug") || "";
  const toast = (t) => { const d = document.createElement("div"); d.className = "toast"; d.innerHTML = "<i></i><span></span>"; d.lastChild.textContent = t; document.getElementById("toasts").appendChild(d); setTimeout(() => d.remove(), 2600); };
  const view = createRoot(root);
  const msg = (title, text) => view.render(
    <div className="msg rv"><svg className="ico" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.3"><rect x="5" y="10" width="14" height="10" rx="1" /><path d="M8 10V7a4 4 0 0 1 8 0v3" /></svg>
      <h1>{title}</h1><p>{text}</p><a className="btn btn-ghost" href="/index.html">Découvrir STEP-Up</a></div>);

  // Équivalent de GET /api/public/cv/:slug — renvoie toujours la dernière version enregistrée
  // En ligne, le CV vient du serveur ; le prototype local (sans serveur) garde la lecture sur l'appareil.
  let r = null;
  if (slug) {
    try {
      const res = await fetch(`/api/cv/public/${slug}/`, { headers: { Accept: "application/json" } });
      if (res.ok) r = { cv: (await res.json()).cv, owner: false };
      else if (res.status === 404 && (res.headers.get("content-type") || "").includes("json")) r = { private: true };
    } catch (_) { /* serveur injoignable : lecture locale */ }
    if (!r) r = SU.CV.bySlug(slug);
  }
  // Même message pour « introuvable » et « privé » : on ne révèle pas l'existence d'un CV privé.
  if (!r || r.private) { msg("CV non disponible", "Ce CV n’existe pas ou son auteur ne l’a pas rendu public."); return; }

  const cv = r.cv, name = cv.personal.full_name || "CV";
  document.title = `${name} · CV · STEP-Up`;
  const who = document.getElementById("who"); who.textContent = "CV de "; const b = document.createElement("b"); b.textContent = name; who.appendChild(b);
  const upd = cv.updated_at ? new Date(cv.updated_at).toLocaleString("fr-FR", { dateStyle: "long", timeStyle: "short" }) : "—";
  flushSync(() => view.render(<>
    <div className="cv-public-meta"><span>Mis à jour le {upd}{cv.version ? " · version " + cv.version : ""}</span>{r.owner && <span className="owner">{cv.is_public ? "Vous voyez votre CV public" : "Aperçu propriétaire : ce CV est privé"}</span>}</div>
    <div className="fit" id="fit"><div className="scale" id="scale"><CVSheet cv={cv} photoSrc={SU.CV.photoSrc(cv.passport_photo_url)} placeholder={false} /></div></div>
  </>));
  const fit = document.getElementById("fit"), scale = document.getElementById("scale");
  function size() { const s = Math.min(1, (innerWidth - 24) / 794), h = scale.firstElementChild.offsetHeight; scale.style.transform = `scale(${s})`; fit.style.width = 794 * s + "px"; fit.style.height = h * s + "px"; }
  size(); addEventListener("resize", size);
  const pdf = document.getElementById("pdf"), copy = document.getElementById("copy");
  pdf.hidden = copy.hidden = false;
  pdf.onclick = () => { document.title = "CV - " + name; window.print(); };
  copy.onclick = async () => { try { await navigator.clipboard.writeText(location.href); toast("Lien copié"); } catch (_) { toast(location.href); } };
  addEventListener("storage", (e) => { if (e.key && e.key.startsWith("stepup.db")) location.reload(); }); // suit les mises à jour en direct
})();
