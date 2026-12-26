// Inviter un camarade : lien par WhatsApp, puis points rouges (inscrit), verts (confirmé par le CP) et versés (actif depuis un mois).
import React, { useEffect, useState } from 'react';
import { api } from './client.js';
import { frDate, informer, signaler } from './outils.jsx';

const lien = (code) => `${window.location.origin}/app.html#/inscription?invite=${code}`;
const ETATS = {
  ROUGE: ['En attente du CP', 'rouge', 'Le point sera gagné quand son chef de promotion l’aura confirmé(e) dans l’auditoire.'],
  VERT: ['Gagné, pas encore utilisable', 'vert', ''],
  BUDGET: ['Gagné, en attente du budget', 'vert', 'Le point arrivera tout seul dès que STEP-Up aura approvisionné son budget.'],
  VERSE: ['Dans vos points', 'verse', ''],
};
const vert = (c) => `Utilisable à partir du ${frDate(c.utilisable_le)} si votre camarade est actif : connecté au moins 3 semaines sur les 4 dernières (${c.semaines}/4) et ${c.participe ? 'a déjà participé ✓' : 'une participation ou une invitation à son tour'}.`;

export default function Inviter() {
  const [x, setX] = useState(null);
  useEffect(() => { api('/espace/invitations').then(setX).catch(signaler); }, []);
  if (!x) return <p className="mp-note">Chargement…</p>;
  const url = lien(x.code), texte = `Rejoins-moi sur STEP-Up : stages, emplois et activités pour les étudiants. Inscris-toi avec ton université ici :\n${url}`;
  const copier = () => navigator.clipboard.writeText(url).then(() => informer('Lien copié'), () => informer(url));
  return (<>
    <section className="mp-sec">
      <h2>Inviter un camarade</h2>
      <p className="mp-note">Envoyez votre lien. Votre camarade s’inscrit et remplit le formulaire avec son université. Vous gagnez {x.points_par_invitation} point par personne.</p>
      <div className="mp-row"><a className="btn btn-primary" href={'https://wa.me/?text=' + encodeURIComponent(texte)} target="_blank" rel="noopener noreferrer">Inviter par WhatsApp</a>
        <button type="button" className="btn btn-ghost" onClick={copier}>Copier le lien</button></div>
    </section>
    <section className="mp-sec">
      <h2>Mes points d’invitation</h2>
      <div className="points-chiffres">
        <div className="points-case inv-rouge"><b>{x.rouges}</b><span>en attente : bientôt gagnés</span></div>
        <div className="points-case inv-vert"><b>{x.verts}</b><span>gagnés, pas encore utilisables</span></div>
        <div className="points-case"><b>{x.verses}</b><span>ajoutés à vos points</span></div>
      </div>
      {!x.camarades.length ? <p className="mp-note m0">Personne ne s’est encore inscrit avec votre lien.</p> : (
        <ul className="historique-points">{x.camarades.map((c) => (
          <li key={c.id}><span className={'pts inv-' + ETATS[c.etat][1]}>{c.points}</span>
            <span><b>{c.nom}</b> · <span className={'inv-' + ETATS[c.etat][1]}>{ETATS[c.etat][0]}</span><small>{c.etat === 'VERT' ? vert(c) : ETATS[c.etat][2] || 'Inscrit(e) le ' + frDate(c.inscrit_le)}</small></span></li>))}
        </ul>)}
      <p className="mp-note m0 mt10">Si votre camarade reste inactif, le point reste ici, inutilisable. Il rejoint vos points dès que votre camarade devient actif.</p>
    </section>
  </>);
}
