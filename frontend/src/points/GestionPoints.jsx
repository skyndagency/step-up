// Administration des points : missions, événements, informations, échanges, récompenses, ajustements, comptes
import React, { useContext, useEffect, useState } from 'react';
import { api, devise, montant as fc, nomAction } from './client.js';
import { confirmer, demander, signaler, frDate, frDateHeure, Onglets, Photo } from './outils.jsx';
import Budgets from './Budgets.jsx';
import Controle from './Controle.jsx';
import Conseil, { Agent, ChampUniversite, EtatConseil } from './Conseil.jsx';

const ONGLETS = [['conseil', 'Conseil'], ['budgets', 'Budgets et barème'], ['missions', 'Missions'], ['presences', 'Événements'], ['payants', 'Événements payants'], ['controle', 'Contrôle d’entrée'], ['informations', 'Informations'], ['opportunites', 'Opportunités'], ['paiements', 'Échanges en argent'], ['regles', 'Récompenses'], ['ajustements', 'Ajustements'], ['membre', 'Compte d’un membre'], ['bareme', 'Réglages']];
const STATUT_MISSION = { BROUILLON: 'Brouillon', OUVERTE: 'Ouverte aux inscriptions', FERMEE: 'Inscriptions fermées', TERMINEE: 'Terminée', ANNULEE: 'Annulée' };
const NOTES = [['ABSENT', 'Absent · 0'], ['PARTIEL', 'Partiel · ½'], ['CONFORME', 'Conforme · 1'], ['EXCELLENT', 'Excellent · 1,25']];
/** moi : la réponse de /moi (droits de la personne connectée). */
export default function GestionPoints({ moi, onglet: o, choisir: setOnglet }) {
  const g = moi.gestionnaire;
  const L = g.controle ? ONGLETS : ONGLETS.filter(([k]) => k !== 'controle');
  const onglet = L.some(([k]) => k === o) ? o : 'conseil';
  if (!g.admin) return <Controle />;
  return (
    <Agent.Provider value={g}><div className="pile">
      <Onglets liste={L} actif={onglet} choisir={setOnglet} nom="Rubriques des points" />
      {!g.gerer && <p className="encart m0">Consultation seule : vos tâches ne permettent pas de modifier les points.</p>}
      {onglet === 'conseil' && <Conseil aller={setOnglet} />}
      {onglet === 'budgets' && <Budgets moi={g} />}
      {onglet === 'missions' && <Missions />}
      {onglet === 'presences' && <Presences aller={setOnglet} />}
      {onglet === 'payants' && <Presences type="PAYANT" aller={setOnglet} />}
      {onglet === 'controle' && <Controle />}
      {onglet === 'informations' && <Informations />}
      {onglet === 'opportunites' && <Opportunites />}
      {onglet === 'paiements' && <Paiements />}
      {onglet === 'regles' && <Regles />}
      {onglet === 'ajustements' && <Ajustements />}
      {onglet === 'membre' && <CompteMembre />}
      {onglet === 'bareme' && <Bareme />}
    </div></Agent.Provider>
  );
}

// ---------------- Informations ----------------
const FIAB = { VRAIE: 'Vraie', PARTIELLE: 'En partie vraie', NON_VERIFIABLE: 'Non vérifiable', FAUSSE: 'Fausse' };
const VIDE_INFO = { matricule: '', reference: '', fiabilite: 'VRAIE', importance: '1' };
function Informations() {
  const [liste, setListe] = useState(null);
  const [f, setF] = useState(VIDE_INFO);
  const [msg, setMsg] = useState('');
  const charger = () => api('/gestion/informations').then(setListe).catch((x) => setMsg(x.message));
  useEffect(() => { charger(); }, []);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const noter = async (e) => {
    e.preventDefault(); setMsg('');
    try { const r = await api('/gestion/informations', { method: 'POST', body: { ...f, importance: +f.importance } }); setMsg(`Note enregistrée : ${r.points_total} point(s) pour cette information.`); setF(VIDE_INFO); charger(); }
    catch (x) { setMsg(x.message); }
  };
  return (
    <section className="mp-sec">
      <h3>Noter une information</h3>
      <p className="mp-note">Points = base du barème × fiabilité × importance. Une fausse information fait perdre des points. Renoter la même référence corrige la note : seule la différence est écrite.</p>
      <form className="form-mission" onSubmit={noter}>
        <div className="mp-row">
          <label className="f">Matricule du membre<input value={f.matricule} onChange={set('matricule')} /></label>
          <label className="f">Référence de l’information<input value={f.reference} onChange={set('reference')} maxLength={60} /></label>
          <label className="f">Fiabilité<select value={f.fiabilite} onChange={set('fiabilite')}>{Object.entries(FIAB).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>
          <label className="f">Importance<select value={f.importance} onChange={set('importance')}>{[1, 2, 4, 8].map((n) => <option key={n} value={n}>× {n}</option>)}</select></label>
        </div>
        <div className="mp-row"><button className="btn btn-primary" disabled={!f.matricule.trim() || !f.reference.trim()}>Enregistrer la note</button></div>
      </form>
      {msg && <p className="mp-note" role="status">{msg}</p>}
      {liste?.length > 0 && <div className="table-wrap"><table className="table">
        <thead><tr><th>Référence</th><th>Membre</th><th>Note</th><th>Points</th><th>Notée par</th></tr></thead>
        <tbody>{liste.map((x) => <tr key={x.id}><td><b>{x.reference}</b></td><td>{x.nom}<br /><span className="mp-note">{x.matricule}</span></td><td>{FIAB[x.fiabilite]} × {x.importance}</td><td><b>{x.points}</b></td><td>{x.par_nom || '—'}<br /><span className="mp-note">{frDateHeure(x.evalue_le)}</span></td></tr>)}</tbody>
      </table></div>}
    </section>);
}

// ---------------- Missions ----------------
const VIDE = { universite: '', titre: '', points_base: '20', places: '', lieu: '', date_debut: '', date_fin: '', description: '' };
function Missions() {
  const [liste, setListe] = useState(null);
  const [f, setF] = useState(null);
  const [err, setErr] = useState('');
  const [ouverte, setOuverte] = useState(null);
  const charger = () => api('/gestion/missions').then(setListe).catch(signaler);
  useEffect(() => { charger(); }, []);
  const set = (k, v) => setF((o) => ({ ...o, [k]: v }));
  const sauver = async (e) => {
    e.preventDefault(); setErr('');
    try {
      const body = { ...f, points_base: +f.points_base, places: f.places === '' ? null : +f.places };
      if (f.id) await api('/gestion/missions/' + f.id, { method: 'PATCH', body }); else await api('/gestion/missions', { method: 'POST', body });
      setF(null); charger();
    } catch (x) { setErr(x.message); }
  };
  const statut = async (m, s) => {
    if (s === 'ANNULEE' && !await confirmer(`Annuler la mission « ${m.titre} » ?`)) return;
    if (s === 'TERMINEE' && !await confirmer('Terminer la mission ? Les notes déjà données restent ; vous pourrez encore corriger une note.')) return;
    try { await api('/gestion/missions/' + m.id, { method: 'PATCH', body: { statut: s } }); charger(); } catch (x) { signaler(x); }
  };
  if (ouverte) return <Participants m={ouverte} onRetour={() => { setOuverte(null); charger(); }} />;
  return (
    <section className="mp-sec">
      <div className="head-row"><h3 className="m0">Missions</h3>
        {!f && <button className="btn btn-primary btn-sm" onClick={() => setF(VIDE)}>+ Nouvelle mission</button>}</div>
      <p className="mp-note">Points gagnés = points de base × note du travail (absent 0, partiel ½, conforme 1, excellent 1,25). Proposez la mission au conseil : dès que STEP-Up et la coordination sont d’accord, elle est en ligne. Les membres s’inscrivent, vous choisissez les participants, puis vous les notez.</p>
      {f && (
        <form className="form-mission" onSubmit={sauver}>
          <label className="f">Titre<input value={f.titre} onChange={(e) => set('titre', e.target.value)} placeholder="Aide à l’accueil du public" autoFocus /></label>
          <ChampUniversite valeur={f.universite} choisir={(u) => set('universite', u)} />
          <div className="mp-row">
            <label className="f">Points de base<input type="number" min="1" max="10000" value={f.points_base} onChange={(e) => set('points_base', e.target.value)} /></label>
            <label className="f">Places (vide = sans limite)<input type="number" min="1" value={f.places ?? ''} onChange={(e) => set('places', e.target.value)} /></label>
            <label className="f">Lieu<input value={f.lieu || ''} onChange={(e) => set('lieu', e.target.value)} /></label>
          </div>
          <div className="mp-row">
            <label className="f">Début<input type="date" value={f.date_debut || ''} onChange={(e) => set('date_debut', e.target.value)} /></label>
            <label className="f">Fin<input type="date" value={f.date_fin || ''} onChange={(e) => set('date_fin', e.target.value)} /></label>
          </div>
          <label className="f">Description (ce qu’il faut faire, horaires, tenue…)<textarea rows="4" maxLength={4000} value={f.description || ''} onChange={(e) => set('description', e.target.value)} /></label>
          {err && <p className="emsg">{err}</p>}
          <div className="mp-row"><button className="btn btn-primary">{f.id ? 'Enregistrer' : 'Créer (brouillon)'}</button><button type="button" className="btn btn-ghost" onClick={() => { setF(null); setErr(''); }}>Annuler</button></div>
        </form>)}
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length === 0 ? <p className="mp-note">Aucune mission.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>Mission</th><th>Points</th><th>Inscrits</th><th>Retenus</th><th>Notés</th><th>Statut</th><th></th></tr></thead>
          <tbody>{liste.map((m) => (
            <tr key={m.id}>
              <td><b>{m.titre}</b><br /><span className="mp-note">{[m.lieu, m.date_debut && frDate(m.date_debut)].filter(Boolean).join(' · ')}</span></td>
              <td>{m.points_base}<br /><span className="mp-note">{m.points_verses} versés</span></td>
              <td>{m.inscrits}</td><td>{m.retenus}{m.places ? ' / ' + m.places : ''}</td><td>{m.notes}</td>
              <td>{STATUT_MISSION[m.statut]}<small>{m.universite || 'Tout STEP-Up'}</small><EtatConseil type="mission" x={m} onChange={charger} /></td>
              <td className="actions-cell">
                {m.peut_gerer && <><button className="btn btn-ghost btn-sm" onClick={() => setOuverte(m)}>Participants</button>
                {['BROUILLON', 'OUVERTE', 'FERMEE'].includes(m.statut) && <button className="btn btn-ghost btn-sm" onClick={() => setF({ ...m, date_debut: m.date_debut?.slice(0, 10) || '', date_fin: m.date_fin?.slice(0, 10) || '' })}>Modifier</button>}
                {m.statut === 'OUVERTE' && <button className="btn btn-ghost btn-sm" onClick={() => statut(m, 'FERMEE')}>Fermer les inscriptions</button>}
                {m.statut === 'FERMEE' && <><button className="btn btn-ghost btn-sm" onClick={() => statut(m, 'OUVERTE')}>Rouvrir</button><button className="btn btn-primary btn-sm" onClick={() => statut(m, 'TERMINEE')}>Terminer</button></>}
                {['BROUILLON', 'OUVERTE', 'FERMEE'].includes(m.statut) && <button className="btn btn-ghost btn-sm danger" onClick={() => statut(m, 'ANNULEE')}>Annuler</button>}</>}
              </td>
            </tr>))}</tbody>
        </table></div>)}
    </section>
  );
}

