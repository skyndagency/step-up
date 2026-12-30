import React, { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import DeleteAccount from "../components/DeleteAccount.jsx";
import { Button, Field, Icon, LangSelect, LegalLinks, PasswordPair, PhoneInput, VacationPick, pwValid, useLang } from "../components/ui.jsx";
import { HOME, COMPLETE } from "../routes.js";
import { StepUpLogo } from "../components/Logo.jsx";
import { InviteBanner } from "../components/InviteLink.jsx";
import { AddressCascade, AssistedInput, CountryCitySelect, IncrementalSelect, UniversityAutocomplete } from "../components/combo.jsx";

/* Connexion Google : Google Identity Services, Client ID fourni par l'API (/api/auth/config/). */
const GSI_LOCALE = { fr: "fr", en: "en", ar: "ar", zh: "zh_CN" };
function GoogleButton({ onCredential, sep }) {
  const ref = useRef(null);
  const [state, setState] = useState("loading"); // loading | ready | off
  const lang = useLang();
  const cb = useRef(onCredential); cb.current = onCredential;
  useEffect(() => {
    let alive = true;
    (async () => {
      const cfg = window.SUApi && (await window.SUApi.config());
      if (!alive) return;
      if (!cfg || !cfg.google_client_id) { setState("off"); return; }
      await new Promise((res, rej) => {
        if (window.google && window.google.accounts) return res();
        const s = document.createElement("script"); s.src = "https://accounts.google.com/gsi/client"; s.async = true; s.onload = res; s.onerror = rej; document.head.appendChild(s);
      }).catch(() => setState("off"));
      if (!alive || !window.google) return;
      window.google.accounts.id.initialize({ client_id: cfg.google_client_id, callback: (r) => cb.current(r.credential), ux_mode: "popup" });
      setState("ready");
    })();
    return () => { alive = false; };
  }, []);
  // Le bouton officiel est dessiné par Google dans la langue choisie ; on le redessine quand elle change.
  useEffect(() => {
    if (state !== "ready" || !ref.current || !window.google) return;
    ref.current.innerHTML = "";
    window.google.accounts.id.renderButton(ref.current, { theme: "outline", size: "large", text: "continue_with", shape: "rectangular", width: Math.min(320, Math.max(200, Math.floor(ref.current.closest(".g-wrap").clientWidth) || 320)), locale: GSI_LOCALE[lang] || "fr" });
  }, [state, lang]);
  // Connexion Google non configurée (pas de GOOGLE_CLIENT_ID) : ni bouton ni séparateur.
  if (state === "off") return null;
  return (
    <>
    <div className="g-wrap">
      <div ref={ref} hidden={state !== "ready"} data-i18n-skip="" />
      {state !== "ready" && (
        <button type="button" className="btn btn-ghost btn-block g-btn" disabled>
          <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path fill="#4285F4" d="M23 12.3c0-.8-.1-1.6-.2-2.3H12v4.4h6.2a5.3 5.3 0 0 1-2.3 3.5v2.9h3.7c2.2-2 3.4-5 3.4-8.5z"/><path fill="#34A853" d="M12 24c3.1 0 5.7-1 7.6-2.8l-3.7-2.9c-1 .7-2.3 1.1-3.9 1.1-3 0-5.5-2-6.4-4.7H1.8v3A11.5 11.5 0 0 0 12 24z"/><path fill="#FBBC05" d="M5.6 14.7a6.9 6.9 0 0 1 0-4.4v-3H1.8a11.5 11.5 0 0 0 0 10.4z"/><path fill="#EA4335" d="M12 4.6c1.7 0 3.2.6 4.4 1.7l3.3-3.3A11.5 11.5 0 0 0 1.8 7.3l3.8 3c.9-2.7 3.4-4.7 6.4-4.7z"/></svg>
          Chargement…
        </button>
      )}
    </div>
    <div className="or"><span>{sep}</span></div>
    </>
  );
}

const PILLARS = ["Mentorat", "Stages", "Mi-temps", "Training", "Projets"];
/** Pages d'accès (connexion, inscription, invitation) : panneau de marque indigo avec le logo animé, formulaire à droite. */
export function Frame({ title, sub, children, className = "" }) {
  useEffect(() => { document.title = title + " · STEP-Up"; }, [title]);
  return (
    <div className="auth auth-split">
      <aside className="auth-hero">
        <a href="index.html" className="auth-logo" aria-label="STEP-Up, retour au site"><StepUpLogo size={30} tones={["#b9b9f9", "#d6d9fc", "#ffffff", "#F7C918"]} />STEP-UP</a>
        <div className="auth-mark">
          <StepUpLogo size={104} animated tones={["#b9b9f9", "#d6d9fc", "#ffffff", "#F7C918"]} />
          <h2>De l’amphi à l’emploi.</h2>
          <p>STEP-Up Program accompagne les étudiants vers leur premier emploi, avec les entreprises et les établissements partenaires.</p>
        </div>
        <ul className="auth-pillars" aria-label="Les cinq piliers du programme">{PILLARS.map((p, i) => <li key={p} style={{ animationDelay: `${0.8 + i * 0.08}s` }}>{p}</li>)}</ul>
      </aside>
      <main className="auth-main">
        <div className={`auth-card ${className}`.trim()}>
          <h1>{title}</h1>{sub && <p className="auth-sub">{sub}</p>}
          {children}
        </div>
      </main>
      <LangSelect className="lang-fab" />
    </div>
  );
}

export function Login() {
  const SU = window.SU, nav = useNavigate();
  const [email, setEmail] = useState(""), [pw, setPw] = useState(""), [rem, setRem] = useState(true), [err, setErr] = useState("");
  const [show, setShow] = useState(false);
  const go = (u) => nav(HOME(u), { replace: true });
  async function submit(e) {
    e && e.preventDefault();
    setErr("");
    if (!SU.validEmail(email.trim()) || !pw) { setErr("Saisissez votre e-mail et votre mot de passe."); return; }
    const r = await SU.login(email.trim(), pw, rem);
    if (!r.ok) { setErr(r.err); return; }
    go(r.user);
  }
  async function google(credential) {
    setErr("");
    const r = await SU.loginGoogle(credential, rem);
    if (!r.ok) setErr(r.err); else if (r.pending) setErr("Votre compte entreprise est en attente de validation par le Super administrateur STEP-Up."); else go(r.user);
  }
  // Comptes de démonstration : développement uniquement, jamais affichés sur le site en ligne.
  const demo = import.meta.env.DEV ? SU.DEMO_ACCOUNTS.map((e) => SU.byEmail(e)).filter(Boolean) : [];
  return (
    <Frame title="Connexion">
      <GoogleButton onCredential={google} sep="ou avec votre e-mail" />
      <form onSubmit={(e) => e.preventDefault()} noValidate className="auth-form">
        <Field label="E-mail" id="lEmail"><input className="input" id="lEmail" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} autoFocus /></Field>
        <Field label="Mot de passe" id="lPw">
          <div className="pw-wrap"><input className="input" id="lPw" type={show ? "text" : "password"} autoComplete="current-password" value={pw} onChange={(e) => setPw(e.target.value)} />
            <button type="button" className="icon-btn" onClick={() => setShow((s) => !s)} aria-label={show ? "Masquer le mot de passe" : "Afficher le mot de passe"}><Icon name="eye" /></button></div>
        </Field>
        <div className="auth-row"><label className="check"><input type="checkbox" checked={rem} onChange={(e) => setRem(e.target.checked)} />Rester connecté</label><Link to="/mot-de-passe" className="lnk">Mot de passe oublié ?</Link></div>
        {location.search === "?supprime=1" && !err && <div className="alert info" role="status"><span>Votre compte est supprimé.</span></div>}
        {err && <div className="alert err" role="alert">{err}</div>}
        <Button type="submit" className="btn-block" onClick={submit} busyLabel="Connexion…">Se connecter</Button>
      </form>
      <p className="auth-alt">Pas encore de compte ? <Link to="/inscription" className="lnk">Créer un compte</Link></p>
      {demo.length > 0 && (
        <details className="demo"><summary>Comptes de démonstration</summary>
          <div className="demo-list">{demo.map((u) => <button type="button" key={u.email} className="chip" onClick={() => { setEmail(u.email); setPw(SU.DEMO_PASSWORD); }}>{u.fonction || SU.ROLES[u.role]}</button>)}</div>
        </details>
      )}
    </Frame>
  );
}

