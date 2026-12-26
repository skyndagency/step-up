// Espace du membre : mes points, événements, missions, opportunités, échanges
import React, { useEffect, useState } from 'react';
import { api, montant as fc, nomAction } from './client.js';
import { confirmer, frDate, frDateHeure, Onglets } from './outils.jsx';
import Inviter from './Inviter.jsx';

const ONGLETS = [['points', 'Mes points'], ['inviter', 'Inviter un camarade'], ['missions', 'Missions'], ['payants', 'Événements payants'], ['opportunites', 'Opportunités'], ['echanger', 'Échanger']];
export default function EspacePoints({ onglet: o, choisir: setOnglet }) {
  const onglet = ONGLETS.some(([k]) => k === o) ? o : 'points';
  return (
    <div className="pile">
      <Onglets liste={ONGLETS} actif={onglet} choisir={setOnglet} nom="Mes points" />
      {onglet === 'points' && <MesPoints aller={setOnglet} />}
      {onglet === 'inviter' && <Inviter />}
      {onglet === 'missions' && <Missions />}
      {onglet === 'payants' && <EvenementsPayants />}
      {onglet === 'opportunites' && <Opportunites />}
      {onglet === 'echanger' && <EchangerPoints />}
    </div>);
}

const OPERATEURS = ['M-Pesa', 'Airtel Money', 'Orange Money', 'Afrimoney'];
const STATUT_CONVERSION = { EN_ATTENTE: ['En attente de paiement', ''], PAYEE: ['Payé', 'ok'], REFUSEE: ['Refusé', 'ko'], ANNULEE: ['Annulé', ''] };

