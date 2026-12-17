import React, { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { Button, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { confirmBox, menu, toast } from "../components/feedback.jsx";
import { LOC, DAY, day, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { AuditoireSection } from "./Auditoire.jsx";
import ActivityFeed from "../components/ActivityFeed.jsx";

/* Actualités (publication réservée à la Coordination) et e-Valve (avis PDF/JPEG) — ex-js/news.js. */
const size = (b) => (b >= 1048576 ? (b / 1048576).toFixed(1).replace(".", ",") + " Mo" : Math.max(1, Math.round(b / 1024)) + " Ko");
const readTime = (t) => Math.max(1, Math.round(String(t).split(/\s+/).length / 200));

const urls = new Map(); // id de fichier → URL objet (couvertures, miniatures), gardées pour la session
function useBlobUrl(key, getter) {
  const [u, setU] = useState(() => (key ? urls.get(key) || null : null));
  useEffect(() => {
    if (!key) { setU(null); return; }
    if (urls.has(key)) { setU(urls.get(key)); return; }
    let alive = true;
    Promise.resolve(getter()).then((b) => { if (!b) return; const x = urls.get(key) || URL.createObjectURL(b); urls.set(key, x); if (alive) setU(x); }).catch(() => {});
    return () => { alive = false; };
  }, [key]); // eslint-disable-line
  return u;
}
function Art({ n, src }) {
  const cover = useBlobUrl(n.cover_file_id || null, () => window.SU.News.cover(n.cover_file_id));
  const img = src || cover;
  return <div className={`nw-art cat-${n.category}`}><span className="st"><i /><i /><i /><i /></span>{img && <img alt="" src={img} />}</div>;
}
const go = (nav, id) => nav("/actualites?id=" + id);

/* ═════════════════ ACTUALITÉS ═════════════════ */
export function NewsPage() {
  const SU = useSUData(), N = SU.News, nav = useNavigate();
  const [sp, setSp] = useSearchParams();
  const id = sp.get("id"), cat = sp.get("cat") || "";
  const [query, setQuery] = useState(""), [qIn, setQIn] = useState(""), [edit, setEdit] = useState(null);
  useEffect(() => { const t = setTimeout(() => setQuery(qIn), 160); return () => clearTimeout(t); }, [qIn]);
  if (id) return <Article key={id} id={id} />;
  const canPub = N.canPublish(), me = SU.current();
  const all = N.list({ q: query }), L = cat ? all.filter((n) => n.category === cat) : all;
  const recent = new Date(Date.now() - 14 * DAY).toISOString();
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Actualités STEP-Up</span><h1>Actualités</h1><p>Annonces, opportunités et événements du programme.</p></div>
        {canPub && <div className="ph-a"><Button icon="plus" onClick={() => setEdit({})}>Publier une actualité</Button></div>}</div>
      <Carousel />
      <ActivityFeed lieu="actualites" title="Événements et activités" />
      <div className="nw-bar">
        <div className="chips-f" role="toolbar" aria-label="Filtrer par type d’actualité">
          {[["", "Tous", all.length], ...Object.entries(N.CAT).map(([k, l]) => [k, l, all.filter((n) => n.category === k).length])].map(([k, l, c]) => (
            <button key={k} type="button" aria-pressed={cat === k} onClick={() => setSp(k ? { cat: k } : {}, { replace: true })}>{l}<em>{c}</em></button>
          ))}
        </div>
        <label className="nw-search"><Icon name="search" /><input className="input" type="search" placeholder="Rechercher une actualité" aria-label="Rechercher une actualité" value={qIn} onChange={(e) => setQIn(e.target.value)} /></label>
      </div>
      {L.length ? <div className="nw-grid">{L.map((n, i) => (
        <article key={n.id} className="nw-card" role="link" tabIndex={0} style={{ animationDelay: `${Math.min(i, 8) * 50}ms` }}
          onClick={(e) => { if (!e.target.closest(".mg")) go(nav, n.id); }} onKeyDown={(e) => { if (e.key === "Enter" && e.target === e.currentTarget) go(nav, n.id); }}>
          <div className="flags">{n.status === "brouillon" && <span className="dr">Brouillon</span>}{n.is_featured && <span>À la une</span>}
            {n.status === "publie" && !(n.viewers || []).includes(me.id) && n.published_at > recent && <span className="new">Nouveau</span>}</div>
          {canPub && <div className="mg"><button type="button" className="icon-btn" data-menu aria-label={`Gérer « ${n.title} »`} onClick={(e) => { e.stopPropagation(); manageMenu(e.currentTarget, n, setEdit); }}><Icon name="dots" /></button></div>}
          <Art n={n} />
          <div className="bd"><span className={`nw-tag cat-${n.category}`}>{n.category_label}</span><h3>{n.title}</h3><p>{n.excerpt}</p>
            <div className="ft"><span>{day(n.published_at || n.updated_at)}</span><span className="sp" /><span>{readTime(n.body)} min de lecture</span></div></div>
        </article>
      ))}</div> : <div className="nw-empty">Aucune actualité{cat ? ` dans « ${N.CAT[cat]} »` : ""}{query ? ` pour « ${query} »` : ""}.</div>}
      {edit && <Editor n={edit.id ? edit : null} onClose={() => setEdit(null)} onDone={(n) => { if (!edit.id) go(nav, n.id); }} />}
    </div>
  );
}

function manageMenu(anchor, n, setEdit, after) {
  const SU = window.SU;
  menu(anchor, [
    { label: "Modifier", icon: "pen", run: () => setEdit(n) },
    { label: n.is_featured ? "Retirer de la une" : "Mettre à la une", icon: "pulse", run: () => { const r = SU.News.toggleFeatured(n.id); toast(r.is_featured ? "Actualité mise à la une" : "Actualité retirée de la une"); refresh(); } }, "-",
    { label: "Supprimer", icon: "trash", danger: true, run: async () => { if (await confirmBox("Supprimer cette actualité ?", `« ${n.title} » sera retirée pour tous.`, "Supprimer", true)) { await SU.News.remove(n.id); toast("Actualité supprimée"); refresh(); after && after(); } } },
  ]);
}

/* carrousel : lecture automatique, pause au survol / focus, flèches, pagination, clavier, glisser */
const DUR = 6000;
function Carousel() {
  const SU = useSUData(), F = SU.News.featured(), nav = useNavigate();
  const [cur, setCur] = useState(0), [paused, setPaused] = useState(false), [cycle, setCycle] = useState(0);
  const ref = useRef(null), x0 = useRef(null), timing = useRef({ startedAt: 0, remaining: DUR });
  const n = F.length, idx = n ? cur % n : 0;
  const goTo = (i) => { setCur(((i % n) + n) % n); timing.current.remaining = DUR; setCycle((c) => c + 1); };
  useEffect(() => {
    if (paused || n < 2) return;
    timing.current.startedAt = Date.now();
    const t = setTimeout(() => goTo(idx + 1), timing.current.remaining);
    return () => { clearTimeout(t); timing.current.remaining = Math.max(400, timing.current.remaining - (Date.now() - timing.current.startedAt)); };
  }, [paused, cycle, n]); // eslint-disable-line
  useEffect(() => { const on = () => setPaused(document.hidden || !!(ref.current && ref.current.matches(":hover"))); document.addEventListener("visibilitychange", on); return () => document.removeEventListener("visibilitychange", on); }, []);
  if (!n) return null;
  return (
    <section ref={ref} className={`nw-car${paused ? " paused" : ""}`} tabIndex={0} aria-roledescription="carrousel" aria-label="Actualités à la une" style={{ "--dur": `${DUR}ms` }}
      onMouseEnter={() => setPaused(true)} onMouseLeave={() => { if (!ref.current.contains(document.activeElement)) setPaused(false); }}
      onFocus={() => setPaused(true)} onBlur={(e) => { if (!ref.current.contains(e.relatedTarget) && !ref.current.matches(":hover")) setPaused(false); }}
      onKeyDown={(e) => { if (e.key === "ArrowLeft") { e.preventDefault(); goTo(idx - 1); } if (e.key === "ArrowRight") { e.preventDefault(); goTo(idx + 1); } }}
      onPointerDown={(e) => { if (!e.target.closest("button,a")) x0.current = e.clientX; }}
      onPointerUp={(e) => { if (x0.current !== null && Math.abs(e.clientX - x0.current) > 50) { goTo(idx + (e.clientX < x0.current ? 1 : -1)); x0.current = -1e9; } else x0.current = null; }}
      onClick={(e) => { if (!e.target.closest("button,a") && x0.current !== -1e9) go(nav, F[idx].id); x0.current = null; }}>
      {F.map((x, i) => (
        <article key={x.id} className={`nw-slide${i === idx ? " on" : ""}`} role="group" aria-roledescription="diapositive" aria-label={`${i + 1} sur ${n}`} aria-hidden={i !== idx}>
          <Art n={x} /><div className="shade" />
          <div className="nw-sc"><span className="nw-tag light">{x.category_label}</span><h2>{x.title}</h2><p>{x.excerpt}</p>
            <div><Link className="btn" to={`/actualites?id=${x.id}`} tabIndex={i === idx ? 0 : -1}>Lire l’article</Link><span className="meta">{day(x.published_at)}{x.event && x.event.date ? " · le " + day(x.event.date) : ""}</span></div></div>
        </article>
      ))}
      <div className="nw-ctl">
        <div className="nw-dots" role="tablist" aria-label="Choisir une actualité">
          {F.map((x, k) => <button key={x.id + ":" + (k === idx ? cycle : "")} type="button" role="tab" aria-label={x.title} aria-selected={k === idx} className={k === idx ? "on" : k < idx ? "done" : ""} onClick={() => goTo(k)}><i /></button>)}
        </div>
        <span className="nw-pz">En pause</span><span className="nw-count">{String(idx + 1).padStart(2, "0")} / {String(n).padStart(2, "0")}</span>
        {n > 1 && <><button type="button" className="nw-arr nw-prev" aria-label="Actualité précédente" onClick={() => goTo(idx - 1)}><Icon name="back" /></button>
          <button type="button" className="nw-arr nw-next" aria-label="Actualité suivante" onClick={() => goTo(idx + 1)}><Icon name="back" /></button></>}
      </div>
    </section>
  );
}

function Article({ id }) {
  const SU = useSUData(), nav = useNavigate();
  const [counted, setCounted] = useState(false), [edit, setEdit] = useState(false), once = useRef(null);
  useEffect(() => { if (once.current !== id) { once.current = id; SU.News.get(id, { count: true }); } setCounted(true); }, [id]); // une lecture comptée par ouverture (même sous StrictMode)
  const n = counted ? SU.News.get(id) : null;
  const back = <Link className="nw-back" to="/actualites"><Icon name="back" />Toutes les actualités</Link>;
  if (!counted) return <div className="view">{back}</div>;
  if (!n) return <div className="view">{back}<div className="nw-empty">Cette actualité n’existe plus ou n’est pas encore publiée.</div></div>;
  const canPub = SU.News.canPublish();
  const rel = SU.News.list().filter((x) => x.id !== n.id && x.status === "publie").sort((a, b) => (b.category === n.category) - (a.category === n.category)).slice(0, 3);
  const ev = n.event && n.event.date ? new Date(n.event.date + "T12:00") : null;
  function ics() {
    const d = n.event.date.replace(/-/g, ""), e = new Date(new Date(n.event.date + "T12:00").getTime() + DAY).toISOString().slice(0, 10).replace(/-/g, "");
    const s = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//STEP-Up//Actualites//FR", "BEGIN:VEVENT", `UID:${n.id}@stepup`, `DTSTART;VALUE=DATE:${d}`, `DTEND;VALUE=DATE:${e}`, `SUMMARY:${n.title.replace(/[,;]/g, " ")}`, `LOCATION:${(n.event.lieu || "").replace(/[,;]/g, " ")}`, "END:VEVENT", "END:VCALENDAR"].join("\r\n");
    const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([s], { type: "text/calendar" })); a.download = "evenement-stepup.ics"; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }
  async function share() { const u = location.href; try { await navigator.clipboard.writeText(u); toast("Lien copié"); } catch (_) { toast(u); } }
  async function del() { if (await confirmBox("Supprimer cette actualité ?", `« ${n.title} » sera retirée pour tous.`, "Supprimer", true)) { await SU.News.remove(id); toast("Actualité supprimée"); refresh(); nav("/actualites"); } }
  return (
    <div className="view">
      {back}
      <article className="nw-a"><span className={`nw-tag cat-${n.category}`}>{n.category_label}</span>{n.status === "brouillon" && <> <span className="tag tn-warn">Brouillon</span></>}{n.is_featured && <> <span className="tag tn-info">À la une</span></>}
        <h1>{n.title}</h1>{!n.body.startsWith(n.excerpt) && <p className="lede">{n.excerpt}</p>}
        <div className="meta"><span>Par {n.author}</span><span>{n.published_at ? "Publié le " + day(n.published_at) : "Non publié"}</span>
          {n.published_at && n.updated_at > n.published_at && <span>Mis à jour le {day(n.updated_at)}</span>}<span>{readTime(n.body)} min de lecture</span>
          {canPub && <span>{n.views || 0} lecture{(n.views || 0) > 1 ? "s" : ""}</span>}</div>
        <div className="cover"><Art n={n} /></div>
        {ev && <div className="nw-ev"><div className="d"><b>{ev.getDate()}</b><small>{ev.toLocaleDateString(LOC(), { month: "short" })}</small></div>
          <div className="i"><b>{ev.toLocaleDateString(LOC(), { weekday: "long", day: "numeric", month: "long", year: "numeric" })}</b>{n.event.lieu || "Lieu communiqué prochainement"}</div>
          <Button variant="ghost" size="sm" icon="dl" onClick={ics}>Ajouter à mon agenda</Button></div>}
        <div className="txt">{n.body.split(/\n{2,}|\n/).filter((p) => p.trim()).map((p, i) => <p key={i}>{p}</p>)}</div>
        <div className="nw-acts"><Button variant="quiet" size="sm" icon="ext" onClick={share}>Copier le lien</Button>
          {canPub && <><Button variant="ghost" size="sm" icon="pen" onClick={() => setEdit(true)}>Modifier</Button><Button variant="quiet" size="sm" icon="trash" onClick={del}>Supprimer</Button></>}</div>
      </article>
      {rel.length > 0 && <section className="nw-rel"><h2>À lire aussi</h2><div className="nw-grid">{rel.map((r, i) => (
        <article key={r.id} className="nw-card" role="link" tabIndex={0} style={{ animationDelay: `${i * 60}ms` }} onClick={() => go(nav, r.id)} onKeyDown={(e) => e.key === "Enter" && go(nav, r.id)}>
          <Art n={r} /><div className="bd"><span className={`nw-tag cat-${r.category}`}>{r.category_label}</span><h3>{r.title}</h3><div className="ft"><span>{day(r.published_at)}</span></div></div>
        </article>))}</div></section>}
      {edit && <Editor n={n} onClose={() => setEdit(false)} />}
    </div>
  );
}

function Editor({ n: n0, onClose, onDone }) {
  const SU = window.SU, N = SU.News, n = n0 || {};
  const [f, setF] = useState({ category: n.category || "", title: n.title || "", excerpt: n.excerpt || "", body: n.body || "", date: (n.event && n.event.date) || "", lieu: (n.event && n.event.lieu) || "", featured: !!n.is_featured });
  const [file, setFile] = useState(null), [removeCover, setRemoveCover] = useState(false), [err, setErr] = useState("");
  const [preview, setPreview] = useState(null), fileRef = useRef(null);
  useEffect(() => { if (!file) { setPreview(null); return; } const u = URL.createObjectURL(file); setPreview(u); return () => URL.revokeObjectURL(u); }, [file]);
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === "checkbox" ? e.target.checked : e.target.value });
  async function save(status) {
    const r = await N.save({ id: n.id, title: f.title, category: f.category || undefined, excerpt: f.excerpt, body: f.body, is_featured: f.featured, status, event_date: f.date, event_lieu: f.lieu, remove_cover: removeCover }, file);
    if (!r.ok) { setErr(r.err); return; }
    onClose(); toast(status === "publie" ? "Actualité publiée" : "Brouillon enregistré"); refresh(); onDone && onDone(r.news);
  }
  return (
    <Drawer title={n.id ? "Modifier l’actualité" : "Publier une actualité"} onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button variant="ghost" onClick={() => save("brouillon")} busyLabel="Enregistrement…">Enregistrer en brouillon</Button>
        <Button icon="send" onClick={() => save("publie")} busyLabel="Enregistrement…">{n.status === "publie" ? "Mettre à jour" : "Publier"}</Button></>}>
      <div className="field"><span className="flabel">Type d’actualité <span className="cb-req">*</span></span><div className="nw-cats" role="radiogroup">
        {Object.entries(N.CAT).map(([k, l]) => <label key={k} className={`cat-${k}`}><input type="radio" name="nwC" value={k} checked={f.category === k} onChange={set("category")} />{l}</label>)}</div></div>
      <div className="field"><label htmlFor="eT">Titre <span className="cb-req">*</span></label><input className="input" id="eT" maxLength={120} value={f.title} onChange={set("title")} data-autofocus /></div>
      <div className="field"><label htmlFor="eX">Chapeau <span style={{ color: "var(--smoke)" }}>(résumé des cartes)</span></label><textarea className="input" id="eX" rows={2} maxLength={220} value={f.excerpt} onChange={set("excerpt")} /></div>
      <div className="field"><label htmlFor="eB">Article <span className="cb-req">*</span></label><textarea className="input" id="eB" rows={9} placeholder="Un paragraphe par ligne." value={f.body} onChange={set("body")} /></div>
      {f.category === "evenements" && <div className="grid2"><div className="field"><label htmlFor="eD">Date de l’événement</label><input className="input" type="date" id="eD" value={f.date} onChange={set("date")} /></div>
        <div className="field"><label htmlFor="eL">Lieu</label><input className="input" id="eL" value={f.lieu} onChange={set("lieu")} /></div></div>}
      <div className="field"><label htmlFor="eF">Image de couverture <span style={{ color: "var(--smoke)" }}>(facultative · JPEG, PNG, WebP · 4 Mo)</span></label>
        <div className="nw-cov"><div className="nw-pv"><Art n={{ category: f.category || "officielle", cover_file_id: removeCover || file ? null : n.cover_file_id }} src={preview} /></div>
          <div><input ref={fileRef} type="file" id="eF" accept="image/jpeg,image/png,image/webp" className="input" onChange={(e) => { setFile(e.target.files[0] || null); setRemoveCover(false); }} />
            {(file || (n.cover_file_id && !removeCover)) && <Button variant="quiet" size="sm" onClick={() => { setFile(null); setRemoveCover(true); fileRef.current.value = ""; }}>Retirer l’image</Button>}</div></div></div>
      <label className="switch"><div><b>Mettre à la une</b><small>Affichée dans le carrousel.</small></div><input type="checkbox" className="tg" checked={f.featured} onChange={set("featured")} aria-label="Mettre à la une" /></label>
      <ErrBox msg={err} />
    </Drawer>
  );
}

