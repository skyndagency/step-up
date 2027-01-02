/* Super administrateur · comptes (serveur) : création directe (entreprise, département de stage…), rôle, statut,
   et tâches du rôle activées ou retirées une à une (défaut de paiement, sanction…). Voir accounts/team.py. */
import React, { useEffect, useRef, useState } from "react";
import { Button, Field, Icon, Seg } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { day, fmt } from "../lib/format.js";
import { can } from "../lib/can.js";
import { AddressCascade, UniversityAutocomplete } from "../components/combo.jsx";

const api = () => window.SUApi;
const ROLES = { etudiant: "Étudiant", entreprise: "Entreprise", universite: "Département de stage (université / institut)", coordination: "Coordination", superadmin: "Super administrateur" };
const SHORT = { etudiant: "Étudiant", entreprise: "Entreprise", universite: "Département de stage", coordination: "Coordination", superadmin: "Super admin" };
const STATUT = { actif: ["Actif", "tn-ok"], en_attente: ["En attente", "tn-warn"], suspendu: ["Suspendu", "tn-err"] };

export default function UsersAdmin() {
  const [q, setQ] = useState(""), [role, setRole] = useState(""), [st, setSt] = useState("");
  // ?create=universite&org=… (raccourci depuis « Activations ») : formulaire de création déjà rempli.
  const qs = new URLSearchParams(location.hash.split("?")[1] || "");
  const [data, setData] = useState({ loading: true }), [open, setOpen] = useState(null), [page, setPage] = useState(1);
  const [create, setCreate] = useState(qs.get("create") ? { role: qs.get("create"), organisation: qs.get("org") || "" } : false);
  const load = async () => {
    const p = new URLSearchParams({ page: String(page) }); if (q.trim()) p.set("q", q.trim()); if (role) p.set("role", role); if (st) p.set("statut", st);
    const r = await api().get(`/auth/admin/users/?${p}`);
    setData(r.ok ? { rows: r.data.results || r.data, count: r.data.count ?? (r.data.length || 0), next: !!r.data.next } : { err: (r.data && r.data.detail) || "Serveur injoignable." });
  };
  useEffect(() => { const t = setTimeout(load, q ? 250 : 0); return () => clearTimeout(t); }, [q, role, st, page]); // eslint-disable-line
  const patch = async (u, body, ok) => { const r = await api().send("PATCH", `/auth/admin/users/${u.id}/`, body); if (!r.ok) { toast(r.err, "err"); return null; } toast(ok); load(); return r.data; };

  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Administration</span><h1>Utilisateurs</h1><p className="lead">{data.count ?? "…"} comptes · rôles, statuts et tâches de chaque compte</p></div>
        {can("admin.users.edit") && <Button icon="plus" onClick={() => setCreate(true)}>Créer un compte</Button>}</div>
      <div className="filters">
        <input className="input" type="search" placeholder="Nom, e-mail, organisation, identifiant" aria-label="Rechercher" value={q} onChange={(e) => { setPage(1); setQ(e.target.value); }} />
        <select className="input" aria-label="Rôle" value={role} onChange={(e) => { setPage(1); setRole(e.target.value); }}><option value="">Tous les rôles</option>{Object.entries(SHORT).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
        <Seg label="Statut" value={st} onChange={(v) => { setPage(1); setSt(v); }} options={[["", "Tous"], ["actif", "Actifs"], ["en_attente", "En attente"], ["suspendu", "Suspendus"]]} />
      </div>
      <ErrBox msg={data.err} />
      {data.rows && <section className="card sec-card">{data.rows.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Compte</th><th>Rôle</th><th>Statut</th><th>Tâches</th><th>Dernière connexion</th><th /></tr></thead><tbody>
        {data.rows.map((u) => <tr key={u.id}>
          <td><b>{u.first_name} {u.last_name}</b><small>{u.email}{u.organisation ? " · " + u.organisation : ""}</small></td>
          <td>{SHORT[u.role]}{u.team_owner_email && <small>Membre d’équipe · {u.team_owner_email}</small>}</td>
          <td><span className={`tag ${STATUT[u.statut][1]}`}>{STATUT[u.statut][0]}</span></td>
          <td>{(u.disabled_tasks || []).length ? <span className="tag tn-warn">{u.disabled_tasks.length} retirée{u.disabled_tasks.length > 1 ? "s" : ""}</span> : <span className="muted">Toutes</span>}</td>
          <td className="muted">{u.last_login ? fmt(u.last_login) : "Jamais"}</td>
          <td><Button size="sm" variant="quiet" onClick={() => setOpen(u)}>Gérer</Button></td></tr>)}
      </tbody></table></div> : <p className="sec-empty">Aucun compte ne correspond.</p>}
        {(page > 1 || data.next) && <div className="aud-row" style={{ display: "flex", gap: 8, justifyContent: "flex-end", padding: 12 }}>
          <Button size="sm" variant="quiet" disabled={page <= 1} onClick={() => setPage(page - 1)}>Précédent</Button>
          <Button size="sm" variant="quiet" disabled={!data.next} onClick={() => setPage(page + 1)}>Suivant</Button></div>}
      </section>}
      {open && <UserDrawer u={open} onClose={() => setOpen(null)} onChange={async (body, msg) => { const n = await patch(open, body, msg); if (n) setOpen(n); }}
        onDelete={async () => {
          if (!(await confirmBox("Supprimer définitivement ?", `${open.email} et ses données seront supprimés. Cette action est irréversible.`, "Supprimer", true))) return;
          const r = await api().send("DELETE", `/auth/admin/users/${open.id}/`); if (!r.ok) return toast(r.err, "err"); toast("Compte supprimé"); setOpen(null); load();
        }} />}
      {create && <CreateDrawer init={create === true ? null : create} onClose={() => setCreate(false)} onDone={() => { setCreate(false); load(); }} />}
    </div>
  );
}

