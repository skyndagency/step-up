/* Staff du CP : l'adjoint, les responsables désignés par le chef de promotion (dix personnes au plus) et leur groupe privé.
   API : backend/auditoires (staff/, staff/messages/, members/<id>/staff|adjoint/). Documentation : docs/auditoires.md */
import React, { useEffect, useRef, useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { fmt } from "../lib/format.js";
import { Signaler } from "./Moderation.jsx";

const api = () => window.SUApi;
const initials = (n) => n.split(" ").map((x) => x[0]).join("").slice(0, 2).toUpperCase();

/** Bloc « Staff du CP » de Mon auditoire. Tout membre voit qui fait quoi ; le CP compose ; le staff ouvre son groupe. */
export function StaffCard({ version, onChange }) {
  const [d, setD] = useState(null), [form, setForm] = useState(null), [chat, setChat] = useState(false);
  const load = async () => { const r = await api().get("/auditoires/staff/"); if (r.ok) setD(r.data); };
  useEffect(() => { load(); }, [version]);
  if (!d) return null;
  const chef = d.role === "chef", adjoint = d.members.find((m) => m.adjoint), label = (k) => (d.roles.find((r) => r.key === k) || {}).label || k;
  const refresh = () => { load(); onChange(); };
  const remove = async (m) => {
    if (!(await confirmBox(m.adjoint ? "Retirer ce rôle d’adjoint ?" : "Retirer cette personne du staff ?", `${m.name} reste membre de l’auditoire, mais n’aura plus accès au groupe du staff.`, "Retirer", true))) return;
    const r = await api().send("POST", `/auditoires/members/${m.id}/${m.adjoint ? "adjoint" : "staff"}/`, m.adjoint ? {} : { role: "" });
    toast(r.ok ? "Retiré du staff" : r.err, r.ok ? "" : "err"); refresh();
  };
  const full = d.members.length >= d.max;
  return (
    <section className="aud-card staff">
      <div className="aud-h"><div className="aud-t"><span className="eyebrow">Autour du chef de promotion</span><h2>Staff du CP</h2>
        <p>{chef ? "Vous désignez votre adjoint et vos responsables, et vous pouvez les retirer à tout moment." : "Le CP désigne son adjoint et ses responsables."}</p></div>
        <span className="aud-exp"><Icon name="users" /><b dir="ltr">{`${d.members.length} / ${d.max}`}</b></span></div>
      {chef && !adjoint && <div className="alert warn"><Icon name="user" /><span>Vous n’avez pas encore d’adjoint. Il vous remplace et valide les demandes avec vous.</span></div>}
      <ul className="aud-members">
        <li><span className="av">{initials(d.chef || "CP")}</span><div><b>{d.chef}</b><small>Chef de promotion</small></div></li>
        {d.members.map((m) => (
          <li key={m.id}><span className="av">{initials(m.name)}</span><div><b>{m.name}</b><small>{m.adjoint ? "Chef de promotion adjoint" : label(m.staff_role)}</small></div><span className="sp" />
            {chef && <>{!m.adjoint && <Button variant="quiet" size="sm" onClick={() => setForm({ id: m.id, role: m.staff_role })}>Changer</Button>}
              <Button variant="quiet" size="sm" onClick={() => remove(m)}>Retirer</Button></>}</li>))}
      </ul>
      {!d.members.length && !chef && <p className="muted">Le CP n’a pas encore désigné son staff.</p>}
      <div className="aud-row">
        {chef && <Button icon="plus" disabled={full} onClick={() => setForm({ id: "", role: adjoint ? "" : "adjoint" })}>Désigner un membre</Button>}
        {d.in_staff && <Button variant={chef ? "ghost" : "primary"} icon="mail" onClick={() => setChat(true)}>Groupe du staff{d.unread > 0 && <span className="count">{d.unread}</span>}</Button>}
        {chef && full && <span className="muted aud-wait">Votre staff est complet : retirez d’abord quelqu’un pour désigner une autre personne.</span>}
      </div>
      {form && <Designer d={d} start={form} onClose={() => setForm(null)} onDone={() => { setForm(null); refresh(); }} />}
      {chat && <StaffChat chef={chef} manager={chef || d.role === "adjoint"} onClose={() => { setChat(false); refresh(); }} />}
    </section>
  );
}

function Designer({ d, start, onClose, onDone }) {
  const [people, setPeople] = useState(null), [id, setId] = useState(start.id), [role, setRole] = useState(start.role), [err, setErr] = useState("");
  useEffect(() => { api().get("/auditoires/manage/").then((r) => (r.ok ? setPeople(r.data.members.filter((m) => m.role === "membre")) : setErr(r.err || "Serveur injoignable."))); }, []);
  const adjoint = d.members.some((m) => m.adjoint);
  const save = async () => {
    setErr("");
    if (!id) return setErr("Choisissez un membre.");
    if (!role) return setErr("Choisissez une fonction.");
    const r = await api().send("POST", `/auditoires/members/${id}/${role === "adjoint" ? "adjoint" : "staff"}/`, role === "adjoint" ? {} : { role });
    if (!r.ok) return setErr(r.err);
    toast("Staff mis à jour"); onDone();
  };
  return (
    <Drawer title="Désigner un membre du staff" onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="check" onClick={save} busyLabel="Envoi…">Désigner</Button></>}>
      <p className="muted">La personne est prévenue aussitôt et le groupe du staff s’ouvre pour elle.</p>
      <div className="field"><label htmlFor="stM">Membre de l’auditoire</label>
        <select id="stM" className="input" value={id} disabled={!people} onChange={(e) => setId(e.target.value)}><option value="">Choisir</option>
          {(people || []).map((m) => <option key={m.id} value={m.id} data-i18n-skip="">{m.name} · {m.matricule}</option>)}</select>
        {people && !people.length && <small className="muted">Aucun autre membre : acceptez d’abord des étudiants dans votre auditoire.</small>}</div>
      <fieldset className="staff-roles"><legend>Fonction</legend>
        {[...(adjoint ? [] : [{ key: "adjoint", label: "Chef de promotion adjoint", help: "Vous remplace, valide les demandes et publie des communiqués." }]), ...d.roles].map((r) => (
          <label key={r.key} className={role === r.key ? "on" : ""}><input type="radio" name="stR" checked={role === r.key} onChange={() => setRole(r.key)} /><span><b>{r.label}</b><small>{r.help}</small></span></label>))}
      </fieldset>
      <ErrBox msg={err} />
    </Drawer>
  );
}