// échanger ses points contre de l'argent (séances ouvertes par l'administration : en ligne ou au siège)
function EchangerPoints() {
  const [x, setX] = useState(null);
  const [n, setN] = useState({});
  const [mm, setMm] = useState({ numero: '', operateur: '' });
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(0);
  const charger = () => api('/espace/paiements-points').then((d) => { setX(d); setMm((m) => (m.numero ? m : { numero: d.mobile_money.numero || '', operateur: d.mobile_money.operateur || '' })); }).catch((e) => setErr(e.message));
  useEffect(() => { charger(); }, []);
  if (!x) return err ? <p className="emsg">{err}</p> : <p className="mp-note">Chargement…</p>;
  const demander = async (s) => {
    setErr(''); setBusy(s.id);
    const body = s.mode_echange === 'PAQUET' ? { seance: s.id, paquets: +n[s.id] || 1 } : { seance: s.id, points: +n[s.id] };
    try { await api('/espace/paiements-points', { method: 'POST', body: { ...body, ...mm } }); setN({ ...n, [s.id]: '' }); await charger(); }
    catch (e) { setErr(e.message); } finally { setBusy(0); }
  };
  const annuler = async (ref) => { setErr(''); try { await api('/espace/paiements-points/' + ref, { method: 'DELETE' }); await charger(); } catch (e) { setErr(e.message); } };
  return (
    <section className="mp-sec">
      <h2>Échanger mes points</h2>
      {x.seances.some((s) => s.en_ligne) && (
        <div className="mp-row mb10">
          <label className="f">Numéro Mobile Money qui recevra l’argent<input type="tel" inputMode="tel" autoComplete="tel" value={mm.numero} onChange={(e) => setMm({ ...mm, numero: e.target.value })} placeholder="+243 8…" /></label>
          <label className="f">Opérateur<select value={mm.operateur} onChange={(e) => setMm({ ...mm, operateur: e.target.value })}><option value="">Choisir…</option>{OPERATEURS.map((o) => <option key={o}>{o}</option>)}</select></label>
        </div>)}
      {x.seances.length === 0 ? <p className="mp-note m0">Aucun échange ouvert pour vous en ce moment. Vous serez prévenu(e) au prochain.</p> : x.seances.map((s) => {
        const paquet = s.mode_echange === 'PAQUET';
        const nbP = paquet ? Math.max(1, +n[s.id] || 1) : 0;
        const pts = paquet ? nbP * s.paquet_points : +n[s.id] || 0;
        const maxi = Math.min(s.echangeables, s.max_points || Infinity);
        return (
          <article key={s.id} className="mission echange-seance">
            <div className="mission-tete"><b>{s.titre}</b><span className="mission-pts">Échange : {s.offre}</span></div>
            {s.beneficiaires === 'DESIGNES' && <p className="encart ok m0">✓ Vous êtes désigné(e) pour cet échange{s.motif_designation ? ' : ' + s.motif_designation : ''}.</p>}
            {s.source && <p className="encart ok m0">✓ « {s.source} » paye : vous y étiez présent(e). Vous pouvez échanger les points gagnés là.</p>}
            <p className="mp-note m0">{[paquet ? (s.paquets_max ? `${s.paquets_max} échange(s) par personne` : null) : `minimum ${s.min_points} pt(s), une seule fois par personne`, !paquet && s.max_points && `maximum ${s.max_points} par personne`,
              s.date_fin && 'jusqu’au ' + frDate(s.date_fin), `${s.echangeables} point(s) échangeable(s)`].filter(Boolean).join(' · ')}</p>
            {s.au_siege && <p className="m0">Au siège{s.lieu ? ' (' + s.lieu + ')' : ''} : présentez-vous avec votre carte ou votre matricule.</p>}
            {s.en_ligne && (s.attente ? <p className="etat-mission m0">Vous avez une demande en attente pour cet échange.</p>
              : paquet ? (s.paquets_possibles < 1 ? <p className="mp-note m0">{s.echangeables < s.paquet_points ? `Il vous faut ${s.paquet_points} point(s) échangeable(s).` : 'Vous avez déjà utilisé cet échange.'}</p> : (
                <div className="echange">
                  {s.paquets_possibles > 1 && <label className="f">Nombre d’échanges (1 à {s.paquets_possibles})
                    <input type="number" min="1" max={s.paquets_possibles} value={n[s.id] ?? '1'} onChange={(e) => setN({ ...n, [s.id]: e.target.value })} /></label>}
                  <p className="m0">Vous donnez <b>{pts} point(s)</b> et recevez <b>{fc(nbP * s.paquet_montant)}</b> par Mobile Money au <b>{mm.numero || 'numéro à compléter'}</b>{mm.operateur ? ` (${mm.operateur})` : ''}.</p>
                  <button className="btn btn-primary btn-sm" disabled={busy === s.id || !mm.numero.trim() || nbP > s.paquets_possibles} onClick={() => demander(s)}>Échanger en ligne</button>
                </div>))
              : s.deja > 0 ? <p className="mp-note m0">Vous avez déjà utilisé cet échange.</p> : maxi < s.min_points ? <p className="mp-note m0">Il vous faut au moins {s.min_points} point(s) échangeable(s) pour demander un paiement en ligne.</p> : (
              <div className="echange">
                <label className="f">Points à échanger ({s.min_points} à {maxi})
                  <input type="number" min={s.min_points} max={maxi} value={n[s.id] ?? ''} onChange={(e) => setN({ ...n, [s.id]: e.target.value })} /></label>
                {pts > 0 && <p className="m0">Vous recevrez <b>{fc(pts * s.taux)}</b> par Mobile Money au <b>{mm.numero || 'numéro à compléter'}</b>{mm.operateur ? ` (${mm.operateur})` : ''}.</p>}
                <button className="btn btn-primary btn-sm" disabled={busy === s.id || !mm.numero.trim() || pts < s.min_points || pts > maxi} onClick={() => demander(s)}>Demander le paiement en ligne</button>
              </div>))}
          </article>);
      })}
      {err && <p className="emsg">{err}</p>}
      {x.conversions.length > 0 && (<>
        <h3 className="mt10">Mes paiements</h3>
        <ul className="historique-points paiements">{x.conversions.map((v) => (
          <li key={v.reference}><span className="pts">{fc(v.montant)}</span>
            <span><b>{v.reference}</b> · {v.paquets ? `${v.points} pt(s) (${v.paquets} échange(s))` : `${v.points} pt(s) × ${fc(v.taux)}`} · {v.mode === 'SIEGE' ? 'au siège' : 'Mobile Money ' + (v.numero_mm || '')}
              <span className={'etat-mission ' + STATUT_CONVERSION[v.statut][1]}> · {STATUT_CONVERSION[v.statut][0]}</span>
              {v.transaction_ref && <> · transaction {v.transaction_ref}</>}{v.motif && <> · {v.motif}</>}
              <small>{frDateHeure(v.demande_le)}</small>
              {v.statut === 'EN_ATTENTE' && <button className="lien" onClick={() => annuler(v.reference)}>Annuler ma demande</button>}</span></li>))}
        </ul></>)}
    </section>
  );
}