function UserDrawer({ u, onClose, onChange, onDelete }) {
  const me = window.SU.current(), self = me && me.email === u.email, T = window.SU.Team;
  const groups = (T && T.roleGroups(u.role)) || [], off = new Set(u.disabled_tasks || []);
  const [role, setRole] = useState(u.role);
  useEffect(() => setRole(u.role), [u.role]);
  const toggle = (id) => { const n = new Set(off); n.has(id) ? n.delete(id) : n.add(id); onChange({ disabled_tasks: [...n] }, n.has(id) ? "Tâche retirée" : "Tâche réactivée"); };
  const changeRole = async () => {
    if (role === u.role) return;
    if (!(await confirmBox(`Passer ${u.first_name} en « ${SHORT[role]} » ?`, `Son interface devient celle du rôle « ${SHORT[role]} ». Toutes les tâches de ce rôle lui sont ouvertes.`, "Changer le rôle"))) { setRole(u.role); return; }
    onChange({ role }, "Rôle modifié");
  };
  return (
    <Drawer title={`${u.first_name} ${u.last_name}`} onClose={onClose} className="wide"
      foot={<>{!self && can("admin.users.delete") && <Button variant="quiet" className="danger-text" onClick={onDelete}>Supprimer le compte</Button>}<Button variant="quiet" onClick={onClose}>Fermer</Button></>}>
      <p className="muted" style={{ marginTop: 0 }}>{u.email}{u.organisation ? ` · ${u.organisation}` : ""}{u.su_id ? ` · ${u.su_id}` : ""} · inscrit le {day(u.date_joined)}</p>

      <section className="sect"><h3 style={{ fontWeight: 300 }}>Statut</h3>
        <div style={{ display: "flex", gap: 8, flexWrap: "wrap", alignItems: "center" }}>
          <span className={`tag ${STATUT[u.statut][1]}`}>{STATUT[u.statut][0]}</span>
          {!self && can("admin.users.status") && (u.statut !== "actif"
            ? <Button size="sm" onClick={() => onChange({ statut: "actif" }, u.statut === "en_attente" ? "Compte validé" : "Compte réactivé")}>{u.statut === "en_attente" ? "Valider" : "Réactiver"}</Button>
            : <Button size="sm" variant="quiet" onClick={() => onChange({ statut: "suspendu" }, "Compte suspendu")}>Suspendre</Button>)}
        </div></section>

      {(u.role === "etudiant" || u.role === "universite") && !u.team_owner_email && <UniversiteDuCompte key={u.id + u.universite} u={u} onChange={onChange} />}

      <section className="sect"><h3 style={{ fontWeight: 300 }}>Rôle</h3>
        {u.team_owner_email ? <p className="muted">Membre de l’équipe de {u.team_owner_email} : son rôle suit celui de son organisation.</p> :
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
            <select className="input" aria-label="Rôle" value={role} onChange={(e) => setRole(e.target.value)} disabled={self || !can("admin.users.edit")} style={{ maxWidth: 360 }}>
              {Object.entries(ROLES).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
            {role !== u.role && <Button size="sm" onClick={changeRole}>Appliquer</Button>}
          </div>}
        <p className="muted" style={{ fontSize: 13 }}>Chaque personne ne voit que l’interface de son rôle.</p></section>

      <section className="sect"><div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8 }}>
          <h3 style={{ fontWeight: 300, margin: 0 }}>Tâches du rôle « {SHORT[u.role]} »</h3>
          {off.size > 0 && can("admin.users.edit") && <Button size="sm" variant="quiet" onClick={() => onChange({ disabled_tasks: [] }, "Toutes les tâches réactivées")}>Tout réactiver</Button>}</div>
        <p className="muted" style={{ fontSize: 13 }}>Une tâche retirée disparaît des menus de la personne et le serveur refuse l’action (« Action suspendue par l’administration »). Exemple : défaut de paiement.</p>
        {groups.length === 0 ? <p className="sec-empty">Aucune tâche réglable pour ce rôle.</p> : groups.map((g) => <div key={g.key} className="tk-group">
          <b className="tk-h">{g.label}</b>
          {g.tasks.map((t) => <label key={t.id} className="switch tk-row"><div><span>{t.label}</span><small className="mono">{t.id}</small></div>
            <input type="checkbox" className="tg" checked={!off.has(t.id)} disabled={self || !can("admin.users.edit") || !!u.team_owner_email} onChange={() => toggle(t.id)} aria-label={`${t.label} : ${off.has(t.id) ? "retirée" : "active"}`} /></label>)}
        </div>)}
        {u.team_owner_email && <p className="muted" style={{ fontSize: 13 }}>Les tâches d’un membre d’équipe sont attribuées par le responsable de son équipe.</p>}
      </section>
    </Drawer>
  );
}

