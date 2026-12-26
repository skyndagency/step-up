// Conseil : tout ce qui touche aux points est validé par STEP-Up et par la coordination de l'université avant d'être en ligne.
import React, { createContext, useContext, useEffect, useState } from 'react';
import { api } from './client.js';
import { confirmer, demander, frDate, informer, signaler } from './outils.jsx';

export const Agent = createContext({}); // compte connecté : { cote: 'STEPUP' | 'COORD', universite, super, gerer }

/** Pour quels étudiants : STEP-Up choisit l'université ; une coordination travaille pour la sienne. */
export function ChampUniversite({ valeur, choisir, vide = 'Tous les étudiants de STEP-Up' }) {
  const moi = useContext(Agent), [l, setL] = useState([]);
  useEffect(() => { if (moi.cote === 'STEPUP') api('/gestion/focaux').then((x) => setL(x.universites)).catch(signaler); }, []);
  if (moi.cote !== 'STEPUP') return <p className="mp-note m0">Pour les étudiants de : <b>{moi.universite || 'tout STEP-Up'}</b></p>;
  return (
    <label className="f">Pour quels étudiants<select value={valeur || ''} onChange={(e) => choisir(e.target.value)}>
      <option value="">{vide}</option>{[...new Set([...l, valeur].filter(Boolean))].map((u) => <option key={u}>{u}</option>)}</select></label>);
}

/** Les deux accords, et les boutons de la personne connectée. */
export function EtatConseil({ type, x, onChange }) {
  const [busy, setBusy] = useState(false);
  const { gerer } = useContext(Agent);
  const agir = async (action, motif) => {
    setBusy(true);
    try { await api(`/gestion/conseil/${type}/${x.id}`, { method: 'POST', body: { action, motif } }); informer(action === 'accorder' ? 'Accord donné : c’est en ligne.' : action === 'proposer' ? 'Proposé : l’autre côté est prévenu.' : 'Renvoyé avec votre remarque.'); onChange(); }
    catch (e) { signaler(e); } finally { setBusy(false); }
  };
  const refuser = async () => { const m = await demander('Que faut-il revoir ? L’autre côté recevra votre remarque.'); if (m) agir('refuser', m); };
  const accorder = async () => { if (await confirmer(`Donner votre accord pour « ${x.titre} » ? Ce sera en ligne aussitôt.`, { titre: 'Valider en conseil', ok: 'Donner mon accord' })) agir('accorder'); };
  if (x.conseil === 'APPROUVE') return <small className="cs-ok">✓ Validé en conseil</small>;
  return (
    <div className="cs">
      {x.conseil === 'PROPOSE' && <small className="cs-attente">{x.accords.stepup ? '✓ STEP-Up' : '… STEP-Up'} · {x.accords.coordination ? '✓ Coordination' : '… Coordination'}</small>}
      {x.conseil === 'REFUSE' && <small className="emsg">À revoir : {x.refus_motif}</small>}
      {gerer && x.a_proposer && <button type="button" className="btn btn-primary btn-sm" disabled={busy} onClick={() => agir('proposer')}>Proposer au conseil</button>}
      {gerer && x.a_signer && <><button type="button" className="btn btn-primary btn-sm" disabled={busy} onClick={accorder}>Donner mon accord</button>
        <button type="button" className="btn btn-ghost btn-sm" disabled={busy} onClick={refuser}>À revoir</button></>}
    </div>);
}