// formations payées en points à l'entrée (scan de la carte ou matricule)
function EvenementsPayants() {
  const [x, setX] = useState(null);
  const [err, setErr] = useState('');
  useEffect(() => { api('/espace/evenements-payants').then(setX).catch((e) => setErr(e.message)); }, []);
  return (
    <section className="mp-sec">
      <h2>Événements payants</h2>
      <p className="mp-note mtn4">Formations, spectacles, sorties… Avec des points, vous payez moins d’argent. Le jour venu, présentez votre carte (ou votre matricule) à l’entrée et choisissez votre tarif.</p>
      {x && <p className="m0">Vos points disponibles : <b>{x.solde}</b></p>}
      {err && <p className="emsg">{err}</p>}
      {!x ? <p className="mp-note">Chargement…</p> : x.evenements.length === 0 ? <p className="mp-note m0">Aucun événement payant pour l’instant.</p> : (
        <div className="missions">{x.evenements.map((f) => (
          <article key={f.id} className={'mission' + (f.participe ? ' ok' : f.ouvert && !f.tarifs.some((t) => t.possible) ? ' grisee' : '')}>
            <div className="mission-tete"><b>{f.titre}</b></div>
            <p className="mp-note m0">{[f.lieu, f.date_evt && 'le ' + frDate(f.date_evt), f.places && `${f.places} place(s), ${f.inscrits} déjà entrée(s)`].filter(Boolean).join(' · ')}</p>
            {f.description && <p className="m0 mission-desc">{f.description}</p>}
            {f.participe ? <p className="etat-mission ok m0">✓ Vous avez participé.</p> : !f.ouvert ? <p className="mp-note m0">Événement terminé.</p> : (
              <div className="tarifs">{f.tarifs.map((t) => (
                <span key={t.code} className="tarif"><b>{t.code === 'POINTS' ? (t.argent ? `${fc(t.argent)} + ${t.points} points` : `${t.points} points`) : fc(t.argent)}</b>
                  <small className={t.possible ? '' : 'manque'}>{t.code === 'ARGENT' ? 'sans points' : t.possible ? 'avec vos points' : `il vous manque ${t.manque} point(s)`}</small></span>))}</div>)}
          </article>))}</div>)}
    </section>
  );
}