/** Université du compte : elle ouvre un espace privé, seul le super administrateur la change après la validation. */
function UniversiteDuCompte({ u, onChange }) {
  const [edit, setEdit] = useState(false), [err, setErr] = useState(""), ref = useRef(null), nom = u.universite || (u.role === "universite" ? u.organisation : "");
  const enregistrer = async () => {
    const non = ref.current.validate(); if (non) return setErr(non);
    const x = ref.current.get(), n = x.other ? x.other.name : (window.SU.Ref.university(x.university_id) || {}).name;
    if (x.other) { const c = ref.current.commit(); if (!c.ok) return setErr(c.err); }
    if (!(await confirmBox("Changer l’université ?", `${u.first_name} ${u.last_name} quitte l’espace de « ${nom || "—"} » et entre dans celui de « ${n} ».`, "Changer l’université"))) return;
    await onChange(u.role === "universite" ? { universite: n, organisation: n } : { universite: n }, "Université modifiée");
  };
  return (
    <section className="sect"><h3 style={{ fontWeight: 300 }}>Université</h3>
      <p style={{ margin: "0 0 8px" }}>{nom || "Non renseignée"}</p>
      {!edit ? can("admin.users.edit") && <Button size="sm" variant="ghost" onClick={() => setEdit(true)}>Changer l’université</Button> : <>
        <UniversityAutocomplete ref={ref} label="Nouvelle université" required /><ErrBox msg={err} />
        <div className="actions"><Button size="sm" variant="quiet" onClick={() => setEdit(false)}>Annuler</Button><Button size="sm" onClick={enregistrer}>Enregistrer</Button></div></>}
      <p className="muted" style={{ fontSize: 13 }}>Elle ouvre l’espace privé de cette université : avis, auditoires, stages, élections.</p></section>
  );
}