function Participants({ m, onRetour }) {
  const [liste, setListe] = useState(null);
  const [choix, setChoix] = useState(() => new Set());
  const [notes, setNotes] = useState({});
  const [msg, setMsg] = useState('');
  const charger = () => api(`/gestion/missions/${m.id}/participants`).then((l) => { setListe(l); setNotes(Object.fromEntries(l.filter((p) => p.note).map((p) => [p.membre_id, p.note]))); });
  useEffect(() => { charger(); }, []);
  const basculer = (id) => setChoix((c) => { const n = new Set(c); n.has(id) ? n.delete(id) : n.add(id); return n; });
  const decider = async (statut) => {
    setMsg('');
    try { const r = await api(`/gestion/missions/${m.id}/decision`, { method: 'POST', body: { statut, membres: [...choix] } }); setMsg(`${r.faits} participant(s) mis à jour`); setChoix(new Set()); charger(); }
    catch (x) { setMsg(x.message); }
  };
  const noter = async () => {
    setMsg('');
    const liste2 = liste.filter((p) => p.statut === 'RETENU' && notes[p.membre_id] && notes[p.membre_id] !== p.note).map((p) => ({ membre: p.membre_id, note: notes[p.membre_id] }));
    if (!liste2.length) return setMsg('Aucune note nouvelle ou modifiée');
    try { const r = await api(`/gestion/missions/${m.id}/notes`, { method: 'POST', body: { notes: liste2 } }); setMsg(`${r.faits} note(s) enregistrée(s), points écrits au grand livre${r.refus.length ? ' · ' + r.refus.length + ' refus' : ''}`); charger(); }
    catch (x) { setMsg(x.message); }
  };
  const fermee = ['TERMINEE', 'ANNULEE'].includes(m.statut);
  return (
    <section className="mp-sec">
      <button className="btn btn-ghost btn-sm mb10" onClick={onRetour}>← Missions</button>
      <h3 className="m0">{m.titre}</h3>
      <p className="mp-note">{m.points_base} points de base · {STATUT_MISSION[m.statut]}{m.places ? ` · ${m.places} place(s)` : ''}</p>
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length === 0 ? <p className="mp-note">Personne ne s’est encore inscrit.</p> : (<>
        {!fermee && <div className="mp-row mb10">
          <button className="btn btn-primary btn-sm" disabled={!choix.size} onClick={() => decider('RETENU')}>Retenir la sélection ({choix.size})</button>
          <button className="btn btn-ghost btn-sm" disabled={!choix.size} onClick={() => decider('NON_RETENU')}>Ne pas retenir</button></div>}
        <div className="table-wrap"><table className="table">
          <thead><tr><th></th><th>Membre</th><th>Solde</th><th>Décision</th><th>Note → points</th></tr></thead>
          <tbody>{liste.map((p) => (
            <tr key={p.membre_id}>
              <td>{!p.note && !fermee && <input type="checkbox" checked={choix.has(p.membre_id)} onChange={() => basculer(p.membre_id)} aria-label={'Choisir ' + p.matricule} />}</td>
              <td>{p.nom}<br /><span className="mp-note">{p.matricule} · {p.telephone}</span></td>
              <td>{p.solde}</td>
              <td>{p.statut === 'RETENU' ? '✓ Retenu' : p.statut === 'NON_RETENU' ? 'Non retenu' : 'Inscrit'}</td>
              <td>{p.statut === 'RETENU' ? (<>
                <select value={notes[p.membre_id] || ''} onChange={(e) => setNotes({ ...notes, [p.membre_id]: e.target.value })} aria-label="Note">
                  <option value="">Noter…</option>{NOTES.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
                {p.points != null && <span className="mp-note"> → {p.points} pts</span>}</>) : '—'}</td>
            </tr>))}</tbody>
        </table></div>
        {liste.some((p) => p.statut === 'RETENU') && <div className="mp-row mt10"><button className="btn btn-primary" onClick={noter}>Enregistrer les notes</button></div>}
      </>)}
      {msg && <p className="mp-note">{msg}</p>}
    </section>
  );
}

