// Budgets de points : STEP-Up fixe le sien ; une université propose le sien (validé par STEP-Up) ou reçoit un forfait.
// Budget → lignes (plafonds) → barème (règles : quelle action rapporte combien). Un point n'a pas de valeur en argent.
import React, { useContext, useEffect, useState } from 'react';
import { api, montant as argent } from './client.js';
import { Agent, ChampUniversite } from './Conseil.jsx';
import { confirmer, demander, informer, signaler, frDate, useEchap, Onglets } from './outils.jsx';

const nb = (n) => (n == null ? '—' : Number(n).toLocaleString('fr-FR'));
const ETATS = { BROUILLON: ['Brouillon', 'e-bro'], A_CONFIRMER: ['À valider par STEP-Up', 'e-conf'], OUVERT: ['Ouvert', 'e-ouv'], CLOS: ['Clos', 'e-clo'] };
const Etat = ({ s }) => <span className={'bp-etat ' + ETATS[s][1]}>{ETATS[s][0]}</span>;
const periode = (b) => (b.debut || b.fin ? `${b.debut ? frDate(b.debut) : '…'} → ${b.fin ? frDate(b.fin) : 'sans fin'}` : 'Sans période');
/** Jauge à une seule teinte ; les chiffres restent écrits à côté. */
function Jauge({ part, alerte }) {
  const p = Math.max(0, Math.min(100, part || 0));
  return <div className="bp-jauge" role="img" aria-label={`${p} % distribué`}><i style={{ width: p + '%' }} className={alerte && p >= alerte ? 'haut' : ''} /></div>;
}
const Alerte = ({ p, seuil }) => (p != null && p >= seuil ? <span className="bp-alerte">⚠ {p} % consommé</span> : null);

export default function Budgets({ moi }) {
  const [id, setId] = useState(0);
  const [onglet, setOnglet] = useState('lignes');
  return id ? <DetailBudget id={id} moi={moi} onglet={onglet} aller={(o) => setOnglet(o || 'lignes')} retour={() => { setId(0); setOnglet('lignes'); }} />
    : <ListeBudgets ouvrir={setId} />;
}

// ---------------- Liste ----------------
function ListeBudgets({ ouvrir }) {
  const moi = useContext(Agent);
  const [x, setX] = useState(null);
  const [err, setErr] = useState('');
  const [creer, setCreer] = useState(false);
  const charger = () => api('/gestion/budgets').then(setX).catch((e) => setErr(e.message));
  useEffect(() => { charger(); }, []);
  if (err) return <div className="budgets"><p className="emsg">{err}</p></div>;
  if (!x) return <div className="budgets"><p className="mp-note">Chargement…</p></div>;
  return (
    <div className="budgets">
      <div className="bp-tete">
        <p className="mp-note m0">Les points de chaque université viennent de son budget. S’il manque des points, ceux des étudiants attendent, puis arrivent tout seuls dès que le budget est approvisionné.</p>
        {(x.peut_fixer || (moi.gerer && moi.universite)) && <button type="button" className="btn btn-primary" onClick={() => setCreer(true)}>{x.peut_fixer ? '+ Nouveau budget' : 'Proposer un budget'}</button>}
      </div>
      {x.attentes.length > 0 && <p className="encart m0">Points en attente de budget : {x.attentes.map((a) => `${a.universite || 'STEP-Up'} ${nb(a.points)}`).join(' · ')}.</p>}
      {!x.budgets.length && <p className="encart m0">Aucun budget pour l’instant.</p>}
      <div className="bp-cartes">
        {x.budgets.map((b) => (
          <button type="button" key={b.id} className="bp-carte" onClick={() => ouvrir(b.id)}>
            <span className="bp-c-t"><span><b>{b.nom}</b><small>{b.universite || 'STEP-Up'} · {periode(b)}{b.source ? ' · ' + b.source : ''}</small></span><Etat s={b.statut} /></span>
            <span className="bp-c-v"><b>{b.total_points == null ? 'Sans plafond' : nb(b.total_points)}</b>{b.total_points != null && <span>points</span>}</span>
            <Jauge part={b.pourcentage} alerte={b.alerte_pct} />
            <span className="bp-chiffres"><span><b>{nb(b.distribue)}</b> distribués</span><span><b>{b.reste == null ? '—' : nb(b.reste)}</b> restants</span><span><b>{nb(b.membres)}</b> membres</span></span>
            <span className="bp-c-p">
              <Alerte p={b.pourcentage} seuil={b.alerte_pct} />
              {b.attente > 0 && <span className="bp-attente">{b.attente} action(s) en attente de budget</span>}
              {b.statut === 'A_CONFIRMER' && <span className="bp-attente">Proposé : STEP-Up doit le valider</span>}
            </span>
          </button>))}
      </div>
      {creer && <FenetreBudget onFermer={() => setCreer(false)} onFini={(b) => { setCreer(false); ouvrir(b.id); }} />}
    </div>);
}

