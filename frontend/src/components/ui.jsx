import { surTelephone } from "../lib/boutons.js";
import React, { useEffect, useMemo, useRef, useState } from "react";
import { ICONS } from "../lib/icons.js";
import { DIAL, LEN, TOP, detect, flag, group } from "../lib/phone.js";

export const Icon = ({ name, className = "ico" }) => (
  <svg className={className} viewBox="0 0 24 24" aria-hidden="true" dangerouslySetInnerHTML={{ __html: ICONS[name] || "" }} />
);

/** Bouton avec retour immédiat : état pressé, chargement (aria-busy), désactivé pendant l'action asynchrone. */
export function Button({ variant = "primary", size, icon, onClick, busyLabel, children, className = "", type = "button", ...rest }) {
  const [busy, setBusy] = useState(false), [fait, setFait] = useState(false);
  const alive = useRef(true);
  useEffect(() => { alive.current = true; return () => { alive.current = false; }; }, []); // StrictMode : monté deux fois
  async function handle(e) {
    if (!onClick || busy) return;
    // Réussi : un message de succès s'est affiché pendant l'action. Le bouton le montre un instant (téléphone).
    let ok = false;
    const note = (ev) => { ok = ev.detail !== "err"; };
    addEventListener("su:toast", note);
    try {
      const r = onClick(e);
      if (!r || typeof r.then !== "function") { ok = false; return; }
      setBusy(true);
      try { await r; } finally { if (alive.current) setBusy(false); }
    } finally {
      removeEventListener("su:toast", note);
      if (ok && alive.current && surTelephone()) { setFait(true); setTimeout(() => alive.current && setFait(false), 1500); }
    }
  }
  const cls = `btn btn-${variant}${size ? " btn-" + size : ""}${fait ? " fait" : ""} ${className}`;
  return (
    <button type={type} className={cls} onClick={handle} disabled={busy || rest.disabled} aria-busy={busy || undefined} {...rest}>
      {busy ? <span className="spin" aria-hidden="true" /> : fait ? <Icon name="check" /> : icon ? <Icon name={icon} /> : null}
      {busy && busyLabel ? busyLabel : children}
    </button>
  );
}

export function Field({ label, id, hint, error, children, optional }) {
  return (
    <div className={`field${error ? " bad" : ""}`}>
      {label && <label htmlFor={id}>{label}{optional && <span className="opt"> · facultatif</span>}</label>}
      {children}
      {error ? <span className="err-msg" role="alert">{error}</span> : hint ? <span className="hint">{hint}</span> : null}
    </div>
  );
}

const RULES = [["8 caractères", (v) => v.length >= 8], ["une lettre", (v) => /[A-Za-z]/.test(v)], ["un chiffre", (v) => /\d/.test(v)]];
/** Mot de passe + confirmation, contrôlés à chaque frappe. */
export function PasswordPair({ value, confirm, onChange, onConfirm, showRules = true, labels = ["Mot de passe", "Confirmer le mot de passe"], idp = "pw" }) {
  const [show, setShow] = useState(false);
  const match = confirm ? confirm === value : null;
  return (
    <>
      <Field label={labels[0]} id={idp}>
        <div className="pw-wrap">
          <input className="input" id={idp} type={show ? "text" : "password"} autoComplete="new-password" value={value} onChange={(e) => onChange(e.target.value)} aria-describedby={idp + "-rules"} />
          <button type="button" className="icon-btn" onClick={() => setShow((s) => !s)} aria-label={show ? "Masquer le mot de passe" : "Afficher le mot de passe"}><Icon name="eye" /></button>
        </div>
        {showRules && <ul className="pw-rules" id={idp + "-rules"} aria-live="polite">{RULES.map(([l, f]) => <li key={l} data-ok={f(value) ? "1" : "0"}><i aria-hidden="true" />{l}</li>)}</ul>}
      </Field>
      <Field label={labels[1]} id={idp + "2"}>
        <input className={`input${match === false ? " is-bad" : match ? " is-good" : ""}`} id={idp + "2"} type={show ? "text" : "password"} autoComplete="new-password" value={confirm} onChange={(e) => onConfirm(e.target.value)} aria-invalid={match === false} aria-describedby={idp + "2-m"} />
        <span id={idp + "2-m"} className={`pw-match ${match === null ? "" : match ? "ok" : "ko"}`} role="status">{match === null ? "" : match ? "Les mots de passe correspondent." : "Les mots de passe ne correspondent pas."}</span>
      </Field>
    </>
  );
}
/** Sous la case « J’accepte les conditions d’utilisation ». */
export const LegalLinks = () => <p className="hint"><a className="lnk" href="/conditions.html" target="_blank" rel="noreferrer">Lire les conditions</a> · <a className="lnk" href="/confidentialite.html" target="_blank" rel="noreferrer">Confidentialité</a></p>;
export const pwValid = (v) => RULES.every(([, f]) => f(v));

/** Téléphone : indicatif pays (auto-sélection, « +33… » collé détecté) + numéro mis en forme et contrôlé.
    La valeur émise reste un numéro international complet (« +243 812 345 678 »). */