function CreateDrawer({ init, onClose, onDone }) {
  const [f, setF] = useState({ role: "entreprise", organisation: "", first_name: "", last_name: "", email: "", telephone: "", adresse: "", ville: "Kinshasa", ...(init || {}) });
  const [err, setErr] = useState(""), [done, setDone] = useState(null);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  // Département de stage : établissement choisi dans la liste des universités et instituts (menu déroulant avec recherche).
  const Ref = window.SU.Ref, uniRef = useRef(null);
  const initUni = useRef((() => { const n = String((init && init.organisation) || "").trim().toLowerCase(); const u = n && Ref.universities().find((x) => x.name.toLowerCase() === n || (x.sigle || "").toLowerCase() === n); return u ? u.id : null; })());
  const pickUni = (x) => { const u = x.university_id && Ref.university(x.university_id); setF((p) => ({ ...p, organisation: u ? u.name : (x.other && x.other.name) || "", ville: u && u.city ? u.city : p.ville })); };
  const save = async () => {
    setErr("");
    const body = { ...f };
    if (f.role === "universite") {
      const msg = uniRef.current && uniRef.current.validate();
      if (msg) return setErr(msg);
      const x = uniRef.current.get();
      if (x.other) { const c = uniRef.current.commit(); if (!c.ok) return setErr(c.err); }
      const u = x.university_id && Ref.university(x.university_id);
      body.organisation = u ? u.name : x.other.name;
      if (u && u.city) body.ville = u.city;
    }
    const r = await api().send("POST", "/auth/admin/users/", body);
    if (!r.ok) return setErr(r.err);
    setDone(r.data);
  };
  if (done) return (
    <Drawer title="Compte créé" onClose={onDone} foot={<Button onClick={onDone}>Terminé</Button>}>
      <div className="g-done"><Icon name="check" /><span>{done.first_name} {done.last_name} · {SHORT[done.role]}{done.organisation ? " · " + done.organisation : ""}</span></div>
      <p>Transmettez ces informations à la personne. Le mot de passe provisoire n’est affiché <b>qu’une seule fois</b> ; elle le changera dans « Profil » à sa première connexion.</p>
      <Field label="E-mail de connexion" id="cdMail"><input className="input mono" id="cdMail" readOnly value={done.email} onFocus={(e) => e.target.select()} /></Field>
      <Field label="Mot de passe provisoire" id="cdPw"><input className="input mono" id="cdPw" readOnly value={done.temporary_password} onFocus={(e) => e.target.select()} /></Field>
      <Button size="sm" variant="quiet" icon="send" onClick={() => navigator.clipboard.writeText(`STEP-Up · ${location.origin}/app.html\nE-mail : ${done.email}\nMot de passe provisoire : ${done.temporary_password}`).then(() => toast("Informations copiées"))}>Copier les informations</Button>
    </Drawer>
  );
  return (
    <Drawer title="Créer un compte" onClose={onClose} foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save} busyLabel="Création…">Créer le compte</Button></>}>
      <Field label="Type de compte" id="cdRole"><select className="input" id="cdRole" value={f.role} onChange={(e) => setF({ ...f, role: e.target.value, organisation: "" })}>{Object.entries(ROLES).filter(([k]) => k !== "etudiant").map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></Field>
      {f.role === "entreprise" && <Field label="Nom de l’entreprise" id="cdOrg"><input className="input" id="cdOrg" value={f.organisation} onChange={set("organisation")} placeholder="Ex. Lumen Télécom" /></Field>}
      {f.role === "universite" && <UniversityAutocomplete ref={uniRef} label="Université ou institut" required value={initUni.current} onChange={pickUni} />}
      <div className="g2"><Field label="Prénom du responsable" id="cdFirst"><input className="input" id="cdFirst" value={f.first_name} onChange={set("first_name")} /></Field>
        <Field label="Nom" id="cdLast"><input className="input" id="cdLast" value={f.last_name} onChange={set("last_name")} /></Field></div>
      <Field label="E-mail de connexion" id="cdEmail"><input className="input" id="cdEmail" type="email" value={f.email} onChange={set("email")} /></Field>
      <Field label="Téléphone" id="cdTel" optional><input className="input" id="cdTel" value={f.telephone} onChange={set("telephone")} /></Field>
      {f.role === "entreprise" && <AddressCascade withCity label="Adresse du siège" onChange={(t) => setF((p) => ({ ...p, adresse: t }))} onLocation={(x) => setF((p) => ({ ...p, ville: x.city || p.ville, pays: x.country || "CD" }))} />}
      <p className="muted" style={{ fontSize: 13 }}>Le compte est actif tout de suite. Un mot de passe provisoire est généré et affiché une seule fois.</p>
      <ErrBox msg={err} />
    </Drawer>
  );
}