// ---------------- Détail ----------------
const ONGLETS = [['lignes', 'Lignes du budget'], ['bareme', 'Barème (règles)'], ['attente', 'En attente de budget'], ['journal', 'Journal']];
function DetailBudget({ id, moi: agent, onglet, aller, retour }) {
  const [x, setX] = useState(null);
  const [err, setErr] = useState('');
  const [fen, setFen] = useState(null); // { type, objet }
  const charger = () => api('/gestion/budgets/' + id).then(setX).catch((e) => setErr(e.message));
  useEffect(() => { charger(); }, [id]);
  if (err) return <div className="budgets"><button type="button" className="btn btn-ghost btn-sm" onClick={retour}>← Tous les budgets</button><p className="emsg">{err}</p></div>;
  if (!x) return <div className="budgets"><p className="mp-note">Chargement…</p></div>;
  const b = x.budget; const m = x.peut_modifier; const stepup = agent.super;
  const action = async (quoi, texte, titre) => {
    const motif = quoi === 'refuser' && stepup ? await demander('Que faut-il revoir ? La coordination recevra votre remarque.') : '';
    if (quoi === 'refuser' && stepup ? !motif : !(await confirmer(texte, { titre }))) return;
    try { const r = await api(`/gestion/budgets/${id}/${quoi}`, { method: 'POST', body: { motif } }); if (r.message) informer(r.message); charger(); } catch (e) { signaler(e); }
  };
  const fini = () => { setFen(null); charger(); };
  return (
    <div className="budgets">
      <button type="button" className="btn btn-ghost btn-sm retour-espace" onClick={retour}>← Tous les budgets</button>
      <div className="bp-titre">
        <div><h2>{b.nom} <Etat s={b.statut} /></h2><p className="mp-note m0">{b.universite || 'STEP-Up'} · {periode(b)}{b.source ? ' · ' + b.source : ''}{b.description ? ' · ' + b.description : ''}</p></div>
        <div className="bp-actions">
          {m && <button type="button" className="btn btn-ghost btn-sm" onClick={() => setFen({ type: 'budget' })}>Modifier</button>}
          {x.a_envoyer && <button type="button" className="btn btn-primary btn-sm" onClick={() => action('envoyer', stepup ? `Ouvrir « ${b.nom} » ? Ses points sont disponibles aussitôt${b.universite ? ' pour les étudiants de ' + b.universite : ''}.` : `Envoyer « ${b.nom} » à STEP-Up ? Le super administrateur le validera.`, stepup ? 'Ouvrir le budget' : 'Proposer le budget')}>{stepup ? 'Ouvrir le budget' : 'Envoyer à STEP-Up'}</button>}
          {x.peut_valider && <button type="button" className="btn btn-primary btn-sm" onClick={() => action('valider', `Valider « ${b.nom} » (${nb(b.total_points)} points), proposé par ${b.demande_par_nom || 'la coordination'} ?`, 'Valider le budget')}>Valider le budget</button>}
          {b.statut === 'A_CONFIRMER' && agent.gerer && <button type="button" className="btn btn-ghost btn-sm" onClick={() => action('refuser', 'Reprendre ce budget pour le modifier ?', 'Reprendre')}>{stepup ? 'À revoir' : 'Reprendre'}</button>}
          {b.statut === 'OUVERT' && b.total_points != null && agent.gerer && (stepup || b.peut_demander) && <button type="button" className="btn btn-primary btn-sm" onClick={() => setFen({ type: 'recharge' })}>{stepup ? '+ Ajouter des points' : 'Demander des points'}</button>}
          {stepup && b.statut === 'OUVERT' && <button type="button" className="btn btn-ghost btn-sm" onClick={() => action('clore', `Clore « ${b.nom} » ? Ses règles s’arrêtent. Les étudiants gardent leurs points.`, 'Clore le budget')}>Clore</button>}
        </div>
      </div>
      {b.statut === 'A_CONFIRMER' && <p className="encart">Proposé par {b.demande_par_nom || 'la coordination'} : le super administrateur de STEP-Up doit le valider.</p>}
      {x.recharges.some((y) => y.statut === 'EN_ATTENTE') && <p className="encart">Demande de points en cours : +{nb(x.recharges.find((y) => y.statut === 'EN_ATTENTE').points)}. Réponse de STEP-Up attendue (onglet Conseil).</p>}
      <div className="bp-kpis">
        <div><small>Total</small><b>{b.total_points == null ? 'Sans plafond' : nb(b.total_points)}</b><em>{b.reparti ? `${nb(b.reparti)} répartis en lignes` : 'points'}</em></div>
        <div><small>Distribués</small><b>{nb(b.distribue)}</b><em>{b.pourcentage != null ? b.pourcentage + ' %' : ' '}</em></div>
        <div><small>Restants</small><b>{b.reste == null ? '—' : nb(b.reste)}</b><em>{b.fin ? 'jusqu’au ' + frDate(b.fin) : 'sans date de fin'}</em></div>
        <div><small>En attente</small><b>{nb(x.attente.p)}</b><em>{x.attente.n} action(s)</em></div>
      </div>
      <div className="bp-bilan"><span>Payé aux étudiants lors des échanges : <b>{argent(b.paye.montant)}</b> <small>({nb(b.paye.points)} points, {nb(b.paye.membres)} personne(s))</small></span></div>
      <Onglets liste={ONGLETS.map(([k, l]) => [k, k === 'attente' && x.attente.n ? `${l} (${x.attente.n})` : l])} actif={onglet} choisir={aller} nom="Rubriques du budget" />
      {onglet === 'lignes' && <Lignes x={x} m={m} setFen={setFen} />}
      {onglet === 'bareme' && <Bareme x={x} m={m} setFen={setFen} recharger={charger} />}
      {onglet === 'attente' && <Attente id={id} />}
      {onglet === 'journal' && <Journal id={id} />}
      {fen?.type === 'budget' && <FenetreBudget b={b} onFermer={() => setFen(null)} onFini={fini} />}
      {fen?.type === 'ligne' && <FenetreLigne b={b} ligne={fen.objet} onFermer={() => setFen(null)} onFini={fini} />}
      {fen?.type === 'deplacer' && <FenetreDeplacer b={b} lignes={x.lignes} onFermer={() => setFen(null)} onFini={fini} />}
      {fen?.type === 'regle' && <FenetreRegle b={b} lignes={x.lignes} regle={fen.objet} onFermer={() => setFen(null)} onFini={fini} />}
      {fen?.type === 'recharge' && <FenetreRecharge b={b} stepup={stepup} onFermer={() => setFen(null)} onFini={fini} />}
    </div>);
}

