/* Marque de l'université du compte : en tête du menu, en haut de l'écran et sur l'accueil (src/lib/apparence.js). */
import React from "react";
import { Icon } from "./ui.jsx";
import { teintes, useApparence } from "../lib/apparence.js";

export function LogoUniversite({ className = "" }) {
  const { f, logo } = useApparence();
  return <span className={`un-logo ${className}${logo ? " has" : ""}`} style={teintes(f)}>{logo ? <img src={logo} alt="" /> : <span className="un-sig" translate="no">{f.sigle.slice(0, 7)}</span>}</span>;
}

/** Page d'un module que l'université n'a pas ouvert (ancien lien, notification, favori). */
export function ModuleFerme() {
  return (
    <div className="vl-deny menu-ferme"><Icon name="lock" /><h1>Module fermé</h1>
      <p className="muted">Votre université n’a pas ouvert ce module. Vos données restent enregistrées.</p>
      <div><a className="btn btn-ghost" href="#/tableau">Retour à l’accueil</a></div>
    </div>
  );
}

export function AccueilUniversite() {
  const { f, banniere } = useApparence();
  if (!f) return null;
  const lieu = [f.adresse, f.ville].filter(Boolean).join(", "), web = /^https?:\/\//i.test(f.site_web) && f.site_web;
  return (
    <section className={`ue${banniere ? " ph-oui" : ""}`} style={teintes(f)} aria-label={f.nom}>
      {banniere && <img className="ue-ban" src={banniere} alt="" />}
      <div className="ue-corps">
        <LogoUniversite className="ue-logo" />
        <div className="ue-txt"><b translate="no">{f.nom}</b>{f.slogan && <span translate="no">{f.slogan}</span>}</div>
      </div>
      {(f.accueil || f.adresse || f.telephone || f.email || web) && <div className="ue-bas">
        {f.accueil && <p translate="no">{f.accueil}</p>}
        <div className="ue-liens">
          {f.telephone && <a href={`tel:${f.telephone.replace(/[^+\d]/g, "")}`}>{f.telephone}</a>}
          {f.email && <a href={`mailto:${f.email}`}>{f.email}</a>}
          {web && <a href={web} target="_blank" rel="noopener noreferrer"><Icon name="globe" />Site web</a>}
          {lieu && <span translate="no">{lieu}</span>}
        </div></div>}
    </section>
  );
}
