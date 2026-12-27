import React, { useState } from "react";
import { Button, Field } from "./ui.jsx";

/** Suppression du compte : immédiate pour un étudiant, simple demande pour une organisation ou un membre d’équipe. */
export default function DeleteAccount({ SU, me, noPw }) {
  const [open, setOpen] = useState(false), [v, setV] = useState(""), [err, setErr] = useState(""), [sent, setSent] = useState("");
  const student = me.role === "etudiant";
  async function go() {
    setErr("");
    if (!v.trim()) return setErr(noPw ? "Saisissez exactement l’adresse e-mail de votre compte." : "Saisissez votre mot de passe.");
    const r = await window.SUApi.send("POST", "/auth/account/delete/", noPw ? { confirm: v } : { password: v });
    if (!r.ok) return setErr(r.network ? "Serveur STEP-Up injoignable." : r.err);
    if (!r.data.deleted) return setSent(r.data.detail);
    // Ce navigateur gardait une copie du profil, du CV et des fichiers : elle part aussi.
    const lang = localStorage.getItem("stepup.lang");
    SU.save = () => {};
    [localStorage, sessionStorage].forEach((s) => Object.keys(s).filter((k) => k.startsWith("stepup.")).forEach((k) => s.removeItem(k)));
    if (lang) localStorage.setItem("stepup.lang", lang);
    try { indexedDB.deleteDatabase("stepup.files"); } catch (_) {}
    location.replace("/app.html?supprime=1#/connexion");
  }
  return (
    <section className="card sect"><div className="card-h"><h2>Supprimer mon compte</h2></div>
      {sent ? <div className="alert info" role="status"><span>{sent}</span></div> : !open ? <>
        <p className="muted" style={{ margin: "0 0 12px" }}>{student ? "Votre compte et vos informations personnelles sont effacés tout de suite." : "Votre demande est transmise à l’administration de STEP-Up, car d’autres personnes dépendent de ce compte."} <a className="lnk" href="/suppression-compte.html" target="_blank" rel="noreferrer">Ce qui est effacé et ce qui est gardé</a></p>
        <Button variant="danger" onClick={() => setOpen(true)}>{student ? "Supprimer mon compte" : "Demander la suppression"}</Button>
      </> : <form className="auth-form" onSubmit={(e) => e.preventDefault()} noValidate>
        {student && <div className="alert err"><span>C’est définitif : le compte ne pourra pas être récupéré.</span></div>}
        <Field label={noPw ? "Confirmez avec votre adresse e-mail" : "Confirmez avec votre mot de passe"} id="dPw"><input className="input" id="dPw" type={noPw ? "email" : "password"} autoComplete={noPw ? "off" : "current-password"} value={v} onChange={(e) => setV(e.target.value)} autoFocus /></Field>
        {err && <div className="alert err" role="alert">{err}</div>}
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}><Button type="submit" variant="danger" onClick={go} busyLabel="Suppression…">{student ? "Oui, supprimer définitivement" : "Envoyer la demande"}</Button>
          <Button variant="quiet" onClick={() => { setOpen(false); setV(""); setErr(""); }}>Annuler</Button></div>
      </form>}
    </section>
  );
}
