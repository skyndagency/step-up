/* Module Points (backend/points, docs/points.md).
   · Étudiant (/points) : solde, missions, événements, opportunités, échanges, invitations.
   · Coordination et super administrateur (/coord/points) : budgets, barème, missions, événements, contrôle d'entrée, échanges. */
import React, { useEffect, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { api } from "../points/client.js";
import EspacePoints from "../points/EspacePoints.jsx";
import GestionPoints from "../points/GestionPoints.jsx";
import "../points/points.css";

function Cadre({ titre, texte, surtitre, role, children }) {
  const [moi, setMoi] = useState(null), [err, setErr] = useState(""), [q, setQ] = useSearchParams();
  useEffect(() => { api("/moi").then(setMoi).catch((e) => setErr(e.message)); }, []);
  const onglet = q.get("tab"), choisir = (k) => setQ({ tab: k }, { replace: true });
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">{surtitre}</span><h1>{titre}</h1><p>{texte}</p></div></div>
      <div className="mp">
        {err ? <p className="emsg" role="alert">{err}</p> : !moi ? <p className="mp-note">Chargement…</p>
          : !moi[role] ? <p className="encart m0">Cette page n’est pas ouverte à votre compte.</p> : children({ moi, onglet, choisir })}
      </div>
    </div>
  );
}

export const PointsStudent = () => (
  <Cadre role="membre" surtitre="Engagement" titre="Mes points" texte="Rendez service, participez, et utilisez vos points pour les opportunités, les événements et les échanges.">
    {({ moi, onglet, choisir }) => (moi.membre.statut === "VALIDE" ? <EspacePoints onglet={onglet} choisir={choisir} />
      : <p className="encart m0">Votre inscription n’est pas encore validée : vos points s’ouvriront juste après.</p>)}
  </Cadre>
);
export const PointsCoord = () => (
  <Cadre role="gestionnaire" surtitre="Engagement" titre="Points des étudiants" texte="STEP-Up et la coordination de chaque université décident et suivent ensemble : missions, événements, échanges et budgets.">
    {({ moi, onglet, choisir }) => <GestionPoints moi={moi} onglet={onglet} choisir={choisir} />}
  </Cadre>
);
