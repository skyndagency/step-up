/* Communiqués d'un auditoire : à l'affiche, puis aux archives à la fin de leur durée (API backend/auditoires, docs/auditoires.md).
   Rien ne disparaît avant la clôture de l'année : une archive reste lisible par tous les membres. */
import React, { useEffect, useRef, useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { day, fmt } from "../lib/format.js";

const api = () => window.SUApi;
export const size = (b) => (b >= 1048576 ? (b / 1048576).toFixed(1).replace(".", ",") + " Mo" : Math.max(1, Math.round(b / 1024)) + " Ko");
const SIGNS = { jaime: ["👍", "J’aime"], merci: ["🙏", "Merci"], recu: ["✅", "Bien reçu"] };
const COLORS = { jaune: "Jaune", rose: "Rose", vert: "Vert", bleu: "Bleu", lilas: "Lilas" };
export const CATS = { annonce: ["Annonces", "bell"], horaire: ["Horaires", "clock"], cours: ["Cours", "book"], tp: ["Travaux pratiques", "pen"], examen: ["Examens et interrogations", "check"], frais: ["Frais et cotisations", "card"], vie: ["Vie de la promotion", "users"] };
const DUREES = [[60, "1 heure"], [90, "1 h 30"], [180, "3 heures"], [720, "12 heures"], [1440, "24 heures"], [2880, "2 jours"], [10080, "1 semaine"], [0, "Sans limite"]];
const UNITES = { min: ["minutes", 1], h: ["heures", 60], j: ["jours", 1440] };
const plain = (s) => String(s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();

/** « 1 h 12 », « 2 j 4 h » : temps d'affichage restant. */
function left(ms) {
  const m = Math.max(1, Math.ceil(ms / 6e4)), j = Math.floor(m / 1440), h = Math.floor((m % 1440) / 60), r = m % 60;
  return j ? `${j} j${h ? ` ${h} h` : ""}` : h ? `${h} h${r ? ` ${String(r).padStart(2, "0")}` : ""}` : `${r} min`;
}
/** À l'affiche : ce qui reste à lire, puis les épinglés, puis le reste. Archives : par date. */
function groupes(list, archives) {
  const t0 = new Date(); t0.setHours(0, 0, 0, 0);
  const g = archives ? [["Aujourd’hui", []], ["Cette semaine", []], ["Ce mois-ci", []], ["Plus tôt", []]] : [["À lire", []], ["Épinglés", []], ["Autres communiqués", []]];
  list.forEach((c) => {
    const age = (t0 - new Date(c.archived_at)) / 864e5;
    const i = archives ? (age <= 0 ? 0 : age <= 7 ? 1 : age <= 31 ? 2 : 3) : !c.read && !c.mine ? 0 : c.pinned ? 1 : 2;
    g[i][1].push(c);
  });
  return g.filter((x) => x[1].length);
}

/* ── Une durée d'affichage : propositions, ou une valeur libre ── */
export function DureePick({ value, onChange }) {
  const [libre, setLibre] = useState(false), [n, setN] = useState("4"), [u, setU] = useState("h");
  const set = (nn, uu) => { setN(nn); setU(uu); onChange(Math.round((Number(nn) || 0) * UNITES[uu][1])); };
  return (
    <fieldset className="cq-duree"><legend>Durée d’affichage</legend>
      <div className="chips-f">{DUREES.map(([m, l]) => <button type="button" key={m} aria-pressed={!libre && value === m} onClick={() => { setLibre(false); onChange(m); }}>{l}</button>)}
        <button type="button" aria-pressed={libre} onClick={() => { setLibre(true); set(n, u); }}>Autre durée</button></div>
      {libre && <div className="aud-row"><input className="input" type="number" min="1" inputMode="numeric" value={n} onChange={(e) => set(e.target.value, u)} aria-label="Durée" />
        <select className="input" value={u} onChange={(e) => set(n, e.target.value)} aria-label="Unité">{Object.entries(UNITES).map(([k, [l]]) => <option key={k} value={k}>{l}</option>)}</select></div>}
      <small className="muted">{value ? "Ensuite, il se range tout seul dans les archives. Rien n’est supprimé." : "Il reste à l’affiche jusqu’à ce que vous l’archiviez."}</small>
    </fieldset>
  );
}

/* ── Signes et lecteurs ── */
function Reactions({ c, manager }) {
  const [mine, setMine] = useState(c.reaction), [n, setN] = useState(c.reactions || {}), [who, setWho] = useState(false);
  useEffect(() => { setMine(c.reaction); setN(c.reactions || {}); }, [c]);
  const busy = useRef(false);
  const react = async (k) => {
    if (busy.current) return; busy.current = true;
    const next = mine === k ? "" : k, r = await api().send("POST", `/auditoires/communiques/${c.id}/`, { action: "react", reaction: next });
    busy.current = false;
    if (!r.ok) return toast(r.err, "err");
    setN((x) => ({ ...x, ...(mine ? { [mine]: Math.max(0, x[mine] - 1) } : {}), ...(next ? { [next]: (x[next] || 0) + 1 } : {}) })); setMine(next);
  };
  return (
    <div className="aud-signs">
      {Object.entries(SIGNS).map(([k, [e, l]]) => (c.mine
        ? n[k] > 0 && <span key={k} className="sign"><i aria-hidden="true">{e}</i><span>{l}</span><b>{n[k]}</b></span>
        : <button type="button" key={k} className={`sign${mine === k ? " on" : ""}`} aria-pressed={mine === k} onClick={() => react(k)}><i aria-hidden="true">{e}</i><span>{l}</span>{n[k] > 0 && <b>{n[k]}</b>}</button>))}
      {manager && <button type="button" className="sign who" onClick={() => setWho(true)}><Icon name="eye" /><span>Qui a lu</span><b>{`${c.reads}/${c.audience}`}</b></button>}
      {who && <Readers c={c} onClose={() => setWho(false)} />}
    </div>
  );
}
function Readers({ c, onClose }) {
  const [st, setSt] = useState({}), [tab, setTab] = useState("unread"), d = st.d;
  useEffect(() => { api().get(`/auditoires/communiques/${c.id}/lecteurs/`).then((r) => setSt(r.ok ? { d: r.data } : { err: (r.data && r.data.detail) || "Serveur injoignable." })); }, [c.id]);
  const l = d ? d[tab] : [];
  return (
    <Drawer title="Qui a lu ce communiqué" onClose={onClose}>
      <p className="muted" data-i18n-skip="">{(c.title || c.text).slice(0, 120)}</p>
      {st.err ? <ErrBox msg={st.err} /> : !d ? <p className="sec-empty">Chargement…</p> : <>
        <div className="aud-row" role="group" aria-label="Filtrer">{[["unread", "Pas encore lu"], ["read", "Lu"]].map(([k, t]) => (
          <button type="button" key={k} className={`sign${tab === k ? " on" : ""}`} aria-pressed={tab === k} onClick={() => setTab(k)}><span>{t}</span><b>{d[k].length}</b></button>))}</div>
        {l.length ? <ul className="aud-members">{l.map((u) => <li key={u.id}><div><b data-i18n-skip="">{u.name}</b><small className="mono">{u.matricule}</small></div><span className="sp" />
          {tab === "read" && <small>{u.reaction ? `${SIGNS[u.reaction][0]} ` : ""}{fmt(u.read_at)}</small>}</li>)}</ul>
          : <p className="sec-empty">{tab === "unread" ? "Tout le monde a lu." : "Personne n’a encore lu."}</p>}</>}
    </Drawer>
  );
}

/* ── Une carte ── */
async function openFile(c, download) {
  const r = await api().blob(`/auditoires/communiques/${c.id}/${download ? "?download=1" : ""}`);
  if (!r.ok) return toast(r.err, "err");
  const url = URL.createObjectURL(r.blob);
  if (download) { const a = document.createElement("a"); a.href = url; a.download = c.file_name; document.body.appendChild(a); a.click(); a.remove(); }
  else window.open(url, "_blank", "noopener");
  setTimeout(() => URL.revokeObjectURL(url), 60000);
}
function useThumb(c) {
  const [u, setU] = useState(null);
  useEffect(() => {
    if (c.kind !== "file" || c.file_kind !== "jpeg") return;
    let alive = true, url;
    api().blob(`/auditoires/communiques/${c.id}/`).then((r) => { if (alive && r.ok) { url = URL.createObjectURL(r.blob); setU(url); } });
    return () => { alive = false; if (url) URL.revokeObjectURL(url); };
  }, [c.id]); // eslint-disable-line react-hooks/exhaustive-deps
  return u;
}
function Carte({ c, i, manager, now, onChange }) {
  const thumb = useThumb(c), file = c.kind === "file", cat = CATS[c.category] || CATS.annonce;
  useEffect(() => { if (!file && !c.read) api().send("POST", `/auditoires/communiques/${c.id}/`, { action: "read" }); }, [c.id]); // eslint-disable-line react-hooks/exhaustive-deps
  const fin = !c.archived_at && c.expires_at && new Date(c.expires_at), debut = new Date(c.created_at);
  const reste = fin ? fin - now : 0, part = fin ? Math.max(0, Math.min(1, reste / Math.max(1, fin - debut))) : 0;
  return (
    <article className={`cq ${file ? "f" : `p aud-postit c-${c.color}`}${c.archived_at ? " old" : ""}${!c.read && !c.mine ? " new" : ""}`} style={{ animationDelay: `${Math.min(i, 8) * 45}ms` }}>
      <header><span className="cq-cat"><Icon name={cat[1]} /><span>{cat[0]}</span></span><span className="sp" />
        {c.archived_at ? <span className="cq-t"><span>Archivé le</span> {day(c.archived_at)}</span> : fin ? <span className={`cq-t${reste < 36e5 ? " vite" : ""}`}><Icon name="clock" /><span>encore</span> <b>{left(reste)}</b></span> : null}</header>
      {file && <button type="button" className="vl-th" aria-label={`Aperçu de « ${c.title} »`} onClick={() => openFile(c)}>
        {c.file_kind === "jpeg" ? <img alt="" src={thumb || undefined} /> : <span className="vl-pdf"><i /><i /><i /><i /><i /><i /><i /></span>}<span className={`vl-fmt ${c.file_kind}`}>{c.file_kind === "pdf" ? "PDF" : "JPEG"}</span></button>}
      <div className="cq-b">{c.title && <h3 data-i18n-skip="">{c.title}</h3>}{c.text && <p data-i18n-skip="">{c.text}</p>}</div>
      {file && <div className="aud-row"><Button variant="ghost" size="sm" icon="eye" onClick={() => openFile(c)}>Ouvrir</Button><Button variant="quiet" size="sm" icon="dl" onClick={() => openFile(c, true)}>Télécharger</Button><small className="muted">{size(c.file_size)}</small></div>}
      <Reactions c={c} manager={manager} />
      <footer><span><span data-i18n-skip="">{c.author}</span> · {fmt(c.created_at)}</span>{manager && <Outils c={c} onChange={onChange} />}</footer>
      {fin && <i className="cq-vie" style={{ "--p": part }} aria-hidden="true" />}
    </article>
  );
}
function Outils({ c, onChange }) {
  const [remettre, setRemettre] = useState(false);
  const act = async (body, ok) => { const r = await api().send("POST", `/auditoires/communiques/${c.id}/`, body); toast(r.ok ? ok : r.err, r.ok ? "" : "err"); if (r.ok) onChange(); };
  const del = async () => { if (!(await confirmBox("Supprimer ce communiqué ?", "Il disparaîtra aussi des archives, pour tous les membres. Pour le retirer de l’affiche sans le perdre, archivez-le.", "Supprimer", true))) return; const r = await api().send("DELETE", `/auditoires/communiques/${c.id}/`); if (r.ok || r.status === 204) { toast("Communiqué supprimé"); onChange(); } else toast(r.err, "err"); };
  const B = ({ icon, t, on }) => <button type="button" className="icon-btn" title={t} aria-label={t} onClick={on}><Icon name={icon} /></button>;
  return <span className="cq-o">{c.archived_at ? <B icon="reply" t="Remettre à l’affiche" on={() => setRemettre(true)} />
    : <><B icon="star" t={c.pinned ? "Désépingler" : "Épingler en tête"} on={() => act({ action: "pin" }, c.pinned ? "Désépinglé" : "Épinglé en tête")} /><B icon="inbox" t="Archiver" on={() => act({ action: "archive" }, "Rangé dans les archives")} /></>}
    <B icon="trash" t="Supprimer" on={del} />
    {remettre && <Remettre onClose={() => setRemettre(false)} onOk={(duree) => { setRemettre(false); act({ action: "restore", duree }, "Remis à l’affiche"); }} />}</span>;
}
function Remettre({ onClose, onOk }) {
  const [d, setD] = useState(1440);
  return <Modal onClose={onClose} label="Remettre à l’affiche"><h3>Remettre à l’affiche</h3><DureePick value={d} onChange={setD} /><div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={() => onOk(d)}>Remettre à l’affiche</Button></div></Modal>;
}

/* ── Publier ── */
export function PublishDrawer({ kind, onClose, onDone }) {
  const [title, setTitle] = useState(""), [text, setText] = useState(""), [color, setColor] = useState("jaune"), [duree, setDuree] = useState(kind === "postit" ? 1440 : 0), [cat, setCat] = useState("annonce"), [pinned, setPinned] = useState(false);
  const [file, setFile] = useState(null), [err, setErr] = useState("");
  const pick = async (f) => { setErr(""); setFile(null); if (!f) return; const c = await window.SU.Valve.check(f); if (!c.ok) return setErr(c.err); setFile(f); setTitle((t) => t || f.name.replace(/\.[^.]+$/, "").replace(/[-_]+/g, " ")); };
  const publish = async () => {
    setErr("");
    let r;
    if (kind === "postit") r = await api().send("POST", "/auditoires/communiques/", { kind, title, text, color, pinned, duree, category: cat });
    else { const fd = new FormData(); Object.entries({ kind: "file", title, text, pinned: pinned ? "1" : "", duree: duree || "", category: cat }).forEach(([k, v]) => fd.append(k, v)); fd.append("file", file); r = await api().upload("/auditoires/communiques/", fd); }
    if (!r.ok) return setErr(r.err);
    toast("Communiqué publié"); onDone(); onClose();
  };
  return (
    <Drawer title={kind === "postit" ? "Nouveau post-it" : "Publier un fichier (PDF ou JPEG)"} onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="send" onClick={publish} disabled={kind === "postit" ? !text.trim() : !file} busyLabel="Publication…">Publier</Button></>}>
      {kind === "postit" && <article className={`cq p aud-postit c-${color}`} aria-hidden="true"><header><span className="cq-cat"><Icon name={CATS[cat][1]} /><span>{CATS[cat][0]}</span></span></header><div className="cq-b">{title && <h3>{title}</h3>}<p>{text || "Votre texte s’affiche ici."}</p></div></article>}
      {kind !== "postit" && <div className="field"><span className="flabel">Fichier <span className="cb-req">*</span></span>
        <label className="vl-drop"><Icon name="dl" /><span>{file ? file.name : <>Choisissez un fichier <u>PDF ou JPEG</u></>}</span><small>.pdf, .jpg, .jpeg · 10 Mo maximum</small>
          <input type="file" accept=".jpg,.jpeg,.pdf,image/jpeg,application/pdf" onChange={(e) => pick(e.target.files[0])} aria-label="Choisir le fichier" /></label></div>}
      <div className="field"><label htmlFor="cX">{kind === "postit" ? "Texte du post-it" : "Description"} {kind !== "postit" && <span className="muted">(facultative)</span>}</label>
        <textarea id="cX" className="input" rows={4} maxLength={500} value={text} onChange={(e) => setText(e.target.value)} placeholder={kind === "postit" ? "Ex. Cours de statistique annulé demain, 8 h." : ""} /><small className="muted">{text.length}/500</small></div>
      <div className="field"><label htmlFor="cT">Titre {kind === "postit" && <span className="muted">(facultatif)</span>}</label><input id="cT" className="input" maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} placeholder={kind === "postit" ? "Ex. Rappel" : "Ex. Horaire des cours · semestre 1"} /></div>
      <DureePick value={duree} onChange={setDuree} />
      <fieldset className="cq-duree"><legend>Classement</legend><div className="chips-f">{Object.entries(CATS).map(([k, [l, ic]]) => <button type="button" key={k} aria-pressed={cat === k} onClick={() => setCat(k)}><Icon name={ic} />{l}</button>)}</div></fieldset>
      {kind === "postit" && <div className="field"><span className="flabel">Couleur</span><div className="aud-colors">{Object.entries(COLORS).map(([k, l]) => <label key={k} className={`c-${k}`}><input type="radio" name="pc" checked={color === k} onChange={() => setColor(k)} aria-label={l} /></label>)}</div></div>}
      <label className="switch"><div><b>Épingler en tête</b><small>Reste affiché en premier.</small></div><input type="checkbox" className="tg" checked={pinned} onChange={(e) => setPinned(e.target.checked)} aria-label="Épingler en tête" /></label>
      <ErrBox msg={err} />
    </Drawer>
  );
}