/** Groupe privé du CP, de son adjoint et des responsables. */
function StaffChat({ chef, manager, onClose }) {
  const [d, setD] = useState(null), [old, setOld] = useState([]), [more, setMore] = useState(false), [text, setText] = useState(""), [orient, setOrient] = useState(false);
  const [err, setErr] = useState(""), [report, setReport] = useState(null), key = useRef(""), end = useRef(null), last = useRef(0);
  const load = async () => {
    const r = await api().get("/auditoires/staff/messages/");
    if (!r.ok) { if (r.status === 403) { toast("Vous ne faites plus partie du staff.", "err"); onClose(); } else setErr((r.data && r.data.detail) || "Serveur injoignable."); return; }
    setErr(""); setD((x) => { if (!x) setMore(r.data.more); return r.data; });
  };
  useEffect(() => { load(); const t = setInterval(() => !document.hidden && load(), 15000); return () => clearInterval(t); }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const recent = d ? d.results : [], ids = new Set(recent.map((m) => m.id));
  const list = [...recent, ...old.filter((m) => !ids.has(m.id))].sort((a, b) => a.id - b.id), newest = list.length ? list[list.length - 1].id : 0;
  useEffect(() => { if (newest > last.current && end.current) end.current.scrollIntoView({ block: "end" }); last.current = newest; }, [newest]);
  const before = async () => { const r = await api().get(`/auditoires/staff/messages/?avant=${list[0].id}`); if (r.ok) { setOld((o) => [...o, ...r.data.results]); setMore(r.data.more); } };
  const send = async () => {
    if (!text.trim()) return;
    key.current = key.current || `${Date.now()}-${Math.random().toString(36).slice(2, 10)}`; // le même envoi répété ne crée pas de doublon
    const r = await api().send("POST", "/auditoires/staff/messages/", { text, orientation: orient, cle: key.current });
    if (!r.ok) return setErr(r.err);
    key.current = ""; setText(""); setOrient(false); setErr(""); await load();
  };
  const del = async (m) => { if (!(await confirmBox("Supprimer ce message ?", "Il disparaîtra pour tout le staff.", "Supprimer", true))) return; const r = await api().send("DELETE", `/auditoires/staff/messages/${m.id}/`); if (!r.ok && r.status !== 204) toast(r.err, "err"); setOld((o) => o.filter((x) => x.id !== m.id)); load(); };
  return (
    <Drawer title="Groupe du staff" className="staff-chat" onClose={onClose}
      foot={<div className="staff-write"><ErrBox msg={err} />
        <textarea className="input" rows={2} maxLength={1000} value={text} onChange={(e) => { setText(e.target.value); key.current = ""; }} placeholder="Écrire au staff" aria-label="Écrire au staff" />
        <div className="aud-row">{manager && <label className="staff-or"><input type="checkbox" checked={orient} onChange={(e) => setOrient(e.target.checked)} /> <span>Orientation du CP</span></label>}<span className="sp" />
          <Button icon="send" onClick={send} disabled={!text.trim()} busyLabel="Envoi…">Envoyer</Button></div></div>}>
      <div className="vl-scope st"><Icon name="lock" /><span>Visible seulement par le CP, son adjoint et ses responsables.</span></div>
      {d && d.orientation && <div className="staff-pin"><small>Dernière orientation</small><p data-i18n-skip="">{d.orientation.text}</p></div>}
      {more && <Button variant="quiet" size="sm" onClick={before}>Messages plus anciens</Button>}
      {d && !list.length && <p className="sec-empty">Aucun message. Écrivez la première orientation.</p>}
      <ul className="staff-msgs">{list.map((m) => (
        <li key={m.id} className={`${m.mine ? "moi" : ""}${m.orientation ? " orient" : ""}`}>
          {m.orientation && <span className="tag">Orientation</span>}
          {!m.mine && <b data-i18n-skip="">{m.author}</b>}<p data-i18n-skip="">{m.text}</p>
          <footer><time>{fmt(m.created_at)}</time>
            {!m.mine && <button type="button" className="lnk" onClick={() => setReport(m)}>Signaler</button>}
            {(m.can_delete || chef) && <button type="button" className="lnk" onClick={() => del(m)}>Supprimer</button>}</footer>
          {m.read && <details><summary>{m.unread.length ? <><span>Lu par</span> {m.read.length} / {m.read.length + m.unread.length}</> : <span>Lu par tout le staff</span>}</summary>
            {m.read.length > 0 && <p><span>Lu :</span> <span data-i18n-skip="">{m.read.join(", ")}</span></p>}{m.unread.length > 0 && <p><span>Pas encore lu :</span> <span data-i18n-skip="">{m.unread.join(", ")}</span></p>}</details>}
        </li>))}</ul>
      <span ref={end} />
      {report && <Signaler type="staff" id={report.id} auteur={report.author} onClose={(b) => { setReport(null); if (b) load(); }} />}
    </Drawer>
  );
}