export function Register() {
  const SU = window.SU, nav = useNavigate();
  const [role, setRole] = useState("etudiant");
  const [f, setF] = useState({ prenom: "", nom: "", postnom: "", email: "", tel: "", org: "", adresse: "", vacation: "" });
  const [pw, setPw] = useState(""), [pw2, setPw2] = useState("");
  const [cgu, setCgu] = useState(false), [err, setErr] = useState(""), [done, setDone] = useState(null);
  const [country, setCountry] = useState("CD"), [place, setPlace] = useState({ country: "CD", city: "Kinshasa", province: "KIN" });
  const ctl = { ccs: useRef(null), uni: useRef(null), lvl: useRef(null), fil: useRef(null) }, adr = useRef(null);
  const set = (k) => (e) => setF({ ...f, [k]: e.target ? e.target.value : e });
  async function submit(e) {
    e && e.preventDefault(); setErr("");
    const adrErr = role === "entreprise" && adr.current ? adr.current.validate() : "";
    const c = Object.fromEntries(Object.entries(ctl).map(([k, r]) => [k, r.current])), loc = c.ccs.get(), u = role === "etudiant" ? c.uni.get() : {};
    const compErr = [c.ccs.validate(), ...(role === "etudiant" ? [c.uni.validate(), c.lvl.validate(), c.fil.validate()] : [])].filter(Boolean);
    if (!f.prenom.trim() || !f.nom.trim() || !SU.validEmail(f.email.trim()) || compErr.length || adrErr || (role === "entreprise" && (!f.org.trim() || f.adresse.trim().length < 8))) { setErr("Complétez les champs signalés."); return; }
    if (role === "etudiant" && !f.vacation) { setErr("Choisissez votre vacation : jour ou soir."); return; }
    if (!pwValid(pw)) { setErr("Mot de passe : 8 caractères minimum, avec une lettre et un chiffre."); return; }
    if (pw !== pw2) { setErr("Les mots de passe ne correspondent pas."); return; }
    if (!cgu) { setErr("Acceptez les conditions d’utilisation."); return; }
    const d = { role, prenom: f.prenom, nom: f.nom, postnom: f.postnom, email: f.email, tel: f.tel, org: f.org, adresse: f.adresse, pays: loc.country, ville: loc.city,
      university_id: u.university_id, university_other: u.other, niveau: role === "etudiant" ? c.lvl.get() : "", filiere: role === "etudiant" ? c.fil.get() : "",
      vacation: role === "etudiant" ? f.vacation : "" };
    const r = await SU.register(d, pw);
    if (!r.ok) { setErr(r.err); return; }
    if (r.pending) { setDone("pending"); return; }
    nav(HOME(r.user), { replace: true });
  }
  async function google(credential) {
    const r = await SU.loginGoogle(credential, true, role);
    if (!r.ok) setErr(r.err); else if (r.pending) setDone("pending"); else nav(r.user.profileIncomplete ? COMPLETE : HOME(r.user), { replace: true });
  }
  if (done) return <Frame title="Compte créé" sub="Votre compte entreprise sera activé après validation. Vous recevrez un e-mail."><Link to="/connexion" className="btn btn-primary btn-block">Retour à la connexion</Link></Frame>;
  return (
    <Frame title="Créer un compte">
      <InviteBanner />
      <div className="role-tabs" role="tablist" aria-label="Type de compte">
        {[["etudiant", "Étudiant"], ["entreprise", "Entreprise"]].map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={role === k} className={role === k ? "on" : ""} onClick={() => setRole(k)}>{l}</button>)}
      </div>
      <GoogleButton onCredential={google} sep="ou remplissez le formulaire" />
      <form onSubmit={(e) => e.preventDefault()} noValidate className="auth-form">
        {role === "entreprise" && <Field label="Raison sociale" id="rOrg"><input className="input" id="rOrg" value={f.org} onChange={set("org")} autoComplete="organization" /></Field>}
        <div className={role === "etudiant" ? "g3" : "g2"}><Field label="Nom" id="rNom"><input className="input" id="rNom" value={f.nom} onChange={set("nom")} autoComplete="family-name" /></Field>
          {role === "etudiant" && <Field label="Postnom" id="rPostnom" optional><input className="input" id="rPostnom" value={f.postnom} onChange={set("postnom")} autoComplete="additional-name" /></Field>}
          <Field label="Prénom" id="rPrenom"><input className="input" id="rPrenom" value={f.prenom} onChange={set("prenom")} autoComplete="given-name" /></Field></div>
        <Field label="E-mail" id="rEmail"><input className="input" id="rEmail" type="email" value={f.email} onChange={set("email")} autoComplete="email" /></Field>
        <PhoneInput id="rTel" value={f.tel} onChange={(v) => setF({ ...f, tel: v })} country={country} optional />
        <CountryCitySelect ref={ctl.ccs} country="CD" city="Kinshasa" required labels={{ country: "Pays", city: "Ville" }} autoFocusCity={false} onChange={(v) => { setCountry(v.country || "CD"); setPlace(v); }} />
        {role === "entreprise" && <AddressCascade ref={adr} label="Adresse du siège" required country={place.country} province={place.province} city={place.city} onChange={(t) => setF((x) => ({ ...x, adresse: t }))} />}
        {role === "etudiant" && <>
          <UniversityAutocomplete ref={ctl.uni} required />
          <IncrementalSelect ref={ctl.lvl} label="Niveau" required requiredMsg="Choisissez votre niveau." items={SU.Ref.levels().map((l) => ({ value: l.id, label: l.label, hint: l.hint, keys: l.keys }))} />
          <AssistedInput ref={ctl.fil} label="Filière" required requiredMsg="Indiquez votre filière." source={() => SU.Ref.fields().map((x) => x.name)} createHint="Nouvelle filière" />
          <VacationPick id="rVac" value={f.vacation} onChange={(v) => setF({ ...f, vacation: v })} />
        </>}
        <PasswordPair value={pw} confirm={pw2} onChange={setPw} onConfirm={setPw2} idp="rPw" />
        <label className="check"><input type="checkbox" checked={cgu} onChange={(e) => setCgu(e.target.checked)} />J’accepte les conditions d’utilisation.</label><LegalLinks />
        {err && <div className="alert err" role="alert">{err}</div>}
        <Button type="submit" className="btn-block" onClick={submit} busyLabel="Création…">Créer mon compte</Button>
      </form>
      <p className="auth-alt">Déjà inscrit ? <Link to="/connexion" className="lnk">Se connecter</Link></p>
    </Frame>
  );
}