/* ── Le tableau ── */
export function Communiques({ manager, version }) {
  const [st, setSt] = useState({}), [arch, setArch] = useState(false), [cat, setCat] = useState(""), [q, setQ] = useState(""), [now, setNow] = useState(Date.now());
  const load = async () => { const r = await api().get(`/auditoires/communiques/${arch ? "?archives=1" : ""}`); setSt(r.ok ? { d: r.data, arch } : { err: (r.data && r.data.detail) || "Serveur injoignable." }); };
  useEffect(() => { load(); }, [arch, version]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { const t = setInterval(() => setNow(Date.now()), 20000); return () => clearInterval(t); }, []);
  const all = st.d && st.arch === arch ? st.d.results : null;
  // La durée d'un post-it se termine pendant qu'on regarde : il part aux archives sous nos yeux.
  const fini = !arch && all && all.some((c) => c.expires_at && new Date(c.expires_at) <= now);
  useEffect(() => { if (fini) load(); }, [fini, now]); // eslint-disable-line react-hooks/exhaustive-deps
  if (st.err) return <ErrBox msg={st.err} />;
  const dans = all || [], s = plain(q.trim()), l = dans.filter((c) => (!cat || c.category === cat) && (!s || plain(`${c.title} ${c.text} ${c.author}`).includes(s)));
  const par = Object.keys(CATS).map((k) => [k, dans.filter((c) => c.category === k).length]).filter((x) => x[1]);
  let i = 0;
  return (
    <section className="cq-tab" aria-label="Communiqués">
      <div className="cq-barre">
        <div className="ev-seg" role="tablist">{[[false, "À l’affiche"], [true, "Archives"]].map(([k, t]) => <button type="button" key={t} role="tab" aria-selected={arch === k} className={arch === k ? "on" : ""} onClick={() => { setArch(k); setCat(""); }}>{t}{st.d && (k ? st.d.archives : !arch && dans.length) > 0 && <em>{k ? st.d.archives : dans.length}</em>}</button>)}</div>
        <span className="sp" /><label className="nw-search"><Icon name="search" /><input className="input" type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Rechercher un communiqué" aria-label="Rechercher un communiqué" /></label></div>
      {par.length > 1 && <div className="chips-f" role="group" aria-label="Classement"><button type="button" aria-pressed={!cat} onClick={() => setCat("")}>Tout<em>{dans.length}</em></button>
        {par.map(([k, n]) => <button type="button" key={k} aria-pressed={cat === k} onClick={() => setCat(cat === k ? "" : k)}><Icon name={CATS[k][1]} />{CATS[k][0]}<em>{n}</em></button>)}</div>}
      {!all ? <div className="nw-empty">Chargement…</div> : !l.length ? <div className="nw-empty">{dans.length ? "Aucun communiqué ne correspond à votre recherche." : arch ? "Les archives sont vides. Un post-it y arrive à la fin de sa durée d’affichage." : manager ? "Publiez un post-it ou un fichier pour votre promotion." : "Rien à l’affiche pour le moment. Les anciens communiqués sont dans les archives."}</div>
        : groupes(l, arch).map(([t, L]) => <div key={t} className="cq-g"><h3><span>{t}</span><em>{L.length}</em></h3><div className="cq-l">{L.map((c) => <Carte key={c.id} c={c} i={i++} manager={manager} now={now} onChange={load} />)}</div></div>)}
    </section>
  );
}
