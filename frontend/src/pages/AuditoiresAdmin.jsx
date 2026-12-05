/* Coordination STEP-Up · valves d'auditoire : candidatures de chef, chefs en place, demandes sans réponse, clôture de l'année. */
import React, { useEffect, useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { day, fmt } from "../lib/format.js";
import { can } from "../lib/can.js";

const api = () => window.SUApi;

export default function AuditoiresAdmin() {
  const [st, setSt] = useState({ loading: true }), [confirmTxt, setConfirmTxt] = useState(""), [err, setErr] = useState("");
  const load = async () => { const r = await api().get("/auditoires/admin/"); setSt(r.ok ? { data: r.data } : { err: (r.data && r.data.detail) || "Serveur injoignable." }); };
  useEffect(() => { load(); }, []);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const d = st.data;

  const decide = async (c, approve) => {
    let note = "";
    if (!approve) { note = window.prompt(`Motif du refus pour ${c.name} :`, "") || ""; if (!note.trim()) return toast("Indiquez un motif.", "err"); }
    let r = await api().send("POST", `/auditoires/admin/candidatures/${c.id}/`, { approve, note });
    if (r.status === 409 && await confirmBox("Remplacer le chef actuel ?", r.err, "Remplacer")) r = await api().send("POST", `/auditoires/admin/candidatures/${c.id}/`, { approve, note, replace: true });
    if (!r.ok) return toast(r.err, "err");
    toast(approve ? `${c.name} est chef de promotion` : "Candidature refusée"); load();
  };
  const replace = async (a) => {
    const m = window.prompt(`Matricule du nouveau chef de « ${a.name} » (étudiant de cette promotion) :`, "");
    if (!m || !m.trim()) return;
    const r = await api().send("POST", `/auditoires/admin/auditoires/${a.id}/chef/`, { matricule: m.trim().toUpperCase() });
    if (!r.ok) return toast(r.err, "err"); toast("Chef de promotion remplacé"); load();
  };
  const close = async () => {
    setErr("");
    if (!(await confirmBox(`Clôturer l’année ${d.year} ?`, `${d.closure.auditoires} auditoire(s), ${d.closure.members} membre(s) et ${d.closure.communiques} communiqué(s) seront supprimés définitivement. Les chefs seront retirés et chaque étudiant devra confirmer sa nouvelle promotion.`, "Clôturer", true))) return;
    const r = await api().send("POST", "/auditoires/admin/closure/", { confirm: confirmTxt.trim() });
    if (!r.ok) return setErr(r.err);
    toast(`Année ${r.data.closed} clôturée · ${r.data.opened} ouverte`); setConfirmTxt(""); load();
  };

  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination STEP-Up</span><h1>Valves d’auditoire</h1><p>Année académique {d.year} · chefs de promotion, demandes et clôture annuelle.</p></div></div>
      <div className="cards" style={{ marginBottom: 16 }}>
        <div className="card"><div className="ci"><Icon name="shield" /></div><div className="n">{d.candidatures.length}</div><div className="l">Candidatures de chef à examiner</div></div>
        <div className="card"><div className="ci"><Icon name="users" /></div><div className="n">{d.auditoires.length}</div><div className="l">Auditoires actifs</div></div>
        <div className="card"><div className="ci"><Icon name="id" /></div><div className="n">{d.closure.members}</div><div className="l">Étudiants membres</div></div>
        <div className="card"><div className="ci"><Icon name="pause" /></div><div className="n">{d.late_requests.length}</div><div className="l">Demandes sans réponse (14 j)</div></div>
      </div>

      <section className="card sect"><div className="card-h"><h2>Candidatures de chef de promotion</h2></div>
        {d.candidatures.length === 0 ? <p className="sec-empty">Aucune candidature en attente.</p> : <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Étudiant</th><th>Promotion</th><th>Motivation</th><th>Reçue</th><th /></tr></thead><tbody>
          {d.candidatures.map((c) => <tr key={c.id}><td><b style={{ fontWeight: 400 }}>{c.name}</b><span className="t2 mono">{c.matricule} · {c.email}</span></td><td>{c.promotion}</td><td className="muted">{c.motivation || "—"}</td><td className="muted">{fmt(c.created_at)}</td>
            <td style={{ whiteSpace: "nowrap" }}>{can("coord.aud.chefs") && <><Button size="sm" onClick={() => decide(c, true)}>Valider</Button> <Button variant="quiet" size="sm" onClick={() => decide(c, false)}>Refuser</Button></>}</td></tr>)}
        </tbody></table></div>}
      </section>

      <section className="card sect"><div className="card-h"><h2>Auditoires de l’année</h2></div>
        {d.auditoires.length === 0 ? <p className="sec-empty">Aucun auditoire pour le moment.</p> : <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Auditoire</th><th>Chef de promotion</th><th>Membres</th><th>Demandes</th><th /></tr></thead><tbody>
          {d.auditoires.map((a) => <tr key={a.id}><td><b style={{ fontWeight: 400 }}>{a.name}</b><span className="t2">{a.university}</span></td>
            <td>{a.chef ? <>{a.chef.name}<span className="t2 mono">{a.chef.matricule}</span></> : <span className="tag tn-warn">Sans chef</span>}{a.adjoints.length > 0 && <span className="t2">Adjoint : {a.adjoints.join(", ")}</span>}</td>
            <td className="mono">{a.members}</td><td>{a.pending ? <span className="tag tn-warn">{a.pending} en attente</span> : "—"}</td>
            <td>{can("coord.aud.chefs") && <Button variant="quiet" size="sm" onClick={() => replace(a)}>Remplacer le chef</Button>}</td></tr>)}
        </tbody></table></div>}
      </section>

      {d.late_requests.length > 0 && <section className="card sect"><div className="card-h"><h2>Demandes sans réponse depuis 14 jours</h2></div>
        <ul className="todo">{d.late_requests.map((r) => <li key={r.id}><a href="#/coord/auditoires"><span><b>{r.student}</b> → {r.auditoire} · chef : {r.chef || "—"} · depuis le {day(r.created_at)}</span></a></li>)}</ul>
        <p className="muted" style={{ margin: "12px 0 0" }}>Contactez le chef ou remplacez-le pour débloquer ces étudiants.</p></section>}

      {can("coord.aud.close") && <section className="card sect aud-close"><div className="card-h"><h2>Clôture de l’année académique {d.year}</h2></div>
        <p>La clôture vide <b>définitivement</b> toutes les valves d’auditoire (communiqués et fichiers), retire les chefs de promotion et ouvre l’année suivante. Chaque étudiant devra confirmer sa nouvelle promotion (passage, redoublement ou fin d’études) avant de refaire une demande ou une candidature.</p>
        <p className="muted">À supprimer : {d.closure.auditoires} auditoire(s), {d.closure.members} membre(s), {d.closure.communiques} communiqué(s). Un bilan chiffré est conservé dans le journal.</p>
        <div className="field"><label htmlFor="clo">Pour confirmer, saisissez « {d.year} »</label>
          <div className="aud-row"><input id="clo" className="input mono" value={confirmTxt} onChange={(e) => setConfirmTxt(e.target.value)} placeholder={d.year} style={{ maxWidth: 220 }} />
            <Button className="btn-danger" onClick={close} disabled={confirmTxt.trim() !== d.year}>Clôturer l’année</Button></div></div>
        <ErrBox msg={err} />
        {d.history.length > 0 && <div className="muted" style={{ fontSize: 13 }}>Clôtures précédentes : {d.history.map((h) => `${h.label} (${Object.entries(h.summary || {}).map(([k, v]) => `${v} ${k}`).join(", ")})`).join(" · ")}</div>}
      </section>}
    </div>
  );
}
