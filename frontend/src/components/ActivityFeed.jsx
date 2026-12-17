/* Fiches d'activité diffusées (backend/paiements : diffusion cochée à la création) :
   Actualités, valve publique, valve de l'université et valve d'auditoire.
   Chaque fiche : affiche, date, lieu, prix ou « Gratuit », places restantes, bouton « Participer ». */
import React, { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { Icon } from "./ui.jsx";
import ShareButton from "./Share.jsx";

const api = () => window.SUApi;
const MONTHS = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."];
export const moneyText = (a) => (a.free ? "Gratuit" : new Intl.NumberFormat("fr-FR", { style: "currency", currency: a.currency || "CDF", maximumFractionDigits: 0 }).format(Number(a.price)));

/** Image servie par l'API (jeton de session) : chargée en blob, puis affichée. */
export function ApiImg({ path, alt = "", className = "", fallback = null, onClick }) {
  const [url, setUrl] = useState(null), [fail, setFail] = useState(false);
  useEffect(() => {
    let alive = true, u = null; setFail(false); setUrl(null);
    if (!path || !api()) { setFail(true); return undefined; }
    api().blob(path).then((r) => { if (!alive) return; if (r.ok) { u = URL.createObjectURL(r.blob); setUrl(u); } else setFail(true); });
    return () => { alive = false; if (u) URL.revokeObjectURL(u); };
  }, [path]);
  if (fail) return fallback;
  if (!url) return <span className={`api-img-wait ${className}`} aria-hidden="true" />;
  return <img src={url} alt={alt} className={className} onClick={onClick} loading="lazy" />;
}

/** Bloc date « 14 / mars » ou « À venir ». */
export function DateBlock({ iso }) {
  if (!iso) return <span className="ev-date soon"><b>★</b><small>À venir</small></span>;
  const d = new Date(iso);
  return <span className="ev-date"><b>{d.getDate()}</b><small>{MONTHS[d.getMonth()]}</small><i>{d.toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" })}</i></span>;
}

/** Jauge des places : « 32 inscrits · plus que 8 places ». */
export function Places({ a }) {
  if (a.capacity == null) return <span className="ev-places"><Icon name="users" />{a.participants} inscrit{a.participants > 1 ? "s" : ""}</span>;
  const pct = Math.min(100, Math.round(100 * (a.capacity - (a.remaining ?? 0)) / a.capacity)), low = a.remaining > 0 && a.remaining <= Math.max(5, a.capacity / 5);
  return (
    <span className={`ev-places${a.remaining === 0 ? " full" : low ? " low" : ""}`}>
      <span className="ev-gauge"><i style={{ width: `${pct}%` }} /></span>
      {a.remaining === 0 ? "Complet" : low ? `Dernières places : plus que ${a.remaining}` : `${a.remaining} places sur ${a.capacity}`}
    </span>
  );
}

export function ActivityCard({ a, i = 0 }) {
  const mine = a.mine && a.mine.ticket;
  return (
    <article className={`ev-card${a.free ? " free" : ""}`} style={{ animationDelay: `${Math.min(i, 6) * 60}ms` }}>
      <Link to={`/payer/${a.code}`} className="ev-art" aria-label={`Voir « ${a.title} »`}>
        {a.poster ? <ApiImg path={`/paiements/media/${a.code}/affiche/`} alt="" fallback={<span className="ev-gen" />} /> : <span className="ev-gen"><Icon name="ticket" /></span>}
        <DateBlock iso={a.starts_at} />
        <span className={`ev-price${a.free ? " free" : ""}`}>{moneyText(a)}</span>
        {a.photos && a.photos.length > 0 && <span className="ev-ph"><Icon name="image" />{a.photos.length}</span>}
      </Link>
      <div className="ev-bd">
        <h3>{a.title}</h3>
        {a.place && <p className="ev-meta"><Icon name="globe" />{a.place}</p>}
        <Places a={a} />
        <div className="ev-foot"><ShareButton kind="activite" target={a.code} title={a.title} text={[a.place, moneyText(a)].filter(Boolean).join(" · ")} count={a.shares || 0} />{mine ? <Link to={`/payer/${a.code}`} className="btn btn-ghost btn-sm"><Icon name="check" />Inscrit · mon QR code</Link>
          : a.state !== "open" || a.remaining === 0 ? <span className="tag tn-neutral">{a.remaining === 0 ? "Complet" : "Inscriptions fermées"}</span>
          : <Link to={`/payer/${a.code}`} className="btn btn-primary btn-sm">{a.free ? "Réserver ma place" : "Participer"}</Link>}</div>
      </div>
    </article>
  );
}

/** Bandeau des activités d'un lieu de diffusion ; rien s'il n'y en a pas. */
export default function ActivityFeed({ lieu, title = "Activités et événements" }) {
  const [list, setList] = useState(null);
  useEffect(() => {
    let alive = true;
    if (!api()) return undefined;
    api().get(`/paiements/diffusion/?lieu=${lieu}`).then((r) => alive && setList(r.ok ? r.data.activities : []));
    return () => { alive = false; };
  }, [lieu]);
  if (!list || !list.length) return null;
  return (
    <section className="ev-feed" aria-label={title}>
      <div className="ev-feed-h"><span className="ev-dot" /><h2>{title}</h2><span className="muted">{list.length} à venir</span></div>
      <div className="ev-strip">{list.map((a, i) => <ActivityCard key={a.code} a={a} i={i} />)}</div>
    </section>
  );
}