// ---------------- Opportunités ----------------
const TYPES_OPP = { EMPLOI: 'Emploi', RECRUTEMENT: 'Recrutement', STAGE: 'Stage', AUTRE: 'Autre' };
const STATUT_OPP = { BROUILLON: 'Brouillon', OUVERTE: 'Ouverte aux candidatures', FERMEE: 'Candidatures fermées', CLOTUREE: 'Clôturée', ANNULEE: 'Annulée' };
const VIDE_OPP = { universite: '', titre: '', partenaire: '', type: 'EMPLOI', lieu: '', date_limite: '', places: '', seuil: '0', mise: '0', description: '' };
function Opportunites() {
  const [liste, setListe] = useState(null);
  const [f, setF] = useState(null);
  const [err, setErr] = useState('');
  const [ouverte, setOuverte] = useState(null);
  const charger = () => api('/gestion/opportunites').then(setListe).catch(signaler);
  useEffect(() => { charger(); }, []);
  const set = (k, v) => setF((o) => ({ ...o, [k]: v }));
  const sauver = async (e) => {
    e.preventDefault(); setErr('');
    try {
      const body = { ...f, seuil: +f.seuil || 0, mise: +f.mise || 0, places: f.places === '' || f.places == null ? null : +f.places };
      if (f.id) await api('/gestion/opportunites/' + f.id, { method: 'PATCH', body }); else await api('/gestion/opportunites', { method: 'POST', body });
      setF(null); charger();
    } catch (x) { setErr(x.message); }
  };
  const statut = async (o, s) => {
    if (s === 'ANNULEE' && !await confirmer(`Annuler « ${o.titre} » ? Les points en réserve seront rendus aux candidats.`)) return;
    if (s === 'CLOTUREE' && !await confirmer('Clôturer ? Les candidatures encore en cours seront « non retenues » et leurs points rendus.')) return;
    try { await api('/gestion/opportunites/' + o.id, { method: 'PATCH', body: { statut: s } }); charger(); } catch (x) { signaler(x); }
  };
  if (ouverte) return <Candidats o={ouverte} onRetour={() => { setOuverte(null); charger(); }} />;
  return (
    <section className="mp-sec">
      <div className="head-row"><h3 className="m0">Opportunités (emplois, recrutements, stages)</h3>
        {!f && <button className="btn btn-primary btn-sm" onClick={() => setF(VIDE_OPP)}>+ Nouvelle opportunité</button>}</div>
      <p className="mp-note">Tous les membres la voient ; elle est grisée pour ceux qui n’ont pas le <b>minimum</b> de points. En postulant, le membre met en <b>réserve</b> des points : retenu, ils sont utilisés ; non retenu, ils sont rendus.</p>
      {f && (
        <form className="form-mission" onSubmit={sauver}>
          <label className="f">Titre<input value={f.titre} onChange={(e) => set('titre', e.target.value)} placeholder="Stage en communication" autoFocus /></label>
          <ChampUniversite valeur={f.universite} choisir={(u) => set('universite', u)} />
          <div className="mp-row">
            <label className="f">Partenaire<input value={f.partenaire || ''} onChange={(e) => set('partenaire', e.target.value)} placeholder="Entreprise, école…" /></label>
            <label className="f">Type<select value={f.type} onChange={(e) => set('type', e.target.value)}>{Object.entries(TYPES_OPP).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>
            <label className="f">Lieu<input value={f.lieu || ''} onChange={(e) => set('lieu', e.target.value)} /></label>
          </div>
          <div className="mp-row">
            <label className="f">Minimum de points pour postuler<input type="number" min="0" value={f.seuil} onChange={(e) => set('seuil', e.target.value)} /></label>
            <label className="f">Points mis en réserve en postulant<input type="number" min="0" value={f.mise} onChange={(e) => set('mise', e.target.value)} /></label>
            <label className="f">Places (vide = sans limite)<input type="number" min="1" value={f.places ?? ''} onChange={(e) => set('places', e.target.value)} /></label>
            <label className="f">Date limite<input type="date" value={f.date_limite || ''} onChange={(e) => set('date_limite', e.target.value)} /></label>
          </div>
          <label className="f">Description (profil, conditions, documents…)<textarea rows="4" maxLength={4000} value={f.description || ''} onChange={(e) => set('description', e.target.value)} /></label>
          {err && <p className="emsg">{err}</p>}
          <div className="mp-row"><button className="btn btn-primary">{f.id ? 'Enregistrer' : 'Créer (brouillon)'}</button><button type="button" className="btn btn-ghost" onClick={() => { setF(null); setErr(''); }}>Annuler</button></div>
        </form>)}
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length === 0 ? <p className="mp-note">Aucune opportunité.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>Opportunité</th><th>Minimum / réserve</th><th>Candidats</th><th>Retenus</th><th>Statut</th><th></th></tr></thead>
          <tbody>{liste.map((o) => (
            <tr key={o.id}>
              <td><b>{o.titre}</b><br /><span className="mp-note">{[TYPES_OPP[o.type], o.partenaire, o.date_limite && 'avant le ' + frDate(o.date_limite)].filter(Boolean).join(' · ')}</span></td>
              <td>{o.seuil} / {o.mise}</td><td>{o.candidats}{o.en_cours ? <span className="mp-note"> ({o.en_cours} en cours)</span> : ''}</td>
              <td>{o.retenus}{o.places ? ' / ' + o.places : ''}</td><td>{STATUT_OPP[o.statut]}<small>{o.universite || 'Tout STEP-Up'}</small><EtatConseil type="opportunite" x={o} onChange={charger} /></td>
              <td className="actions-cell">
                {o.peut_gerer && <><button className="btn btn-ghost btn-sm" onClick={() => setOuverte(o)}>Candidats</button>
                {['BROUILLON', 'OUVERTE', 'FERMEE'].includes(o.statut) && <button className="btn btn-ghost btn-sm" onClick={() => setF({ ...o, date_limite: o.date_limite?.slice(0, 10) || '' })}>Modifier</button>}
                {o.statut === 'OUVERTE' && <button className="btn btn-ghost btn-sm" onClick={() => statut(o, 'FERMEE')}>Fermer les candidatures</button>}
                {o.statut === 'FERMEE' && <><button className="btn btn-ghost btn-sm" onClick={() => statut(o, 'OUVERTE')}>Rouvrir</button><button className="btn btn-primary btn-sm" onClick={() => statut(o, 'CLOTUREE')}>Clôturer</button></>}
                {['BROUILLON', 'OUVERTE', 'FERMEE'].includes(o.statut) && <button className="btn btn-ghost btn-sm danger" onClick={() => statut(o, 'ANNULEE')}>Annuler</button>}</>}
              </td>
            </tr>))}</tbody>
        </table></div>)}
    </section>
  );
}
const ETAT_CAND = { EN_COURS: 'En cours', RETENU: '✓ Retenu', NON_RETENU: 'Non retenu', ANNULEE: 'Annulée' };
function Candidats({ o, onRetour }) {
  const [liste, setListe] = useState(null);
  const [choix, setChoix] = useState(() => new Set());
  const [msg, setMsg] = useState('');
  const charger = () => api(`/gestion/opportunites/${o.id}/candidats`).then(setListe).catch(signaler);
  useEffect(() => { charger(); }, []);
  const basculer = (id) => setChoix((c) => { const n = new Set(c); n.has(id) ? n.delete(id) : n.add(id); return n; });
  const decider = async (statut) => {
    setMsg('');
    if (statut === 'RETENU' && !await confirmer(`Retenir ${choix.size} candidat(s) ? Leurs ${o.mise} point(s) en réserve seront utilisés.`)) return;
    try { const r = await api(`/gestion/opportunites/${o.id}/decision`, { method: 'POST', body: { statut, membres: [...choix] } }); setMsg(`${r.faits} candidat(s) mis à jour`); setChoix(new Set()); charger(); }
    catch (x) { setMsg(x.message); }
  };
  const ouverte = ['OUVERTE', 'FERMEE'].includes(o.statut);
  return (
    <section className="mp-sec">
      <button className="btn btn-ghost btn-sm mb10" onClick={onRetour}>← Opportunités</button>
      <h3 className="m0">{o.titre}</h3>
      <p className="mp-note">{[o.partenaire, `minimum ${o.seuil} pts`, `réserve ${o.mise} pts`, o.places && o.places + ' place(s)'].filter(Boolean).join(' · ')} · {STATUT_OPP[o.statut]}</p>
      <p className="mp-note">Classement par <b>score de performance</b> (points gagnés récemment × fiabilité des informations × présence aux missions), puis par total gagné.</p>
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length === 0 ? <p className="mp-note">Aucun candidat.</p> : (<>
        {ouverte && <div className="mp-row mb10">
          <button className="btn btn-primary btn-sm" disabled={!choix.size} onClick={() => decider('RETENU')}>Retenir ({choix.size})</button>
          <button className="btn btn-ghost btn-sm" disabled={!choix.size} onClick={() => decider('NON_RETENU')}>Ne pas retenir (points rendus)</button></div>}
        <div className="table-wrap"><table className="table">
          <thead><tr><th></th><th>Candidat</th><th>Score</th><th>Total gagné</th><th>Décision</th></tr></thead>
          <tbody>{liste.map((c) => (
            <tr key={c.id}>
              <td>{c.statut === 'EN_COURS' && ouverte && <input type="checkbox" checked={choix.has(c.membre_id)} onChange={() => basculer(c.membre_id)} aria-label={'Choisir ' + c.matricule} />}</td>
              <td>{c.nom}<br /><span className="mp-note">{c.matricule} · {c.telephone}</span></td>
              
              <td><b>{c.score}</b></td><td>{c.cumul}</td><td>{ETAT_CAND[c.statut] || c.statut}</td>
            </tr>))}</tbody>
        </table></div>
      </>)}
      {msg && <p className="mp-note">{msg}</p>}
    </section>
  );
}

