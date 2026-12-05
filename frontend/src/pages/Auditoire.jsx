/* « Mon auditoire » : troisième valve, propre à une promotion et à une année académique (store.js > Auditoire).
   Accès par invitation du chef de promotion, par demande de l'étudiant confirmée par le chef, ou par lien partagé.
   L'auditoire et ses avis disparaissent à la fin de l'année académique (30 septembre). */
import React, { useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { day, refresh } from "../lib/format.js";

/** Invitation, demande à confirmer ou lien partagé, ouverts depuis une notification ou un message. */
function LinkCard({ link, onDone }) {
  const A = window.SU.Auditoire;
  const run = async (fn, okMsg) => { const r = fn(); if (!r.ok) { toast(r.err, "err"); return; } toast(okMsg); onDone(); refresh(); };
  if (link.kind === "invalid") return <div className="aud-link"><Icon name="x" /><div><b>Lien invalide ou expiré</b><p>Cet auditoire n’existe plus ou le lien a été renouvelé par le chef de promotion.</p></div><Button variant="ghost" size="sm" onClick={onDone}>Fermer</Button></div>;
  if (link.kind === "invite") {
    if (link.status !== "pending") return <div className="aud-link"><Icon name="check" /><div><b>Invitation déjà traitée</b><p>{link.auditoire} · {link.year}</p></div><Button variant="ghost" size="sm" onClick={onDone}>Fermer</Button></div>;
    return (
      <div className="aud-link"><Icon name="mail" />
        <div><b>{link.from} vous invite dans l’auditoire « {link.auditoire} »</b><p>Année académique {link.year}. {link.mine ? "Acceptez pour accéder à la valve de votre promotion." : "Cette invitation a été envoyée à une autre adresse e-mail."}</p></div>
        {link.mine && <div className="aud-acts"><Button size="sm" onClick={() => run(() => A.answerInvite(link.token, true), "Bienvenue dans votre auditoire")}>Accepter</Button>
          <Button variant="ghost" size="sm" onClick={() => run(() => A.answerInvite(link.token, false), "Invitation déclinée")}>Décliner</Button></div>}
      </div>
    );
  }
  if (link.kind === "request") {
    if (link.status !== "pending") return <div className="aud-link"><Icon name="check" /><div><b>Demande déjà traitée</b><p>{link.student} · {link.auditoire}</p></div><Button variant="ghost" size="sm" onClick={onDone}>Fermer</Button></div>;
    return (
      <div className="aud-link"><Icon name="user" />
        <div><b>{link.student} demande à rejoindre « {link.auditoire} »</b><p>{link.email} · année {link.year}. {link.chef ? "Confirmez pour activer son accès à la valve." : "Seul le chef de promotion peut confirmer cette demande."}</p></div>
        {link.chef && <div className="aud-acts"><Button size="sm" onClick={() => run(() => A.answerRequest(link.token, true), "Accès activé")}>Confirmer et activer</Button>
          <Button variant="ghost" size="sm" onClick={() => run(() => A.answerRequest(link.token, false), "Demande refusée")}>Refuser</Button></div>}
      </div>
    );
  }
  return (
    <div className="aud-link"><Icon name="users" />
      <div><b>Rejoindre l’auditoire « {link.auditoire} »</b><p>Lien d’invitation de {link.chef}, chef de promotion · année {link.year}.</p></div>
      {link.member ? <Button variant="ghost" size="sm" onClick={onDone}>Vous êtes déjà membre</Button>
        : <div className="aud-acts"><Button size="sm" onClick={() => run(() => A.joinByLink(link.token), "Bienvenue dans votre auditoire")}>Rejoindre</Button></div>}
    </div>
  );
}

/** Étudiant sans auditoire cette année : créer celui de sa promotion, ou demander à en rejoindre un. */
function Onboarding() {
  const SU = window.SU, A = SU.Auditoire, me = SU.current(), y = A.year();
  const level = (SU.Ref.level(me.niveau) || {}).label || "";
  const [nm, setNm] = useState([level.split(" ")[0], me.filiere].filter(Boolean).join(" ")), [err, setErr] = useState("");
  const [chef, setChef] = useState(""), [err2, setErr2] = useState("");
  const list = A.joinable();
  const create = () => { setErr(""); const r = A.create({ name: nm }); if (!r.ok) return setErr(r.err); toast("Auditoire créé : vous êtes chef de promotion"); refresh(); };
  const ask = (opts) => { setErr2(""); const r = A.request(opts); if (!r.ok) { if (opts.chefEmail) setErr2(r.err); else toast(r.err, "err"); return; } toast(`Demande envoyée à ${r.chef || "votre chef de promotion"}`); setChef(""); refresh(); };
  return (
    <div className="aud-on">
      <section className="card">
        <div className="ci"><Icon name="id" /></div>
        <h2>Créer l’auditoire de ma promotion</h2>
        <p className="muted">Vous devenez chef de promotion : vous invitez vos camarades, confirmez leurs demandes et publiez les avis. L’auditoire vaut pour l’année académique {y.label} et disparaît le {day(y.expires_at)}.</p>
        <div className="field"><label htmlFor="audNm">Nom de la promotion</label><input id="audNm" className="input" value={nm} maxLength={80} onChange={(e) => setNm(e.target.value)} placeholder="Ex. L3 Sciences économiques" /></div>
        <ErrBox msg={err} />
        <div><Button onClick={create}>Créer l’auditoire</Button></div>
      </section>
      <section className="card">
        <div className="ci"><Icon name="users" /></div>
        <h2>Rejoindre un auditoire</h2>
        <p className="muted">Demandez l’accès : votre chef de promotion reçoit un lien pour confirmer et activer votre compte dans l’auditoire. Vous pouvez aussi attendre son invitation.</p>
        {list.length > 0 && <ul className="aud-list">{list.map((a) => (
          <li key={a.id}><div><b>{a.name}</b><small>{a.chef ? a.chef.name : "—"} · {a.member_count} membre{a.member_count > 1 ? "s" : ""} · {a.academic_year}</small></div>
            {a.requested ? <span className="tag tn-warn">Demande en attente</span> : <Button variant="ghost" size="sm" onClick={() => ask({ auditoireId: a.id })}>Demander l’accès</Button>}</li>))}</ul>}
        <div className="field"><label htmlFor="audChef">Ou envoyez la demande à l’e-mail de votre chef de promotion</label>
          <div className="aud-row"><input id="audChef" className="input" type="email" value={chef} onChange={(e) => setChef(e.target.value)} placeholder="chef.promotion@exemple.com" />
            <Button variant="ghost" onClick={() => ask({ chefEmail: chef })} disabled={!chef.trim()}>Envoyer</Button></div></div>
        <ErrBox msg={err2} />
      </section>
    </div>
  );
}

/** Membre : carte de l'auditoire ; le chef gère invitations, demandes et membres. */
function Panel({ aud }) {
  const SU = window.SU, A = SU.Auditoire;
  const [emails, setEmails] = useState(""), [err, setErr] = useState(""), [open, setOpen] = useState(false);
  const invite = () => { setErr(""); const r = A.invite(emails); if (!r.ok) return setErr(r.err); setEmails(""); toast(`${r.sent} invitation${r.sent > 1 ? "s" : ""} envoyée${r.sent > 1 ? "s" : ""}${r.skipped.length ? ` · ${r.skipped.length} ignorée(s)` : ""}`); refresh(); };
  const copy = async (link) => { const url = `${location.origin}/app.html${link}`; try { await navigator.clipboard.writeText(url); toast("Lien d’invitation copié"); } catch (_) { window.prompt("Copiez le lien d’invitation :", url); } };
  const requests = aud.pending.filter((p) => p.kind === "request"), invites = aud.pending.filter((p) => p.kind === "invite");
  const act = (r, msg) => { if (!r.ok) return toast(r.err || "Action impossible.", "err"); toast(msg); refresh(); };
  return (
    <section className="aud-card">
      <div className="aud-h">
        <div className="aud-t"><span className="eyebrow">Auditoire · {aud.university}</span><h2>{aud.name}</h2>
          <p>Année académique {aud.academic_year} · chef de promotion : <b>{aud.is_chef ? "vous" : aud.chef && aud.chef.name}</b> · {aud.member_count} membre{aud.member_count > 1 ? "s" : ""}</p></div>
        <span className="aud-exp" title="L’auditoire, ses avis et leurs fichiers seront supprimés à cette date."><Icon name="pause" />Disparaît le {day(aud.expires_at)}</span>
      </div>
      {aud.is_chef && <>
        {requests.length > 0 && <div className="aud-req"><b>Demandes d’accès à confirmer</b>{requests.map((p) => (
          <div key={p.id} className="aud-li"><span>{p.who}</span><span className="sp" />
            <Button size="sm" onClick={() => act(A.answerRequest(p.token, true), "Accès activé")}>Confirmer et activer</Button>
            <Button variant="quiet" size="sm" onClick={() => act(A.answerRequest(p.token, false), "Demande refusée")}>Refuser</Button></div>))}</div>}
        <div className="aud-inv">
          <div className="field"><label htmlFor="audInv">Inviter des étudiants (adresses e-mail, séparées par des virgules)</label>
            <div className="aud-row"><input id="audInv" className="input" value={emails} onChange={(e) => setEmails(e.target.value)} placeholder="etudiant1@exemple.com, etudiant2@exemple.com" />
              <Button icon="send" onClick={invite} disabled={!emails.trim()}>Inviter</Button></div></div>
          <ErrBox msg={err} />
          <div className="aud-row"><Button variant="ghost" size="sm" icon="ext" onClick={() => copy(aud.join_link)}>Copier le lien d’invitation</Button>
            <Button variant="quiet" size="sm" onClick={async () => { if (await confirmBox("Renouveler le lien ?", "L’ancien lien d’invitation cessera de fonctionner.", "Renouveler")) { const r = A.renewLink(); if (r.ok) copy(r.link); refresh(); } }}>Renouveler le lien</Button>
            {invites.length > 0 && <span className="muted aud-wait">{invites.length} invitation{invites.length > 1 ? "s" : ""} en attente</span>}</div>
        </div>
      </>}
      <button type="button" className="lnk aud-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>{open ? "Masquer les membres" : `Voir les membres (${aud.member_count})`}</button>
      {open && <ul className="aud-members">{aud.members.map((m) => (
        <li key={m.id}><span className="av">{m.name.split(" ").map((x) => x[0]).join("").slice(0, 2).toUpperCase()}</span><div><b>{m.name}{m.chef ? " · chef de promotion" : ""}</b><small>{m.email}</small></div><span className="sp" />
          {aud.is_chef && !m.chef && <><Button variant="quiet" size="sm" onClick={async () => { if (await confirmBox("Transmettre le rôle de chef ?", `${m.name} deviendra chef de promotion de « ${aud.name} ».`, "Transmettre")) act(A.transferChef(m.id), "Rôle de chef transmis"); }}>Nommer chef</Button>
            <Button variant="quiet" size="sm" onClick={async () => { if (await confirmBox("Retirer ce membre ?", `${m.name} n’aura plus accès à l’auditoire.`, "Retirer", true)) act(A.removeMember(m.id), "Membre retiré"); }}>Retirer</Button></>}
        </li>))}</ul>}
      {!aud.is_chef && <div className="aud-row"><Button variant="quiet" size="sm" onClick={async () => { if (await confirmBox("Quitter l’auditoire ?", "Vous n’aurez plus accès à ses avis.", "Quitter", true)) act(A.leave(), "Vous avez quitté l’auditoire"); }}>Quitter l’auditoire</Button></div>}
    </section>
  );
}

/** En-tête de l'onglet « Mon auditoire » : lien ouvert, puis création / adhésion, ou carte de l'auditoire. */
export function AuditoireSection({ aud, sp, setSp }) {
  const link = window.SU.Auditoire.link({ inv: sp.get("inv"), req: sp.get("req"), join: sp.get("join") });
  const close = () => setSp({ t: "auditoire" }, { replace: true });
  return (
    <>
      {link.kind !== "none" && <LinkCard link={link} onDone={close} />}
      {aud ? <Panel aud={aud} /> : <Onboarding />}
    </>
  );
}