export function PhoneInput({ id = "tel", value, onChange, country, label = "Téléphone", optional, required, hint }) {
  const ctry = country || ((window.SU && window.SU.current && window.SU.current()) || {}).pays || "CD";
  const isos = useMemo(() => {
    const name = (iso) => (window.SUData.countries.find((c) => c.iso === iso) || { name: iso }).name;
    return [...TOP, ...Object.keys(DIAL).filter((k) => !TOP.includes(k)).sort((a, b) => name(a).localeCompare(name(b), "fr"))].map((iso) => [iso, name(iso)]);
  }, []);
  const det = detect(value || "");
  const [cc, setCc] = useState(det ? det.iso : DIAL[ctry] ? ctry : "CD");
  useEffect(() => { if (!value && DIAL[ctry]) setCc(ctry); }, [ctry]); // suit le pays du formulaire tant que rien n'est saisi
  const national = det ? det.rest : String(value || "").replace(/\D/g, "");
  const exp = LEN[cc];
  const err = national && exp && !exp.includes(national.length) ? `${exp.join(" ou ")} chiffres attendus après +${DIAL[cc]}` : "";
  function emit(raw, iso = cc) {
    const d = String(raw).trim(), found = d.startsWith("+") ? detect(d) : null;
    let n; if (found) { iso = found.iso; setCc(iso); n = found.rest; } else n = d.replace(/\D/g, "").replace(/^00/, "");
    n = n.replace(/^0+/, "");
    onChange(n ? `+${DIAL[iso]} ${group(iso, n)}` : "");
  }
  return (
    <Field label={required ? <>{label} <span className="cb-req">*</span></> : label} id={id} error={err} optional={optional} hint={hint}>
      <div className={`tel-wrap${err ? " bad" : ""}`}>
        <span className="tel-cc-box"><span className="tel-cc-v" aria-hidden="true">{flag(cc)} +{DIAL[cc]}</span>
          <select className="tel-cc" aria-label="Indicatif du pays" value={cc} onChange={(e) => { setCc(e.target.value); emit(national, e.target.value); }}>
            {isos.map(([iso, n]) => <option key={iso} value={iso}>+{DIAL[iso]} · {n}</option>)}
          </select>
        </span>
        <input className="input" id={id} type="tel" inputMode="tel" autoComplete="tel" placeholder="812 345 678" value={det ? group(det.iso, national) : value || ""} onChange={(e) => emit(e.target.value)} aria-invalid={!!err} />
      </div>
    </Field>
  );
}

export function Kpi({ label, value, tone = "", note, delta, href }) {
  const Tag = href ? "a" : "div";
  return (
    <Tag className={`kpi ${tone}`} href={href}>
      <span className="l">{label}</span><span className="v">{value}</span>
      {(delta || note) && <span className="d">{delta && <b className={delta[0]}>{delta[1]}</b>}{note && <span>{note}</span>}</span>}
    </Tag>
  );
}

export function Seg({ options, value, onChange, label }) {
  return (
    <span className="ind-seg" role="group" aria-label={label}>
      {options.map(([v, l]) => <button key={String(v)} type="button" aria-pressed={v === value} onClick={() => onChange(v)}>{l}</button>)}
    </span>
  );
}

/** Vacation de l'étudiant : jour OU soir (un seul choix). Les auditoires du jour et du soir sont séparés. */
export const VACATIONS = { jour: "Vacation jour", soir: "Vacation soir" };
export function VacationPick({ value, onChange, id = "vac", required = true }) {
  return (
    <div className="field" role="radiogroup" aria-labelledby={id + "L"}>
      <span className="lbl" id={id + "L"}>Vacation {required && <span className="cb-req">*</span>}</span>
      <div className="vac-pick">
        {Object.entries(VACATIONS).map(([k, l]) => <label key={k} className={value === k ? "on" : ""}>
          <input type="radio" name={id} value={k} checked={value === k} onChange={() => onChange(k)} />{l}</label>)}
      </div>
    </div>
  );
}

/* Sélecteur de langue (FR / EN / العربية / 中文). Les libellés restent dans leur propre langue (data-i18n-skip). */
export function useLang() {
  const [lang, setLang] = useState(window.SUi18n ? window.SUi18n.lang : "fr");
  useEffect(() => {
    const on = (e) => setLang(e.detail);
    document.addEventListener("su:lang", on);
    return () => document.removeEventListener("su:lang", on);
  }, []);
  return lang;
}
export function LangSelect({ className = "lang-sel" }) {
  const lang = useLang();
  const langs = (window.SUi18n && window.SUi18n.langs) || [{ code: "fr", label: "Français" }];
  return (
    <select className={className} value={lang} onChange={(e) => window.SUi18n.set(e.target.value)} aria-label="Langue / Language / اللغة / 语言" data-i18n-skip="">
      {langs.map((l) => <option key={l.code} value={l.code} lang={l.code}>{l.label}</option>)}
    </select>
  );
}

export const Empty = ({ children }) => <p className="sec-empty">{children}</p>;

const initials = (u) => (u ? (u.role === "entreprise" && u.org ? u.org.split(/\s+/).slice(0, 2).map((w) => w[0]).join("") : (u.prenom?.[0] || "") + (u.nom?.[0] || "")).toUpperCase() : "?");
/** Pastille d'initiales colorée selon le rôle (css .av / .r-{role}). */
export const Avatar = ({ u, className = "" }) => <span className={`av ${u ? "r-" + u.role : ""} ${className}`.trim()}>{initials(u)}</span>;