function Lignes({ x, m, setFen }) {
  const b = x.budget;
  return (
    <section className="mp-sec">
      <div className="bp-sec-t"><h3>Lignes du budget <small>répartition par service</small></h3>
        {m && <><button type="button" className="btn btn-ghost btn-sm" onClick={() => setFen({ type: 'deplacer' })} disabled={x.lignes.filter((l) => l.plafond != null).length < 2}>⇄ Déplacer des points</button>
          <button type="button" className="btn btn-primary btn-sm" onClick={() => setFen({ type: 'ligne' })}>+ Ligne</button></>}</div>
      {b.total_points != null && <p className="mp-note mtn4">{nb(b.reparti)} points répartis sur {nb(b.total_points)} · {nb(Math.max(0, b.total_points - b.reparti))} non répartis.</p>}
      {!x.lignes.length ? <p className="encart m0">Aucune ligne : ajoutez les services de ce budget (recommandations, missions, événements…).</p> : (
        <div className="bp-table"><table>
          <thead><tr><th>Ligne (service)</th><th>Plafond</th><th>Consommation</th><th>Distribués</th><th>Restants</th><th>Règles actives</th>{m && <th aria-label="Actions" />}</tr></thead>
          <tbody>{x.lignes.map((l) => (
            <tr key={l.id}>
              <td data-l="Ligne"><b>{l.nom}</b></td>
              <td data-l="Plafond">{l.plafond == null ? 'Sans plafond' : nb(l.plafond)}</td>
              <td data-l="Consommation" className="bp-conso">{l.plafond != null ? <><Jauge part={l.pourcentage} alerte={b.alerte_pct} /><Alerte p={l.pourcentage} seuil={b.alerte_pct} /></> : '—'}</td>
              <td data-l="Distribués">{nb(l.distribue)}</td>
              <td data-l="Restants">{l.reste == null ? '—' : nb(l.reste)}</td>
              <td data-l="Règles">{l.nb_regles}</td>
              {m && <td className="bp-act"><button type="button" className="btn btn-ghost btn-sm" onClick={() => setFen({ type: 'ligne', objet: l })}>Modifier</button></td>}
            </tr>))}</tbody>
        </table></div>)}
      <p className="mp-note mt10 m0">Une ligne épuisée s’arrête seule, sans toucher les autres : les actions suivantes sont mises en attente. Tout déplacement de points est inscrit au journal.</p>
    </section>);
}

