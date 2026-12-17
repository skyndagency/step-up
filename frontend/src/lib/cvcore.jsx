import React, { useEffect, useLayoutEffect, useRef } from "react";
import { LOC } from "./format.js";

/* STEP-Up · CV : schéma des sections et rendu des 3 modèles (ex-js/cv-core.js).
   Partagé par l'éditeur (aperçu live), la page publique (cv.html), Cohorte et Candidatures :
   les mêmes données produisent toujours le même CV, photo comprise. Classes CSS : css/cv.css. */
export const LEVELS = ["Langue maternelle", "C2 · Bilingue", "C1 · Avancé", "B2 · Intermédiaire supérieur", "B1 · Intermédiaire", "A2 · Élémentaire", "A1 · Débutant"];
// [champ, libellé, type, options] — le 1er champ sert de titre à l'entrée dans l'éditeur
export const SECTIONS = {
  experience: { title: "Expériences professionnelles et stages", add: "Ajouter une expérience", side: false,
    fields: [["role", "Poste", "text"], ["company", "Entreprise ou organisation", "text"], ["city", "Ville", "text"], ["start", "Début", "month"], ["end", "Fin", "month"], ["current", "Poste actuel", "check"], ["description", "Missions et résultats", "textarea"]] },
  education: { title: "Parcours académique", add: "Ajouter une formation", side: false,
    fields: [["diploma", "Diplôme ou formation", "text"], ["school", "Établissement", "text"], ["city", "Ville", "text"], ["start", "Début", "month"], ["end", "Fin", "month"], ["current", "En cours", "check"], ["description", "Description", "textarea"]] },
  skills: { title: "Compétences", add: "Ajouter une compétence", side: true, fields: [["name", "Compétence", "text"], ["level", "Niveau", "level"]] },
  languages: { title: "Langues", add: "Ajouter une langue", side: true, fields: [["name", "Langue", "text"], ["level", "Niveau", "select", LEVELS]] },
  projects: { title: "Projets et publications", add: "Ajouter un projet", side: false, fields: [["title", "Titre", "text"], ["link", "Lien", "url"], ["date", "Date", "month"], ["description", "Description", "textarea"]] },
  references: { title: "Références", add: "Ajouter une référence", side: false, fields: [["name", "Nom", "text"], ["role", "Fonction", "text"], ["company", "Organisation", "text"], ["contact", "Contact (e-mail ou téléphone)", "text"]] },
};
export const TEMPLATES = { classique: "Classique académique", moderne: "Moderne corporate", minimal: "Minimaliste" };
export const COLORS = ["#533afd", "#0e2a47", "#1f7ae0", "#0f7b4f", "#b4232c", "#7a3fb8", "#b7791f", "#334155"];
export const PHOTO = { ratio: 3 / 4, minW: 300, minH: 400, maxBytes: 5 * 1024 * 1024, types: ["image/jpeg", "image/png", "image/webp"] };

export const uid = () => "i" + Math.random().toString(36).slice(2, 9);
export function fmtMonth(m) {
  if (!m) return ""; const [y, mo] = String(m).split("-");
  if (!mo) return y;
  return new Date(+y, +mo - 1, 1).toLocaleDateString(LOC(), { month: "short", year: "numeric" });
}
function period(i) { const a = fmtMonth(i.start), b = i.current ? "aujourd’hui" : fmtMonth(i.end); return a && b ? `${a} – ${b}` : a || b || ""; }
export function safeUrl(u) {
  u = String(u || "").trim(); if (!u) return "";
  if (!/^[a-z]+:\/\//i.test(u)) u = "https://" + u;
  try { const x = new URL(u); return /^https?:$/.test(x.protocol) ? x.href : ""; } catch (_) { return ""; }
}
const shortUrl = (u) => u.replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, "");

/* ── recadrage : tout en % du cadre 3:4, indépendant de la taille d'affichage ── */
export function cropSize(c) { const f = PHOTO.ratio, r = c.w / c.h; return { wp: 100 * c.zoom * Math.max(1, r / f), hp: 100 * c.zoom * Math.max(1, f / r) }; }
export function clampCrop(c) {
  c.zoom = Math.min(4, Math.max(1, +c.zoom || 1));
  const { wp, hp } = cropSize(c), mx = 50 / wp, my = 50 / hp;
  c.cx = Math.min(1 - mx, Math.max(mx, +c.cx)); c.cy = Math.min(1 - my, Math.max(my, +c.cy));
  if (!isFinite(c.cx)) c.cx = 0.5; if (!isFinite(c.cy)) c.cy = 0.5;
  return c;
}
export function cropStyle(c) {
  const { wp, hp } = cropSize(c);
  return { width: `${wp.toFixed(3)}%`, height: `${hp.toFixed(3)}%`, left: `${(50 - c.cx * wp).toFixed(3)}%`, top: `${(50 - c.cy * hp).toFixed(3)}%` };
}