/* ═════════════════ e-VALVE ═════════════════ */
const Lock = () => <svg className="ico" viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="1" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></svg>;

async function download(n) {
  const r = await window.SU.Valve.file(n.id, { download: true });
  if (!r.ok) return toast(r.err, "err");
  const a = document.createElement("a"); a.href = URL.createObjectURL(r.blob); a.download = r.name; document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 4000);
  toast("Téléchargement de " + r.name); refresh();
}

function Thumb({ n }) {
  const u = useBlobUrl("th:" + n.id, async () => { const r = await window.SU.Valve.file(n.id, { thumb: true }); return r.ok ? r.blob : null; });
  return <img alt="" src={u || undefined} />;
}

export function Valve() {
  const SU = useSUData(), V = SU.Valve, me = SU.current();
  const tabs = V.tabs();
  const [sp, setSp] = useSearchParams();
  const t = sp.get("t") || tabs[0];
  const [kind, setKind] = useState(""), [qIn, setQIn] = useState(""), [query, setQuery] = useState("");
  const [view, setView] = useState(null), [pub, setPub] = useState(false);
  useEffect(() => { const x = setTimeout(() => setQuery(qIn), 200); return () => clearTimeout(x); }, [qIn]);
  if (!me) return null; // session terminée pendant l'affichage (déconnexion, expiration) : le garde redirige
  const uni = me.university_id && SU.Ref.university(me.university_id);
  const allowed = tabs.includes(t);
  const board = allowed && t !== "auditoire"; // Mon auditoire : valve servie par l'API (Auditoire.jsx), avec son propre tableau
  const all = board ? V.list(t, query) : [], L = kind ? all.filter((n) => n.file.kind === kind) : all;
  async function rm(n) { if (await confirmBox("Retirer cet avis ?", `« ${n.title} » et son fichier seront supprimés de la ${V.CAT[t]}.`, "Retirer", true)) { const r = await V.remove(n.id); toast(r.ok ? "Avis retiré" : r.err, r.ok ? "" : "err"); refresh(); } }
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Tableau d’affichage numérique</span><h1>e-Valve</h1><p>Avis officiels PDF ou JPEG, à consulter ou télécharger.</p></div>
        <div className="ph-a">{board && V.canPublish(t) && <Button icon="plus" onClick={() => setPub(true)}>Publier un avis</Button>}</div></div>
      <div className="jtabs" role="tablist">
        {["student", "auditoire", "public"].filter((k) => tabs.includes(k)).map((k) => {
          const LL = V.list(k), nw = LL.filter((x) => x.is_new).length;
          return <button key={k} type="button" role="tab" aria-selected={t === k} onClick={() => setSp({ t: k }, { replace: true })}>{k === "student" ? <Lock /> : k === "auditoire" ? <Icon name="users" /> : <Icon name="globe" />}{V.CAT[k]}{k === "student" && uni ? " · " + (uni.sigle || uni.name) : ""}<em>{nw ? nw + " nouveau" + (nw > 1 ? "x" : "") : LL.length}</em></button>;
        })}
      </div>
      {!allowed ? (
        <div className="vl-deny"><Lock /><h2 style={{ fontWeight: 300 }}>Accès réservé</h2><p className="muted">La Student Valve est réservée aux étudiants de l’établissement. Votre compte ({SU.ROLES[me.role]}) n’y a pas accès.</p><Link className="btn btn-ghost" to="/e-valve?t=public">Ouvrir la Public Valve</Link></div>
      ) : <>
        {t === "auditoire" && <><ActivityFeed lieu="auditoire" title="Activités de votre promotion" /><AuditoireSection key={me.id} /></>}
        {board && <>
        {t === "student"
          ? <div className="vl-scope st"><Lock /><span><b>Réservé aux étudiants de {uni ? uni.name : "votre établissement"}.</b>{V.canPublish("student") ? " Vous publiez au nom de votre établissement." : ""}</span></div>
          : <div className="vl-scope"><Icon name="globe" /><span><b>Avis publics de la Coordination STEP-Up</b>, visibles par tous les utilisateurs connectés.</span></div>}
        <ActivityFeed key={t} lieu={t === "student" ? "universite" : "publique"} title={t === "student" ? "Activités de votre établissement" : "Activités ouvertes à tous"} />
        <div className="nw-bar">
          <div className="chips-f">{[["", "Tous les formats"], ["pdf", "PDF"], ["jpeg", "Images JPEG"]].map(([k, l]) => <button key={k} type="button" aria-pressed={kind === k} onClick={() => setKind(k)}>{l}<em>{k ? all.filter((n) => n.file.kind === k).length : all.length}</em></button>)}</div>
          <label className="nw-search"><Icon name="search" /><input className="input" type="search" value={qIn} onChange={(e) => setQIn(e.target.value)} placeholder="Rechercher un avis" aria-label="Rechercher un avis" /></label>
        </div>
        {L.length ? <div className="vl-board">{L.map((n, i) => (
          <article key={n.id} className={`vl-n${n.pinned ? " pin" : ""}`} style={{ animationDelay: `${Math.min(i, 8) * 50}ms` }}>
            <button type="button" className="vl-th" aria-label={`Aperçu de « ${n.title} »`} onClick={() => setView({ list: L, i })}>
              {n.file.kind === "jpeg" ? <Thumb n={n} /> : <span className="vl-pdf"><i /><i /><i /><i /><i /><i /><i /></span>}
              {n.is_new && <span className="vl-new">Nouveau</span>}<span className={`vl-fmt ${n.file.kind}`}>{n.file.kind === "pdf" ? "PDF" : "JPEG"}</span></button>
            <div className="vl-bd"><h3>{n.title}</h3>{n.description && <p>{n.description}</p>}
              <span className="who">{n.publisher} · {day(n.published_at)} · {size(n.file.size)}{n.can_manage ? ` · ${n.downloads || 0} téléchargement${(n.downloads || 0) > 1 ? "s" : ""}` : ""}</span>
              <div className="acts"><Button variant="ghost" size="sm" icon="eye" onClick={() => setView({ list: L, i })}>Aperçu</Button><Button variant="quiet" size="sm" icon="dl" onClick={() => download(n)}>Télécharger</Button><span className="sp" />
                {n.can_manage && <><button type="button" className="icon-btn" title={n.pinned ? "Désépingler" : "Épingler en tête"} aria-label={n.pinned ? "Désépingler" : "Épingler en tête"} onClick={() => { const r = V.togglePin(n.id); toast(r.pinned ? "Avis épinglé" : "Avis désépinglé"); refresh(); }}><Icon name="pulse" /></button>
                  <button type="button" className="icon-btn" title="Retirer l’avis" aria-label="Retirer l’avis" onClick={() => rm(n)}><Icon name="trash" /></button></>}</div></div>
          </article>
        ))}</div> : <div className="nw-empty">Aucun avis{query ? ` pour « ${query} »` : ""} pour le moment.</div>}
        </>}
      </>}
      {view && <Viewer list={view.list} start={view.i} onClose={() => { setView(null); refresh(); }} />}
      {pub && <PublishDrawer cat={t} onClose={() => setPub(false)} />}
    </div>
  );
}