// ---------------- Paiements des points ----------------
const VIDE_SEANCE = { titre: '', mode_echange: 'PAQUET', taux: '', min_points: '10', max_points: '', paquet_points: '2', paquet_montant: '', paquets_max: '1', budget: '',
  au_siege: true, en_ligne: true, lieu: 'Siège', date_debut: '', date_fin: '', universite: '', mission: '', evenement: '', beneficiaires: 'TOUS', motif_designation: '' };
// un point n'a pas de valeur fixe : le montant se décide à chaque échange
const offre = (s) => (s.mode_echange === 'PAQUET' ? `${s.paquet_points} pt(s) contre ${fc(s.paquet_montant)}` : `1 pt contre ${fc(s.taux)}`);
function Paiements() {
  const [seances, setSeances] = useState(null);
  const [f, setF] = useState(null);
  const [err, setErr] = useState('');
  const [demandes, setDemandes] = useState(null);
  const [sources, setSources] = useState({ MISSION: [], EVENEMENT: [] });
  const [designes, setDesignes] = useState(null); // séance dont on gère les personnes désignées
  const charger = () => { api('/gestion/seances').then(setSeances).catch(signaler); api('/gestion/conversions?statut=EN_ATTENTE').then(setDemandes).catch(signaler); };
  useEffect(() => { charger(); Promise.all([api('/gestion/missions'), api('/gestion/evenements')]).then(([m, e]) => setSources({ MISSION: m.filter((x) => x.notes > 0), EVENEMENT: e.filter((x) => x.type === 'PRESENCE' && x.presents > 0) })).catch(signaler); }, []);
  const set = (k, v) => setF((o) => ({ ...o, [k]: v }));
  const creer = async (e) => {
    e.preventDefault(); setErr('');
    const nb = (v) => (v === '' || v == null ? null : +v);
    try {
      const s = await api('/gestion/seances', { method: 'POST', body: { ...f, taux: nb(f.taux), min_points: +f.min_points || 1, max_points: nb(f.max_points), budget: nb(f.budget),
        paquet_points: nb(f.paquet_points), paquet_montant: nb(f.paquet_montant), paquets_max: nb(f.paquets_max) } });
      setF(null); charger(); if (s.beneficiaires === 'DESIGNES') setDesignes(s);
    } catch (x) { setErr(x.message); }
  };
  const basculer = (s) => api('/gestion/seances/' + s.id, { method: 'PATCH', body: { ouverte: !s.ouverte } }).then(charger, signaler);
  const paquet = f?.mode_echange === 'PAQUET';
  return (<>
    <section className="mp-sec">
      <div className="head-row"><h3 className="m0">Échanges de points contre de l’argent</h3>
        {!f && <button className="btn btn-primary btn-sm" onClick={() => setF(VIDE_SEANCE)}>+ Nouvel échange</button>}</div>
      <p className="mp-note">Un point n’a pas de prix fixe : vous décidez le montant à chaque échange, en {devise()}. Vous pouvez aussi faire payer une mission ou un événement précis, même longtemps après : seuls ses présents y ont droit.</p>
      {f && (
        <form className="form-mission" onSubmit={creer}>
          <label className="f">Titre<input value={f.titre} onChange={(e) => set('titre', e.target.value)} placeholder="Échange de décembre" autoFocus /></label>
          <div className="f"><span>Échange proposé</span><div className="puces-choix">
            <button type="button" className={'puce' + (paquet ? ' on' : '')} aria-pressed={paquet} onClick={() => set('mode_echange', 'PAQUET')}>Par paquet (N points contre un montant)</button>
            <button type="button" className={'puce' + (!paquet ? ' on' : '')} aria-pressed={!paquet} onClick={() => set('mode_echange', 'TAUX')}>Montant par point</button></div></div>
          {paquet ? (
            <div className="mp-row">
              <label className="f">Points du paquet<input type="number" min="1" value={f.paquet_points} onChange={(e) => set('paquet_points', e.target.value)} /></label>
              <label className="f">Contre ({devise()})<input type="number" min="1" value={f.paquet_montant} onChange={(e) => set('paquet_montant', e.target.value)} placeholder="20000" /></label>
              <label className="f">Fois par personne<input type="number" min="1" value={f.paquets_max} onChange={(e) => set('paquets_max', e.target.value)} /></label>
              <label className="f">Enveloppe totale en {devise()}<input type="number" min="1" value={f.budget} onChange={(e) => set('budget', e.target.value)} /></label>
            </div>) : (
            <div className="mp-row">
              <label className="f">{devise()} pour un point<input type="number" min="1" value={f.taux} onChange={(e) => set('taux', e.target.value)} placeholder="800" /></label>
              <label className="f">Minimum de points<input type="number" min="1" value={f.min_points} onChange={(e) => set('min_points', e.target.value)} /></label>
              <label className="f">Maximum par personne (vide = sans)<input type="number" min="1" value={f.max_points} onChange={(e) => set('max_points', e.target.value)} /></label>
              <label className="f">Enveloppe totale en {devise()}<input type="number" min="1" value={f.budget} onChange={(e) => set('budget', e.target.value)} /></label>
            </div>)}
          {paquet && +f.paquet_points > 0 && +f.paquet_montant > 0 && <p className="encart m0">Le membre verra : <b>Échange : {f.paquet_points} point(s) contre {fc(f.paquet_montant)}</b>{f.paquets_max ? ` · ${f.paquets_max} fois au plus` : ''}.</p>}
          {!paquet && +f.taux > 0 && <p className="mp-note m0">Exemple : 10 points = {fc(10 * f.taux)}.</p>}
          <div className="f"><span>Qui peut échanger</span><div className="puces-choix">
            {[['TOUS', 'Tous les étudiants'], ['MISSION', 'Les présents d’une mission'], ['EVENEMENT', 'Les présents d’un événement'], ['DESIGNES', 'Personnes désignées']].map(([k, l]) => (
              <button type="button" key={k} className={'puce' + (f.beneficiaires === k ? ' on' : '')} aria-pressed={f.beneficiaires === k} onClick={() => set('beneficiaires', k)}>{l}</button>))}</div></div>
          {sources[f.beneficiaires] && (() => { const k = f.beneficiaires === 'MISSION' ? 'mission' : 'evenement'; return (
            <label className="f">{k === 'mission' ? 'La mission qui paye' : 'L’événement qui paye'}<select value={f[k]} onChange={(e) => set(k, e.target.value)}><option value="">Choisir…</option>{sources[f.beneficiaires].map((x) => <option key={x.id} value={x.id}>{x.titre}{x.date_evt || x.date_debut ? ' · ' + frDate(x.date_evt || x.date_debut) : ''}</option>)}</select>
              <small>Chaque présent peut échanger au plus les points gagnés là, une seule fois.</small></label>); })()}
          {!sources[f.beneficiaires] && <ChampUniversite valeur={f.universite} choisir={(u) => set('universite', u)} />}
          {f.beneficiaires === 'DESIGNES' && <label className="f">Pour quelle action (vu par les personnes désignées)<input value={f.motif_designation} onChange={(e) => set('motif_designation', e.target.value)} placeholder="Ex. Équipe de l’accueil de Ngaliema" maxLength={300} /></label>}
          <div className="mp-row">
            <label className="mp-chk"><input type="checkbox" checked={f.au_siege} onChange={(e) => set('au_siege', e.target.checked)} /> Au siège</label>
            <label className="mp-chk"><input type="checkbox" checked={f.en_ligne} onChange={(e) => set('en_ligne', e.target.checked)} /> En ligne (Mobile Money)</label>
            <label className="f">Lieu<input value={f.lieu} onChange={(e) => set('lieu', e.target.value)} /></label>
            <label className="f">Du<input type="date" value={f.date_debut} onChange={(e) => set('date_debut', e.target.value)} /></label>
            <label className="f">Au<input type="date" value={f.date_fin} onChange={(e) => set('date_fin', e.target.value)} /></label>
          </div>
          {err && <p className="emsg">{err}</p>}
          <div className="mp-row"><button className="btn btn-primary">Créer (à valider en conseil)</button><button type="button" className="btn btn-ghost" onClick={() => { setF(null); setErr(''); }}>Annuler</button></div>
        </form>)}
      {!seances ? <p className="mp-note">Chargement…</p> : seances.length === 0 ? <p className="mp-note">Aucun échange.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>Titre</th><th>Échange</th><th>Pour qui</th><th>Payé</th><th>En attente</th><th></th></tr></thead>
          <tbody>{seances.map((s) => (
            <tr key={s.id}><td><b>{s.titre}</b><br /><span className="mp-note">{[s.au_siege && 'siège', s.en_ligne && 'en ligne', s.date_fin && 'jusqu’au ' + frDate(s.date_fin), s.budget && 'enveloppe ' + fc(s.budget)].filter(Boolean).join(' · ')}</span></td>
              <td><b>{offre(s)}</b><br /><span className="mp-note">{s.mode_echange === 'PAQUET' ? (s.paquets_max ? `${s.paquets_max} fois par personne` : 'sans limite') : `min ${s.min_points} / max ${s.max_points || '—'}`}</span></td>
              <td>{s.source ? <>Présents : {s.source}<small>{s.nb_designes} personne(s)</small></> : s.beneficiaires === 'DESIGNES' ? <><b>{s.nb_designes}</b> désignée(s){s.conseil !== 'APPROUVE' && s.peut_gerer && <><br /><button className="lien" onClick={() => setDesignes(s)}>Gérer</button></>}</> : 'Tous'}<small>{s.universite || 'Tout STEP-Up'}</small></td>
              <td>{fc(s.paye)}<br /><span className="mp-note">{s.points_payes} pts</span></td><td>{s.demandes} ({fc(s.en_attente)})</td>
              <td><EtatConseil type="seance" x={s} onChange={charger} />{s.conseil === 'APPROUVE' && s.peut_gerer && <button className="btn btn-ghost btn-sm" onClick={() => basculer(s)}>{s.ouverte ? 'Fermer' : 'Rouvrir'}</button>}</td></tr>))}</tbody>
        </table></div>)}
    </section>
    {designes && <Designes seance={designes} onFermer={() => { setDesignes(null); charger(); }} />}
    <DemandesEnLigne demandes={demandes} onChange={charger} />
    <Guichet seances={(seances || []).filter((s) => s.ouverte && s.au_siege && s.peut_gerer)} onChange={charger} />
  </>);
}