function Bareme({ x, m, setFen, recharger }) {
  const basculer = async (r) => {
    try { await api('/gestion/budgets/regles/' + r.id, { method: 'PUT', body: { statut: r.statut === 'ACTIVE' ? 'ARRETEE' : 'ACTIVE' } }); recharger(); } catch (e) { signaler(e); }
  };
  const plafonds = (r) => [r.plafond_jour && `${r.plafond_jour} / jour`, r.plafond_mois && `${r.plafond_mois} / mois`, r.plafond_total && `${r.plafond_total} au total`].filter(Boolean).join(' · ') || '—';
  return (
    <section className="mp-sec">
      <div className="bp-sec-t"><h3>Barème <small>qui gagne combien, pour quoi, sur quelle ligne</small></h3>
        {m && <button type="button" className="btn btn-primary btn-sm" onClick={() => setFen({ type: 'regle' })} disabled={!x.lignes.length}>+ Nouvelle règle</button>}</div>
      {!x.lignes.length && <p className="encart">Créez d’abord une ligne du budget.</p>}
      {!x.regles.length ? <p className="encart m0">Aucune règle : sans règle active, ce budget ne verse aucun point.</p> : (
        <div className="bp-table"><table>
          <thead><tr><th>Action</th><th>Points</th><th>Ligne</th><th>Mode</th><th>Versement</th><th>Plafond par membre</th><th>Versés</th><th>Active</th>{m && <th aria-label="Modifier" />}</tr></thead>
          <tbody>{x.regles.map((r) => (
            <tr key={r.id} className={r.statut === 'ARRETEE' ? 'bp-off' : ''}>
              <td data-l="Action"><b>{r.libelle}</b><small>{r.debut || r.fin ? `${r.debut ? frDate(r.debut) : '…'} → ${r.fin ? frDate(r.fin) : '…'}` : ''}</small></td>
              <td data-l="Points"><b>{r.fixe ? nb(r.points) : '—'}</b><small>{r.formule || ''}</small></td>
              <td data-l="Ligne">{r.ligne_nom}</td>
              <td data-l="Mode"><span className={'bp-mode ' + (r.mode === 'AUTO' ? 'm-auto' : 'm-man')}>{r.mode === 'AUTO' ? 'Automatique' : 'Manuel'}</span></td>
              <td data-l="Versement">{r.moment}</td>
              <td data-l="Plafond">{plafonds(r)}</td>
              <td data-l="Versés">{nb(r.verses)}{r.membres ? <small>{nb(r.membres)} membre(s)</small> : null}</td>
              <td data-l="Active"><button type="button" role="switch" aria-checked={r.statut === 'ACTIVE'} className={'bp-inter' + (r.statut === 'ACTIVE' ? ' on' : '')} disabled={!m} onClick={() => basculer(r)}
                aria-label={(r.statut === 'ACTIVE' ? 'Arrêter' : 'Activer') + ' : ' + r.libelle} /></td>
              {m && <td className="bp-act"><button type="button" className="btn btn-ghost btn-sm" onClick={() => setFen({ type: 'regle', objet: r })}>Modifier</button></td>}
            </tr>))}</tbody>
        </table></div>)}
      <p className="mp-note mt10 m0">Si deux budgets ouverts récompensent la même action, celle du budget qui finit le plus tôt s’applique.</p>
    </section>);
}