/* ── icônes (trait 1.5, couleur héritée) ── */
const I = {
  phone: <path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a1 1 0 0 1-1 1A16 16 0 0 1 4 5a1 1 0 0 1 1-1z" />,
  mail: <><rect x="3" y="5" width="18" height="14" rx="1" /><path d="M3 7l9 6 9-6" /></>,
  pin: <><path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z" /><circle cx="12" cy="9.5" r="2.5" /></>,
  in: <><rect x="3" y="3" width="18" height="18" rx="2" /><path d="M8 10v7M8 7v.01M12 17v-4a2 2 0 0 1 4 0v4M12 10v7" /></>,
  gh: <path d="M9 19c-4 1.2-4-2-6-2.5M15 21v-3.5a3 3 0 0 0-.9-2.3c3-.3 6.1-1.5 6.1-6.6a5 5 0 0 0-1.4-3.6 4.7 4.7 0 0 0-.1-3.5s-1.1-.3-3.6 1.4a12.4 12.4 0 0 0-6.4 0C6.2 1.3 5.1 1.6 5.1 1.6a4.7 4.7 0 0 0-.1 3.5 5 5 0 0 0-1.4 3.6c0 5.1 3.1 6.3 6.1 6.6a3 3 0 0 0-.9 2.3V21" />,
  web: <><circle cx="12" cy="12" r="9" /><path d="M3 12h18M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3z" /></>,
  user: <><circle cx="12" cy="8" r="4" /><path d="M4 21c0-4 4-6 8-6s8 2 8 6" /></>,
};
const Ico = ({ n }) => <svg className="cv-i" viewBox="0 0 24 24" aria-hidden="true">{I[n]}</svg>;
const Para = ({ s }) => String(s).split("\n").map((l, i, a) => <React.Fragment key={i}>{l}{i < a.length - 1 && <br />}</React.Fragment>);

/* ── blocs ── */
function Photo({ cv, src, placeholder, onPhoto }) {
  if (!cv.show_passport_photo) return null;
  const frame = cv.photo_frame === "rounded" ? "rounded" : "rect";
  if (!src || !cv.passport_crop_data) {
    return placeholder ? <div className={`cv-photo ${frame} is-empty`} data-photo-slot onClick={onPhoto}><Ico n="user" /><b>Photo passeport</b><small>35 × 45 mm · 3:4</small></div> : null;
  }
  return <div className={`cv-photo ${frame}`} data-photo-slot onClick={onPhoto}><img src={src} alt={`Photo de ${cv.personal.full_name || ""}`} style={cropStyle(cv.passport_crop_data)} /></div>;
}
function contactList(p) {
  const L = [];
  if (p.phone) L.push(<li key="ph"><Ico n="phone" /><span>{p.phone}</span></li>);
  if (p.email) L.push(<li key="em"><Ico n="mail" /><a href={`mailto:${p.email}`}>{p.email}</a></li>);
  const loc = [p.city, p.country].filter(Boolean).join(", ");
  if (loc) L.push(<li key="lo"><Ico n="pin" /><span>{loc}</span></li>);
  [["linkedin", "in"], ["github", "gh"], ["portfolio", "web"]].forEach(([k, i]) => { const u = safeUrl(p[k]); if (u) L.push(<li key={k}><Ico n={i} /><a href={u} target="_blank" rel="noopener">{shortUrl(u)}</a></li>); });
  return L.length ? <ul className="cv-contact">{L}</ul> : null;
}
function Items({ k, items }) {
  if (k === "skills") return <div className="cv-skills">{items.map((i) => <div key={i.id} className="cv-skill cv-entry"><span>{i.name}</span><i className="cv-dots" aria-label={`Niveau ${+i.level || 0} sur 5`}>{[1, 2, 3, 4, 5].map((n) => <b key={n} className={n <= (+i.level || 0) ? "on" : ""} />)}</i></div>)}</div>;
  if (k === "languages") return <div className="cv-langs">{items.map((i) => <div key={i.id} className="cv-lang cv-entry"><b>{i.name}</b><span>{i.level}</span></div>)}</div>;
  if (k === "references") return <div className="cv-refs">{items.map((i) => <div key={i.id} className="cv-ref cv-entry"><b>{i.name}</b><span>{[i.role, i.company].filter(Boolean).join(" · ")}</span><span className="cv-muted">{i.contact}</span></div>)}</div>;
  return items.map((i) => {
    let main, org, when, link = null;
    if (k === "experience") { main = i.role; org = [i.company, i.city].filter(Boolean).join(" · "); when = period(i); }
    else if (k === "education") { main = i.diploma; org = [i.school, i.city].filter(Boolean).join(" · "); when = period(i); }
    else { main = i.title; org = ""; when = fmtMonth(i.date); const u = safeUrl(i.link); if (u) link = <a className="cv-link" href={u} target="_blank" rel="noopener">{shortUrl(u)}</a>; }
    return <div key={i.id} className="cv-entry"><div className="cv-when">{when}</div><div className="cv-what"><b>{main}</b>{org && <span className="cv-org">{org}</span>}{link}{i.description && <p><Para s={i.description} /></p>}</div></div>;
  });
}
function Section({ s }) {
  const meta = SECTIONS[s.key]; if (!meta || !s.visible) return null;
  const items = (s.items || []).filter((i) => i.visible !== false && Object.entries(i).some(([k, v]) => !["id", "visible", "current", "level"].includes(k) && String(v || "").trim()));
  if (!items.length) return null;
  return <section className={`cv-sec cv-sec-${s.key}`}><h2 className="cv-sec-title">{meta.title}</h2><div className="cv-sec-body"><Items k={s.key} items={items} /></div></section>;
}

