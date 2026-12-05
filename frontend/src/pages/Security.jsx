import React, { useEffect, useState } from "react";
import { Button, Empty, Kpi, Seg } from "../components/ui.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { LOC } from "../lib/format.js";
import { can } from "../lib/can.js";

const ROLE = { etudiant: "Étudiant", entreprise: "Entreprise", universite: "Université", coordination: "Coordination", superadmin: "Super admin" };
const ST = { actif: "Actif", en_attente: "En attente", suspendu: "Suspendu" };
const ago = (d) => { const m = Math.round((Date.now() - new Date(d)) / 60000); return m < 1 ? "à l’instant" : m < 60 ? `${m} min` : m < 1440 ? `${Math.round(m / 60)} h` : `${Math.round(m / 1440)} j`; };
const dur = (m) => (m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}`);
const when = (d) => new Date(d).toLocaleString(LOC(), { day: "2-digit", month: "short", hour: "2-digit", minute: "2-digit" });

async function load(SU, hours) {
  const Api = window.SUApi;
  if (Api && !Api.connected && (await Api.available())) await Api.refresh();
  if (Api && Api.connected) {
    const r = await Api.security(hours);
    if (r.ok) {
      const d = r.data, fl = new Map(d.accounts.map((a) => [a.id, a])), lk = (a) => !!(a && a.locked_until && new Date(a.locked_until) > new Date());
      return { source: "api", s: { online: d.summary.online, lf: d.summary.login_failed, lfp: d.summary.login_failed_prev, sf: d.summary.signup_failed, sfp: d.summary.signup_failed_prev },
        events: d.events.map((e) => ({ ...e, kind: e.kind === "signup_failed" ? "signup" : "login", account: e.user_id ? { id: e.user_id, email: e.email, statut: fl.get(e.user_id)?.statut || "actif", locked: lk(fl.get(e.user_id)) } : null })),
        sessions: d.sessions.map((x) => ({ sid: x.sid, name: x.user, email: x.email, role: x.role, start: x.started_at, last: x.last_seen, ended: x.ended_at, why: x.end_reason, online: x.online, min: x.duration_minutes, dev: `${x.device} · ${x.os} · ${x.browser}`, ip: x.ip })),
        accounts: d.accounts.map((a) => ({ id: a.id, email: a.email, name: a.name, role: a.role, statut: a.statut, locked: lk(a) })) };
    }
  }
  const o = SU.Security.overview(hours), lk = (u) => !!(u && u.lock && u.lock.until > Date.now());
  return { source: "local", s: { online: o.summary.online, lf: o.summary.loginFails, lfp: o.summary.loginFailsPrev, sf: o.summary.signupFails, sfp: o.summary.signupFailsPrev },
    events: o.events.map((e) => ({ ...e, kind: e.kind === "signup_fail" ? "signup" : "login", account: e.account ? { id: e.account.id, email: e.account.email, statut: e.account.statut, locked: lk(e.account) } : null })),
    sessions: o.sessions.map((x) => ({ sid: x.id, name: x.user ? SU.name(x.user) : "Compte supprimé", email: x.user?.email || "", role: x.user?.role, start: x.startedAt, last: x.lastSeen, ended: x.endedAt, why: x.endReason, online: x.online, min: x.durationMin, dev: `${x.device} · ${x.os} · ${x.browser}` })),
    accounts: o.accounts.map((u) => ({ id: u.id, email: u.email, name: SU.name(u), role: u.role, statut: u.statut, locked: lk(u) })) };
}
async function act(SU, source, kind, t) {
  const local = SU.byEmail(t.email || "");
  if (source === "api") {
    const map = { unlock: ["POST", `/auth/admin/users/${t.id}/unlock/`], activate: ["PATCH", `/auth/admin/users/${t.id}/`, { statut: "actif" }], suspend: ["PATCH", `/auth/admin/users/${t.id}/`, { statut: "suspendu" }],
      delete: ["DELETE", `/auth/admin/users/${t.id}/`], revoke: ["POST", `/auth/admin/sessions/${t.sid}/revoke/`] }[kind];
    const r = await window.SUApi.send(...map); if (!r.ok) return { ok: false, err: r.err };
    if (!local) return { ok: true };
  }
  const id = local ? local.id : t.id;
  if (kind === "unlock") SU.Security.unlock(id);
  if (kind === "activate") { SU.setStatus([id], "actif"); SU.Security.unlock(id); }
  if (kind === "suspend") { const r = SU.setStatus([id], "suspendu"); if (source === "local" && !r.n) return { ok: false, err: "Action impossible sur ce compte." }; }
  if (kind === "delete") { const r = SU.deleteUsers([id]); if (source === "local" && !r.n) return { ok: false, err: "Suppression impossible sur ce compte." }; }
  if (kind === "revoke" && source === "local") return SU.Security.revoke(t.sid);
  return { ok: true };
}
const LABEL = { unlock: "Déverrouiller", activate: "Activer", suspend: "Suspendre", delete: "Supprimer définitivement", revoke: "Révoquer" };

export default function Security() {
  const SU = window.SU;
  const [hours, setHours] = useState(24), [kind, setKind] = useState(""), [q, setQ] = useState(""), [d, setD] = useState(null), [n, setN] = useState(0);
  useEffect(() => { let on = true; load(SU, hours).then((x) => on && setD(x)); return () => { on = false; }; }, [hours, n]);
  useEffect(() => { const t = setInterval(() => !document.hidden && setN((x) => x + 1), 30000); return () => clearInterval(t); }, []);
  if (!d) return <div className="view"><p className="sec-empty">Chargement…</p></div>;
  const needle = q.trim().toLowerCase();
  const ev = d.events.filter((e) => (!kind || e.kind === kind) && (!needle || (e.email || "").includes(needle)));
  const ss = d.sessions.filter((x) => !needle || `${x.email} ${x.name}`.toLowerCase().includes(needle));
  async function run(k, t) {
    const danger = ["delete", "suspend", "revoke"].includes(k);
    if (!(await confirmBox(`${LABEL[k]} ?`, k === "delete" ? `${t.email} sera supprimé avec ses données. Irréversible.` : t.email, LABEL[k], danger))) return;
    const r = await act(SU, d.source, k, t);
    if (!r.ok) toast(r.err || "Action refusée.", "err"); else { toast("Fait"); setN((x) => x + 1); }
  }
  const fix = (a) => <>
    {a.locked && can("admin.sec.unlock") && <Button variant="quiet" size="sm" onClick={() => run("unlock", a)}>Déverrouiller</Button>}
    {a.statut !== "actif" && can("admin.users.status") && <Button variant="ghost" size="sm" onClick={() => run("activate", a)}>{a.statut === "suspendu" ? "Réactiver" : "Activer"}</Button>}
  </>;
  return (
    <div className="view">
      <div className="ph"><div><h1>Sécurité</h1></div>
        <div className="ph-tools"><Seg label="Période" value={hours} onChange={setHours} options={[[24, "24 h"], [168, "7 j"], [720, "30 j"]]} />
          <input className="input sec-q" type="search" placeholder="E-mail ou nom" aria-label="Filtrer" value={q} onChange={(e) => setQ(e.target.value)} />
          <span className={`sec-src ${d.source}`}>{d.source === "api" ? "Serveur" : "Local"}</span></div></div>
      <div className="ind-kpis">
        <Kpi label="En ligne" value={d.s.online} tone="good" />
        <Kpi label="Connexions refusées" value={d.s.lf} tone={d.s.lf ? "bad" : "good"} delta={[d.s.lf > d.s.lfp ? "down" : "flat", `${d.s.lf - d.s.lfp >= 0 ? "+" : ""}${d.s.lf - d.s.lfp}`]} />
        <Kpi label="Inscriptions refusées" value={d.s.sf} tone={d.s.sf ? "warn" : "good"} />
        <Kpi label="Comptes à traiter" value={d.accounts.length} tone={d.accounts.length ? "warn" : "good"} />
      </div>
      <section className="card sec-card"><div className="card-h"><h2>Sessions</h2></div>
        {ss.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Utilisateur</th><th>Appareil</th><th>Début</th><th>Activité</th><th>Durée</th><th>État</th><th /></tr></thead><tbody>
          {ss.map((x) => <tr key={x.sid}><td><b>{x.name}</b><small>{x.email}{x.role ? ` · ${ROLE[x.role]}` : ""}</small></td><td>{x.dev}{x.ip && <small>IP {x.ip}</small>}</td>
            <td className="mono">{when(x.start)}</td><td className="mono">{ago(x.last)}</td><td className="mono">{dur(x.min)}</td>
            <td>{x.online ? <span className="sec-dot on">En ligne</span> : x.ended ? <><span className="sec-dot off">Terminée</span><small>{x.why}</small></> : <span className="sec-dot idle">Inactive</span>}</td>
            <td>{!x.ended && can("admin.sec.revoke") && <Button variant="quiet" size="sm" onClick={() => run("revoke", x)}>Révoquer</Button>}</td></tr>)}
        </tbody></table></div> : <Empty>Aucune session.</Empty>}
      </section>
      <section className="card sec-card"><div className="card-h"><h2>Tentatives refusées</h2><Seg label="Type" value={kind} onChange={setKind} options={[["", "Toutes"], ["login", "Connexion"], ["signup", "Inscription"]]} /></div>
        {ev.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Date</th><th>Type</th><th>Identifiant saisi</th><th>Motif</th><th>Appareil</th><th>Compte</th></tr></thead><tbody>
          {ev.map((e, i) => <tr key={e.id || i}><td className="mono">{when(e.at)}</td><td><span className={`pill ${e.kind}`}>{e.kind === "signup" ? "Inscription" : "Connexion"}</span></td><td><b>{e.email || "—"}</b></td><td>{e.reason}</td>
            <td>{e.device} · {e.browser}{e.ip && <small>IP {e.ip}</small>}</td><td className="sec-acts">{e.account ? fix(e.account) : <span className="muted">—</span>}</td></tr>)}
        </tbody></table></div> : <Empty>Aucune tentative refusée.</Empty>}
      </section>
      <section className="card sec-card"><div className="card-h"><h2>Comptes à traiter</h2></div>
        {d.accounts.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Compte</th><th>Rôle</th><th>État</th><th>Actions</th></tr></thead><tbody>
          {d.accounts.map((a) => <tr key={a.id}><td><b>{a.name}</b><small>{a.email}</small></td><td>{ROLE[a.role]}</td><td><span className={`pill st-${a.statut}`}>{ST[a.statut]}</span>{a.locked && <span className="pill locked">Verrouillé</span>}</td>
            <td className="sec-acts">{fix(a)}{a.statut === "actif" && can("admin.users.status") && <Button variant="quiet" size="sm" onClick={() => run("suspend", a)}>Suspendre</Button>}{can("admin.users.delete") && <Button variant="danger" size="sm" onClick={() => run("delete", a)}>Supprimer</Button>}</td></tr>)}
        </tbody></table></div> : <Empty>Rien à traiter.</Empty>}
      </section>
      <p className="foot-note">Les mots de passe saisis ne sont jamais enregistrés.</p>
    </div>
  );
}
