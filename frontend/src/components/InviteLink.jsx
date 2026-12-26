/* Lien d'invitation (points) : #/inscription?invite=CODE. Le code est gardé sur l'appareil pendant l'inscription,
   puis envoyé une seule fois quand le nouvel étudiant est connecté. API : backend/points (espace/parrain, invitation). */
import React, { useEffect, useState } from "react";
import { useLocation } from "react-router-dom";
import { toast } from "./feedback.jsx";

const KEY = "stepup.invite";
const garder = (v) => { try { v ? localStorage.setItem(KEY, v) : localStorage.removeItem(KEY); } catch { /* navigation privée */ } };

/** Page d'inscription : qui invite. */
export function InviteBanner() {
  const loc = useLocation(), [prenom, setPrenom] = useState("");
  const code = (new URLSearchParams(loc.search).get("invite") || "").toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12);
  useEffect(() => {
    if (!code) return;
    garder(code);
    fetch(`/api/points/invitation/${code}/`).then((r) => (r.ok ? r.json() : null)).then((d) => { if (d) setPrenom(d.prenom); else garder(""); }).catch(() => {});
  }, [code]);
  return prenom ? <p className="auth-sub" role="status"><b data-i18n-skip="">{prenom}</b> vous invite sur STEP-Up. Remplissez le formulaire avec votre université.</p> : null;
}

/** Espace connecté : relie le nouvel étudiant à la personne qui l'a invité. */
export default function InviteLink() {
  const me = window.SU.current(), role = me && me.role;
  useEffect(() => {
    let code = "";
    try { code = localStorage.getItem(KEY) || ""; } catch { /* navigation privée */ }
    if (!code || !role || !window.SUApi) return;
    if (role !== "etudiant") { garder(""); return; }
    window.SUApi.send("POST", "/points/espace/parrain/", { code }).then((r) => {
      if (r.ok) toast(`Invitation de ${r.data.parrain} enregistrée`);
      if (r.ok || [404, 409, 422].includes(r.status)) garder(""); // sinon (réseau, profil à compléter) : nouvel essai plus tard
    });
  }, [role]);
  return null;
}