function Attente({ id }) {
  const [l, setL] = useState(null);
  const charger = () => api(`/gestion/budgets/${id}/attente`).then(setL).catch((e) => { signaler(e); setL([]); });
  useEffect(() => { charger(); }, [id]);
  if (!l) return <p className="mp-note">Chargement…</p>;
  const total = l.reduce((s, a) => s + a.points, 0);
  return (
    <section className="mp-sec">
      <div className="bp-sec-t"><h3>Points en attente de budget <small>{l.length} action(s) · {nb(total)} point(s)</small></h3></div>
      <p className="mp-note mtn4">Points déjà gagnés que le budget ne couvre pas encore. Ils sont versés tout seuls dès que le budget est approvisionné.</p>
      {!l.length ? <p className="encart m0">Rien en attente.</p> : (
        <div className="bp-table"><table>
          <thead><tr><th>Date</th><th>Membre</th><th>Action</th><th>Points</th></tr></thead>
          <tbody>{l.map((a) => <tr key={a.id}><td data-l="Date">{frDate(a.cree_le)}</td><td data-l="Membre">{a.matricule}</td><td data-l="Action">{a.motif}</td><td data-l="Points">{a.points}</td></tr>)}</tbody>
        </table></div>)}
    </section>);
}

const OPERATIONS = { BUDGET_CREE: 'Budget créé', BUDGET_TOTAL: 'Total modifié', BUDGET_MODIFIE: 'Budget modifié', BUDGET_PROPOSE: 'Budget proposé', BUDGET_A_REVOIR: 'À revoir',
  BUDGET_OUVERT: 'Budget ouvert', BUDGET_APPROVISIONNE: 'Points ajoutés', POINTS_DEMANDES: 'Points demandés', POINTS_REFUSES: 'Demande refusée', BUDGET_CLOS: 'Budget clos', LIGNE_CREEE: 'Ligne créée', LIGNE_PLAFOND: 'Plafond modifié', LIGNE_SUPPRIMEE: 'Ligne supprimée',
  LIGNE_DEPLACEMENT: 'Points déplacés', REGLE_CREEE: 'Règle créée', REGLE_MODIFIEE: 'Règle modifiée' };
function Journal({ id }) {
  const [l, setL] = useState(null);
  useEffect(() => { api(`/gestion/budgets/${id}/journal`).then(setL).catch((e) => { signaler(e); setL([]); }); }, [id]);
  if (!l) return <p className="mp-note">Chargement…</p>;
  return (
    <section className="mp-sec"><h3>Journal du budget</h3>
      {!l.length ? <p className="encart m0">Aucune opération enregistrée.</p> : (
        <ul className="bp-journal">{l.map((j) => <li key={j.id}><span>{new Date(j.le).toLocaleString('fr-FR', { dateStyle: 'short', timeStyle: 'short' })}</span><b>{OPERATIONS[j.action] || j.action}</b> {j.detail}<small>{j.par_nom || '—'}</small></li>)}</ul>)}
    </section>);
}