export default function Conseil({ aller }) {
  const moi = useContext(Agent), [l, setL] = useState(null);
  const charger = () => api('/gestion/conseil').then(setL).catch((e) => { signaler(e); setL([]); });
  useEffect(() => { charger(); }, []);
  const decider = async (x, oui) => {
    const motif = oui ? '' : x.type === 'budget' ? await demander('Que faut-il revoir ?') : 'Refusé';
    if (!oui && !motif) return;
    if (oui && !await confirmer(`${x.libelle} : ${x.titre}\n${x.detail}\n\nDonner votre accord ?`, { titre: 'Valider en conseil', ok: 'Donner mon accord' })) return;
    try {
      if (x.type === 'budget') await api(`/gestion/budgets/${x.id}/${oui ? 'valider' : 'refuser'}`, { method: 'POST', body: { motif } });
      else if (x.type === 'recharge') await api(`/gestion/budgets/recharges/${x.id}/decision`, { method: 'POST', body: { accorder: oui } });
      else await api(`/gestion/points/ajustements/${x.id}/decision`, { method: 'POST', body: { valider: oui } });
      charger();
    } catch (e) { signaler(e); }
  };
  const autre = moi.cote === 'STEPUP' ? 'la coordination' : 'STEP-Up';
  const carte = (x) => (
    <article key={x.type + x.id} className="mission">
      <div className="mission-tete"><b>{x.titre}</b><span className="mission-pts">{x.libelle}</span></div>
      <p className="mp-note m0">{x.universite || 'Tout STEP-Up'} · {frDate(x.le)}{x.par ? ' · ' + x.par : ''}</p>
      <p className="m0">{x.detail}</p>
      {x.accords ? <EtatConseil type={x.type} x={x} onChange={charger} />
        : x.a_signer && moi.gerer && <div className="actions-fiche"><button type="button" className="btn btn-primary btn-sm" onClick={() => decider(x, true)}>Donner mon accord</button>
          <button type="button" className="btn btn-ghost btn-sm" onClick={() => decider(x, false)}>{x.type === 'budget' ? 'À revoir' : 'Refuser'}</button></div>}
    </article>);
  const a = (l || []).filter((x) => x.a_signer), b = (l || []).filter((x) => !x.a_signer);
  return (<>
    <section className="mp-sec">
      <h2>À valider ensemble</h2>
      <p className="mp-note">Missions, événements, récompenses, échanges et budgets : rien n’est ouvert aux étudiants sans l’accord de STEP-Up et de la coordination de l’université.</p>
      {moi.cote === 'COORD' && !moi.universite && <p className="encart">Votre compte n’est pas encore rattaché à une université. Demandez au super administrateur de vous désigner comme coordination.</p>}
      {!l ? <p className="mp-note">Chargement…</p> : (<>
        <h3>Votre accord est attendu ({a.length})</h3>
        {a.length ? <div className="missions mb12">{a.map(carte)}</div> : <p className="mp-note">Rien à valider.</p>}
        {b.length > 0 && <><h3>En attente de {autre} ({b.length})</h3><div className="missions">{b.map(carte)}</div></>}
      </>)}
      <p className="mp-note m0 mt10">Pour proposer : créez une <button type="button" className="lien" onClick={() => aller('missions')}>mission</button>, un <button type="button" className="lien" onClick={() => aller('presences')}>événement</button> ou un <button type="button" className="lien" onClick={() => aller('paiements')}>échange</button>, puis « Proposer au conseil ».</p>
    </section>
    <Focaux />
  </>);
}

function Focaux() {
  const moi = useContext(Agent), [x, setX] = useState(null), [f, setF] = useState({ compte: '', universite: '' });
  useEffect(() => { api('/gestion/focaux').then(setX).catch(signaler); }, []);
  const ajouter = async (e) => { e.preventDefault(); try { setX(await api('/gestion/focaux', { method: 'POST', body: { compte: +f.compte, universite: f.universite } })); setF({ compte: '', universite: '' }); } catch (y) { signaler(y); } };
  const retirer = async (c) => { if (await confirmer(`Retirer ${c.nom} (${c.universite}) ? Cette université n’aura plus de coordination pour les points.`)) api('/gestion/focaux?id=' + c.id, { method: 'DELETE' }).then(setX, signaler); };
  if (!x) return null;
  const stepup = moi.cote === 'STEPUP';
  return (
    <section className="mp-sec">
      <h3>Coordinations des universités</h3>
      <p className="mp-note">La coordination est le point focal : elle propose, cosigne et suit les points de son université avec STEP-Up.</p>
      {!x.focaux.length ? <p className="encart">Aucune coordination désignée.</p> : <ul className="liste-projets">{x.focaux.map((c) => (
        <li key={c.id} className="projet-l"><span><b>{c.universite}</b><small>{c.nom}</small></span>{stepup && <button type="button" className="btn btn-ghost btn-sm" onClick={() => retirer(c)}>Retirer</button>}</li>))}</ul>}
      {stepup && (
        <form className="mp-row mt10" onSubmit={ajouter}>
          <label className="f">Compte de la coordination<select value={f.compte} onChange={(e) => setF({ ...f, compte: e.target.value })}><option value="">Choisir…</option>{x.comptes.map((c) => <option key={c.id} value={c.id}>{c.nom} · {c.email}</option>)}</select></label>
          <label className="f">Université<input list="mp-universites" value={f.universite} onChange={(e) => setF({ ...f, universite: e.target.value })} placeholder="Nom exact, comme chez les étudiants" /><datalist id="mp-universites">{x.universites.map((u) => <option key={u} value={u} />)}</datalist></label>
          <button className="btn btn-primary" disabled={!f.compte || f.universite.trim().length < 3}>Désigner</button>
        </form>)}
    </section>);
}
