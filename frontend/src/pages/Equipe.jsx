/* Équipe : le compte principal (ou un membre qui en a la tâche) invite des sous-utilisateurs,
   leur donne une fonction (modèle prêt à l'emploi ou personnalisée) et coche leurs tâches.
   Invitation : lien envoyé par e-mail, valable 7 jours ; la personne choisit son mot de passe. */
import React, { useCallback, useEffect, useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { Button, Empty, Field, Icon, PasswordPair, pwValid } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { day, fmt, pl, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { HOME } from "../routes.js";
import { Frame } from "./Auth.jsx";

/* En ligne, l'équipe vient du serveur (/api/auth/team/). Sans serveur (démonstration), elle reste dans le navigateur (js/team.js). */
const enLigne = () => !!(window.SUApi && window.SU.Remote && window.SU.Remote.on());
const lien = (token) => `${location.origin}${location.pathname.replace(/[^/]*$/, "")}app.html#/invitation?t=${token}`;
const invitation = (i) => ({ id: i.id, prenom: i.first_name, nom: i.last_name, email: i.email, fonction: i.fonction, tasks: i.tasks, by: i.invited_by, expired: i.expired, expires_at: i.expires_at, link: lien(i.token) });
const membre = (m) => ({ id: m.id, name: `${m.first_name} ${m.last_name}`.trim(), email: m.email, fonction: m.fonction, tasks: m.tasks, statut: m.statut, lastLogin: m.last_login, manageable: m.manageable, self: m.self });
const S = {
  async lire() {
    if (!enLigne()) return { ok: true, members: window.SU.Team.members(), invites: window.SU.Team.invites() };
    const r = await window.SUApi.get("/auth/team/");
    return r.ok ? { ok: true, members: r.data.members.map(membre), invites: r.data.invites.map(invitation) } : { ok: false, err: (r.data && r.data.detail) || "Serveur STEP-Up injoignable : réessayez." };
  },
  envoi: (method, path, body) => window.SUApi.send(method, "/auth/team/" + path, body),
  async invite(f) {
    if (!enLigne()) return window.SU.Team.invite(f);
    const r = await S.envoi("POST", "", { email: f.email, first_name: f.prenom, last_name: f.nom, fonction: f.titre, preset: f.preset, tasks: f.tasks });
    return r.ok ? { ok: true, invite: invitation(r.data), link: lien(r.data.token), mailed: r.data.mailed } : r;
  },
  update: async (id, f) => (enLigne() ? S.envoi("PATCH", `${id}/`, { fonction: f.titre, tasks: f.tasks }) : window.SU.Team.update(id, f)),
  setStatus: async (id, statut) => (enLigne() ? S.envoi("PATCH", `${id}/`, { statut }) : window.SU.Team.setStatus(id, statut)),
  remove: async (id) => (enLigne() ? S.envoi("DELETE", `${id}/`) : window.SU.Team.remove(id)),
  revokeInvite: async (id) => (enLigne() ? S.envoi("DELETE", `invites/${id}/`) : window.SU.Team.revokeInvite(id)),
  async renewInvite(id) {
    if (!enLigne()) return window.SU.Team.renewInvite(id);
    const r = await S.envoi("PATCH", `invites/${id}/`, {});
    return r.ok ? { ok: true, link: lien(r.data.token) } : r;
  },
};

const ST = { actif: "Actif", suspendu: "Suspendu" };

/** Cases à cocher des tâches, regroupées par domaine. Les tâches que je n'ai pas sont grisées. */
function TaskPicker({ catalog, value, mine, onChange }) {
  const set = new Set(value), have = new Set(mine);
  const toggle = (id, on) => { const n = new Set(set); on ? n.add(id) : n.delete(id); onChange([...n]); };
  const group = (g, on) => { const n = new Set(set); g.tasks.forEach((t) => { if (have.has(t.id)) on ? n.add(t.id) : n.delete(t.id); }); onChange([...n]); };
  return (
    <div className="tm-groups">
      {catalog.map((g) => {
        const usable = g.tasks.filter((t) => have.has(t.id)), all = usable.length > 0 && usable.every((t) => set.has(t.id));
        return (
          <fieldset key={g.key} className="tm-group">
            <legend>
              <span>{g.label}</span>
              {usable.length > 1 && <button type="button" className="lnk" onClick={() => group(g, !all)}>{all ? "Tout décocher" : "Tout cocher"}</button>}
            </legend>
            {g.tasks.map((t) => (
              <label key={t.id} className={`check tm-task${have.has(t.id) ? "" : " off"}`} title={have.has(t.id) ? "" : "Vous n’avez pas cette tâche : vous ne pouvez pas l’attribuer."}>
                <input type="checkbox" checked={set.has(t.id)} disabled={!have.has(t.id)} onChange={(e) => toggle(t.id, e.target.checked)} />
                <span>{t.label}{t.sensitive && <em className="tm-sens">sensible</em>}</span>
              </label>
            ))}
          </fieldset>
        );
      })}
    </div>
  );
}

/** Tiroir d'invitation (nouveau membre) ou de modification des tâches (membre existant). */
function MemberDrawer({ member, onClose, onDone }) {
  const SU = window.SU, T = SU.Team, me = SU.current();
  const catalog = T.catalog(), presets = T.presets(), mine = T.tasks(me);
  const [f, setF] = useState(() => member
    ? { prenom: "", nom: "", email: member.email, preset: member.preset || "", fonction: presets.some((p) => member.fonction.startsWith(p.label)) ? "" : member.fonction, tasks: member.tasks }
    : { prenom: "", nom: "", email: "", preset: "", fonction: "", tasks: [] });
  const [err, setErr] = useState(""), [done, setDone] = useState(null);
  const set = (k) => (e) => setF((x) => ({ ...x, [k]: e.target.value }));
  const have = new Set(mine);
  const applyPreset = (id) => {
    const p = presets.find((x) => x.id === id);
    setF((x) => ({ ...x, preset: id, tasks: p ? p.tasks.filter((t) => have.has(t)) : x.tasks }));
  };
  const preset = presets.find((p) => p.id === f.preset);
  const custom = preset && !(preset.tasks.length === f.tasks.length && preset.tasks.every((t) => f.tasks.includes(t)));
  async function save() {
    setErr("");
    const titre = f.fonction.trim() || (preset ? `${preset.label}${custom ? " (personnalisée)" : ""}` : "Fonction personnalisée"), d = { ...f, titre };
    const r = member ? await S.update(member.id, d) : await S.invite(d);
    if (!r.ok) return setErr(r.err);
    onDone();
    if (member) { toast("Tâches mises à jour"); onClose(); } else setDone(r);
  }
  if (done) {
    return (
      <Drawer title={done.mailed === false ? "Invitation créée" : "Invitation envoyée"} onClose={onClose} foot={<Button onClick={onClose}>Terminer</Button>}>
        <div className="alert ok"><Icon name="check" />{done.mailed === false ? <span>Transmettez ce lien vous-même à {done.invite.prenom} {done.invite.nom} : il est valable 7 jours et ne sert qu’une fois.</span> : <span>{done.invite.prenom} {done.invite.nom} reçoit un e-mail à <b>{done.invite.email}</b> avec un lien valable 7 jours.</span>}</div>
        <Field label="Lien d’invitation" id="tmLink" hint="Vous pouvez aussi le transmettre vous-même (messagerie, WhatsApp…).">
          <div className="tm-link"><input className="input" id="tmLink" readOnly value={done.link} onFocus={(e) => e.target.select()} />
            <Button variant="ghost" size="sm" onClick={async () => { try { await navigator.clipboard.writeText(done.link); toast("Lien copié"); } catch (_) { toast("Copie impossible : sélectionnez le lien.", "err"); } }}>Copier</Button></div>
        </Field>
        <p className="muted">Fonction : <b>{done.invite.fonction}</b> · {done.invite.tasks.length} tâche{pl(done.invite.tasks.length)}</p>
      </Drawer>
    );
  }
  return (
    <Drawer className="wide" title={member ? `Tâches de ${member.name}` : "Inviter un membre"} onClose={onClose}
      foot={<><Button variant="ghost" onClick={onClose}>Annuler</Button><Button onClick={save} busyLabel="Enregistrement…">{member ? "Enregistrer" : "Envoyer l’invitation"}</Button></>}>
      {!member && (
        <div className="tm-row">
          <Field label="Prénom" id="tmP"><input className="input" id="tmP" value={f.prenom} onChange={set("prenom")} autoFocus /></Field>
          <Field label="Nom" id="tmN"><input className="input" id="tmN" value={f.nom} onChange={set("nom")} /></Field>
          <Field label="E-mail professionnel" id="tmE"><input className="input" id="tmE" type="email" value={f.email} onChange={set("email")} /></Field>
        </div>
      )}
      <h4 className="tm-h">Fonction</h4>
      <div className="tm-presets" role="radiogroup" aria-label="Fonction prête à l’emploi">
        {presets.map((p) => {
          const blocked = p.tasks.some((t) => !have.has(t));
          return (
            <button key={p.id} type="button" role="radio" aria-checked={f.preset === p.id} className={`tm-preset${f.preset === p.id ? " on" : ""}`} disabled={blocked}
              title={blocked ? "Contient des tâches que vous n’avez pas." : ""} onClick={() => applyPreset(p.id)}>
              <b>{p.label}</b><small>{p.tasks.length} tâche{pl(p.tasks.length)}</small>
            </button>
          );
        })}
        <button type="button" role="radio" aria-checked={!f.preset} className={`tm-preset${!f.preset ? " on" : ""}`} onClick={() => setF((x) => ({ ...x, preset: "" }))}><b>Personnalisée</b><small>Je coche moi-même</small></button>
      </div>
      <Field label="Intitulé affiché" id="tmF" optional hint={preset ? `Laissé vide : « ${preset.label}${custom ? " (personnalisée)" : ""} »` : "Ex. : Chargée des admissions"}>
        <input className="input" id="tmF" value={f.fonction} onChange={set("fonction")} placeholder={preset ? preset.label : "Intitulé de la fonction"} />
      </Field>
      <h4 className="tm-h">Tâches <span className="muted">· {f.tasks.length} cochée{pl(f.tasks.length)}</span></h4>
      <p className="muted tm-note">Toujours accessibles à tous les membres : Accueil, Actualités et e-Valve (lecture), Messages, Profil.</p>
      <TaskPicker catalog={catalog} value={f.tasks} mine={mine} onChange={(tasks) => setF((x) => ({ ...x, tasks }))} />
      <ErrBox msg={err} />
    </Drawer>
  );
}

function TaskList({ tasks }) {
  const T = window.SU.Team, [open, setOpen] = useState(false);
  return (
    <div className="tm-tl">
      <button type="button" className="lnk" onClick={() => setOpen((o) => !o)} aria-expanded={open}>{tasks.length} tâche{pl(tasks.length)}</button>
      {open && <ul>{tasks.map((t) => <li key={t}>{T.label(t)}</li>)}</ul>}
    </div>
  );
}

export default function Equipe() {
  const SU = useSUData(), T = SU.Team, me = SU.current();
  const [edit, setEdit] = useState(null);
  const [data, setData] = useState(null);
  const charger = useCallback(() => S.lire().then((r) => setData((d) => (r.ok ? r : { ...(d || { members: [], invites: [] }), err: r.err }))), []);
  useEffect(() => { charger(); }, [charger]);
  const suite = () => { refresh(); return charger(); };
  const { members, invites, err: panne } = data || { members: [], invites: [] };
  const orgName = SU.name(me.teamOwner || me);
  async function status(m, s) {
    if (s === "suspendu" && !(await confirmBox(`Suspendre ${m.name} ?`, "Son accès est coupé immédiatement. Ses tâches sont conservées.", "Suspendre", true))) return;
    const r = await S.setStatus(m.id, s); r.ok ? toast(s === "actif" ? "Accès réactivé" : "Accès suspendu") : toast(r.err, "err"); await suite();
  }
  async function remove(m) {
    if (!(await confirmBox(`Retirer ${m.name} de l’équipe ?`, "Son compte est supprimé. Le travail déjà fait (cotations, décisions, messages) reste en place.", "Retirer", true))) return;
    const r = await S.remove(m.id); r.ok ? toast("Membre retiré") : toast(r.err, "err"); await suite();
  }
  async function revoke(i) {
    if (!(await confirmBox("Annuler l’invitation ?", `${i.email} ne pourra plus utiliser le lien.`, "Annuler l’invitation", true))) return;
    const r = await S.revokeInvite(i.id); r.ok ? toast("Invitation annulée") : toast(r.err, "err"); await suite();
  }
  async function renew(i) { const r = await S.renewInvite(i.id); if (!r.ok) return toast(r.err, "err"); await copy(r.link); await suite(); }
  async function copy(link) { try { await navigator.clipboard.writeText(link); toast("Lien copié"); } catch (_) { toast("Copie impossible.", "err"); } }
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">{orgName}</span><h1>Équipe</h1>
        <p className="lead">Invitez vos collaborateurs et attribuez à chacun une fonction et des tâches précises. Ils ne voient que ce que vous leur confiez.</p></div>
        <Button icon="plus" onClick={() => setEdit("new")}>Inviter un membre</Button></div>

      {panne && <div className="alert err" role="alert"><span>{panne}</span> <button type="button" className="lnk" onClick={charger}>Réessayer</button></div>}
      {!data ? <Empty>Chargement…</Empty> : <section className="card sec-card">{members.length ? <div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Membre</th><th>Fonction</th><th>Tâches</th><th>Statut</th><th>Dernière connexion</th><th>Actions</th></tr></thead><tbody>
        {members.map((m) => (
          <tr key={m.id}>
            <td><b>{m.name}</b>{m.self && <span className="tm-you">vous</span>}<small>{m.email}</small></td>
            <td>{m.fonction}{m.invited_by && <small>Invité par {m.invited_by}</small>}</td>
            <td><TaskList tasks={m.tasks} /></td>
            <td><span className={`pill st-${m.statut}`}>{ST[m.statut] || m.statut}</span></td>
            <td className="mono">{fmt(m.lastLogin)}</td>
            <td className="sec-acts">{m.manageable ? <>
              <Button variant="ghost" size="sm" onClick={() => setEdit(m)}>Tâches</Button>
              {m.statut === "actif" ? <Button variant="quiet" size="sm" onClick={() => status(m, "suspendu")}>Suspendre</Button> : <Button variant="ghost" size="sm" onClick={() => status(m, "actif")}>Réactiver</Button>}
              <Button variant="quiet" size="sm" className="danger-text" onClick={() => remove(m)}>Retirer</Button></>
              : <span className="muted">{m.self ? "—" : "Tâches plus larges que les vôtres"}</span>}</td>
          </tr>
        ))}
      </tbody></table></div> : <Empty>Aucun membre pour l’instant. Invitez un collaborateur pour lui confier une partie du travail.</Empty>}</section>}

      {invites.length > 0 && <>
        <h2 className="tm-sec">Invitations en attente</h2>
        <section className="card sec-card"><div className="sec-scroll"><table className="tbl sec-tbl"><thead><tr><th>Personne</th><th>Fonction</th><th>Tâches</th><th>Expire</th><th>Actions</th></tr></thead><tbody>
          {invites.map((i) => (
            <tr key={i.id}>
              <td><b>{i.prenom} {i.nom}</b><small>{i.email}</small></td>
              <td>{i.fonction}<small>Par {i.by}</small></td>
              <td><TaskList tasks={i.tasks} /></td>
              <td>{i.expired ? <span className="pill st-suspendu">Expirée</span> : day(i.expires_at)}</td>
              <td className="sec-acts">
                {i.expired ? <Button variant="ghost" size="sm" onClick={() => renew(i)}>Renouveler</Button>
                  : <Button variant="ghost" size="sm" onClick={() => copy(i.link)}>Copier le lien</Button>}
                <Button variant="quiet" size="sm" className="danger-text" onClick={() => revoke(i)}>Annuler</Button></td>
            </tr>
          ))}
        </tbody></table></div></section>
      </>}

      {edit && <MemberDrawer member={edit === "new" ? null : edit} onClose={() => setEdit(null)} onDone={suite} />}
    </div>
  );
}

/** Page publique : la personne invitée découvre sa fonction et ses tâches, puis crée son accès. */
export function Invitation() {
  const SU = window.SU, nav = useNavigate(), [qs] = useSearchParams(), token = qs.get("t") || "";
  const [info, setInfo] = useState(null), [fini, setFini] = useState(false);
  useEffect(() => {
    let la = true;
    (async () => {
      // Le lien vient du serveur ; à défaut (démonstration), il vit dans ce navigateur.
      if (!SU.LIVE && SU.Team.inviteInfo(token).ok) return SU.Team.inviteInfo(token);
      const r = await window.SUApi.invitation(token); if (!r.ok) return r;
      const i = r.data, groupes = SU.Team.catalog(i.role);
      return { ok: true, serveur: true, email: i.email, prenom: i.first_name, nom: i.last_name, fonction: i.fonction, org: i.organisation, by: i.invited_by,
        tasks: i.tasks.map((t) => ({ id: t, label: SU.Team.label(t), group: (groupes.find((g) => g.tasks.some((x) => x.id === t)) || {}).label || "" })) };
    })().then((x) => { if (la) setInfo(x); });
    return () => { la = false; };
  }, [token]);
  const [pw, setPw] = useState(""), [pw2, setPw2] = useState(""), [err, setErr] = useState("");
  const me = SU.current();
  async function accept() {
    setErr("");
    if (!pwValid(pw)) return setErr("Choisissez un mot de passe conforme.");
    if (pw !== pw2) return setErr("Les deux mots de passe ne correspondent pas.");
    if (info.serveur) {
      const r = await window.SUApi.invitation(token, { password: pw, password_confirm: pw2 });
      return r.ok ? setFini(true) : setErr(r.err);
    }
    const r = await SU.Team.accept(token, { pw });
    if (!r.ok) return setErr(r.err);
    toast("Bienvenue dans l’équipe"); nav(HOME(SU.current()), { replace: true });
  }
  if (!info) return <Frame className="tm-inv" title="Invitation"><p className="muted">Chargement…</p></Frame>;
  if (fini && info.ok) return (
    <Frame className="tm-inv" title={`Bienvenue chez ${info.org}`}>
      <div className="alert ok"><Icon name="check" /><span>Votre accès est créé. Connectez-vous avec {info.email} et le mot de passe que vous venez de choisir.</span></div>
      <Link to="/connexion" className="btn btn-primary btn-block">Me connecter</Link>
    </Frame>
  );
  const groups = info.ok ? info.tasks.reduce((m, t) => { (m[t.group] = m[t.group] || []).push(t.label); return m; }, {}) : {};
  const open = info.ok && !me;
  return (
    <Frame className="tm-inv" title={open ? `Rejoindre ${info.org}` : "Invitation"} sub={open ? <>{info.by} vous invite comme <b>{info.fonction}</b>.</> : null}>
        {!info.ok ? <>
          <div className="alert err" role="alert">{info.err}</div>
          <p className="auth-alt"><Link to="/connexion" className="lnk">Aller à la connexion</Link></p>
        </> : me ? <>
          <div className="alert info"><span>Vous êtes connecté avec {me.email}. Déconnectez-vous pour accepter l’invitation destinée à {info.email}.</span></div>
          <Button className="btn-block" onClick={() => { SU.logout(); location.reload(); }}>Se déconnecter</Button>
        </> : <>
          <div className="tm-inv-tasks"><h4>Vos tâches</h4>
            {Object.entries(groups).map(([g, L]) => <div key={g}><b>{g}</b><ul>{L.map((l) => <li key={l}>{l}</li>)}</ul></div>)}
            <p className="muted">Et, comme tout membre : Accueil, Actualités, e-Valve, Messages, Profil.</p></div>
          {/* Le bouton envoie (clic ou touche Entrée) : le formulaire ne doit pas envoyer une seconde fois. */}
          <form onSubmit={(e) => e.preventDefault()} noValidate className="auth-form">
            <Field label="E-mail" id="ivE"><input className="input" id="ivE" value={info.email} readOnly /></Field>
            <p className="muted">{info.prenom} {info.nom}</p>
            <PasswordPair value={pw} confirm={pw2} onChange={setPw} onConfirm={setPw2} idp="ivPw" />
            {err && <div className="alert err" role="alert">{err}</div>}
            <Button type="submit" className="btn-block" onClick={accept} busyLabel="Création…">Accepter et créer mon accès</Button>
          </form>
        </>}
    </Frame>
  );
}