/** personnes désignées pour une séance d'échange. */
function Designes({ seance, onFermer }) {
  const [l, setL] = useState(null);
  const [mat, setMat] = useState('');
  const [missions, setMissions] = useState([]);
  const [activites, setActivites] = useState([]);
  const [msg, setMsg] = useState('');
  const charger = () => api(`/gestion/seances/${seance.id}/beneficiaires`).then(setL).catch(signaler);
  useEffect(() => { charger(); api('/gestion/missions').then(setMissions).catch(() => {}); api('/gestion/evenements').then(setActivites).catch(() => {}); }, [seance.id]);
  const ajouter = async (body) => {
    setMsg('');
    try { const r = await api(`/gestion/seances/${seance.id}/beneficiaires`, { method: 'POST', body }); setMsg(`${r.ajoutes} personne(s) ajoutée(s)${r.inconnus?.length ? ` · introuvables ou non validés : ${r.inconnus.join(', ')}` : ''}.`); setMat(''); charger(); }
    catch (x) { setMsg(x.message); }
  };
  const retirer = (x) => api(`/gestion/seances/${seance.id}/beneficiaires/${x.membre_id}`, { method: 'DELETE' }).then(charger, signaler);
  const ORIG = { MANUEL: 'ajout manuel', MISSION: 'mission', ACTIVITE: 'activité' };
  return (
    <section className="mp-sec designes">
      <div className="head-row"><h3 className="m0">Personnes désignées · {seance.titre}</h3><button className="btn btn-ghost btn-sm" onClick={onFermer}>Fermer</button></div>
      <p className="mp-note mtn4">Seules ces personnes verront l’échange « {offre(seance)} ». Complétez la liste avant de le proposer au conseil.{seance.motif_designation ? ` Action : ${seance.motif_designation}.` : ''}</p>
      <div className="designes-ajout">
        <label className="f">Matricules (un par ligne ou séparés par des virgules)<textarea rows={3} value={mat} onChange={(e) => setMat(e.target.value.toUpperCase())} placeholder="ETU-…" /></label>
        <button className="btn btn-primary btn-sm" disabled={!mat.trim()} onClick={() => ajouter({ matricules: mat.split(/[\s,;]+/).filter(Boolean) })}>Ajouter ces matricules</button>
        <div className="mp-row">
          <select defaultValue="" onChange={(e) => { if (e.target.value) ajouter({ mission: +e.target.value }); e.target.value = ''; }}><option value="">+ Retenus d’une mission…</option>{missions.map((m) => <option key={m.id} value={m.id}>{m.titre}</option>)}</select>
          <select defaultValue="" onChange={(e) => { if (e.target.value) ajouter({ evenement: +e.target.value }); e.target.value = ''; }}><option value="">+ Présents à une activité…</option>{activites.map((a) => <option key={a.id} value={a.id}>{a.titre}</option>)}</select>
        </div>
      </div>
      {msg && <p className="mp-note">{msg}</p>}
      {!l ? <p className="mp-note">Chargement…</p> : !l.length ? <p className="encart m0">Personne n’est encore désigné.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>Membre</th><th>Désigné(e) par</th><th></th></tr></thead>
          <tbody>{l.map((x) => <tr key={x.membre_id}><td>{x.nom}<br /><span className="mp-note">{x.matricule}</span></td><td>{ORIG[x.origine]} · {frDate(x.ajoute_le)}</td>
            <td><button className="btn btn-ghost btn-sm" onClick={() => retirer(x)}>Retirer</button></td></tr>)}</tbody>
        </table></div>)}
    </section>);
}
function DemandesEnLigne({ demandes, onChange }) {
  const [tr, setTr] = useState({});
  const [msg, setMsg] = useState('');
  const decider = async (v, payer) => {
    setMsg('');
    const motif = payer ? '' : await demander('Raison du refus (le membre la verra) :');
    if (!payer && !motif) return;
    try { await api(`/gestion/conversions/${v.reference}/decision`, { method: 'POST', body: { payer, transaction_ref: tr[v.reference] || '', motif } }); onChange(); }
    catch (x) { setMsg(x.message); }
  };
  return (
    <section className="mp-sec">
      <h3>Demandes de paiement en ligne</h3>
      <p className="mp-note mtn4">Envoyez le montant par Mobile Money au numéro indiqué, puis tapez la référence de la transaction et cliquez « Payé ». Les points sont alors retirés. En cas de refus, ils sont rendus au membre.</p>
      {!demandes ? <p className="mp-note">Chargement…</p> : demandes.length === 0 ? <p className="mp-note m0">Aucune demande en attente.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>Membre</th><th>Montant</th><th>Mobile Money</th><th>Référence de la transaction</th><th></th></tr></thead>
          <tbody>{demandes.map((v) => (
            <tr key={v.reference}><td>{v.nom}<br /><span className="mp-note">{v.matricule} · {v.reference}</span></td>
              <td><b>{fc(v.montant)}</b><br /><span className="mp-note">{v.points} pts{v.paquets ? ` (${v.paquets} échange(s))` : ' × ' + fc(v.taux)}</span></td>
              <td>{v.numero_mm}<br /><span className="mp-note">{v.operateur}</span></td>
              <td><input value={tr[v.reference] || ''} onChange={(e) => setTr({ ...tr, [v.reference]: e.target.value })} placeholder="ex. MP2612180001" /></td>
              <td className="actions-cell"><button className="btn btn-primary btn-sm" disabled={(tr[v.reference] || '').trim().length < 4} onClick={() => decider(v, true)}>Payé</button>
                <button className="btn btn-ghost btn-sm" onClick={() => decider(v, false)}>Refuser</button></td></tr>))}</tbody>
        </table></div>)}
      {msg && <p className="emsg">{msg}</p>}
    </section>
  );
}
function Guichet({ seances, onChange }) {
  const [seance, setSeance] = useState('');
  const [m, setM] = useState('');
  const [p, setP] = useState(null);
  const [pts, setPts] = useState('');
  const [msg, setMsg] = useState(null);
  useEffect(() => { if (!seance && seances.length === 1) setSeance(String(seances[0].id)); }, [seances.length]);
  const s = seances.find((x) => String(x.id) === seance);
  const chercher = async (e) => {
    e.preventDefault(); setMsg(null); setP(null);
    try { setP(await api('/gestion/guichet?matricule=' + encodeURIComponent(m.trim()))); } catch (x) { setMsg({ ok: false, t: x.message }); }
  };
  const payer = async () => {
    const paq = s.mode_echange === 'PAQUET';
    const montantP = paq ? +pts * s.paquet_montant : +pts * s.taux; const pointsP = paq ? +pts * s.paquet_points : +pts;
    if (!await confirmer(`Payer ${fc(montantP)} à ${p.nom} contre ${pointsP} point(s) ?`)) return;
    try {
      const r = await api('/gestion/guichet', { method: 'POST', body: { membre: p.id, seance: +seance, ...(s.mode_echange === 'PAQUET' ? { paquets: +pts } : { points: +pts }) } });
      setMsg({ ok: true, t: `✓ Reçu ${r.reference} : ${fc(r.montant)} payés contre ${r.points} point(s). Nouveau solde : ${r.solde}.` }); setP(null); setM(''); setPts(''); onChange();
    } catch (x) { setMsg({ ok: false, t: x.message }); }
  };
  return (
    <section className="mp-sec">
      <h3>Guichet du siège</h3>
      <p className="mp-note mtn4">Le membre se présente avec sa carte ou son matricule. Vérifiez la photo, puis payez.</p>
      {seances.length === 0 ? <p className="mp-note m0">Aucun échange ouvert au siège.</p> : (<>
        <div className="mp-row">
          <select value={seance} onChange={(e) => setSeance(e.target.value)}><option value="">Échange…</option>{seances.map((x) => <option key={x.id} value={x.id}>{x.titre} · {offre(x)}</option>)}</select>
          <form className="mp-row grow" onSubmit={chercher}>
            <input className="grow" placeholder="Matricule" value={m} onChange={(e) => setM(e.target.value.toUpperCase())} />
            <button className="btn btn-primary" disabled={!seance || !m.trim()}>Chercher</button>
          </form>
        </div>
        {p && (
          <div className="controle-fiche">
            <Photo src={p.photo_url} nom={p.nom} />
            <div>
              <b className="controle-nom">{p.nom}</b>
              <span className="mp-note">{p.matricule} · solde <b>{p.solde}</b> point(s){p.reserve ? ` (+${p.reserve} en réserve)` : ''}</span>
              {p.statut !== 'VALIDE' ? <span className="emsg">Compte non validé ou suspendu.</span> : (<>
                {s?.mode_echange === 'PAQUET' ? (
                  <label className="f">Nombre d’échanges ({offre(s)}{s.paquets_max ? `, ${s.paquets_max} au plus` : ''})
                    <input type="number" min="1" value={pts} onChange={(e) => setPts(e.target.value)} /></label>
                ) : (
                  <label className="f">Points à payer ({s?.min_points} minimum{s?.max_points ? ', ' + s.max_points + ' maximum' : ''})
                    <input type="number" min={s?.min_points} max={p.solde} value={pts} onChange={(e) => setPts(e.target.value)} /></label>)}
                {+pts > 0 && s && <p className="m0">Montant : <b>{fc(s.mode_echange === 'PAQUET' ? +pts * s.paquet_montant : +pts * s.taux)}</b>{s.mode_echange === 'PAQUET' ? ` contre ${+pts * s.paquet_points} point(s)` : ''}</p>}
                <button className="btn btn-primary" disabled={!(+pts > 0) || (s?.mode_echange === 'PAQUET' ? +pts * s.paquet_points : +pts) > p.solde} onClick={payer}>Payer</button></>)}
            </div>
          </div>)}
      </>)}
      {msg && <p className={'encart controle-msg ' + (msg.ok ? 'ok' : 'ko')}>{msg.t}</p>}
    </section>
  );
}