/* Fin d'inscription après « Continuer avec Google » : l'utilisateur est connecté, mais doit fournir les mêmes
   données que dans le formulaire d'inscription (sans e-mail ni mot de passe) avant d'accéder à son espace. */
export function CompleteProfile() {
  const SU = window.SU, nav = useNavigate(), me = SU.current();
  const [f, setF] = useState({ prenom: me.prenom || "", nom: me.nom || "", postnom: me.postnom || "", tel: me.tel || "", org: me.org || "", adresse: me.adresse || "", vacation: me.vacation || "" });
  const [cgu, setCgu] = useState(false), [err, setErr] = useState("");
  const [country, setCountry] = useState(me.pays || "CD"), [place, setPlace] = useState({ country: me.pays || "CD", city: me.ville || "Kinshasa", province: null });
  const ctl = { ccs: useRef(null), uni: useRef(null), lvl: useRef(null), fil: useRef(null) }, adr = useRef(null);
  const student = me.role === "etudiant", company = me.role === "entreprise";
  const set = (k) => (e) => setF({ ...f, [k]: e.target ? e.target.value : e });
  async function submit(e) {
    e && e.preventDefault(); setErr("");
    const adrErr = company && adr.current ? adr.current.validate() : "";
    const c = Object.fromEntries(Object.entries(ctl).map(([k, r]) => [k, r.current])), loc = c.ccs.get(), u = student ? c.uni.get() : {};
    const compErr = [c.ccs.validate(), ...(student ? [c.uni.validate(), c.lvl.validate(), c.fil.validate()] : [])].filter(Boolean);
    if (!f.prenom.trim() || !f.nom.trim() || compErr.length || adrErr || (company && (!f.org.trim() || f.adresse.trim().length < 8))) { setErr("Complétez les champs signalés."); return; }
    if (student && !f.vacation) { setErr("Choisissez votre vacation : jour ou soir."); return; }
    if (!cgu) { setErr("Acceptez les conditions d’utilisation."); return; }
    const r = await SU.completeProfile({ prenom: f.prenom, nom: f.nom, postnom: f.postnom, tel: f.tel, org: f.org, adresse: f.adresse, pays: loc.country, ville: loc.city,
      university_id: u.university_id, university_other: u.other, niveau: student ? c.lvl.get() : "", filiere: student ? c.fil.get() : "", vacation: student ? f.vacation : "", cgu });
    if (!r.ok) { setErr(r.err); return; }
    nav(HOME(r.user), { replace: true });
  }
  const logout = () => { SU.logout(); nav("/connexion", { replace: true }); };
  return (
    <Frame title="Complétez votre inscription" sub="Ces informations sont obligatoires, comme pour une inscription classique. Aucun mot de passe : vous vous connectez avec Google.">
      <div className="g-done"><Icon name="check" /><span>Connecté avec Google · <b>{me.email}</b> · {SU.ROLES[me.role]}</span></div>
      <form onSubmit={(e) => e.preventDefault()} noValidate className="auth-form">
        {company && <Field label="Raison sociale" id="cOrg"><input className="input" id="cOrg" value={f.org} onChange={set("org")} autoComplete="organization" /></Field>}
        <div className={me.role === "etudiant" ? "g3" : "g2"}><Field label="Nom" id="cNom"><input className="input" id="cNom" value={f.nom} onChange={set("nom")} autoComplete="family-name" /></Field>
          {me.role === "etudiant" && <Field label="Postnom" id="cPostnom" optional><input className="input" id="cPostnom" value={f.postnom} onChange={set("postnom")} autoComplete="additional-name" /></Field>}
          <Field label="Prénom" id="cPrenom"><input className="input" id="cPrenom" value={f.prenom} onChange={set("prenom")} autoComplete="given-name" /></Field></div>
        <PhoneInput id="cTel" value={f.tel} onChange={(v) => setF({ ...f, tel: v })} country={country} optional />
        <CountryCitySelect ref={ctl.ccs} country={me.pays || "CD"} city={me.ville || "Kinshasa"} required labels={{ country: "Pays", city: "Ville" }} autoFocusCity={false} onChange={(v) => { setCountry(v.country || "CD"); setPlace(v); }} />
        {company && <AddressCascade ref={adr} label="Adresse du siège" required current={me.adresse} country={place.country} province={place.province} city={place.city} onChange={(t) => setF((x) => ({ ...x, adresse: t }))} />}
        {student && <>
          <UniversityAutocomplete ref={ctl.uni} required />
          <IncrementalSelect ref={ctl.lvl} label="Niveau" required requiredMsg="Choisissez votre niveau." items={SU.Ref.levels().map((l) => ({ value: l.id, label: l.label, hint: l.hint, keys: l.keys }))} />
          <AssistedInput ref={ctl.fil} label="Filière" required requiredMsg="Indiquez votre filière." source={() => SU.Ref.fields().map((x) => x.name)} createHint="Nouvelle filière" />
          <VacationPick id="cVac" value={f.vacation} onChange={(v) => setF({ ...f, vacation: v })} />
        </>}
        <label className="check"><input type="checkbox" checked={cgu} onChange={(e) => setCgu(e.target.checked)} />J’accepte les conditions d’utilisation.</label><LegalLinks />
        {err && <div className="alert err" role="alert">{err}</div>}
        <Button type="submit" className="btn-block" onClick={submit} busyLabel="Enregistrement…">Terminer mon inscription</Button>
      </form>
      <p className="auth-alt"><button type="button" className="lnk" onClick={logout}>Se déconnecter</button></p>
      <DeleteAccount SU={SU} me={me} noPw={me.hasPassword === false} />
    </Frame>
  );
}