// ---------------- Fenêtres ----------------
function Fenetre({ titre, onFermer, children, onSubmit }) {
  useEchap(onFermer);
  return (
    <div className="voile" role="dialog" aria-modal="true" aria-label={titre} onClick={(e) => { if (e.target === e.currentTarget) onFermer(); }}>
      <form className="mp-sec fenetre bp-fen" onSubmit={(e) => { e.preventDefault(); onSubmit(); }}>
        <button type="button" className="fen-x" onClick={onFermer} aria-label="Fermer">✕</button>
        <h2>{titre}</h2>{children}
      </form>
    </div>);
}
const Champ = ({ l, err, children, aide }) => <label className="f"><span>{l}</span>{children}{aide && <small className="mp-note">{aide}</small>}{err && <small className="emsg">{err}</small>}</label>;
const useEnvoi = () => {
  const [busy, setBusy] = useState(false); const [e, setE] = useState({});
  const envoyer = async (fn) => { setBusy(true); setE({}); try { await fn(); } catch (x) { setE({ ...(x.champs || {}), _: x.message }); } finally { setBusy(false); } };
  return { busy, e, envoyer };
};

function FenetreBudget({ b, onFermer, onFini }) {
  const moi = useContext(Agent);
  const [f, setF] = useState(() => ({ nom: b?.nom || '', description: b?.description || '', debut: b?.debut || '', fin: b?.fin || '', total_points: b?.total_points ?? '',
    universite: b?.universite || '', source: b?.source || '', alerte_pct: b?.alerte_pct ?? 80 }));
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const { busy, e, envoyer } = useEnvoi();
  return (
    <Fenetre titre={b ? 'Modifier le budget' : moi.cote === 'STEPUP' ? 'Nouveau budget de points' : 'Proposer un budget de points'} onFermer={onFermer}
      onSubmit={() => envoyer(async () => onFini(await api(b ? '/gestion/budgets/' + b.id : '/gestion/budgets', { method: b ? 'PUT' : 'POST', body: f })))}>
      {!b && <ChampUniversite valeur={f.universite} choisir={(u) => setF({ ...f, universite: u })} vide="Budget de STEP-Up (invitations et activités de STEP-Up)" />}
      <Champ l="Nom du budget" err={e.nom}><input value={f.nom} onChange={set('nom')} placeholder="Ex. Programme de fidélité 2027" autoFocus /></Champ>
      <div className="duo"><Champ l="Début" err={e.debut}><input type="date" value={f.debut} onChange={set('debut')} /></Champ><Champ l="Fin" err={e.fin} aide="Vide : sans date de fin"><input type="date" value={f.fin} onChange={set('fin')} /></Champ></div>
      <Champ l="Total de points" err={e.total_points} aide="Vide : sans plafond (à fixer plus tard)"><input type="number" min="0" value={f.total_points} onChange={set('total_points')} /></Champ>
      <Champ l="Source du financement (facultatif)"><input value={f.source} onChange={set('source')} maxLength={160} /></Champ>
      <Champ l="Description (facultatif)"><input value={f.description} onChange={set('description')} maxLength={1000} /></Champ>
      <Champ l="Alerte à (%)" err={e.alerte_pct}><input type="number" min="1" max="100" value={f.alerte_pct} onChange={set('alerte_pct')} /></Champ>
      {e._ && <p className="emsg m0">{e._}</p>}
      <button className="btn btn-primary btn-block" disabled={busy}>{busy ? 'Enregistrement…' : b ? 'Enregistrer' : 'Créer en brouillon'}</button>
    </Fenetre>);
}