function Viewer({ list, start, onClose }) {
  const [cur, setCur] = useState(start), [st, setSt] = useState({ loading: true }), [zoom, setZoom] = useState(false);
  const n = list[cur], many = list.length > 1;
  const step = (d) => setCur((c) => (c + d + list.length) % list.length);
  useEffect(() => {
    let alive = true, url = null; setSt({ loading: true }); setZoom(false);
    window.SU.Valve.file(n.id).then((r) => { if (!alive) return; if (!r.ok) { setSt({ err: r.err }); return; } url = URL.createObjectURL(r.blob); setSt({ url, kind: r.kind }); });
    return () => { alive = false; if (url) URL.revokeObjectURL(url); };
  }, [n.id]);
  useEffect(() => { if (!many) return; const k = (e) => { if (e.key === "ArrowRight") step(1); if (e.key === "ArrowLeft") step(-1); }; document.addEventListener("keydown", k); return () => document.removeEventListener("keydown", k); }, [many]); // eslint-disable-line
  return (
    <Modal className="vl-view" onClose={onClose} label={n.title}>
      <div className="vl-vh"><div><b>{n.title}</b><small>{n.publisher} · {day(n.published_at)} · {n.file.name} · {size(n.file.size)}</small></div>
        <Button size="sm" icon="dl" onClick={() => download(n)}>Télécharger</Button><button type="button" className="icon-btn" onClick={onClose} aria-label="Fermer"><Icon name="x" /></button></div>
      <div className="vl-vb">
        {st.loading ? <span className="spin" style={{ borderColor: "rgba(255,255,255,.3)", borderTopColor: "#fff" }} />
          : st.err ? <p style={{ color: "#fff" }}>{st.err}</p>
          : st.kind === "pdf" ? <iframe src={`${st.url}#view=FitH`} title={n.title} />
          : <img src={st.url} alt={n.title} className={zoom ? "z" : ""} onClick={() => setZoom((z) => !z)} />}
        {many && <><button type="button" className="nw-arr nav p" aria-label="Avis précédent" onClick={() => step(-1)}><Icon name="back" /></button>
          <button type="button" className="nw-arr nw-next nav n" aria-label="Avis suivant" onClick={() => step(1)}><Icon name="back" /></button></>}
      </div>
    </Modal>
  );
}

