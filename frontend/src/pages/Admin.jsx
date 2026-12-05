import React, { useState } from "react";
import { Button, Empty, Seg } from "../components/ui.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { fmt, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { can } from "../lib/can.js";


export function Users() {
  const SU = useSUData(), me = SU.current();
  const [q, setQ] = useState(""), [st, setSt] = useState(""), [role, setRole] = useState("");
  const rows = SU.db.users.filter((u) => (!st || u.statut === st) && (!role || u.role === role) && (!q || `${u.prenom} ${u.nom} ${u.email} ${u.org} ${u.suId}`.toLowerCase().includes(q.toLowerCase())));
  async function setStatus(u, s) { const r = SU.setStatus([u.id], s); r.n ? toast("Statut mis à jour") : toast("Action impossible sur ce compte.", "err"); refresh(); }
  async function del(u) {
    if (!(await confirmBox("Supprimer définitivement ?", `${u.email} et ses données seront supprimés.`, "Supprimer", true))) return;
    const r = SU.deleteUsers([u.id]); r.n ? toast("Compte supprimé") : toast("Suppression impossible.", "err"); refresh();
  }
  return (
    <div className="view">
      <div className="ph"><div><h1>Utilisateurs</h1><p className="lead">{SU.db.users.length} comptes</p></div></div>
      <div className="filters">
        <input className="input" type="search" placeholder="Nom, e-mail, identifiant" aria-label="Rechercher" value={q} onChange={(e) => setQ(e.target.value)} />
        <select className="input" aria-label="Rôle" value={role} onChange={(e) => setRole(e.target.value)}><option value="">Tous les rôles</option>{Object.entries(SU.ROLES).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
        <Seg label="Statut" value={st} onChange={setSt} options={[["", "Tous"], ["actif", "Actifs"], ["en_attente", "En attente"], ["suspendu", "Suspendus"]]} />
      </div>
      <section className="card sec-card">{rows.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Compte</th><th>Rôle</th><th>Statut</th><th>Dernière connexion</th><th>Actions</th></tr></thead><tbody>
        {rows.map((u) => <tr key={u.id}><td><b>{SU.name(u)}</b><small>{u.email}</small></td><td>{SU.ROLES[u.role]}{u.team_of && <small>{u.fonction} · {SU.name(SU.Team.ownerOf(u))}</small>}</td><td><span className={`pill st-${u.statut}`}>{SU.STATUTS[u.statut]}</span></td><td className="mono">{fmt(u.lastLogin)}</td>
          <td className="sec-acts">{u.statut !== "actif" && can("admin.users.status") && <Button variant="ghost" size="sm" onClick={() => setStatus(u, "actif")}>{u.statut === "en_attente" ? "Valider" : "Réactiver"}</Button>}
            {u.statut === "actif" && u.id !== me.id && can("admin.users.status") && <Button variant="quiet" size="sm" onClick={() => setStatus(u, "suspendu")}>Suspendre</Button>}
            {u.id !== me.id && can("admin.users.delete") && <Button variant="quiet" size="sm" className="danger-text" onClick={() => del(u)}>Supprimer</Button>}</td></tr>)}
      </tbody></table></div> : <Empty>Aucun compte ne correspond.</Empty>}</section>
    </div>
  );
}

export function Audit() {
  const SU = useSUData(); const [q, setQ] = useState("");
  const rows = (SU.db.audit || []).filter((a) => !q || `${a.actor} ${a.action} ${a.target} ${a.detail}`.toLowerCase().includes(q.toLowerCase()));
  return (
    <div className="view">
      <div className="ph"><div><h1>Journal</h1></div><input className="input sec-q" type="search" placeholder="Rechercher" aria-label="Rechercher" value={q} onChange={(e) => setQ(e.target.value)} /></div>
      <section className="card sec-card">{rows.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Date</th><th>Auteur</th><th>Action</th><th>Cible</th></tr></thead><tbody>
        {rows.slice(0, 300).map((a) => <tr key={a.id}><td className="mono">{fmt(a.at)}</td><td>{a.actor}</td><td>{a.action}{a.detail && <small>{a.detail}</small>}</td><td>{a.target}</td></tr>)}
      </tbody></table></div> : <Empty>Aucune entrée.</Empty>}</section>
    </div>
  );
}

export function Settings() {
  const SU = useSUData(), S = SU.db.settings;
  const toggle = (k) => { if (!can("admin.settings")) return; S[k] = !S[k]; SU.save(); refresh(); };
  return (
    <div className="view">
      <div className="ph"><div><h1>Paramètres</h1></div></div>
      <section className="card">
        <label className="switch"><div><b>Inscriptions ouvertes</b></div><input type="checkbox" className="tg" checked={S.inscriptions} onChange={() => toggle("inscriptions")} /></label>
        <label className="switch"><div><b>Validation des comptes entreprise</b></div><input type="checkbox" className="tg" checked={S.validationEntreprises} onChange={() => toggle("validationEntreprises")} /></label>
        <div className="switch"><div><b>Données de démonstration</b><small>Remet tout à l’état initial.</small></div>
          <Button variant="danger" size="sm" onClick={async () => { if (await confirmBox("Réinitialiser ?", "Toutes les données locales seront remises à zéro.", "Réinitialiser", true)) { await SU.resetDemo(); location.hash = "#/connexion"; location.reload(); } }}>Réinitialiser</Button></div>
      </section>
    </div>
  );
}