// ---------------- Présences ----------------
function Presences({ type = 'PRESENCE', aller }) {
  const formation = type === 'PAYANT';
  const [liste, setListe] = useState(null);
  const [f, setF] = useState(null);
  const [activites, setActivites] = useState([]);
  const [err, setErr] = useState('');
  const charger = () => api('/gestion/evenements').then((l) => setListe(l.filter((e) => (e.type || 'PRESENCE') === type)));
  useEffect(() => { charger(); }, [type]);
  useEffect(() => { if (!formation) api('/gestion/activites').then(setActivites).catch(signaler); }, []);
  const creer = async (e) => {
    e.preventDefault(); setErr('');
    try { await api('/gestion/evenements', { method: 'POST', body: { ...f, type, points: +f.points, places: f.places ? +f.places : null, prix_argent: f.prix_argent ? +f.prix_argent : null, reste_argent: +f.reste_argent || 0, activite: f.activite ? +f.activite : null } }); setF(null); charger(); } catch (x) { setErr(x.message); }
  };
  const basculer = (ev) => api('/gestion/evenements/' + ev.id, { method: 'PATCH', body: { ouvert: !ev.ouvert } }).then(charger, signaler);
  return (
    <section className="mp-sec">
      <div className="head-row"><h3 className="m0">{formation ? 'Événements payants' : 'Événements qui rapportent des points'}</h3>
        {!f && <button className="btn btn-primary btn-sm" onClick={() => setF({ titre: '', points: formation ? '25' : '3', lieu: '', date_evt: '', heure: '', categorie: formation ? 'SPECTACLE' : 'REUNION', universite: '', prix_argent: '', reste_argent: '', places: '', description: '', activite: '' })}>{formation ? '+ Nouvel événement payant' : '+ Nouvel événement'}</button>}</div>
      <p className="mp-note">{formation
        ? <>Formation, spectacle, sortie… : sans points, l’étudiant paie le plein tarif ; avec des points, il paie moins d’argent. À l’entrée, un contrôleur ouvre <button type="button" className="lien" onClick={() => aller('controle')}>Contrôle d’entrée</button>, scanne la carte ou tape le matricule et choisit le tarif.</>
        : <>Réunions, débats, sorties, campagnes, cérémonies… À l’entrée, un contrôleur ouvre <button type="button" className="lien" onClick={() => aller('controle')}>Contrôle d’entrée</button>, scanne la carte ou tape le matricule : la présence est confirmée une seule fois et les points sont ajoutés.</>}</p>
      {f && (
        <form className="form-mission" onSubmit={creer}>
          <label className="f">Titre<input value={f.titre} onChange={(e) => setF({ ...f, titre: e.target.value })} placeholder={formation ? 'Concert de fin d’année' : 'Journée portes ouvertes'} autoFocus /></label>
          <ChampUniversite valeur={f.universite} choisir={(u) => setF({ ...f, universite: u })} />
          {formation && <div className="mp-row">
            <label className="f">Plein tarif, sans points ({devise()})<input type="number" min="1" value={f.prix_argent} onChange={(e) => setF({ ...f, prix_argent: e.target.value })} placeholder="50000" /><small>Vide : entrée seulement avec des points</small></label>
            <label className="f">Avec des points, il paie ({devise()})<input type="number" min="0" value={f.reste_argent} onChange={(e) => setF({ ...f, reste_argent: e.target.value })} placeholder="20000" /></label>
          </div>}
          <div className="mp-row">
            <label className="f">{formation ? '… et donne (points)' : 'Points de présence'}<input type="number" min="1" max={formation ? 100000 : 1000} value={f.points} onChange={(e) => setF({ ...f, points: e.target.value })} /></label>
            {<label className="f">Type<select value={f.categorie} onChange={(e) => setF({ ...f, categorie: e.target.value })}>{Object.entries(CAT).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>}
            {<label className="f">Heure<input type="time" value={f.heure} onChange={(e) => setF({ ...f, heure: e.target.value })} /></label>}
            {formation && <label className="f">Places (vide = sans limite)<input type="number" min="1" value={f.places} onChange={(e) => setF({ ...f, places: e.target.value })} /></label>}
            <label className="f">Lieu<input value={f.lieu} onChange={(e) => setF({ ...f, lieu: e.target.value })} /></label>
            <label className="f">Date<input type="date" value={f.date_evt} onChange={(e) => setF({ ...f, date_evt: e.target.value })} /></label>
          </div>
          {!formation && <label className="f">Activité STEP-Up liée (facultatif)<select value={f.activite} onChange={(e) => setF({ ...f, activite: e.target.value })}>
            <option value="">Aucune : présences au contrôle d’entrée</option>{activites.map((a) => <option key={a.id} value={a.id}>{a.titre}{a.date ? ' · ' + frDate(a.date.slice(0, 10)) : ''}</option>)}</select>
            <small>Les billets scannés dans « Scanner les entrées » donnent alors les points tout seuls.</small></label>}
          {formation && <label className="f">Description (programme, intervenants, horaires…)<textarea rows="3" maxLength={2000} value={f.description} onChange={(e) => setF({ ...f, description: e.target.value })} /></label>}
          {err && <p className="emsg">{err}</p>}
          <div className="mp-row"><button className="btn btn-primary">Créer (à valider en conseil)</button><button type="button" className="btn btn-ghost" onClick={() => setF(null)}>Annuler</button></div>
        </form>)}
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length === 0 ? <p className="mp-note">Aucun événement.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>{formation ? 'Événement payant' : 'Événement'}</th><th>{formation ? 'Prix' : 'Points'}</th><th>{formation ? 'Entrées' : 'Présents'}</th><th>État</th><th></th></tr></thead>
          <tbody>{liste.map((ev) => (
            <tr key={ev.id}><td><b>{ev.titre}</b><br /><span className="mp-note">{[CAT[ev.categorie], ev.activite_titre && 'lié à « ' + ev.activite_titre + ' »', ev.lieu, ev.date_evt && frDate(ev.date_evt), ev.heure && ev.heure.slice(0, 5)].filter(Boolean).join(' · ')}</span></td>
              <td>{formation && ev.prix_argent != null && <>{fc(ev.prix_argent)}<small>ou, avec des points :</small></>}{ev.points}{formation ? ' pts' : ''}{formation && ev.reste_argent > 0 ? ' + ' + fc(ev.reste_argent) : ''}</td><td>{ev.presents}{ev.places ? ' / ' + ev.places : ''}{formation && ev.presents > 0 ? <><br /><span className="mp-note">{-ev.points_total} pts et {fc(ev.argent_recu)} reçus</span></> : ''}</td><td>{ev.ouvert ? 'Ouvert au contrôle' : ev.conseil === 'APPROUVE' ? 'Fermé' : 'Pas encore en ligne'}<small>{ev.universite || 'Tout STEP-Up'}</small></td>
              <td><EtatConseil type="evenement" x={ev} onChange={charger} />{ev.conseil === 'APPROUVE' && ev.peut_gerer && <button className="btn btn-ghost btn-sm" onClick={() => basculer(ev)}>{ev.ouvert ? 'Fermer' : 'Rouvrir'}</button>}</td></tr>))}</tbody>
        </table></div>)}
    </section>
  );
}

