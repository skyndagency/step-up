import React, { useEffect, useState } from "react";
import { Button, Field } from "./ui.jsx";
import { confirmBox, toast } from "./feedback.jsx";

const api = () => window.SUApi;

/** Profil : adresse où la personne reçoit aussi ses notifications (backend/notifications/adresse.py). */
export default function AdresseMail() {
  const [st, setSt] = useState(null), [adresse, setAdresse] = useState(""), [code, setCode] = useState(""), [err, setErr] = useState(""), [change, setChange] = useState(false);
  const poser = (d) => { setSt(d); setAdresse((a) => a || d.en_attente || d.proposee || ""); };
  useEffect(() => { if (api() && api().connected) api().get("/notifications/email/").then((r) => { if (r.ok) poser(r.data); }); }, []);
  if (!st) return null;
  const appel = async (methode, chemin, corps) => {
    setErr("");
    const r = await api().send(methode, `/notifications/email/${chemin}`, corps);
    if (!r.ok) { setErr(r.network ? "Serveur injoignable. Réessayez." : r.err); return null; }
    setSt(r.data); return r.data;
  };
  const relie = () => { setCode(""); setChange(false); toast("Adresse reliée"); };
  const envoyer = async () => {
    setErr("");
    let r = await api().send("POST", "/notifications/email/", { adresse: adresse.trim() });
    if (r.network) { // e-mail lent à partir : la page a cessé d'attendre, le serveur sait si le code est en route
      const e = await api().get("/notifications/email/");
      if (e.ok && e.data.en_attente === adresse.trim().toLowerCase()) r = e;
      else return setErr("Serveur injoignable. Réessayez.");
    }
    if (!r.ok) return setErr(r.err);
    const d = r.data; setSt(d);
    if (d.en_attente) { setCode(""); toast("Code envoyé"); } else relie();
  };
  const valider = async () => { if (await appel("POST", "code/", { code })) relie(); };
  const retirer = async () => {
    if (!(await confirmBox("Ne plus recevoir d’e-mails ?", "Vos notifications restent dans STEP-Up.", "Retirer l’adresse", true))) return;
    if (await appel("DELETE", "", undefined)) { setChange(false); toast("Adresse retirée"); }
  };
  const attente = st.en_attente, form = !attente && (change || !st.adresse);
  return (
    <section className="card sect"><div className="card-h"><h2>Recevoir par e-mail</h2>{st.adresse && <span className="tag ok">Reliée</span>}</div>
      <p className="muted" style={{ margin: "0 0 12px" }}>Vos messages et notifications STEP-Up arrivent aussi dans votre boîte Gmail ou une autre adresse. STEP-Up ne lit jamais vos e-mails.</p>
      {!st.disponible ? <p className="hint">Les e-mails ne sont pas encore activés.</p> : <div className="auth-form">
        {st.adresse && <p style={{ margin: 0, overflowWrap: "anywhere" }}><b style={{ fontWeight: 500 }}>{st.adresse}</b></p>}
        {st.adresse && <label className="check"><input type="checkbox" checked={st.resume} onChange={(e) => appel("PATCH", "", { resume: e.target.checked })} /><span>Recevoir aussi un résumé le soir : offres, actualités, annonces</span></label>}
        {form && <Field label="Adresse e-mail" id="mAdr"><input className="input" id="mAdr" type="email" autoComplete="email" inputMode="email" value={adresse} onChange={(e) => setAdresse(e.target.value)} onKeyDown={(e) => e.key === "Enter" && envoyer()} /></Field>}
        {attente && <>
          <p style={{ margin: 0, overflowWrap: "anywhere" }}>Un code a été envoyé à <b style={{ fontWeight: 500 }}>{attente}</b>. Regardez aussi dans les courriers indésirables.</p>
          <Field label="Code à 6 chiffres" id="mCode"><input className="input mono" id="mCode" inputMode="numeric" autoComplete="one-time-code" maxLength={7} value={code} onChange={(e) => setCode(e.target.value.replace(/[^\d ]/g, ""))} onKeyDown={(e) => e.key === "Enter" && valider()} /></Field>
        </>}
        {err && <div className="alert err" role="alert">{err}</div>}
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
          {attente && <><Button onClick={valider} busyLabel="Vérification…" disabled={code.replace(/ /g, "").length !== 6}>Confirmer</Button>
            <Button variant="quiet" onClick={() => { setErr(""); setChange(true); setSt({ ...st, en_attente: "" }); }}>Changer d’adresse</Button></>}
          {form && <Button onClick={envoyer} busyLabel="Envoi…">Recevoir un code</Button>}
          {form && st.adresse && <Button variant="quiet" onClick={() => { setErr(""); setChange(false); }}>Annuler</Button>}
          {st.adresse && !form && !attente && <><Button variant="ghost" onClick={() => { setAdresse(""); setChange(true); }}>Changer d’adresse</Button><Button variant="quiet" onClick={retirer}>Ne plus recevoir</Button></>}
        </div>
      </div>}
    </section>
  );
}