function FenetreLigne({ b, ligne, onFermer, onFini }) {
  const [f, setF] = useState({ nom: ligne?.nom || '', plafond: ligne?.plafond ?? '' });
  const { busy, e, envoyer } = useEnvoi();
  const libre = b.total_points == null ? null : b.total_points - b.reparti + (ligne?.plafond || 0);
  return (
    <Fenetre titre={ligne ? 'Modifier la ligne' : 'Nouvelle ligne du budget'} onFermer={onFermer}
      onSubmit={() => envoyer(async () => { await api(ligne ? '/gestion/budgets/lignes/' + ligne.id : `/gestion/budgets/${b.id}/lignes`, { method: ligne ? 'PUT' : 'POST', body: f }); onFini(); })}>
      <Champ l="Service" err={e.nom}><input value={f.nom} onChange={(x) => setF({ ...f, nom: x.target.value })} placeholder="Ex. Vie associative" autoFocus /></Champ>
      <Champ l="Plafond (points)" err={e.plafond} aide={libre != null ? `${nb(libre)} points disponibles dans ce budget · vide : sans plafond propre` : 'Vide : sans plafond propre'}>
        <input type="number" min="0" value={f.plafond} onChange={(x) => setF({ ...f, plafond: x.target.value })} /></Champ>
      {ligne && <p className="mp-note m0">Déjà {nb(ligne.distribue)} points distribués sur cette ligne.</p>}
      {e._ && <p className="emsg m0">{e._}</p>}
      <button className="btn btn-primary btn-block" disabled={busy}>{busy ? 'Enregistrement…' : 'Enregistrer'}</button>
    </Fenetre>);
}

function FenetreDeplacer({ b, lignes, onFermer, onFini }) {
  const L = lignes.filter((l) => l.plafond != null);
  const [f, setF] = useState({ de: L[0]?.id || '', vers: L[1]?.id || '', points: '' });
  const { busy, e, envoyer } = useEnvoi();
  const de = L.find((l) => l.id === +f.de);
  return (
    <Fenetre titre="Déplacer des points entre lignes" onFermer={onFermer}
      onSubmit={() => envoyer(async () => { await api(`/gestion/budgets/${b.id}/deplacer`, { method: 'POST', body: { de: +f.de, vers: +f.vers, points: +f.points } }); onFini(); })}>
      <Champ l="De la ligne"><select value={f.de} onChange={(x) => setF({ ...f, de: x.target.value })}>{L.map((l) => <option key={l.id} value={l.id}>{l.nom} ({nb(l.reste)} restants)</option>)}</select></Champ>
      <Champ l="Vers la ligne"><select value={f.vers} onChange={(x) => setF({ ...f, vers: x.target.value })}>{L.map((l) => <option key={l.id} value={l.id}>{l.nom}</option>)}</select></Champ>
      <Champ l="Points à déplacer" err={e.points} aide={de ? `Au plus ${nb(de.reste)}` : ''}><input type="number" min="1" value={f.points} onChange={(x) => setF({ ...f, points: x.target.value })} autoFocus /></Champ>
      <p className="mp-note m0">Le total du budget ne change pas. Le déplacement est inscrit au journal.</p>
      {e._ && <p className="emsg m0">{e._}</p>}
      <button className="btn btn-primary btn-block" disabled={busy || !f.points}>{busy ? 'Déplacement…' : 'Déplacer'}</button>
    </Fenetre>);
}

