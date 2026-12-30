/* Validation des inscriptions étudiantes (backend/accounts/inscriptions.py) :
   · Coordination, administrateur ou membre d'équipe chargé des inscriptions : « Accepter » attribue le matricule
     STEP-Up et prévient l'étudiant ; « Refuser » demande un motif, que l'étudiant reçoit ;
   · étudiant : bandeau « Inscription en attente » (ou refusée, avec le motif et « Demander un nouvel examen »).
   Exception : un étudiant inscrit par une campagne (Coordination ou CP) a son matricule aussitôt. */
import React, { useEffect, useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { ErrBox } from "../components/overlay.jsx";
import { toast } from "../components/feedback.jsx";
import { fmt } from "../lib/format.js";
import { can } from "../lib/can.js";
import { Portrait } from "../components/Portrait.jsx";

const api = () => window.SUApi;
const level = (id) => { const l = id && window.SU.Ref && window.SU.Ref.levels().find((x) => x.id === id); return l ? l.label : id; };
const TABS = [["attente", "En attente"], ["refusee", "Refusées"], ["validee", "Validées"]];

/** Étudiant dont l'inscription n'est pas encore validée : bandeau en haut de l'espace connecté. */
export function InscriptionBanner() {
  const SU = window.SU, me = SU && SU.current();
  if (!me || me.role !== "etudiant" || !me.inscription || me.inscription === "validee") return null;
  const again = async () => {
    const r = await api().send("POST", "/auth/inscription/reexamen/", {});
    if (!r.ok) return toast(r.err, "err");
    me.inscription = "attente"; me.inscriptionNote = ""; SU.save();
    window.dispatchEvent(new Event("su:refresh"));
    toast("Nouvel examen demandé à la Coordination");
  };
  if (me.inscription === "refusee") return (
    <div className="alert err insc-banner" role="status"><Icon name="x" />
      <span><b>Votre inscription n’a pas été validée.</b> {me.inscriptionNote ? <>Motif : {me.inscriptionNote}. </> : null}
        Corrigez votre profil si nécessaire, puis demandez un nouvel examen.</span>
      <Button size="sm" variant="ghost" onClick={again} busyLabel="Envoi…">Demander un nouvel examen</Button>
    </div>
  );
  return (
    <div className="alert warn insc-banner" role="status"><Icon name="pause" />
      <span><b>Inscription en attente de validation par la Coordination STEP-Up.</b> Votre matricule STEP-Up vous sera attribué dès la validation ;
        vous serez prévenu. En attendant, complétez votre profil et votre CV.</span>
    </div>
  );
}

/** Page d'un menu encore fermé : la bannière du haut dit où en est l'inscription. */
export function MenuFerme() {
  return (
    <div className="vl-deny menu-ferme"><Icon name="lock" /><h1>Menu pas encore ouvert</h1>
      <p className="muted">Il s’ouvrira dès que votre inscription sera validée.</p>
      <p className="muted">Pour aller plus vite, scannez avec votre téléphone le QR code de la campagne de votre CP.</p>
      <div><a className="btn btn-ghost" href="#/tableau">Retour à l’accueil</a></div>
    </div>
  );
}

export default function InscriptionsAdmin() {
  const [tab, setTab] = useState("attente"), [q, setQ] = useState(""), [st, setSt] = useState({ loading: true });
  const [refusing, setRefusing] = useState(null), [note, setNote] = useState(""), [sel, setSel] = useState(new Set());
  const load = async (t = tab, query = q) => {
    const r = await api().get(`/auth/inscriptions/?statut=${t}${query.trim() ? `&q=${encodeURIComponent(query.trim())}` : ""}`);
    setSt(r.ok ? { data: r.data } : { err: (r.data && r.data.detail) || r.err || "Serveur injoignable." });
  };
  useEffect(() => { setSel(new Set()); load(tab); }, [tab]); // eslint-disable-line
  useEffect(() => { const t = setTimeout(() => load(tab, q), 300); return () => clearTimeout(t); }, [q]); // eslint-disable-line
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const { results, counts } = st.data, mayDecide = can("coord.insc.validate");
  const accept = async (u) => {
    const r = await api().send("POST", `/auth/inscriptions/${u.id}/`, { action: "accepter" });
    if (!r.ok) return toast(r.err, "err");
    toast(`${u.name} : inscription validée · matricule ${r.data.matricule}`); load();
  };
  const refuse = async () => {
    const r = await api().send("POST", `/auth/inscriptions/${refusing.id}/`, { action: "refuser", note: note.trim() });
    if (!r.ok) return toast(r.err, "err");
    toast(`${refusing.name} : inscription refusée, l’étudiant est prévenu`); setRefusing(null); setNote(""); load();
  };
  const batch = async () => {
    const r = await api().send("POST", "/auth/inscriptions/lot/", { ids: [...sel] });
    if (!r.ok) return toast(r.err, "err");
    toast(`${r.data.done} inscription(s) validée(s) · matricules attribués`); setSel(new Set()); load();
  };
  const toggle = (id) => { const n = new Set(sel); n.has(id) ? n.delete(id) : n.add(id); setSel(n); };
  const pending = tab === "attente";
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination STEP-Up</span><h1>Inscriptions étudiantes</h1>
        <p>Chaque étudiant inscrit en ligne attend votre validation. « Accepter » lui attribue automatiquement son matricule STEP-Up et le prévient.
          Les étudiants inscrits par une campagne (Coordination ou CP) reçoivent leur matricule aussitôt, sans passer par ici.</p></div></div>
      <div className="cards" style={{ marginBottom: 16 }}>
        <div className="card"><div className="ci"><Icon name="pause" /></div><div className="n">{counts.attente}</div><div className="l">En attente de validation</div></div>
        <div className="card"><div className="ci"><Icon name="x" /></div><div className="n">{counts.refusee}</div><div className="l">Refusées (en attente de correction)</div></div>
      </div>
      <section className="card sect">
        <div className="card-h" style={{ flexWrap: "wrap", gap: 8 }}>
          <div className="jtabs" role="tablist">{TABS.map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}{k !== "validee" ? <em className={k === "attente" && counts[k] && tab !== k ? "hot" : ""}>{counts[k]}</em> : null}</button>)}</div>
          <span className="sp" />
          <input className="input" style={{ maxWidth: 280 }} placeholder="Nom, e-mail, université, téléphone…" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Rechercher" />
        </div>
        {pending && mayDecide && results.length > 1 && <div className="aud-row" style={{ display: "flex", gap: 8, alignItems: "center", margin: "4px 0 10px" }}>
          <label className="muted" style={{ fontSize: 13 }}><input type="checkbox" checked={sel.size === results.length} onChange={(e) => setSel(e.target.checked ? new Set(results.map((r) => r.id)) : new Set())} /> Tout sélectionner</label>
          {sel.size > 0 && <Button size="sm" onClick={batch} busyLabel="…">Accepter la sélection ({sel.size})</Button>}
        </div>}
        {results.length === 0 ? <p className="sec-empty">{pending ? "Aucune inscription en attente." : "Aucune inscription."}</p> : <div className="tbl-wrap"><table className="tbl">
          <thead><tr>{pending && mayDecide && <th />}<th>Étudiant</th><th>Établissement et filière</th><th>{pending ? "Inscrit le" : "Traitée le"}</th><th /></tr></thead>
          <tbody>{results.map((u) => <tr key={u.id}>
            {pending && mayDecide && <td><input type="checkbox" checked={sel.has(u.id)} onChange={() => toggle(u.id)} aria-label={`Sélectionner ${u.name}`} /></td>}
            <td>{u.photo && <span style={{ float: "inline-start", margin: "2px 14px 2px 4px" }}><Portrait src={u.photo} name={u.name} size={40} /></span>}<b style={{ fontWeight: 400 }}>{u.name || "—"}</b><span className="t2">{u.email}{u.telephone ? ` · ${u.telephone}` : ""}{u.matricule ? <> · <span className="mono">{u.matricule}</span></> : null}</span>
              {!u.profile_completed && <span className="t2"><span className="tag tn-warn">Profil Google à compléter</span></span>}</td>
            <td>{u.universite || <span className="muted">Non renseigné</span>}<span className="t2">{[u.filiere, level(u.niveau), u.vacation && `vacation ${u.vacation}`, u.ville].filter(Boolean).join(" · ")}</span></td>
            <td className="muted">{fmt(pending ? u.date_joined : u.at || u.date_joined)}{!pending && (u.source === "campagne" ? <span className="t2">par campagne</span> : u.by ? <span className="t2">par {u.by}</span> : null)}
              {tab === "refusee" && u.note && <span className="t2">Motif : {u.note}</span>}</td>
            <td style={{ whiteSpace: "nowrap" }}>{mayDecide && tab !== "validee" && <>
              <Button size="sm" onClick={() => accept(u)} busyLabel="…">Accepter</Button>{" "}
              {tab === "attente" && <Button variant="quiet" size="sm" onClick={() => { setRefusing(u); setNote(""); }}>Refuser</Button>}</>}</td>
          </tr>)}</tbody></table></div>}
        {refusing && <div className="act-compose" style={{ marginTop: 12 }}>
          <span className="eyebrow">Refuser l’inscription de {refusing.name}</span>
          <div className="field"><label htmlFor="inscNote">Motif <span className="muted">(l’étudiant le reçoit)</span></label>
            <input id="inscNote" className="input" maxLength={300} value={note} onChange={(e) => setNote(e.target.value)} placeholder="Ex. établissement introuvable, nom incomplet, doublon de compte…" autoFocus /></div>
          <div className="aud-row" style={{ display: "flex", gap: 8 }}><Button onClick={refuse} disabled={note.trim().length < 5} busyLabel="…">Refuser l’inscription</Button><Button variant="quiet" onClick={() => setRefusing(null)}>Annuler</Button></div>
        </div>}
      </section>
    </div>
  );
}
