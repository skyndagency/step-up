/* Accueil de l'étudiant validé dont la promotion n'a pas encore de CP : le chemin vers la candidature. */
import React, { useEffect, useState } from "react";
import { Icon } from "./ui.jsx";

export function CpInvite() {
  const [open, setOpen] = useState(false);
  useEffect(() => {
    let alive = true; const api = window.SUApi;
    if (api && api.connected) api.get("/auditoires/me/").then((r) => { if (alive && r.ok) setOpen(!!r.data.cp_open); });
    return () => { alive = false; };
  }, []);
  if (!open) return null;
  return (
    <section className="card cp-inv"><div className="ci"><Icon name="users" /></div>
      <div><h2>Votre promotion n’a pas encore de CP ?</h2><p className="muted">Portez-vous candidat : confirmez votre promotion, puis touchez « Me porter candidat ». La Coordination STEP-Up valide chaque chef.</p></div>
      <a className="btn btn-primary" href="#/e-valve?t=auditoire">Devenir chef de promotion</a></section>
  );
}