export function Forgot() {
  const [email, setEmail] = useState(""), [sent, setSent] = useState(false), [err, setErr] = useState("");
  async function submit() {
    setErr("");
    if (!window.SU.validEmail(email.trim())) { setErr("Saisissez une adresse e-mail valide."); return; }
    const r = await window.SUApi.password("forgot", { email: email.trim() });
    if (r.ok) setSent(true); else setErr(r.err);
  }
  return (
    <Frame title="Mot de passe oublié" sub={sent ? null : "Recevez un lien de réinitialisation."}>
      {sent ? <>
        <div className="alert info" role="status"><span>Si un compte existe pour cette adresse, un lien vient d’être envoyé.</span></div>
        <p className="muted">Le lien est valable 1 heure. S’il n’arrive pas, regardez dans les courriers indésirables.</p>
      </> : <form className="auth-form" onSubmit={(e) => e.preventDefault()} noValidate>
        <Field label="E-mail" id="fEmail"><input className="input" id="fEmail" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} autoFocus /></Field>
        {err && <div className="alert err" role="alert">{err}</div>}
        <Button type="submit" className="btn-block" busyLabel="Envoi…" onClick={submit}>Envoyer le lien</Button>
      </form>}
      <p className="auth-alt"><Link to="/connexion" className="lnk">Retour à la connexion</Link></p>
    </Frame>
  );
}