/** Feuille de CV (A4, 794 px de large). onPhoto : clic sur l'emplacement photo (éditeur). */
export function CVSheet({ cv, photoSrc = null, placeholder = true, onPhoto }) {
  const p = cv.personal || {};
  const tpl = TEMPLATES[cv.template] ? cv.template : "moderne";
  const color = /^#[0-9a-f]{6}$/i.test(cv.color) ? cv.color : "#533afd";
  const photo = <Photo cv={cv} src={photoSrc} placeholder={placeholder} onPhoto={onPhoto} />;
  const summary = p.summary ? <section className="cv-sec cv-summary"><h2 className="cv-sec-title">Profil</h2><div className="cv-sec-body"><p><Para s={p.summary} /></p></div></section> : null;
  const ident = <><h1 className="cv-name">{p.full_name || "Votre nom"}</h1>{p.title && <div className="cv-title">{p.title}</div>}</>;
  const secs = cv.sections || [], contact = contactList(p);
  let body;
  if (tpl === "moderne") {
    body = <>
      <aside className="cv-side">{photo}{cv.badge && <div className="cv-badge"><span>{cv.badge.label}</span><b>{cv.badge.matricule}</b><small>STEP-Up Program</small></div>}{contact && <section className="cv-sec"><h2 className="cv-sec-title">Contact</h2><div className="cv-sec-body">{contact}</div></section>}
        {secs.filter((s) => SECTIONS[s.key] && SECTIONS[s.key].side).map((s) => <Section key={s.key} s={s} />)}</aside>
      <div className="cv-main"><header className="cv-head"><div className="cv-id">{ident}</div></header>{summary}
        {secs.filter((s) => SECTIONS[s.key] && !SECTIONS[s.key].side).map((s) => <Section key={s.key} s={s} />)}</div>
    </>;
  } else {
    body = <>
      <header className="cv-head">{tpl === "minimal" && photo}<div className="cv-id">{ident}{cv.badge && <div className="cv-badge in"><span>{cv.badge.label}</span><b>{cv.badge.matricule}</b></div>}{contact}</div>{tpl === "classique" && photo}</header>
      {summary}{secs.map((s) => <Section key={s.key} s={s} />)}
    </>;
  }
  return <article className={`cv-sheet t-${tpl}`} style={{ "--cv-accent": color }}>{body}</article>;
}

/** CV réduit à la largeur de son conteneur (.cvbox > .cvfit > .cvscale). */
export function CVFit({ cv }) {
  const box = useRef(null), sc = useRef(null);
  const fit = () => { const b = box.current, s = sc.current; if (!b || !s || !b.offsetWidth) return; const k = b.clientWidth / 794; s.style.transform = `scale(${k})`; b.style.height = s.firstElementChild.offsetHeight * k + "px"; };
  useLayoutEffect(fit);
  useEffect(() => { const ro = new ResizeObserver(fit); if (box.current) ro.observe(box.current); return () => ro.disconnect(); }, []);
  return <div className="cvbox"><div className="cvfit" ref={box}><div className="cvscale" ref={sc}><CVSheet cv={cv} photoSrc={window.SU.CV.photoSrc(cv.passport_photo_url)} placeholder={false} /></div></div></div>;
}