function PublishDrawer({ cat, onClose }) {
  const SU = window.SU, V = SU.Valve, me = SU.current(), uni = me.university_id && SU.Ref.university(me.university_id);
  const [title, setTitle] = useState(""), [desc, setDesc] = useState(""), [pinned, setPinned] = useState(false);
  const [file, setFile] = useState(null), [info, setInfo] = useState(null), [fileErr, setFileErr] = useState(""), [err, setErr] = useState(""), [over, setOver] = useState(false);
  const inRef = useRef(null);
  useEffect(() => () => { if (info && info.url) URL.revokeObjectURL(info.url); }, [info]);
  async function pick(f) {
    setFile(null); setInfo(null); setErr(""); setFileErr("");
    if (!f) return;
    const c = await V.check(f);
    if (!c.ok) { setFileErr(c.err); if (inRef.current) inRef.current.value = ""; return; }
    setFile(f); setInfo({ kind: c.kind, url: URL.createObjectURL(f) });
    setTitle((t) => t.trim() ? t : f.name.replace(/\.[^.]+$/, "").replace(/[-_]+/g, " ").replace(/^\w/, (x) => x.toUpperCase()));
  }
  async function publish() {
    const r = await V.publish({ category: cat, title, description: desc, pinned }, file);
    if (!r.ok) { setErr(r.err); return; }
    onClose(); toast(`Avis publié dans la ${V.CAT[cat]}`); refresh();
  }
  return (
    <Drawer title={`Publier dans la ${V.CAT[cat]}`} onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="send" disabled={!file} onClick={publish} busyLabel="Publication…">Publier l’avis</Button></>}>
      <div className={`vl-scope${cat !== "public" ? " st" : ""}`}><Icon name={cat === "student" ? "shield" : cat === "auditoire" ? "users" : "globe"} /><span>{cat === "auditoire" ? <>Visible <b>uniquement</b> par les membres de votre auditoire, jusqu’à la fin de l’année académique.</> : cat === "student" ? <>Visible <b>uniquement</b> par les étudiants de {uni ? uni.name : "votre établissement"}.</> : <>Visible par <b>tous les utilisateurs connectés</b>.</>}</span></div>
      <div className="field"><label htmlFor="pT">Titre de l’avis <span className="cb-req">*</span></label><input className="input" id="pT" maxLength={120} placeholder="Ex. Calendrier des examens · 1re session" value={title} onChange={(e) => setTitle(e.target.value)} /></div>
      <div className="field"><label htmlFor="pD">Description <span style={{ color: "var(--smoke)" }}>(facultative)</span></label><textarea className="input" id="pD" rows={3} maxLength={400} value={desc} onChange={(e) => setDesc(e.target.value)} /></div>
      <div className="field"><span className="flabel">Fichier <span className="cb-req">*</span></span>
        <label className={`vl-drop${over ? " over" : ""}`} onDragEnter={(e) => { e.preventDefault(); setOver(true); }} onDragOver={(e) => { e.preventDefault(); setOver(true); }} onDragLeave={() => setOver(false)}
          onDrop={(e) => { e.preventDefault(); setOver(false); pick(e.dataTransfer.files[0]); }}>
          <Icon name="dl" /><span>Déposez le fichier ici ou <u>parcourez</u></span><small>.jpeg, .jpg, .pdf · 10 Mo maximum</small>
          <input ref={inRef} type="file" accept=".jpg,.jpeg,.pdf,image/jpeg,application/pdf" aria-label="Choisir le fichier de l’avis" onChange={(e) => pick(e.target.files[0])} /></label>
        <ErrBox msg={fileErr} style={{ marginTop: 10 }} />
        {file && info && <div className="vl-file">{info.kind === "jpeg" ? <img src={info.url} alt="" /> : <span className="fi">PDF</span>}
          <div><b>{file.name}</b>{size(file.size)} · {info.kind === "pdf" ? "Document PDF" : "Image JPEG"} · format vérifié</div>
          <Button variant="quiet" size="sm" icon="eye" onClick={() => window.open(info.url, "_blank", "noopener")}>Aperçu</Button></div>}
      </div>
      <label className="switch"><div><b>Épingler en tête</b><small>Reste affiché en premier.</small></div><input type="checkbox" className="tg" checked={pinned} onChange={(e) => setPinned(e.target.checked)} aria-label="Épingler en tête" /></label>
      <ErrBox msg={err} />
    </Drawer>
  );
}
