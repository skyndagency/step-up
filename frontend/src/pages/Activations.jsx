/* Demandes d'activation (backend/campagnes) :
   · étudiant : bouton « Demander l'activation » quand le Département des stages de son établissement
     n'est pas encore sur STEP-Up, ou quand l'e-Valve de sa promotion n'existe pas encore ;
   · Coordination : demandes regroupées par établissement / promotion, « Marquer comme traitée » (les étudiants sont prévenus). */
import React, { useEffect, useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { ErrBox } from "../components/overlay.jsx";
import { toast } from "../components/feedback.jsx";
import { day, fmt } from "../lib/format.js";
import { can } from "../lib/can.js";

const api = () => window.SUApi;
const TEXT = {
  stage: { title: "Département des stages pas encore activé", body: "Signalez-le à la Coordination STEP-Up : elle contacte votre établissement pour l’inscrire. Vous serez prévenu dès que vous pourrez demander votre stage.", btn: "Demander l’activation du Département des stages" },
  auditoire: { title: "L’e-Valve de votre promotion n’existe pas encore ?", body: "Signalez-le à la Coordination STEP-Up : elle crée l’e-Valve de votre auditoire ou propose un chef de promotion. Vous serez prévenu.", btn: "Demander l’activation de l’e-Valve" },
};

/** Bouton étudiant. kind : "stage" | "auditoire". university : nom connu de l'application (repli). */
export function ActivationAsk({ kind, university, compact }) {
  const [mine, setMine] = useState(null), [err, setErr] = useState("");
  const load = () => api() && api().get("/campagnes/activation/").then((r) => r.ok && setMine((r.data.requests || []).find((a) => a.kind === kind) || false));
  useEffect(() => { load(); }, [kind]); // eslint-disable-line
  if (mine === null) return null;
  const T = TEXT[kind];
  const ask = async () => {
    setErr("");
    const r = await api().send("POST", "/campagnes/activation/", { kind, university: university || "" });
    if (!r.ok) return setErr(r.err);
    toast("Demande envoyée à la Coordination STEP-Up"); setMine(r.data);
  };
  const open = mine && mine.status === "open", done = mine && mine.status === "done";
  return (
    <section className={`card act-ask${compact ? " compact" : ""}`}>
      <div className="ci"><Icon name="send" /></div>
      <h2>{T.title}</h2>
      {open ? <><p className="muted">Demande envoyée le {day(mine.created_at)} pour <b>{mine.label}</b>. La Coordination STEP-Up s’en occupe ; vous recevrez une notification.</p><span className="tag tn-warn">Demande en cours</span></>
        : <><p className="muted">{T.body}</p>
          {done && <p className="muted" style={{ fontSize: 13 }}>Votre demande précédente a été traitée le {day(mine.done_at)}{mine.note ? ` : ${mine.note}` : ""}.</p>}
          <div><Button variant="ghost" icon="send" onClick={ask} busyLabel="Envoi…">{T.btn}</Button></div></>}
      <ErrBox msg={err} />
    </section>
  );
}

/** Coordination : demandes d'activation regroupées. */
export default function ActivationsAdmin() {
  const [st, setSt] = useState({ loading: true }), [notes, setNotes] = useState({});
  const load = async () => { const r = await api().get("/campagnes/activation/admin/"); setSt(r.ok ? { data: r.data } : { err: (r.data && r.data.detail) || "Serveur injoignable." }); };
  useEffect(() => { load(); }, []);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const { open, history } = st.data, stage = open.filter((g) => g.kind === "stage"), aud = open.filter((g) => g.kind === "auditoire");
  const resolve = async (g) => {
    const r = await api().send("POST", "/campagnes/activation/admin/", { kind: g.kind, key: g.key, note: (notes[g.kind + g.key] || "").trim() });
    if (!r.ok) return toast(r.err, "err");
    toast(`${r.data.done} étudiant(s) prévenu(s)`); load();
  };
  // Fonction de rendu (pas un composant) : le champ du message garde le curseur pendant la frappe.
  const group = (g) => (
    <div className="act-g" key={g.kind + g.key}>
      <div className="act-h"><div><b>{g.label}</b><span className="t2">{g.count} étudiant{g.count > 1 ? "s" : ""} · depuis le {day(g.since)}</span></div>
        <span className="tag tn-warn">{g.count}</span></div>
      <details><summary className="muted">Voir les étudiants</summary>
        <ul className="todo">{g.students.map((s) => <li key={s.email}><span>{s.name} · <span className="muted">{s.email}</span> · {fmt(s.at)}</span></li>)}</ul></details>
      {can("coord.act.resolve") && <div className="aud-row" style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 8 }}>
        <input className="input" style={{ flex: 1, minWidth: 220 }} placeholder={g.kind === "stage" ? "Message aux étudiants (ex. Département inscrit, demandez votre stage)" : "Message aux étudiants (ex. e-Valve créée, chef : …)"}
          value={notes[g.kind + g.key] || ""} onChange={(e) => setNotes({ ...notes, [g.kind + g.key]: e.target.value })} aria-label="Message aux étudiants" />
        <Button size="sm" onClick={() => resolve(g)} busyLabel="…">Marquer comme traitée</Button>
        {g.kind === "stage" && window.SU.current().role === "superadmin" && <a className="btn btn-quiet btn-sm" href="#/admin/campagnes">Lancer une campagne</a>}
      </div>}
    </div>
  );
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination STEP-Up</span><h1>Demandes d’activation</h1><p>Les étudiants signalent un Département des stages absent ou une e-Valve d’auditoire manquante. Créez ou proposez, puis marquez la demande comme traitée : les étudiants sont prévenus.</p></div></div>
      <div className="cards" style={{ marginBottom: 16 }}>
        <div className="card"><div className="ci"><Icon name="key" /></div><div className="n">{stage.length}</div><div className="l">Départements des stages demandés</div></div>
        <div className="card"><div className="ci"><Icon name="board" /></div><div className="n">{aud.length}</div><div className="l">e-Valves d’auditoire demandées</div></div>
      </div>
      <section className="card sect"><div className="card-h"><h2>Départements des stages</h2></div>
        {stage.length ? stage.map(group) : <p className="sec-empty">Aucune demande en cours.</p>}</section>
      <section className="card sect"><div className="card-h"><h2>e-Valves d’auditoire</h2></div>
        {aud.length ? aud.map(group) : <p className="sec-empty">Aucune demande en cours.</p>}</section>
      {history.length > 0 && <section className="card sect"><div className="card-h"><h2>Traitées récemment</h2></div>
        <ul className="todo">{history.map((h) => <li key={h.kind + h.key}><span>{h.kind_label} · <b>{h.label}</b> · {day(h.done_at)}{h.note ? ` — ${h.note}` : ""}</span></li>)}</ul></section>}
    </div>
  );
}