// ---------------- règles de récompense et paliers ----------------
const CAT = { REUNION: 'Réunion', PRESENCE: 'Présence', DEBAT: 'Débat', SORTIE: 'Sortie', CAMPAGNE: 'Campagne', CEREMONIE: 'Cérémonie', FORMATION: 'Formation', SPECTACLE: 'Spectacle', AUTRE: 'Autre' };
const CONDITIONS = { PRESENCES: 'présences', ACTIVITES: 'activités (présences et missions)', CAMPAGNES: 'campagnes', MISSIONS: 'missions accomplies', PAYANTS: 'événements payants suivis' };
const STATUT_REGLE = { BROUILLON: 'Brouillon', ACTIVE: 'Active', ARRETEE: 'Arrêtée' };
function Regles() {
  const moi = useContext(Agent);
  const [liste, setListe] = useState(null);
  const [f, setF] = useState(null);
  const [msg, setMsg] = useState('');
  const [pal, setPal] = useState('');
  const charger = () => api('/gestion/regles').then(setListe).catch(signaler);
  useEffect(() => { charger(); api('/gestion/paliers').then((x) => setPal(x.paliers.join(', '))); }, []);
  const creer = async (e) => {
    e.preventDefault(); setMsg('');
    try { await api('/gestion/regles', { method: 'POST', body: { ...f, seuil: +f.seuil, points: +f.points } }); setF(null); charger(); } catch (x) { setMsg(x.message); }
  };
  const activer = async (r) => {
    setMsg('');
    try {
      const a = await api(`/gestion/regles/${r.id}/apercu`);
      if (!await confirmer(`Activer « ${r.titre} » ?\n\n${a.membres} membre(s) remplissent déjà la condition : ${a.points} point(s) leur seront versés tout de suite. Ensuite, chaque membre qui atteint ${r.seuil} ${CONDITIONS[r.condition]} recevra ${r.points} point(s) automatiquement (une seule fois).`)) return;
      const x = await api(`/gestion/regles/${r.id}/activer`, { method: 'POST' });
      setMsg(`✓ Règle active : ${x.verses} membre(s) récompensé(s) tout de suite.`); charger();
    } catch (x) { setMsg(x.message); }
  };
  const arreter = async (r) => { if (!await confirmer(`Arrêter « ${r.titre} » ? Les points déjà versés restent acquis.`)) return; api(`/gestion/regles/${r.id}/arreter`, { method: 'POST' }).then(charger, signaler); };
  const paliers = async (e) => { e.preventDefault(); setMsg(''); try { const x = await api('/gestion/paliers', { method: 'PUT', body: { paliers: pal } }); setPal(x.paliers.join(', ')); setMsg('✓ Paliers enregistrés'); } catch (y) { setMsg(y.message); } };
  return (<>
    <section className="mp-sec">
      <div className="head-row"><h3 className="m0">Règles de récompense</h3>
        {!f && <button className="btn btn-primary btn-sm" onClick={() => setF({ universite: '', titre: '', condition: 'PRESENCES', seuil: '5', points: '5' })}>+ Nouvelle règle</button>}</div>
      <p className="mp-note">Exemple : « 5 présences = 5 points ». Après l’accord du conseil, les membres qui remplissent déjà la condition sont récompensés tout de suite ; ensuite, la récompense est versée automatiquement à chaque membre qui l’atteint. Une seule fois par membre et par règle.</p>
      {f && (
        <form className="form-mission" onSubmit={creer}>
          <label className="f">Titre<input value={f.titre} onChange={(e) => setF({ ...f, titre: e.target.value })} placeholder="Assiduité de base" autoFocus /></label>
          <ChampUniversite valeur={f.universite} choisir={(u) => setF({ ...f, universite: u })} />
          <div className="mp-row">
            <label className="f">Quand le membre atteint<input type="number" min="1" value={f.seuil} onChange={(e) => setF({ ...f, seuil: e.target.value })} /></label>
            <label className="f">…<select value={f.condition} onChange={(e) => setF({ ...f, condition: e.target.value })}>{Object.entries(CONDITIONS).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>
            <label className="f">Il reçoit (points)<input type="number" min="1" value={f.points} onChange={(e) => setF({ ...f, points: e.target.value })} /></label>
          </div>
          <div className="mp-row"><button className="btn btn-primary">Créer (brouillon)</button><button type="button" className="btn btn-ghost" onClick={() => setF(null)}>Annuler</button></div>
        </form>)}
      {msg && <p className="mp-note">{msg}</p>}
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length === 0 ? <p className="mp-note">Aucune règle.</p> : (
        <div className="table-wrap"><table className="table">
          <thead><tr><th>Règle</th><th>Condition</th><th>Récompense</th><th>Bénéficiaires</th><th>Statut</th><th></th></tr></thead>
          <tbody>{liste.map((r) => (
            <tr key={r.id}><td><b>{r.titre}</b></td><td>{r.seuil} {CONDITIONS[r.condition]}</td><td>+{r.points} pts</td>
              <td>{r.beneficiaires}<br /><span className="mp-note">{r.points_verses} pts versés</span></td><td>{STATUT_REGLE[r.statut]}<small>{r.universite || 'Tout STEP-Up'}</small></td>
              <td><EtatConseil type="recompense" x={r} onChange={charger} />{r.conseil !== 'APPROUVE' || !r.peut_gerer ? null : r.statut !== 'ACTIVE' ? <button className="btn btn-primary btn-sm" onClick={() => activer(r)}>Réactiver</button> : <button className="btn btn-ghost btn-sm" onClick={() => arreter(r)}>Arrêter</button>}</td></tr>))}</tbody>
        </table></div>)}
    </section>
    <section className="mp-sec">
      <h3>Paliers de félicitations</h3>
      <p className="mp-note mtn4">Nombre d’activités (présences et missions) à partir duquel le membre est prévenu.</p>
      <form className="mp-row" onSubmit={paliers}><input className="grow" disabled={moi.cote !== 'STEPUP'} value={pal} onChange={(e) => setPal(e.target.value)} placeholder="5, 10, 25, 50, 100" />{moi.cote === 'STEPUP' && <button className="btn btn-primary">Enregistrer</button>}</form>
    </section>
  </>);
}