/** Page ouverte par le lien reçu par e-mail : #/nouveau-mot-de-passe?u=…&t=… */
export function ResetPassword() {
  const SU = window.SU, [qs] = useSearchParams(), uid = qs.get("u") || "", token = qs.get("t") || "";
  const [info, setInfo] = useState(null), [essai, setEssai] = useState(0), [pw, setPw] = useState(""), [pw2, setPw2] = useState(""), [err, setErr] = useState(""), [perdu, setPerdu] = useState(false), [done, setDone] = useState(false);
  useEffect(() => {
    let alive = true;
    setInfo(null); setPerdu(false);
    window.SUApi.password("reset", { uid, token }).then((r) => { if (alive) setInfo(r); });
    return () => { alive = false; };
  }, [uid, token, essai]);
  async function submit() {
    setErr("");
    if (!pwValid(pw)) return setErr("Choisissez un mot de passe conforme.");
    if (pw !== pw2) return setErr("Les deux mots de passe ne correspondent pas.");
    const r = await window.SUApi.password("reset", { uid, token, password: pw, password_confirm: pw2 });
    if (!r.ok) { setPerdu(!!r.lien); return setErr(r.err); }
    const me = SU.current();
    if (me && me.email.toLowerCase() === info.data.email.toLowerCase()) await SU.logout(); // sa session vient d’être fermée par le serveur
    setDone(true);
  }
  return (
    <Frame title="Nouveau mot de passe">
      {done ? <>
        <div className="alert info" role="status"><span>Votre mot de passe est changé. Connectez-vous avec le nouveau.</span></div>
        <p className="auth-alt"><Link to="/connexion" className="lnk">Aller à la connexion</Link></p>
      </> : !info ? <p className="muted" role="status">Chargement…</p> : !info.ok ? <>
        <div className="alert err" role="alert">{info.err}</div>
        {info.status === 400 ? <p className="auth-alt"><Link to="/mot-de-passe" className="lnk">Demander un nouveau lien</Link></p>
          : <Button className="btn-block" onClick={() => setEssai((n) => n + 1)}>Réessayer</Button>}
      </> : <form className="auth-form" onSubmit={(e) => e.preventDefault()} noValidate>
        <Field label="E-mail" id="rEmail"><input className="input" id="rEmail" type="email" autoComplete="username" value={info.data.email} readOnly /></Field>
        <PasswordPair value={pw} confirm={pw2} onChange={setPw} onConfirm={setPw2} idp="rPw" />
        <p className="muted">Tous vos appareils seront déconnectés.</p>
        {err && <div className="alert err" role="alert">{err}</div>}
        <Button type="submit" className="btn-block" onClick={submit} busyLabel="Enregistrement…">Changer mon mot de passe</Button>
        {perdu && <p className="auth-alt"><Link to="/mot-de-passe" className="lnk">Demander un nouveau lien</Link></p>}
      </form>}
    </Frame>
  );
}
