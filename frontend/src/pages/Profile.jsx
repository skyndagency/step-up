import React, { useState } from "react";
import { Bloques } from "./Moderation.jsx";
import { Button, Field, PasswordPair, PhoneInput, pwValid } from "../components/ui.jsx";
import { toast } from "../components/feedback.jsx";
import { useSUData } from "../lib/hooks.js";
import { CompanyAvailability } from "./Stages.jsx";
import { PushStatus } from "../components/Notifications.jsx";
import { refresh } from "../lib/format.js";
import { can } from "../lib/can.js";
import { PhotoCarte } from "../components/PhotoProfil.jsx";
import DeleteAccount from "../components/DeleteAccount.jsx";

/** Membre d'équipe : sa fonction et les tâches que son organisation lui a confiées. */
function MyTasks({ SU, me }) {
  const T = SU.Team, mine = new Set(T.tasks(me));
  const groups = T.catalog(me.role).map((g) => ({ ...g, tasks: g.tasks.filter((t) => mine.has(t.id)) })).filter((g) => g.tasks.length);
  return (
    <section className="card sect"><div className="card-h"><h2>Ma fonction</h2><span className="tag plain">{SU.name(me.teamOwner)}</span></div>
      <p style={{ margin: "0 0 4px" }}><b style={{ fontWeight: 500 }}>{me.member.fonction}</b></p>
      <p className="muted" style={{ margin: "0 0 12px", fontSize: 13 }}>Invité par {me.member.invited_by || SU.name(me.teamOwner)}. Pour obtenir une autre tâche, adressez-vous au responsable de votre équipe.</p>
      <div className="tm-groups">{groups.map((g) => <div key={g.key} className="tm-group"><b style={{ fontWeight: 500 }}>{g.label}</b><ul style={{ margin: "6px 0 0", paddingLeft: 18, fontSize: 14, lineHeight: 1.5 }}>{g.tasks.map((t) => <li key={t.id}>{t.label}</li>)}</ul></div>)}</div>
    </section>
  );
}

export default function Profile() {
  const SU = useSUData(), me = SU.current();
  const [f, setF] = useState({ prenom: me.prenom, nom: me.nom, tel: me.tel || "", org: me.org || "" });
  const [old, setOld] = useState(""), [pw, setPw] = useState(""), [pw2, setPw2] = useState(""), [err, setErr] = useState("");
  const ent = me.role === "entreprise" || me.role === "universite";
  const noPw = me.hasPassword === false; // compte créé avec Google, sans mot de passe local
  const gmail = me.mail && me.mail.provider === "gmail" && me.mail.connected;
  async function save() {
    const r = SU.updateUser(me.id, { prenom: f.prenom.trim(), nom: f.nom.trim(), tel: f.tel, ...(ent && !me.member ? { org: f.org.trim() } : {}) });
    r.ok ? toast("Profil enregistré") : toast(r.err, "err"); refresh();
  }
  async function changePw() {
    setErr("");
    if (!pwValid(pw)) return setErr("8 caractères minimum, avec une lettre et un chiffre.");
    if (pw !== pw2) return setErr("Les mots de passe ne correspondent pas.");
    const r = await SU.changePassword(old, pw);
    if (!r.ok) return setErr(r.err);
    setOld(""); setPw(""); setPw2(""); toast(noPw ? "Mot de passe défini" : "Mot de passe modifié"); refresh();
  }
  return (
    <div className="view">
      <div className="ph"><div><h1>Profil</h1><p className="lead">{me.email}{me.matricule ? <> · matricule STEP-Up <b className="mono">{me.matricule}</b></> : me.role === "etudiant" && me.inscription && me.inscription !== "validee" ? <> · matricule STEP-Up attribué à la validation de votre inscription</> : null}</p></div></div>
      <PhotoCarte />
      <div className="two">
        <section className="card"><div className="card-h"><h2>Informations</h2></div>
          <div className="auth-form">
            {ent && !me.member && <Field label="Organisation" id="pOrg"><input className="input" id="pOrg" value={f.org} onChange={(e) => setF({ ...f, org: e.target.value })} /></Field>}
            <div className="g2"><Field label="Prénom" id="pPre"><input className="input" id="pPre" value={f.prenom} onChange={(e) => setF({ ...f, prenom: e.target.value })} /></Field>
              <Field label="Nom" id="pNom"><input className="input" id="pNom" value={f.nom} onChange={(e) => setF({ ...f, nom: e.target.value })} /></Field></div>
            <PhoneInput id="pTel" value={f.tel} onChange={(v) => setF({ ...f, tel: v })} country={me.pays || "CD"} />
            <div><Button onClick={save}>Enregistrer</Button></div>
          </div>
        </section>
        <section className="card"><div className="card-h"><h2>{noPw ? "Définir un mot de passe" : "Mot de passe"}</h2></div>
          <div className="auth-form">
            {noPw ? <p className="hint">Compte Google : définissez un mot de passe pour pouvoir aussi vous connecter par e-mail.</p>
              : <Field label="Mot de passe actuel" id="pOld"><input className="input" id="pOld" type="password" autoComplete="current-password" value={old} onChange={(e) => setOld(e.target.value)} /></Field>}
            <PasswordPair value={pw} confirm={pw2} onChange={setPw} onConfirm={setPw2} idp="pNew" labels={["Nouveau mot de passe", "Confirmer"]} />
            {err && <div className="alert err" role="alert">{err}</div>}
            <div><Button variant="ghost" onClick={changePw} busyLabel="Enregistrement…">{noPw ? "Définir un mot de passe" : "Changer le mot de passe"}</Button></div>
          </div>
        </section>
      </div>
      {me.member && <MyTasks SU={SU} me={me} />}
      {me.role === "entreprise" && can("ent.aca.dispo") && <CompanyAvailability />}
      <section className="card sect"><div className="card-h"><h2>Notifications</h2></div>
        <p className="muted" style={{ margin: "0 0 12px" }}>Chaque action qui vous concerne (messages, candidatures, rendez-vous, stages, cotations, actualités) vous est notifiée sur cet appareil et dans la cloche.</p>
        <PushStatus />
      </section>
      <section className="card sect"><div className="card-h"><h2>Envoi des e-mails</h2></div>
        <div className="mail-opts">
          <div className={`mail-opt${gmail ? " on" : ""}`}><b>Gmail</b><span>{gmail ? "Connecté" : "Envoyer depuis votre boîte Gmail"}</span>
            {gmail ? <Button variant="quiet" size="sm" onClick={() => { SU.Mail.disconnect(); refresh(); }}>Déconnecter</Button>
              : <Button variant="ghost" size="sm" busyLabel="Connexion…" onClick={async () => { await SU.Mail.connect("gmail"); toast("Gmail connecté"); refresh(); }}>Connecter Gmail</Button>}</div>
          <div className={`mail-opt${gmail ? "" : " on"}`}><b>Relais STEP-Up</b><span>{gmail ? "Disponible" : "Utilisé par défaut · réponses vers votre adresse"}</span></div>
        </div>
      </section>
      <Bloques />
      <DeleteAccount SU={SU} me={me} noPw={noPw} />
    </div>
  );
}