// ---------------- Ajustements ----------------
function Ajustements() {
  const [liste, setListe] = useState(null);
  const [f, setF] = useState({ matricule: '', points: '', motif: '' });
  const [msg, setMsg] = useState('');
  const charger = () => api('/gestion/points/ajustements').then(setListe).catch(signaler);
  useEffect(() => { charger(); }, []);
  const envoyer = async (e) => {
    e.preventDefault(); setMsg('');
    try {
      const r = await api('/gestion/points/ajustements', { method: 'POST', body: { ...f, points: +f.points } });
      setMsg(r.attente ? r.message : 'Ajustement enregistré.'); setF({ matricule: '', points: '', motif: '' }); charger();
    } catch (x) { setMsg(x.message); }
  };
  const decider = async (j, valider) => {
    try { await api(`/gestion/points/ajustements/${j.id}/decision`, { method: 'POST', body: { valider } }); charger(); } catch (x) { signaler(x); }
  };
  return (
    <section className="mp-sec">
      <h3>Ajouter ou retirer des points</h3>
      <p className="mp-note mtn4">Bonus (bonne conduite, mission spéciale) ou sanction, toujours avec un motif. Au-delà du seuil fixé dans les réglages, l’autre côté doit valider : la coordination pour STEP-Up, STEP-Up pour la coordination. Un retrait ne fait jamais passer le solde sous zéro.</p>
      <form className="mp-row" onSubmit={envoyer}>
        <input placeholder="Matricule" value={f.matricule} onChange={(e) => setF({ ...f, matricule: e.target.value.toUpperCase() })} />
        <input type="number" placeholder="Points (+ ou –)" value={f.points} onChange={(e) => setF({ ...f, points: e.target.value })} />
        <input className="grow" placeholder="Motif" maxLength={300} value={f.motif} onChange={(e) => setF({ ...f, motif: e.target.value })} />
        <button className="btn btn-primary" disabled={!f.matricule || !+f.points || f.motif.trim().length < 5}>Enregistrer</button>
      </form>
      {msg && <p className="mp-note">{msg}</p>}
      {!liste ? <p className="mp-note">Chargement…</p> : liste.length > 0 && (
        <div className="table-wrap mt10"><table className="table">
          <thead><tr><th>Membre</th><th>Points</th><th>Motif</th><th>Demandé par</th><th>État</th></tr></thead>
          <tbody>{liste.map((j) => (
            <tr key={j.id}><td>{j.nom}<br /><span className="mp-note">{j.matricule}</span></td>
              <td><b>{j.points > 0 ? '+' : ''}{j.points}</b></td><td>{j.motif}</td>
              <td>{j.demande_par_nom}<br /><span className="mp-note">{frDateHeure(j.demande_le)}</span></td>
              <td>{j.statut === 'EN_ATTENTE' ? <><span className="mp-note">{j.a_signer ? 'Votre accord est attendu' : 'En attente de l’autre côté'}</span><br />
                {j.a_signer && <><button className="btn btn-primary btn-sm" onClick={() => decider(j, true)}>Valider</button> <button className="btn btn-ghost btn-sm" onClick={() => decider(j, false)}>Refuser</button></>}</>
                : j.statut === 'VALIDE' ? `Validé${j.traite_par_nom ? ' par ' + j.traite_par_nom : ''}` : `Refusé par ${j.traite_par_nom}`}</td></tr>))}</tbody>
        </table></div>)}
    </section>
  );
}

// ---------------- Compte d'un membre ----------------
function CompteMembre() {
  const [m, setM] = useState('');
  const [x, setX] = useState(null);
  const [err, setErr] = useState('');
  const chercher = async (e) => {
    e.preventDefault(); setErr(''); setX(null);
    try { setX(await api('/gestion/points/membre?matricule=' + encodeURIComponent(m.trim()))); } catch (y) { setErr(y.message); }
  };
  return (
    <section className="mp-sec">
      <h3>Compte de points d’un membre</h3>
      <form className="mp-row" onSubmit={chercher}>
        <input className="grow" placeholder="Matricule" value={m} onChange={(e) => setM(e.target.value.toUpperCase())} />
        <button className="btn btn-primary" disabled={!m.trim()}>Afficher</button>
      </form>
      {err && <p className="emsg">{err}</p>}
      {x && (<>
        <p className="m0 mt10"><b>{x.fiche.nom}</b> · {x.fiche.matricule}</p>
        <div className="points-chiffres mt10">
          <div className="points-case"><b>{x.solde}</b><span>disponibles</span></div>
          <div className="points-case"><b>{x.cumul}</b><span>gagnés à vie</span></div>
          <div className="points-case"><b>{x.niveau}</b><span>niveau</span></div>
          <div className="points-case"><b>{x.score}</b><span>score · fiabilité {x.detail_score.fiabilite} % · présence {x.detail_score.assiduite} %</span></div>
        </div>
        {x.historique.length === 0 ? <p className="mp-note">Aucun mouvement.</p> : (
          <ul className="historique-points">{x.historique.map((l) => (
            <li key={l.id}><span className={'pts ' + (l.points > 0 ? 'plus' : 'moins')}>{l.points > 0 ? '+' : ''}{l.points}</span>
              <span><b>{nomAction(l.type)}</b> · {l.motif}<small>{frDateHeure(l.cree_le)}{l.par_nom ? ' · ' + l.par_nom : ''}</small></span></li>))}
          </ul>)}
      </>)}
    </section>
  );
}

// ---------------- Barème ----------------
// les points de chaque action se règlent dans le barème des budgets
const LIBELLES = [
  ['points_info_base', 'Information vraie : points de base quand le barème ne les fixe pas'],
  ['points_info_penalite', 'Pénalité pour une fausse information'],
  ['seuil_double_validation', 'Ajustement manuel : au-delà de ce nombre, l’autre côté (STEP-Up ou coordination) valide'],
];
function Bareme() {
  const moi = useContext(Agent), stepup = moi.cote === 'STEPUP';
  const [v, setV] = useState(null);
  const [msg, setMsg] = useState('');
  useEffect(() => { api('/gestion/points/parametres').then(setV).catch(signaler); }, []);
  const sauver = async (e) => {
    e.preventDefault(); setMsg('');
    try { setV(await api('/gestion/points/parametres', { method: 'PUT', body: Object.fromEntries(Object.entries(v).map(([k, x]) => [k, +x])) })); setMsg('Enregistré.'); }
    catch (x) { setMsg(x.message); }
  };
  if (!v) return <p className="mp-note">Chargement…</p>;
  return (
    <section className="mp-sec">
      <h3>Pénalités et validation</h3>
      <p className="mp-note">Les points de chaque action se règlent dans « Budgets et barème ». {stepup ? '' : 'Seul STEP-Up modifie ces réglages.'}</p>
      <form onSubmit={sauver} className="bareme">
        {LIBELLES.map(([k, l]) => (
          <label className="f" key={k}>{l}<input type="number" min="0" max="100000" disabled={!stepup} value={v[k] ?? ''} onChange={(e) => setV({ ...v, [k]: e.target.value })} /></label>))}
        {stepup && <button className="btn btn-primary">Enregistrer</button>}{msg && <span className="mp-note"> {msg}</span>}
      </form>
    </section>
  );
}