function FenetreRegle({ b, lignes, regle, onFermer, onFini }) {
  const [cat, setCat] = useState(null);
  useEffect(() => { api('/gestion/budgets/actions').then(setCat).catch(() => setCat({ actions: [] })); }, []);
  const [f, setF] = useState(() => ({ action: regle?.action || 'PRESENCE', ligne_id: regle?.ligne_id || lignes[0]?.id || '', points: regle?.points ?? 1,
    plafond_jour: regle?.plafond_jour ?? '',
    plafond_mois: regle?.plafond_mois ?? '', plafond_total: regle?.plafond_total ?? '', debut: regle?.debut || '', fin: regle?.fin || '', statut: regle?.statut || 'ACTIVE' }));
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const { busy, e, envoyer } = useEnvoi();
  if (!cat) return null;
  const a = cat.actions.find((x) => x.code === f.action) || {};
  const ligne = lignes.find((l) => l.id === +f.ligne_id);
  return (
    <Fenetre titre={regle ? 'Modifier la règle' : 'Nouvelle règle d’attribution'} onFermer={onFermer}
      onSubmit={() => envoyer(async () => { await api(regle ? '/gestion/budgets/regles/' + regle.id : `/gestion/budgets/${b.id}/regles`, { method: regle ? 'PUT' : 'POST', body: f }); onFini(); })}>
      <Champ l="Action" err={e.action}>
        <select value={f.action} onChange={set('action')} disabled={!!regle}>{cat.actions.map((x) => <option key={x.code} value={x.code}>{x.libelle}</option>)}</select></Champ>
      <p className="mp-note m0">{a.mode === 'AUTO' ? 'Automatique' : 'Manuel'} · versé {a.moment}{a.formule ? ' · ' + a.formule : ''}</p>
      <div className="duo">
        {a.fixe ? <Champ l={f.action === 'INFORMATION' ? 'Base (points)' : 'Points'} err={e.points}><input type="number" min="0" value={f.points} onChange={set('points')} /></Champ>
          : <div className="f"><span>Points</span><p className="mp-note m0 bp-formule">{a.formule}</p></div>}
        <Champ l="Ligne du budget" err={e.ligne_id}><select value={f.ligne_id} onChange={set('ligne_id')}>{lignes.map((l) => <option key={l.id} value={l.id}>{l.nom}</option>)}</select></Champ>
      </div>
      <div className="trio">
        <Champ l="Plafond / jour" err={e.plafond_jour}><input type="number" min="1" value={f.plafond_jour} onChange={set('plafond_jour')} placeholder="—" /></Champ>
        <Champ l="Plafond / mois" err={e.plafond_mois}><input type="number" min="1" value={f.plafond_mois} onChange={set('plafond_mois')} placeholder="—" /></Champ>
        <Champ l="Plafond total" err={e.plafond_total}><input type="number" min="1" value={f.plafond_total} onChange={set('plafond_total')} placeholder="—" /></Champ>
      </div>
      <p className="mp-note mtn4">Plafonds par membre, en points. Vide : sans limite.</p>
      <div className="duo"><Champ l="Active du" err={e.debut}><input type="date" value={f.debut} onChange={set('debut')} /></Champ><Champ l="au" err={e.fin}><input type="date" value={f.fin} onChange={set('fin')} /></Champ></div>
      {ligne && <p className="bp-calc">Pris sur la ligne « {ligne.nom} » : {ligne.reste == null ? 'sans plafond' : nb(ligne.reste) + ' points restants'}.</p>}
      {e._ && <p className="emsg m0">{e._}</p>}
      <button className="btn btn-primary btn-block" disabled={busy}>{busy ? 'Enregistrement…' : 'Enregistrer la règle'}</button>
    </Fenetre>);
}

function FenetreRecharge({ b, stepup, onFermer, onFini }) {
  const [f, setF] = useState({ points: '', motif: '' });
  const { busy, e, envoyer } = useEnvoi();
  return (
    <Fenetre titre={stepup ? 'Ajouter des points' : 'Demander des points à STEP-Up'} onFermer={onFermer}
      onSubmit={() => envoyer(async () => { const r = await api(`/gestion/budgets/${b.id}/recharges`, { method: 'POST', body: { ...f, points: +f.points } }); informer(r.message); onFini(); })}>
      <Champ l="Nombre de points" err={e.points}><input type="number" min="1" value={f.points} onChange={(x) => setF({ ...f, points: x.target.value })} autoFocus /></Champ>
      <Champ l="Raison"><input value={f.motif} onChange={(x) => setF({ ...f, motif: x.target.value })} maxLength={300} placeholder="Ex. Plus de présents que prévu" /></Champ>
      {e._ && <p className="emsg m0">{e._}</p>}
      <button className="btn btn-primary btn-block" disabled={busy || !f.points}>{busy ? 'Envoi…' : stepup ? 'Ajouter' : 'Envoyer la demande'}</button>
    </Fenetre>);
}