// opportunités (emplois, recrutements, stages) : actives si l'on a le minimum de points, grisées sinon
const TYPES_OPP = { EMPLOI: 'Emploi', RECRUTEMENT: 'Recrutement', STAGE: 'Stage', AUTRE: 'Opportunité' };
const ETAT_CANDIDATURE = { EN_COURS: ['Candidature envoyée : points en réserve jusqu’à la décision', ''], RETENU: ['Retenu(e) !', 'ok'], NON_RETENU: ['Non retenu(e) : vos points vous ont été rendus', 'ko'], ANNULEE: ['Opportunité annulée : points rendus', 'ko'] };
function Opportunites({ onChange }) {
  const [x, setX] = useState(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(0);
  const charger = () => api('/espace/opportunites').then(setX).catch((e) => setErr(e.message));
  useEffect(() => { charger(); }, []);
  const agir = async (o, retirer) => {
    if (!retirer && o.mise > 0 && !await confirmer(`Postuler met ${o.mise} point(s) en réserve. Retenu(e) : ils sont utilisés. Non retenu(e) : ils vous sont rendus. Continuer ?`)) return;
    setBusy(o.id); setErr('');
    try { await api(`/espace/opportunites/${o.id}/postuler`, { method: retirer ? 'DELETE' : 'POST' }); await charger(); onChange?.(); }
    catch (e) { setErr(e.message); } finally { setBusy(0); }
  };
  return (
    <section className="mp-sec">
      <h2>Opportunités</h2>
      <p className="mp-note mtn4">Emplois, recrutements et stages chez nos partenaires. Chaque opportunité demande un minimum de points : grisée si vous n’en avez pas assez. En postulant, des points sont mis en réserve ; si vous n’êtes pas retenu(e), ils vous sont rendus.</p>
      {x && <p className="m0">Vos points disponibles : <b>{x.solde}</b></p>}
      {err && <p className="emsg">{err}</p>}
      {!x ? <p className="mp-note">Chargement…</p> : x.opportunites.length === 0 ? <p className="mp-note m0">Aucune opportunité pour l’instant. Vous serez prévenu(e) dès qu’une opportunité sera publiée.</p> : (
        <div className="missions">{x.opportunites.map((o) => {
          const c = o.ma_candidature && o.ma_candidature !== 'RETIREE' ? o.ma_candidature : null;
          const grisee = !c && o.statut === 'OUVERTE' && !o.accessible;
          return (
            <article key={o.id} className={'mission' + (grisee ? ' grisee' : '') + (c === 'RETENU' ? ' ok' : '')} aria-disabled={grisee || undefined}>
              <div className="mission-tete"><b>{o.titre}</b><span className="mission-pts">{TYPES_OPP[o.type]}</span></div>
              <p className="mp-note m0">{[o.partenaire, o.lieu, o.date_limite && 'avant le ' + frDate(o.date_limite), o.places && o.places + ' place(s)'].filter(Boolean).join(' · ')}</p>
              <p className="m0 opp-conditions">Minimum : <b>{o.seuil} pts</b>{o.mise > 0 && <> · Mis en réserve en postulant : <b>{o.mise} pts</b></>}</p>
              {o.description && <p className="m0 mission-desc">{o.description}</p>}
              {c && <p className={'etat-mission m0 ' + ETAT_CANDIDATURE[c][1]}>{ETAT_CANDIDATURE[c][0]}</p>}
              <div className="actions-fiche">
                {!c && o.statut === 'OUVERTE' && (o.accessible
                  ? <button className="btn btn-primary btn-sm" disabled={busy === o.id} onClick={() => agir(o)}>Postuler</button>
                  : <span className="manque">Il vous manque {o.manque} point(s)</span>)}
                {c === 'EN_COURS' && <button className="btn btn-ghost btn-sm" disabled={busy === o.id} onClick={() => agir(o, true)}>Retirer ma candidature</button>}
                {!c && o.statut !== 'OUVERTE' && <span className="mp-note">Candidatures fermées</span>}
              </div>
            </article>);
        })}</div>)}
    </section>
  );
}
/** Pour qui s'est inscrit sans le lien : le matricule de la personne qui l'a invité, une seule fois, dans le premier mois. */
function Parrain({ x, onFait }) {
  const [m, setM] = useState('');
  const [err, setErr] = useState('');
  const envoyer = async (e) => {
    e.preventDefault(); setErr('');
    if (!await confirmer(`La personne qui vous a invité(e) a le matricule ${m.trim()} ? Ce choix ne se modifie plus.`)) return;
    try { await api('/espace/parrain', { method: 'POST', body: { matricule: m } }); onFait(); } catch (y) { setErr(y.message); }
  };
  return (
    <section className="mp-sec">
      <h2>Qui m’a invité(e)</h2>
      {x.parrain ? <p className="m0"><b>{x.parrain}</b></p> : (
        <form className="mp-row" onSubmit={envoyer}>
          <label className="f grow">Vous vous êtes inscrit(e) sans lien ? Son matricule<input value={m} onChange={(e) => setM(e.target.value.toUpperCase())} placeholder="ETU-…" /></label>
          <button className="btn btn-primary" disabled={!m.trim()}>Enregistrer</button>
        </form>)}
      {err && <p className="emsg m0 mt8">{err}</p>}
    </section>);
}
function MesPoints({ aller }) {
  const [x, setX] = useState(null);
  const [err, setErr] = useState('');
  const charger = () => api('/espace/points').then(setX).catch((e) => setErr(e.message));
  useEffect(() => { charger(); }, []);
  if (err) return <p className="emsg">{err}</p>;
  if (!x) return <p className="mp-note">Chargement…</p>;
  return (<>
    <section className="mp-sec">
      <h2>Mes points</h2>
      <div className="points-chiffres">
        <div className="points-case"><b>{x.solde}</b><span>disponibles</span></div>
        <div className="points-case"><b>{x.reserve}</b><span>en réserve</span></div>
        <div className="points-case"><b>{x.cumul}</b><span>gagnés depuis l’inscription</span></div>
        <div className="points-case"><b>{x.mois}</b><span>gagnés ce mois-ci</span></div>
      </div>
      {x.attente > 0 && <p className="encart m0 mb12"><b>{x.attente} point(s) en attente</b> : déjà gagnés, ils arriveront tout seuls dès que le budget de points sera approvisionné.</p>}
      <div className="niveaux" aria-label="Niveaux">{x.niveaux.map(([n, min]) => <span key={n} className={'niveau' + (n === x.niveau ? ' actuel' : '')}>{n}<small>{min}+ pts</small></span>)}</div>
      {x.suivant ? <p className="mp-note m0">Encore <b>{x.suivant.manque}</b> point(s) gagnés pour atteindre le niveau « {x.suivant.niveau} ».</p>
        : <p className="mp-note m0">Vous avez atteint le plus haut niveau. Merci pour votre engagement !</p>}
    </section>
    <section className="mp-sec score-perf">
      <h2>Mon score de performance : {x.score}</h2>
      <p className="mp-note mtn4">Il sert à départager les candidats quand une opportunité a moins de places que de candidats. Il ne baisse pas quand vous utilisez vos points.</p>
      <div className="points-chiffres">
        <div className="points-case"><b>{x.detail_score.recents}</b><span>points gagnés récemment (un gain compte moitié moins après 6 mois)</span></div>
        <div className="points-case"><b>{x.detail_score.fiabilite} %</b><span>fiabilité de vos informations{x.detail_score.infos_notees ? ` (${x.detail_score.infos_notees} notée(s))` : ''}</span></div>
        <div className="points-case"><b>{x.detail_score.assiduite} %</b><span>présence aux missions{x.detail_score.missions_notees ? ` (${x.detail_score.missions_notees} notée(s))` : ''}</span></div>
      </div>
      <p className="mp-note m0">Score = points gagnés récemment × fiabilité × présence. Pour le faire monter : rendez des services régulièrement, envoyez des informations vraies, venez aux missions où vous êtes retenu(e).</p>
    </section>
    <Parrain x={x} onFait={charger} />
    <section className="mp-sec">
      <h2>Comment gagner des points</h2>
      <ul className="liste-points">
        <li><b>Missions</b> : inscrivez-vous dans l’onglet « Missions ». Vos points dépendent de votre travail : absent 0, présence partielle la moitié, travail conforme 100 %, excellent +25 %.</li>
        <li><b>Informations utiles</b> : une information vraie rapporte des points, davantage si elle est importante. Une fausse information en fait perdre.</li>
        <li><b>Présences</b> : présentez votre carte (ou votre matricule) à l’entrée des réunions et des événements.</li>
        <li><b>Invitations</b> : <button type="button" className="lien" onClick={() => aller('inviter')}>invitez un camarade</button> par WhatsApp. Le point est gagné quand son CP le confirme, et utilisable après un mois d’activité.</li>
      </ul>
      <p className="m0 mt10"><b>Ce que vos points permettent</b> : postuler aux opportunités, payer moins cher les événements payants, et recevoir de l’argent quand un échange est ouvert.</p>
      <p className="mp-note m0">Un point n’a pas de prix fixe : le montant est décidé à chaque échange. Les points ne s’achètent pas et ne se donnent pas.</p>
    </section>
    <section className="mp-sec">
      <h2>Historique</h2>
      {x.historique.length === 0 ? <p className="mp-note m0">Aucun mouvement pour l’instant.</p> : (
        <ul className="historique-points">{x.historique.map((l) => (
          <li key={l.id}><span className={'pts ' + (l.points > 0 ? 'plus' : 'moins')}>{l.points > 0 ? '+' : ''}{l.points}</span>
            <span><b>{nomAction(l.type)}</b> · {l.motif}<small>{frDateHeure(l.cree_le)}</small></span></li>))}
        </ul>)}
    </section>
  </>);
}

const ETAT_MISSION = { INSCRIT: ['Inscrit(e) : l’administration va choisir les participants', ''], RETENU: ['Retenu(e) pour cette mission', 'ok'], NON_RETENU: ['Non retenu(e) cette fois', 'ko'] };
const NOTE_MISSION = { ABSENT: 'Absent', PARTIEL: 'Présence partielle', CONFORME: 'Travail conforme', EXCELLENT: 'Travail excellent' };
function Missions({ onChange }) {
  const [l, setL] = useState(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(0);
  const charger = () => api('/espace/missions').then(setL).catch((e) => setErr(e.message));
  useEffect(() => { charger(); }, []);
  const agir = async (m, retirer) => {
    setBusy(m.id); setErr('');
    try { await api(`/espace/missions/${m.id}/participer`, { method: retirer ? 'DELETE' : 'POST' }); await charger(); onChange?.(); }
    catch (x) { setErr(x.message); } finally { setBusy(0); }
  };
  return (
    <section className="mp-sec">
      <h2>Missions</h2>
      <p className="mp-note mtn4">Services rendus. Inscrivez-vous : l’administration choisit les participants. À la fin, vos points dépendent de votre travail.</p>
      {err && <p className="emsg">{err}</p>}
      {!l ? <p className="mp-note">Chargement…</p> : l.length === 0 ? <p className="mp-note m0">Aucune mission ouverte pour l’instant. Vous serez prévenu(e) dès qu’une mission sera publiée.</p> : (
        <div className="missions">{l.map((m) => {
          const actif = m.mon_statut && m.mon_statut !== 'RETIRE';
          return (
            <article key={m.id} className={'mission' + (actif ? ' ' + (ETAT_MISSION[m.mon_statut]?.[1] || '') : '')}>
              <div className="mission-tete"><b>{m.titre}</b><span className="mission-pts">{m.points_base} pts</span></div>
              <p className="mp-note m0">{[m.lieu, m.date_debut && 'du ' + frDate(m.date_debut), m.date_fin && 'au ' + frDate(m.date_fin), m.places && m.places + ' place(s)'].filter(Boolean).join(' · ')}</p>
              {m.description && <p className="m0 mission-desc">{m.description}</p>}
              {actif && <p className={'etat-mission m0 ' + (ETAT_MISSION[m.mon_statut]?.[1] || '')}>{ETAT_MISSION[m.mon_statut]?.[0]}
                {m.ma_note && <> · {NOTE_MISSION[m.ma_note]} · <b>{m.mes_points > 0 ? '+' : ''}{m.mes_points} pts</b></>}</p>}
              <div className="actions-fiche">
                {m.statut === 'OUVERTE' && !actif && <button className="btn btn-primary btn-sm" disabled={busy === m.id} onClick={() => agir(m)}>Je participe</button>}
                {m.mon_statut === 'INSCRIT' && <button className="btn btn-ghost btn-sm" disabled={busy === m.id} onClick={() => agir(m, true)}>Me retirer</button>}
                {m.statut !== 'OUVERTE' && !actif && <span className="mp-note">Inscriptions fermées</span>}
              </div>
            </article>);
        })}</div>)}
    </section>
  );
}

