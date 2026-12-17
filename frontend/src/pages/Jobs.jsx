import React, { useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { Avatar, Button, Icon, PhoneInput } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { AssistedInput, CountryCitySelect, IncrementalSelect } from "../components/combo.jsx";
import { CVFit, CVSheet } from "../lib/cvcore.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { LOC, DAY, compose, day, fmt, fmtLong, inDays, isoDate, pad2, pl, refresh, since } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { printNode } from "../lib/print.jsx";
import { can } from "../lib/can.js";
import { CodeField, LetterModal, StudentCodePanel } from "./Stages.jsx";

/* Offres, candidatures et agenda (ex-js/jobs.js).
     JobsStudent · JobsCoord · JobsEntreprise · Offers · Agenda */
const STEPS = ["Envoyée", "Vérification Coordination", "Transmise", "Examen", "Entretien", "Décision"];
const COORD_TONE = { a_examiner: "warn", complement: "info", validee: "ok", refusee: "err" };
const ENT_TONE = { nouvelle: "info", examen: "warn", entretien: "info", retenue: "ok", non_retenue: "err" };
const ENT_COLOR = { nouvelle: "#7389ff", examen: "#d9822b", entretien: "#533afd", retenue: "#0f7b4f", non_retenue: "#c0273b" };
const OFF_ST = { brouillon: ["Brouillon", "neutral"], publiee: ["Publiée", "ok"], cloturee: ["Clôturée", "err"] };
const toM = (t) => { const [h, m] = String(t).split(":").map(Number); return h * 60 + m; };
const toT = (m) => pad2(Math.floor(m / 60)) + ":" + pad2(m % 60);
const stu = (a) => ({ role: "etudiant", prenom: (a.student && a.student.prenom) || "?", nom: (a.student && a.student.nom) || "" });
const place = (o) => { const c = window.SU.Ref.country(o.pays); return [o.ville || o.lieu, c && c.name].filter(Boolean).join(", "); };
const C = () => window.SU.Jobs.CONTRATS;

/* ── blocs partagés ── */
function Timeline({ a }) {
  return <ol className="tline">{a.history.slice().reverse().map((h, i) => <li key={i} className={`r-${h.role}`} style={{ animationDelay: `${i * 50}ms` }}><b>{h.action}</b><span>{h.actor} · {fmtLong(h.at)}</span>{h.detail && <p>{h.detail}</p>}</li>)}</ol>;
}
function printCV(a) {
  const SU = window.SU, cv = SU.Jobs.cvFor(a.id); if (!cv) return;
  printNode(<CVSheet cv={cv} photoSrc={SU.CV.photoSrc(cv.passport_photo_url)} placeholder={false} />, "CV - " + (cv.personal.full_name || ""));
}
function CVPanel({ a }) {
  const cv = window.SU.Jobs.cvFor(a.id);
  if (!cv || !cv.updated_at) return <div className="empty"><Icon name="id" /><div>{a.student ? a.student.prenom : "L’étudiant"} n’a pas encore complété son CV en ligne.</div></div>;
  return <>
    <CVFit cv={cv} />
    <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}><Button variant="ghost" size="sm" onClick={() => printCV(a)}>Imprimer / PDF</Button>
      {cv.is_public && <a className="btn btn-quiet btn-sm" href={`cv/${cv.slug}`} target="_blank" rel="noopener">Page publique du CV</a>}
      <span style={{ fontSize: 12, color: "var(--slate)", alignSelf: "center" }}>Mis à jour {since(cv.updated_at)} · version {cv.version || 0}</span></div>
  </>;
}
function CandHead({ a, children }) {
  const s = a.student || { name: "Compte supprimé" };
  return <div className="cand-head"><Avatar u={stu(a)} className="lg" /><div><h4>{s.name}</h4><small>{[s.univ, s.suId].filter(Boolean).join(" · ") || "—"}</small><div className="tags">{children}</div></div></div>;
}
const OfferMini = ({ a }) => <div className="offer-mini"><b>{a.offer.titre}</b><span>{a.entreprise ? a.entreprise.name : ""} · {a.offer.ref} · {C()[a.offer.contrat] || a.offer.contrat} · {place(a.offer)} · jusqu’au {day(a.offer.limite)}</span></div>;
/** Tiroir à onglets : Dossier / CV / Historique */
function TabbedDrawer({ title, head, panels, foot, onClose }) {
  const [tab, setTab] = useState(0);
  return (
    <Drawer className="wide" title={title} onClose={onClose} foot={foot}>
      {head}
      <div className="dtabs" role="tablist">{panels.map((p, i) => <button key={i} type="button" role="tab" aria-selected={i === tab} onClick={() => setTab(i)}>{p.label}</button>)}</div>
      <div className="dpanel">{panels[tab].body}</div>
    </Drawer>
  );
}

/* ── rendez-vous : encart, .ics, modale calendrier ── */
const rdvOf = (a) => { const id = a.ent && a.ent.appointment_id; return id ? window.SU.Agenda.mine().find((r) => r.id === id) : null; };
function downloadIcs(id) {
  const SU = window.SU, r = SU.Agenda.mine().find((x) => x.id === id); if (!r) return;
  const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([SU.Agenda.ics(r)], { type: "text/calendar;charset=utf-8" }));
  a.download = `stepup-${r.kind}-${r.date}.ics`; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}
function RdvBox({ a, onEdit }) {
  const r = rdvOf(a);
  if (!r) { // rendez-vous fixé depuis un autre appareil (serveur) : résumé envoyé par l'entreprise
    const iv = a.ent && a.ent.interview; if (!iv || !iv.recap) return null;
    return <div className={`iv-box${iv.kind === "convocation" ? " conv" : ""}`}><Icon name="pulse" /><div style={{ flex: 1 }}><b>{iv.kind === "convocation" ? "Convocation" : "Entretien"}{iv.summary ? ` · ${iv.summary}` : ""}</b>
      <p style={{ margin: "6px 0 0", whiteSpace: "pre-wrap", fontSize: 13, color: "var(--steel)" }}>{iv.recap}</p></div></div>;
  }
  return (
    <div className={`iv-box${r.kind === "convocation" ? " conv" : ""}`}><Icon name="pulse" /><div style={{ flex: 1 }}><b>{r.kind === "convocation" ? "Convocation" : "Entretien"} · {window.SU.Agenda.when(r)}</b>
      {r.mode === "visio" ? <>Visioconférence · <a href={r.lieu.lien} target="_blank" rel="noopener">{r.lieu.lien}</a></> : <>{r.lieu.adresse}{r.lieu.salle ? " · " + r.lieu.salle : ""}<br />Contact sur place : {r.lieu.contact}{r.lieu.contact_tel ? " · " + r.lieu.contact_tel : ""}</>}
      <p style={{ margin: "8px 0 0", whiteSpace: "pre-wrap", fontSize: 13, color: "var(--steel)" }}>{r.note}</p>
      <div style={{ marginTop: 10, display: "flex", gap: 12, flexWrap: "wrap" }}>{onEdit && <button type="button" className="lnk" onClick={onEdit}>Modifier le rendez-vous</button>}<button type="button" className="lnk" onClick={() => downloadIcs(r.id)}>Ajouter à mon agenda (.ics)</button></div></div></div>
  );
}
const HOURS = []; for (let m = 7 * 60; m <= 20 * 60; m += 15) HOURS.push(toT(m));
/* Modale calendrier : choix du jour, créneau début/fin vérifié en direct, lieu obligatoire, note de convocation */
function BookModal({ a, status, onClose, onDone }) {
  const SU = window.SU, J = SU.Jobs, conv = status === "retenue", me = SU.current(), cur = rdvOf(a);
  const prev = cur && cur.kind === (conv ? "convocation" : "entretien") ? cur : null;
  const tomorrow = new Date(Date.now() + DAY);
  const sel0 = prev ? prev.date : isoDate(tomorrow.getDay() === 0 ? new Date(Date.now() + 2 * DAY) : tomorrow);
  const [sel, setSel] = useState(sel0), [view, setView] = useState(() => new Date(sel0 + "T12:00"));
  const [start, setStart] = useState(prev ? prev.start : "10:00"), [end, setEnd] = useState(prev ? prev.end : conv ? "11:00" : "10:45"), [mode, setMode] = useState(prev ? prev.mode : "site");
  const L0 = prev ? prev.lieu : { adresse: me.adresse || "", salle: "", contact: `${me.prenom} ${me.nom}`.trim(), contact_tel: me.tel || "", lien: "" };
  const [lieu, setLieu] = useState({ adresse: L0.adresse || "", salle: L0.salle || "", contact: L0.contact || "", contact_tel: L0.contact_tel || "", lien: L0.lien || "" });
  const [note, setNote] = useState(prev ? prev.note : ""), [err, setErr] = useState(""), noteRef = useRef(null);
  const setL = (k) => (e) => { const v = e.target.value; setLieu((x) => ({ ...x, [k]: v })); };
  const tpl = conv
    ? `Félicitations, vous êtes retenu(e) pour le poste « ${a.offer.titre} ». Merci de vous présenter 15 minutes en avance à l’accueil avec une pièce d’identité, votre carte STEP-Up et vos diplômes originaux pour la finalisation de votre dossier.`
    : "Merci de vous présenter 10 minutes en avance avec une pièce d’identité et votre carte STEP-Up. L’entretien durera environ 45 minutes.";
  const ent = a.entreprise ? a.entreprise.id : me.id, sid = a.student_id || (a.student && a.student.id);
  const busy = (d) => SU.Agenda.busy(d, ent, sid, a.id, conv ? "convocation" : "entretien");
  const y = view.getFullYear(), mo = view.getMonth(), first = new Date(y, mo, 1), off = (first.getDay() + 6) % 7, nDays = new Date(y, mo + 1, 0).getDate(), today = isoDate(new Date());
  const b = busy(sel), s = toM(start), e = toM(end), from = 7 * 60, span = 13 * 60;
  const clash = b.find((x) => s < toM(x.end) && e > toM(x.start)), pastSlot = new Date(`${sel}T${start}`) <= new Date();
  const slot = e <= s ? ["bad", "L’heure de fin doit être après l’heure de début."] : pastSlot ? ["bad", "Ce créneau est déjà passé."]
    : clash ? ["bad", `Indisponible : ${clash.mine ? "votre agenda" : "le candidat"} a « ${clash.label} » de ${clash.start} à ${clash.end}.`] : ["ok", `Créneau libre · ${start} – ${end} (${e - s} min)`];
  function nextFree() {
    const dur = Math.max(15, toM(end) - toM(start));
    for (let k = 0; k < 30; k++) {
      const d = new Date(sel + "T12:00"); d.setDate(d.getDate() + k); if ([0, 6].includes(d.getDay())) continue;
      const ds = isoDate(d), bb = busy(ds);
      for (let t = 8 * 60; t + dur <= 18 * 60; t += 15) {
        if (new Date(`${ds}T${toT(t)}`) <= new Date(Date.now() + 36e5)) continue;
        if (!bb.some((x) => t < toM(x.end) && t + dur > toM(x.start))) { setSel(ds); setView(new Date(ds + "T12:00")); setStart(toT(t)); setEnd(toT(t + dur)); return; }
      }
    }
    toast("Aucun créneau libre sur 30 jours", "err");
  }
  async function ok() {
    const r = await J.entUpdate(a.id, status, { appointment: { date: sel, start, end, mode, ...lieu, note } });
    if (!r.ok) return setErr(r.err);
    toast(conv ? "Convocation envoyée · ajoutée aux deux agendas" : "Entretien planifié · ajouté aux deux agendas"); onDone();
  }
  return (
    <Modal className="bk-modal" onClose={onClose} label={conv ? "Convocation" : "Planifier un entretien"}>
      <h3>{conv ? "Retenu par l’entreprise · convocation" : "Planifier un entretien"}</h3>
      <p style={{ margin: "6px 0 0" }}>{a.student ? a.student.name : ""} · {a.offer.titre}. {conv ? "Le créneau est ajouté aux deux agendas ; le candidat reçoit un récapitulatif." : "Le rendez-vous est ajouté aux deux agendas et le candidat est prévenu."}</p>
      <div className="bk">
        <div className="bk-cal"><div className="bk-mh"><button type="button" className="mini" aria-label="Mois précédent" onClick={() => setView(new Date(y, mo - 1, 1))}>‹</button><b>{first.toLocaleDateString(LOC(), { month: "long", year: "numeric" })}</b><button type="button" className="mini" aria-label="Mois suivant" onClick={() => setView(new Date(y, mo + 1, 1))}>›</button></div>
          <div className="bk-dow">{["L", "M", "M", "J", "V", "S", "D"].map((d, i) => <span key={i}>{d}</span>)}</div>
          <div className="bk-days" role="grid">{[...Array(off)].map((_, i) => <span key={"o" + i} />)}{[...Array(nDays)].map((_, i) => {
            const d = i + 1, ds = `${y}-${pad2(mo + 1)}-${pad2(d)}`, bb = busy(ds), past = ds < today, we = [0, 6].includes(new Date(y, mo, d).getDay());
            return <button key={ds} type="button" role="gridcell" className={`${ds === sel ? "on" : ""} ${ds === today ? "today" : ""} ${we ? "we" : ""}`} disabled={past} aria-pressed={ds === sel}
              aria-label={`${new Date(y, mo, d).toLocaleDateString(LOC(), { weekday: "long", day: "numeric", month: "long" })}${bb.length ? ", " + bb.length + " rendez-vous" : ""}`} onClick={() => setSel(ds)}>
              {d}{bb.length > 0 && <i className={`${bb.some((x) => x.mine) ? "e" : ""}${bb.some((x) => !x.mine) ? " c" : ""}`} />}</button>;
          })}</div>
          <div className="bk-leg"><span><i className="e" />Votre agenda</span><span><i className="c" />Agenda du candidat</span></div></div>
        <div className="bk-day">
          <div className="bk-dh"><b>{new Date(sel + "T12:00").toLocaleDateString(LOC(), { weekday: "long", day: "numeric", month: "long" })}</b><span>{b.length ? `${b.length} rendez-vous déjà prévu${pl(b.length)}` : "Aucun rendez-vous ce jour"}</span></div>
          <div className="bk-time"><div className="field"><label htmlFor="bkS">Début</label><select className="input" id="bkS" value={start} onChange={(ev) => { const d = toM(end) - toM(start), v = ev.target.value; setStart(v); setEnd(toT(Math.min(20 * 60, toM(v) + Math.max(15, d)))); }}>{HOURS.slice(0, -1).map((h) => <option key={h}>{h}</option>)}</select></div>
            <div className="field"><label htmlFor="bkE">Fin</label><select className="input" id="bkE" value={end} onChange={(ev) => setEnd(ev.target.value)}>{HOURS.slice(1).map((h) => <option key={h}>{h}</option>)}</select></div></div>
          <div className="bk-dur">{[30, 45, 60, 90].map((d) => <button key={d} type="button" onClick={() => setEnd(toT(Math.min(20 * 60, toM(start) + d)))}>{d < 60 ? d + " min" : d === 60 ? "1 h" : "1 h 30"}</button>)}<button type="button" onClick={nextFree}>Prochain créneau libre</button></div>
          <div className="bk-tl">{[8, 10, 12, 14, 16, 18].map((h) => <span key={h} className="tk" style={{ left: `${((h * 60 - from) / span) * 100}%` }}>{h}h</span>)}
            {b.map((x, i) => <i key={i} className={`busy ${x.mine ? "e" : "c"}`} style={{ left: `${((toM(x.start) - from) / span) * 100}%`, width: `${((toM(x.end) - toM(x.start)) / span) * 100}%` }} title={`${x.label} ${x.start}–${x.end} (${x.mine ? "votre agenda" : "candidat"})`} />)}
            <i className={`sel${clash || e <= s || pastSlot ? " bad" : ""}`} style={{ left: `${((s - from) / span) * 100}%`, width: `${(Math.max(0, e - s) / span) * 100}%` }} /></div>
          <div className={`bk-st ${slot[0]}`} role="status">{slot[1]}</div>
        </div>
      </div>
      <div className="blk" style={{ marginTop: 18 }}><h5>Lieu du rendez-vous <span className="cb-req">*</span></h5>
        <div className="stseg">{[["site", "Sur site"], ["visio", "Visioconférence"]].map(([k, l]) => <button key={k} type="button" aria-pressed={mode === k} onClick={() => setMode(k)}>{l}</button>)}</div>
        {mode === "site" ? <div className="bk-g"><div className="field" style={{ gridColumn: "1/-1" }}><label htmlFor="bkA">Adresse précise (siège, bureau) <span className="cb-req">*</span></label><input className="input" id="bkA" value={lieu.adresse} onChange={setL("adresse")} placeholder="Avenue, numéro, commune, ville" /></div>
          <div className="field"><label htmlFor="bkR">Salle / étage</label><input className="input" id="bkR" value={lieu.salle} onChange={setL("salle")} placeholder="Ex. 3e étage, salle B" /></div>
          <div className="field"><label htmlFor="bkC">Personne à contacter <span className="cb-req">*</span></label><input className="input" id="bkC" value={lieu.contact} onChange={setL("contact")} /></div>
          <PhoneInput id="bkT" label="Téléphone du contact" value={lieu.contact_tel} onChange={(v) => setLieu((x) => ({ ...x, contact_tel: v }))} /></div>
          : <div className="field"><label htmlFor="bkL">Lien de visioconférence <span className="cb-req">*</span></label><input className="input" id="bkL" type="url" value={lieu.lien} onChange={setL("lien")} placeholder="https://" /></div>}
      </div>
      <div className="field" style={{ marginTop: 14 }}><div style={{ display: "flex", justifyContent: "space-between", gap: 8 }}><label htmlFor="bkN">Note de convocation <span className="cb-req">*</span></label><button type="button" className="lnk" style={{ fontSize: 12 }} onClick={() => { setNote(tpl); noteRef.current.focus(); }}>Insérer un modèle</button></div>
        <textarea ref={noteRef} className="input" id="bkN" rows={3} style={{ minHeight: 80 }} placeholder="Documents à apporter, tenue, déroulé, personne à demander…" value={note} onChange={(ev) => setNote(ev.target.value)} /></div>
      <ErrBox msg={err} />
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="check" onClick={ok}>{conv ? "Confirmer et envoyer la convocation" : "Planifier et prévenir"}</Button></div>
    </Modal>
  );
}

/* ═════════════ COORDINATION ═════════════ */
const COORD_TABS = [["a_examiner", "À examiner"], ["complement", "Complément demandé"], ["validee", "Transmises"], ["refusee", "Non transmises"], ["all", "Toutes"]];
export function JobsCoord() {
  const SU = useSUData(), J = SU.Jobs;
  const [sp] = useSearchParams();
  const [tab, setTab] = useState(sp.get("tab") || "a_examiner"), [q, setQ] = useState(""), [offer, setOffer] = useState(""), [open, setOpen] = useState(sp.get("id"));
  const all = J.forCoord(), live = all.filter((a) => !a.withdrawn), n = (k) => (k === "all" ? all.length : live.filter((a) => a.coord.status === k).length), qq = q.toLowerCase();
  const rows = all.filter((a) => (tab === "all" || (!a.withdrawn && a.coord.status === tab)) && (!offer || a.offer_id === offer) && (!qq || [a.ref, a.student && a.student.name, a.offer.titre, a.entreprise && a.entreprise.name].join(" ").toLowerCase().includes(qq)));
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination</span><h1>Candidatures</h1><p>Vérifiez chaque dossier avant transmission ; l’entreprise ne voit que les candidatures validées.</p></div></div>
      <div className="jtabs" role="tablist">{COORD_TABS.map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em className={k === "a_examiner" && n(k) && tab !== k ? "hot" : ""}>{n(k)}</em></button>)}</div>
      <div className="jtools"><div className="search"><Icon name="search" /><input className="input" placeholder="Candidat, offre, référence" aria-label="Rechercher" value={q} onChange={(e) => setQ(e.target.value)} /></div>
        <select className="input" aria-label="Filtrer par offre" value={offer} onChange={(e) => setOffer(e.target.value)}><option value="">Toutes les offres</option>{J.offers().map((o) => <option key={o.id} value={o.id}>{o.titre} · {o.entreprise}</option>)}</select></div>
      <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Référence</th><th>Candidat</th><th>Offre</th><th>Reçue</th><th>Vérification</th><th>Suivi entreprise</th><th /></tr></thead><tbody>
        {rows.length ? rows.map((a, i) => { const todo = a.coord.status === "a_examiner" && !a.withdrawn; return (
          <tr key={a.id} className={a.withdrawn ? "withdrawn" : ""} style={{ animationDelay: `${i * 35}ms`, cursor: "pointer" }} onClick={() => setOpen(a.id)}>
            <td className="mono">{a.ref}</td>
            <td><div className="who"><Avatar u={stu(a)} /><div><b>{a.student ? a.student.name : "Compte supprimé"}</b><small>{(a.student && (a.student.suId || a.student.univ)) || ""}</small></div></div></td>
            <td>{a.offer.titre}<span className="t2">{a.entreprise ? a.entreprise.name : ""}</span></td><td className="muted">{fmt(a.submitted_at)}</td>
            <td>{a.withdrawn ? <span className="tag tn-neutral">Retirée</span> : <span className={`tag tn-${COORD_TONE[a.coord.status]}`}>{J.COORD_ST[a.coord.status]}</span>}</td>
            <td>{a.coord.status === "validee" && a.ent.status ? <span className={`tag tn-${ENT_TONE[a.ent.status]}`}>{J.ENT_ST[a.ent.status]}</span> : <span className="muted">—</span>}</td>
            <td><Button variant={todo ? "primary" : "quiet"} size="sm">{todo ? "Examiner" : "Ouvrir"}</Button></td></tr>); })
          : <tr><td colSpan="7"><div className="empty"><Icon name="check" /><div>{tab === "a_examiner" ? "Aucune candidature à examiner." : "Aucune candidature dans cette vue."}</div></div></td></tr>}
      </tbody></table></div>
      {open && <Review key={open} id={open} onClose={() => setOpen(null)} />}
    </div>
  );
}
const MOTIF_PRESETS = ["Lettre de motivation trop courte ou trop générale.", "CV en ligne incomplet : ajoutez vos expériences et compétences.", "Le profil ne correspond pas aux prérequis de l’offre.", "Pièces justificatives manquantes."];
function Review({ id, onClose }) {
  const SU = window.SU, J = SU.Jobs, a = J.forCoord().find((x) => x.id === id);
  const [chk, setChk] = useState(() => ({ ...((a && a.coord.checklist) || {}) })), [note, setNote] = useState((a && a.coord.note) || "");
  const [dec, setDec] = useState(""), [msg, setMsg] = useState(""), [motif, setMotif] = useState(""), [err, setErr] = useState(""), motifRef = useRef(null);
  if (!a) return null;
  const locked = a.withdrawn || a.coord.status !== "a_examiner", checks = Object.entries(J.CHECKS), nOk = checks.filter(([k]) => chk[k]).length;
  const tags = a.withdrawn ? <span className="tag tn-neutral">Retirée par l’étudiant</span> : <><span className={`tag tn-${COORD_TONE[a.coord.status]}`}>{J.COORD_ST[a.coord.status]}</span>{a.coord.status === "validee" && a.ent.status && <span className={`tag tn-${ENT_TONE[a.ent.status]}`}>Entreprise : {J.ENT_ST[a.ent.status]}</span>}<span className="tag plain">{a.ref}</span></>;
  const summary = a.withdrawn ? <div className="decision-sum neutral">L’étudiant a retiré cette candidature.</div>
    : a.coord.status === "validee" ? <div className="decision-sum ok"><b>Transmise à {a.entreprise ? a.entreprise.name : "l’entreprise"}</b> le {fmtLong(a.coord.reviewed_at)} par {a.coord.reviewed_by}.{a.coord.message_entreprise && <><br />Mot transmis : « {a.coord.message_entreprise} »</>}</div>
    : a.coord.status === "refusee" ? <div className="decision-sum err"><b>Non transmise</b> le {fmtLong(a.coord.reviewed_at)}.<br />Motif : {a.coord.motif}</div>
    : a.coord.status === "complement" ? <div className="decision-sum info"><b>Complément demandé</b> le {fmtLong(a.coord.reviewed_at)}. En attente de l’étudiant.<br />Motif : {a.coord.motif}</div> : null;
  function toggleChk(k, v) { const n = { ...chk, [k]: v }; setChk(n); J.saveCoordNote(a.id, note, n); }
  async function decide() {
    if (dec === "validee" && nOk < checks.length && !(await confirmBox("Grille incomplète", "Tous les points de la grille ne sont pas cochés. Transmettre quand même à l’entreprise ?", "Transmettre"))) return;
    const r = await J.review(a.id, dec, { checklist: chk, note, motif, message: msg });
    if (!r.ok) return setErr(r.err);
    onClose(); toast(dec === "validee" ? `Transmise à ${a.entreprise ? a.entreprise.name : "l’entreprise"} · étudiant notifié` : dec === "complement" ? "Complément demandé · étudiant notifié" : "Candidature non transmise · étudiant notifié"); refresh();
  }
  const mail = <Button variant="quiet" icon="mail" onClick={() => a.student && compose({ to: [a.student.email], subject: `Votre candidature ${a.ref} · ${a.offer.titre}` })}>Écrire à l’étudiant</Button>;
  const dossier = <>
    <OfferMini a={a} />
    <div className="blk"><h5>Lettre de motivation</h5><p className="letter">{a.letter}</p></div>
    <div className="blk"><h5>Grille de vérification</h5><div className="chk">{checks.map(([k, l]) => <label key={k} className="check"><input type="checkbox" checked={!!chk[k]} disabled={locked || !can("coord.cand.note")} onChange={(e) => toggleChk(k, e.target.checked)} />{l}</label>)}</div>
      <div className="chk-bar"><i style={{ width: `${(nOk / checks.length) * 100}%` }} /></div></div>
    <div className="field"><label htmlFor="cNote">Note interne <span style={{ color: "var(--smoke)" }}>(Coordination uniquement)</span></label><textarea className="input" id="cNote" rows={3} style={{ minHeight: 80 }} value={note} readOnly={!can("coord.cand.note")} onChange={(e) => setNote(e.target.value)} onBlur={() => { if (can("coord.cand.note") && note !== (a.coord.note || "")) { J.saveCoordNote(a.id, note, chk); toast("Note enregistrée"); } }} /></div>
    {locked ? summary : <>
      <div className="blk"><h5>Décision</h5><div className="decide" role="radiogroup">
        {[["validee", "d-ok", "check", "Valider et transmettre", "L’entreprise reçoit le dossier et le CV."], ["complement", "", "pen", "Demander un complément", "L’étudiant corrige puis renvoie."], ["refusee", "d-err", "x", "Ne pas transmettre", "Motif communiqué à l’étudiant."]].filter(([k]) => can({ validee: "coord.cand.validate", complement: "coord.cand.complement", refusee: "coord.cand.refuse" }[k])).map(([k, cls, ic, l, s]) => (
          <label key={k} className={cls}><input type="radio" name="dec" value={k} checked={dec === k} onChange={() => { setDec(k); if (k !== "validee") setTimeout(() => motifRef.current && motifRef.current.focus(), 50); }} /><b><Icon name={ic} />{l}</b><small>{s}</small></label>))}
      </div></div>
      {dec === "validee" && <div className="field"><label htmlFor="cMsg">Mot pour l’entreprise <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label><textarea className="input" id="cMsg" rows={3} style={{ minHeight: 70 }} placeholder="Ex. Profil solide, recommandé pour un entretien." value={msg} onChange={(e) => setMsg(e.target.value)} /></div>}
      {dec && dec !== "validee" && <div className="field"><label htmlFor="cMotif">Motif pour l’étudiant <span style={{ color: "var(--err)" }}>*</span></label><textarea ref={motifRef} className="input" id="cMotif" rows={3} style={{ minHeight: 70 }} value={motif} onChange={(e) => setMotif(e.target.value)} />
        <div className="presets">{MOTIF_PRESETS.map((p) => <button key={p} type="button" onClick={() => { setMotif((t) => (t ? t.trim() + "\n" : "") + p); motifRef.current.focus(); }}>{p}</button>)}</div></div>}
      <ErrBox msg={err} />
    </>}
  </>;
  return (
    <TabbedDrawer title="Examen de la candidature" onClose={onClose} head={<CandHead a={a}>{tags}</CandHead>}
      panels={[{ label: "Dossier", body: dossier }, { label: "CV joint", body: <CVPanel a={a} /> }, { label: `Historique (${a.history.length})`, body: <Timeline a={a} /> }]}
      foot={locked ? <>{mail}<Button onClick={onClose}>Fermer</Button></>
        : <>{mail}<Button variant="quiet" onClick={onClose}>Annuler</Button><Button variant={dec === "refusee" ? "danger" : "primary"} disabled={!dec} onClick={decide}>{dec === "validee" ? "Valider et transmettre" : dec === "complement" ? "Envoyer la demande" : dec === "refusee" ? "Confirmer le refus" : "Confirmer la décision"}</Button></>} />
  );
}

/* ═════════════ ENTREPRISE ═════════════ */
export function JobsEntreprise() {
  const SU = useSUData(), J = SU.Jobs;
  const [sp] = useSearchParams();
  const [offer, setOffer] = useState(sp.get("offer") || ""), [open, setOpen] = useState(sp.get("id") ? { id: sp.get("id"), k: 0 } : null);
  const [book, setBook] = useState(null), [refuse, setRefuse] = useState(null), [over, setOver] = useState(null);
  const drag = useRef(null);
  const offers = J.myOffers(), all = J.forEntreprise().filter((a) => !offer || a.offer_id === offer);
  const reopen = (id) => { setOpen(null); setTimeout(() => setOpen({ id, k: Date.now() }), 380); };
  async function moveTo(id, status, after) {
    const a = J.forEntreprise().find((x) => x.id === id); if (!a || a.ent.status === status) return;
    const done = () => { refresh(); if (after) after(); };
    if (status === "entretien" || status === "retenue") return setBook({ a, status, done });
    if (status === "non_retenue") return setRefuse({ a, done });
    const r = await J.entUpdate(id, status); if (!r.ok) return toast(r.err, "err");
    toast(`${a.student ? a.student.name : "Candidature"} · ${J.ENT_ST[status]}`); done();
  }
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Entreprise partenaire</span><h1>Candidatures reçues</h1><p>Profils vérifiés par la Coordination STEP-Up. Glissez une carte pour changer son statut.</p></div></div>
      <div className="jtools"><select className="input" aria-label="Filtrer par offre" value={offer} onChange={(e) => setOffer(e.target.value)}><option value="">Toutes mes offres ({offers.length})</option>{offers.map((o) => <option key={o.id} value={o.id}>{o.titre} · {o.ref}</option>)}</select>
        <Link className="btn btn-quiet btn-sm" to="/agenda"><Icon name="pulse" />Agenda</Link><Link className="btn btn-ghost btn-sm" to="/offres"><Icon name="bag" />Gérer mes offres</Link><span className="hint">{all.length} candidature{pl(all.length)} transmise{pl(all.length)}</span></div>
      <div className="kb">{Object.entries(J.ENT_ST).map(([k, l]) => {
        const L = all.filter((a) => a.ent.status === k);
        return (
          <section key={k} className={`kcol${over === k ? " over" : ""}`} style={{ "--kc": ENT_COLOR[k] }}
            onDragOver={(e) => { if (!drag.current) return; e.preventDefault(); setOver(k); }} onDragLeave={(e) => { if (!e.currentTarget.contains(e.relatedTarget)) setOver(null); }}
            onDrop={(e) => { e.preventDefault(); setOver(null); const id = drag.current; drag.current = null; if (id) moveTo(id, k); }}>
            <div className="kcol-h"><span>{l}</span><em>{L.length}</em></div>
            <div className="kcards">{L.length ? L.map((a, i) => (
              <article key={a.id} className={`kcard${a.withdrawn ? " wd" : ""}`} draggable={!a.withdrawn} tabIndex={0} style={{ animationDelay: `${i * 40}ms` }} aria-label={`${a.student ? a.student.name : ""}, ${a.offer.titre}`}
                onClick={() => setOpen({ id: a.id, k: Date.now() })} onKeyDown={(e) => { if (e.key === "Enter") setOpen({ id: a.id, k: Date.now() }); }}
                onDragStart={(e) => { drag.current = a.id; e.dataTransfer.effectAllowed = "move"; try { e.dataTransfer.setData("text/plain", a.id); } catch (_) {} const t = e.currentTarget; setTimeout(() => t.classList.add("dragging")); }}
                onDragEnd={(e) => { e.currentTarget.classList.remove("dragging"); setOver(null); }}>
                <div className="top"><Avatar u={stu(a)} /><div style={{ minWidth: 0 }}><b>{a.student ? a.student.name : "Compte supprimé"}</b><small>{a.offer.titre}</small></div></div>
                <div className="meta">{a.withdrawn && <span className="chip">Retirée</span>}{a.student && a.student.suId && <span className="chip">{a.student.suId}</span>}
                  {["entretien", "retenue"].includes(a.ent.status) && a.ent.interview && <span className="chip iv"><Icon name="pulse" />{new Date(a.ent.interview.at).toLocaleString(LOC(), { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" })}</span>}
                  <span className="chip">Reçue {since(a.coord.reviewed_at)}</span>{a.ent.note && <span className="chip"><Icon name="pen" />Note</span>}</div>
              </article>)) : <div className="kempty">Déposez une carte ici</div>}</div>
          </section>);
      })}</div>
      {open && <EntDetail key={open.k} id={open.id} onClose={() => setOpen(null)} onMove={(st) => moveTo(open.id, st, () => reopen(open.id))} onBook={(a) => setBook({ a, status: a.ent.status, done: () => { refresh(); reopen(a.id); } })} />}
      {book && <BookModal a={book.a} status={book.status} onClose={() => setBook(null)} onDone={() => { const d = book.done; setBook(null); d(); }} />}
      {refuse && <RefuseModal a={refuse.a} onClose={() => setRefuse(null)} onDone={() => { const d = refuse.done; setRefuse(null); d(); }} />}
    </div>
  );
}
function RefuseModal({ a, onClose, onDone }) {
  const [msg, setMsg] = useState("");
  return (
    <Modal onClose={onClose} label="Ne pas retenir ce candidat">
      <h3>Ne pas retenir ce candidat ?</h3><p>{a.student ? a.student.name : ""} · {a.offer.titre}. Le candidat est prévenu avec bienveillance ; vous pouvez ajouter un retour.</p>
      <div className="field" style={{ marginTop: 12 }}><label htmlFor="dMsg">Retour au candidat <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label><textarea className="input" id="dMsg" rows={3} style={{ minHeight: 80 }} value={msg} onChange={(e) => setMsg(e.target.value)} /></div>
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button>
        <Button variant="danger" onClick={async () => { const r = await window.SU.Jobs.entUpdate(a.id, "non_retenue", { message: msg.trim() }); if (!r.ok) return toast(r.err, "err"); toast("Décision envoyée au candidat"); onDone(); }}>Confirmer</Button></div>
    </Modal>
  );
}
const ENT_TASK = { nouvelle: "ent.cand.triage", examen: "ent.cand.triage", non_retenue: "ent.cand.triage", entretien: "ent.cand.interview", retenue: "ent.cand.hire" };
function EntDetail({ id, onClose, onMove, onBook }) {
  const SU = window.SU, J = SU.Jobs, a = J.forEntreprise().find((x) => x.id === id);
  const [note, setNote] = useState((a && a.ent.note) || ""), [noteSt, setNoteSt] = useState(""), [letter, setLetter] = useState(null), t = useRef(0);
  if (!a) return null;
  const ro = a.withdrawn, iv = a.ent.interview;
  const dossier = <>
    {a.withdrawn && <div className="decision-sum neutral">{a.closed_reason || "Le candidat a retiré sa candidature."}</div>}
    <div className="blk"><h5>Statut</h5><div className="stseg">{Object.entries(J.ENT_ST).map(([k, l]) => <button key={k} type="button" aria-pressed={a.ent.status === k} disabled={ro || !can(ENT_TASK[k])} onClick={() => onMove(k)}>{l}</button>)}</div></div>
    {["entretien", "retenue"].includes(a.ent.status) && iv && <RdvBox a={a} onEdit={() => onBook(a)} />}
    <OfferMini a={a} />
    {a.stage_code && <div className="iv-box"><Icon name="key" /><div style={{ flex: 1 }}><b>Stage académique autorisé · {a.stage_code.university || ""}</b>Code <span className="mono">{a.stage_code.code}</span> · vaut lettre officielle de stage · {a.stage_code.status === "validated_and_locked" ? "verrouillé (admission validée)" : `${a.stage_code.uses}/${a.stage_code.max} entreprises`}
      <div style={{ marginTop: 8 }}><button type="button" className="lnk" onClick={() => setLetter(a.stage_code.id)}>Voir la lettre de stage</button></div>
      <p style={{ margin: "6px 0 0", fontSize: 12, color: "var(--slate)" }}>« Retenu par l’entreprise » valide l’admission : le code est verrouillé et les autres candidatures liées sont clôturées.</p></div></div>}
    <div className="blk"><h5>{a.stage_code ? "Étape Coordination (validée par le code de stage)" : "Vérifié par la Coordination STEP-Up"}</h5>
      {a.coord.message_entreprise && <p className="letter" style={{ borderLeftColor: "var(--ok)" }}>{a.coord.message_entreprise}</p>}
      <ul className="chk ro" style={{ marginTop: 10 }}>{Object.entries(J.CHECKS).map(([k, l]) => <li key={k} className={a.coord.checklist[k] ? "" : "no"}><Icon name={a.coord.checklist[k] ? "check" : "x"} />{l}</li>)}</ul>
      <p style={{ fontSize: 12, color: "var(--slate)", margin: "8px 0 0" }}>Transmise le {fmtLong(a.coord.reviewed_at)}</p></div>
    <div className="blk"><h5>Lettre de motivation</h5><p className="letter">{a.letter}</p></div>
    <div className="field"><label htmlFor="eNote">Note privée <span style={{ color: "var(--smoke)" }}>(votre entreprise uniquement)</span></label>
      <textarea className="input" id="eNote" rows={3} style={{ minHeight: 80 }} placeholder="Impressions, points à vérifier en entretien…" value={note} readOnly={!can("ent.cand.note")}
        onChange={(e) => { const v = e.target.value; setNote(v); clearTimeout(t.current); setNoteSt("…"); t.current = setTimeout(() => { J.entUpdate(id, null, { note: v }); setNoteSt("Note enregistrée"); refresh(); }, 600); }} /><span className="hint">{noteSt}</span></div>
  </>;
  return <>
    <TabbedDrawer title="Candidature" onClose={onClose} head={<CandHead a={a}><span className={`tag tn-${ENT_TONE[a.ent.status]}`}>{J.ENT_ST[a.ent.status]}</span><span className="tag plain">{a.ref}</span></CandHead>}
      panels={[{ label: "Dossier", body: dossier }, { label: "CV", body: <CVPanel a={a} /> }, { label: `Historique (${a.history.length})`, body: <Timeline a={a} /> }]}
      foot={<><Button variant="quiet" icon="mail" onClick={() => compose({ to: ["coordination@stepup.example"], subject: `Candidature ${a.ref} · ${a.offer.titre}` })}>Écrire à la Coordination</Button>
        <Button variant="ghost" icon="mail" onClick={() => a.student && compose({ to: [a.student.email], subject: `Votre candidature · ${a.offer.titre}` })}>Écrire au candidat</Button><Button onClick={onClose}>Fermer</Button></>} />
    {letter && <LetterModal id={letter} onClose={() => setLetter(null)} />}
  </>;
}

/* ═════════════ ÉTUDIANT ═════════════ */
export function JobsStudent() {
  const SU = useSUData(), J = SU.Jobs, CT = C();
  const [sp] = useSearchParams();
  const [tab, setTab] = useState(sp.get("tab") || "offres"), [ctf, setCtf] = useState(""), [apply, setApply] = useState(null), [hist, setHist] = useState(null);
  const myRank = (SU.Ref.level(SU.current().niveau) || { rank: -1 }).rank;
  const mine = J.mine(), live = mine.filter((a) => !a.withdrawn), todo = live.filter((a) => a.coord.status === "complement").length;
  const OF = J.offers().filter((o) => !ctf || o.contrat === ctf);
  async function withdraw(id) {
    if (!(await confirmBox("Retirer cette candidature ?", "La Coordination et l’entreprise ne pourront plus la traiter. Vous pourrez postuler à nouveau.", "Retirer", true))) return;
    const r = await J.withdraw(id); toast(r.ok ? "Candidature retirée" : r.err, r.ok ? "" : "err"); refresh();
  }
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Espace étudiant</span><h1>Offres et candidatures</h1><p>Chaque candidature est vérifiée par la Coordination avant d’être transmise, avec votre CV en ligne.</p></div></div>
      <StudentCodePanel />
      <div className="jtabs" role="tablist"><button type="button" role="tab" aria-selected={tab === "offres"} onClick={() => setTab("offres")}>Offres disponibles<em>{J.offers().length}</em></button>
        <button type="button" role="tab" aria-selected={tab === "mine"} onClick={() => setTab("mine")}>Mes candidatures<em className={todo && tab !== "mine" ? "hot" : ""}>{live.length}</em></button></div>
      {tab === "offres" ? <>
        <div className="chips-f" role="group" aria-label="Type de contrat"><button type="button" aria-pressed={!ctf} onClick={() => setCtf("")}>Toutes</button>{Object.entries(CT).map(([k, l]) => <button key={k} type="button" aria-pressed={ctf === k} onClick={() => setCtf(k)}>{l}</button>)}</div>
        <div className="ofr-grid">{OF.length ? OF.map((o, i) => {
          const a = live.find((x) => x.offer_id === o.id), s = a && J.studentStatus(a), lv = SU.Ref.level(o.niveau_min);
          return (
            <article key={o.id} className="ofr" style={{ animationDelay: `${i * 60}ms` }}><div className="tags"><span className="tag role">{CT[o.contrat] || o.contrat}</span>{o.secteur && <span className="tag plain">{o.secteur}</span>}</div>
              <h3>{o.titre}</h3><div className="co">{o.entreprise} · {place(o)}{o.salaire ? " · " + o.salaire : ""}</div>
              {lv && <div className="co" style={{ fontSize: 13 }}>Niveau minimum : {lv.label}{myRank >= 0 && myRank < lv.rank && <> <span className="tag tn-warn" style={{ marginLeft: 4 }}>Au-dessus de votre niveau</span></>}</div>}
              {(o.filieres || []).length > 0 && <div className="tags">{o.filieres.map((f) => <span key={f} className="tag plain" style={{ background: "var(--mist)" }}>{f}</span>)}</div>}
              <details><summary>Missions et profil recherché</summary><p>{o.desc}{o.profil ? "\n\n" + o.profil : ""}</p></details>
              <div className="act">{a ? <><span className={`tag tn-${s.tone}`}>{s.label}</span><button type="button" className="lnk" onClick={() => setTab("mine")}>Voir le suivi</button></> : <Button size="sm" onClick={() => setApply({ o })}>Postuler</Button>}</div>
              <div className="meta"><span>Réf. {o.ref}</span><span>Jusqu’au <b>{day(o.limite)}</b></span></div></article>);
        }) : <div className="empty"><Icon name="bag" /><div>Aucune offre de ce type pour le moment.</div></div>}</div>
      </> : (mine.length ? <div style={{ display: "grid", gap: 12 }}>{mine.map((a, i) => {
        const s = J.studentStatus(a), iv = a.ent.interview, bad = a.coord.status === "refusee" || a.ent.status === "non_retenue";
        const canWithdraw = !a.withdrawn && a.coord.status !== "refusee" && !["retenue", "non_retenue"].includes(a.ent.status);
        return (
          <article key={a.id} className="app" style={{ animationDelay: `${i * 60}ms` }}>
            <div className="app-h"><div><h3>{a.offer.titre}</h3><small>{a.entreprise ? a.entreprise.name : ""} · {a.ref} · envoyée {since(a.submitted_at)}</small></div><span className={`tag tn-${s.tone}`}>{s.label}</span></div>
            {a.withdrawn ? (a.closed_reason && <div className="alert info"><Icon name="pulse" /><span>{a.closed_reason}</span></div>)
              : <ol className="stp">{STEPS.map((l, k) => <li key={l} className={bad && k === s.step ? "bad" : k < s.step || (k === s.step && s.step === 5) ? "done" : k === s.step ? "cur" : ""}>{l}</li>)}</ol>}
            {a.stage_code && <p style={{ margin: 0, fontSize: 13, color: "var(--slate)" }}><Icon name="key" /> Stage académique · code <span className="mono">{a.stage_code.code}</span> ({a.stage_code.university || ""}) · étape Coordination validée automatiquement</p>}
            {a.coord.status === "complement" && !a.withdrawn && <div className="alert info"><Icon name="pen" /><span><b style={{ fontWeight: 400 }}>La Coordination vous demande un complément :</b><br />{a.coord.motif}</span></div>}
            {a.coord.status === "refusee" && <div className="alert err"><Icon name="x" /><span>Candidature non transmise : {a.coord.motif}</span></div>}
            {["entretien", "retenue"].includes(a.ent.status) && iv && <RdvBox a={a} />}
            {a.ent.status === "retenue" && <div className="alert ok"><Icon name="check" /><span>Félicitations ! {a.entreprise ? a.entreprise.name : "L’entreprise"} a retenu votre candidature. La Coordination vous contacte pour la convention.</span></div>}
            <div className="acts">{a.coord.status === "complement" && !a.withdrawn && <Button size="sm" onClick={() => setApply({ fix: a })}>Compléter et renvoyer</Button>}
              <Button variant="quiet" size="sm" onClick={() => setHist(a)}>Historique</Button>
              {canWithdraw && <Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={() => withdraw(a.id)}>Retirer</Button>}</div>
          </article>);
      })}</div> : <div className="empty"><Icon name="inbox" /><div>Vous n’avez pas encore postulé. <button type="button" className="lnk" onClick={() => setTab("offres")}>Voir les offres</button></div></div>)}
      {apply && <ApplyModal o={apply.o} fix={apply.fix} onClose={() => setApply(null)} onDone={() => { setApply(null); setTab("mine"); refresh(); }} />}
      {hist && <Modal onClose={() => setHist(null)} label="Historique"><h3>Historique · {hist.ref}</h3><div style={{ marginTop: 16 }}><Timeline a={hist} /></div><div className="actions"><Button onClick={() => setHist(null)}>Fermer</Button></div></Modal>}
    </div>
  );
}
function ApplyModal({ o, fix, onClose, onDone }) {
  const SU = window.SU, J = SU.Jobs, cv = SU.CV.mine(), cvOk = !!(cv.updated_at && cv.personal.title), off = fix ? fix.offer : o, aca = !fix && off.contrat === "STAGE_ACA";
  const [letter, setLetter] = useState(fix ? fix.letter : ""), [ok, setOk] = useState(false), [err, setErr] = useState(""), cf = useRef(null);
  const n = letter.trim().length;
  async function go() {
    if (aca && !cf.current.ok()) { cf.current.focus(); return setErr("Code d’autorisation de stage académique invalide ou manquant."); }
    if (!fix && !ok) return setErr("Cochez l’autorisation de transmission.");
    const r = fix ? await J.resubmit(fix.id, letter) : await J.apply(off.id, letter, aca ? cf.current.get() : null);
    if (!r.ok) return setErr(r.err);
    toast(fix ? "Complément envoyé à la Coordination" : r.auto ? "Code accepté · candidature transmise directement à l’entreprise" : "Candidature envoyée · vérification par la Coordination"); onDone();
  }
  return (
    <Modal onClose={onClose} label={fix ? "Compléter ma candidature" : "Postuler"}>
      <h3>{fix ? "Compléter ma candidature" : "Postuler"}</h3>
      <div className="offer-mini" style={{ marginTop: 14 }}><b>{off.titre}</b><span>{fix ? (fix.entreprise ? fix.entreprise.name : "") : off.entreprise} · {off.lieu} · réf. {off.ref}</span></div>
      {fix && <div className="alert info" style={{ marginTop: 14 }}><Icon name="pen" /><span>{fix.coord.motif}</span></div>}
      {!fix && !aca && SU.Remote && SU.Remote.on() && (SU.Cohorte.mine() || {}).status === "brouillon" && <div className="alert warn" style={{ marginTop: 14 }}><Icon name="id" />
        <span>Les stages professionnels et les emplois sont réservés aux candidats de la Cohorte. <a className="lnk" href="#/cohorte">Déposer ma candidature</a> (elle génère aussi votre carte de membre). Sans elle, seuls les stages académiques sont ouverts.</span></div>}
      <div className="field" style={{ marginTop: 16 }}><label htmlFor="aL">Lettre de motivation</label><textarea className="input" id="aL" rows={7} placeholder="Votre motivation et vos atouts pour ce poste." value={letter} onChange={(e) => setLetter(e.target.value)} />
        <span className={`counter${n >= 100 ? " ok" : ""}`}>{n < 100 ? `${n} / 100 caractères minimum` : `${n} caractères`}</span></div>
      <div className="cv-attach" style={{ marginTop: 12 }}><Icon name="id" /><div style={{ flex: 1 }}><b>Votre CV STEP-Up sera joint</b>{cvOk ? `Version ${cv.version || 0}, mise à jour ${since(cv.updated_at)}. La version la plus récente est toujours transmise.` : <span style={{ color: "var(--warn)" }}>CV en ligne incomplet : la Coordination risque de demander un complément.</span>}</div>
        <Link className="btn btn-quiet btn-sm" to="/cv" onClick={onClose}>{cvOk ? "Vérifier" : "Compléter"}</Link></div>
      {aca && <div style={{ marginTop: 14 }}><CodeField ref={cf} offer={off} /></div>}
      {!fix && <label className="check" style={{ marginTop: 14 }}><input type="checkbox" checked={ok} onChange={(e) => setOk(e.target.checked)} />{aca ? "J’accepte que ma candidature, mon CV et ma lettre de stage soient transmis à l’entreprise." : "J’accepte que la Coordination STEP-Up vérifie ma candidature et la transmette à l’entreprise avec mon CV."}</label>}
      <ErrBox msg={err} />
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={go}>{fix ? "Renvoyer à la Coordination" : "Envoyer ma candidature"}</Button></div>
    </Modal>
  );
}

/* ═════════════ ENTREPRISE · MES OFFRES (créer, modifier, publier, clôturer) ═════════════ */
export function Offers() {
  const SU = useSUData(), J = SU.Jobs, CT = C();
  const [sp] = useSearchParams();
  const [tab, setTab] = useState(sp.get("tab") || "all"), [edit, setEdit] = useState(sp.get("new") ? { o: null } : null);
  const all = J.myOffers().sort((a, b) => (b.updated_at || b.created_at || "").localeCompare(a.updated_at || a.created_at || ""));
  const n = (k) => (k === "all" ? all.length : all.filter((o) => o.statut === k).length);
  const L = all.filter((o) => tab === "all" || o.statut === tab), today = new Date().toISOString().slice(0, 10);
  const mineById = (id) => J.myOffers().find((o) => o.id === id);
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Entreprise partenaire</span><h1>Mes offres</h1><p>Créez, publiez, puis clôturez vos offres d’emploi et de stage.</p></div>{can("ent.offres.edit") && <Button icon="plus" onClick={() => setEdit({ o: null })}>Nouvelle offre</Button>}</div>
      <div className="jtabs" role="tablist">{[["all", "Toutes"], ["publiee", "Publiées"], ["brouillon", "Brouillons"], ["cloturee", "Clôturées"]].map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em>{n(k)}</em></button>)}</div>
      {L.length ? <div className="ofr-grid">{L.map((o, i) => {
        const s = J.offerStats(o.id), expired = o.statut === "publiee" && o.limite && o.limite < today, lv = SU.Ref.level(o.niveau_min);
        return (
          <article key={o.id} className="ofr" style={{ animationDelay: `${i * 50}ms` }}>
            <div className="tags"><span className={`tag tn-${OFF_ST[o.statut][1]}`}>{OFF_ST[o.statut][0]}</span><span className="tag role">{CT[o.contrat] || "Contrat à préciser"}</span>{expired && <span className="tag tn-warn">Date limite dépassée</span>}</div>
            <h3>{o.titre}</h3><div className="co">{place(o) || "Lieu à préciser"} · {lv ? lv.label : "niveau à préciser"}</div>
            <div className="ostats"><span><b>{s.total}</b>candidatures</span><span><b>{s.transmises}</b>transmises</span><span><b>{s.retenues}</b>retenues</span></div>
            <div className="act">
              {o.statut !== "cloturee" && can("ent.offres.edit") && <Button variant="ghost" size="sm" icon="pen" onClick={() => setEdit({ o: mineById(o.id) })}>Modifier</Button>}
              {o.statut === "brouillon" && can("ent.offres.publish") && <Button size="sm" onClick={async () => { const r = await J.setOfferStatus(o.id, "publiee"); if (!r.ok) { toast(r.err, "err"); setEdit({ o: mineById(o.id) }); return; } toast("Offre publiée · visible par les étudiants"); refresh(); }}>Publier</Button>}
              {o.statut === "publiee" && can("ent.offres.publish") && <Button variant="quiet" size="sm" onClick={async () => { if (await confirmBox("Clôturer cette offre ?", "Les étudiants ne pourront plus postuler. Les candidatures reçues restent traitables.", "Clôturer")) { const r = await J.setOfferStatus(o.id, "cloturee"); if (!r.ok) return toast(r.err, "err"); toast("Offre clôturée"); refresh(); } }}>Clôturer</Button>}
              {o.statut === "cloturee" && can("ent.offres.publish") && <Button variant="quiet" size="sm" onClick={async () => { const r = await J.setOfferStatus(o.id, "publiee"); toast(r.ok ? "Offre rouverte" : r.err, r.ok ? "" : "err"); refresh(); }}>Rouvrir</Button>}
              {can("ent.offres.edit") && <Button variant="quiet" size="sm" onClick={() => { const x = mineById(o.id); setEdit({ o: { ...x, id: null, titre: x.titre + " (copie)", statut: "brouillon", limite: "" } }); }}>Dupliquer</Button>}
              {s.total > 0 && <Link className="btn btn-quiet btn-sm" to={`/candidatures?offer=${o.id}`}>Candidatures</Link>}
              {o.statut === "brouillon" && !s.total && can("ent.offres.delete") && <Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={async () => { if (await confirmBox("Supprimer ce brouillon ?", "Cette action est irréversible.", "Supprimer", true)) { const r = await J.deleteOffer(o.id); toast(r.ok ? "Brouillon supprimé" : r.err, r.ok ? "" : "err"); refresh(); } }}>Supprimer</Button>}
            </div>
            <div className="meta"><span>Réf. {o.ref}</span><span>{o.limite ? <>Jusqu’au <b>{day(o.limite)}</b></> : "Sans date limite"}</span></div>
          </article>);
      })}</div> : <div className="empty"><Icon name="bag" /><div>Aucune offre ici. <button type="button" className="lnk" onClick={() => setEdit({ o: null })}>Créer une offre</button></div></div>}
      {edit && <OfferEditor o={edit.o} onClose={() => setEdit(null)} onSaved={(publish) => { setEdit(null); if (publish) setTab("publiee"); refresh(); }} />}
    </div>
  );
}
const CT_HINT = { CDI: "Contrat à durée indéterminée", CDD: "Contrat à durée déterminée", STAGE_ACA: "Validation du cursus (volet 2A)", STAGE_PRO: "Immersion et pré-embauche (volet 2B)", PREMIER: "Réservé aux jeunes diplômés" };
function OfferEditor({ o: o0, onClose, onSaved }) {
  const SU = window.SU, J = SU.Jobs, me = SU.current(), isNew = !o0 || !o0.id;
  const o = o0 || { contrat: "", pays: me.pays || "CD", ville: me.ville || "", filieres: [], statut: "brouillon" };
  const [f, setF] = useState({ titre: o.titre || "", contrat: o.contrat || "", desc: o.desc || "", profil: o.profil || "", limite: o.limite || "", salaire: o.salaire || "" });
  const set = (k) => (e) => { const v = e.target.value; setF((x) => ({ ...x, [k]: v })); };
  const [err, setErr] = useState(""), lvl = useRef(null), fil = useRef(null), loc = useRef(null), errRef = useRef(null);
  const min = inDays(1), n = f.desc.trim().length, st = OFF_ST[o.statut || "brouillon"];
  async function go(publish) {
    if (publish || o.statut === "publiee") { lvl.current.validate(); fil.current.validate(); loc.current.validate(); }
    const g = loc.current.get();
    const r = await J.saveOffer({ id: isNew ? null : o.id, ...f, niveau_min: lvl.current.get(), filieres: fil.current.get(), pays: g.country, ville: g.city }, publish);
    if (!r.ok) { setErr(r.err); setTimeout(() => errRef.current && errRef.current.scrollIntoView({ block: "nearest", behavior: "smooth" }), 0); return; }
    toast(publish ? "Offre publiée · visible par les étudiants" : o.statut === "publiee" ? "Offre mise à jour" : "Brouillon enregistré"); onSaved(publish);
  }
  return (
    <Drawer className="wide" title={isNew ? "Nouvelle offre" : "Modifier l’offre"} onClose={onClose}
      foot={<><span className={`tag tn-${st[1]}`} style={{ marginRight: "auto" }}>{st[0]}</span><Button variant="quiet" onClick={onClose}>Annuler</Button>
        {o.statut === "publiee" ? <Button onClick={() => go(false)}>Enregistrer les modifications</Button> : <><Button variant="ghost" onClick={() => go(false)}>Enregistrer le brouillon</Button>{can("ent.offres.publish") && <Button onClick={() => go(true)}>Publier l’offre</Button>}</>}</>}>
      <div className="field"><label htmlFor="oT">Titre du poste <span className="cb-req">*</span></label><input className="input" id="oT" value={f.titre} onChange={set("titre")} placeholder="Ex. Assistant(e) comptable" data-autofocus /></div>
      <div className="field"><span className="flabel">Type de contrat / opportunité <span className="cb-req">*</span></span><div className="ctype" role="radiogroup">
        {Object.entries(C()).map(([k, l]) => <label key={k}><input type="radio" name="oC" value={k} checked={f.contrat === k} onChange={set("contrat")} /><b>{l}</b><small>{CT_HINT[k]}</small></label>)}</div></div>
      <div className="field"><label htmlFor="oD">Description détaillée <span className="cb-req">*</span></label><textarea className="input" id="oD" rows={6} placeholder="Missions, environnement, conditions…" value={f.desc} onChange={set("desc")} />
        <span className={`counter${n >= 50 ? " ok" : ""}`}>{n < 50 ? `${n} / 50 caractères minimum` : `${n} caractères`}</span></div>
      <div className="field"><label htmlFor="oP">Profil recherché</label><textarea className="input" id="oP" rows={3} style={{ minHeight: 80 }} value={f.profil} onChange={set("profil")} /></div>
      <IncrementalSelect ref={lvl} label="Niveau d’étude minimum requis" required value={o.niveau_min || null} items={SU.Ref.levels().map((l) => ({ value: l.id, label: l.label, hint: l.hint, keys: l.keys }))} />
      <AssistedInput ref={fil} label="Filières ciblées" required multiple value={o.filieres || []} source={() => SU.Ref.fields().map((x) => x.name)} placeholder="Ajoutez une ou plusieurs filières…" hint="Choisissez dans la liste ou ajoutez une filière (elle sera normalisée)." />
      <CountryCitySelect ref={loc} country={o.pays || "CD"} city={o.ville || o.lieu || ""} required labels={{ country: "Pays du poste", city: "Ville" }} autoFocusCity={false} />
      <div className="grid2"><div className="field"><label htmlFor="oLim">Date limite de candidature <span className="cb-req">*</span></label><input className="input" type="date" id="oLim" min={min} value={f.limite} onChange={set("limite")} /></div>
        <div className="field"><label htmlFor="oS">Rémunération <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label><input className="input" id="oS" value={f.salaire} onChange={set("salaire")} placeholder="Ex. 650 à 800 USD / mois" /></div></div>
      <div ref={errRef}><ErrBox msg={err} /></div>
    </Drawer>
  );
}

/* ═════════════ AGENDA (entreprise, étudiant, Coordination) ═════════════ */
function RdvCard({ r, i, role, today, onCancel }) {
  return (
    <article className={`rdv${r.status === "annule" ? " off" : ""} k-${r.kind}`} style={{ animationDelay: `${i * 40}ms` }}>
      <div className="rdv-t"><b>{r.start}</b><span>{r.end}</span></div>
      <div className="rdv-b"><div className="tags"><span className={`tag ${r.kind === "convocation" ? "tn-ok" : "tn-info"}`}>{r.kind === "convocation" ? "Convocation · retenu" : "Entretien"}</span>{r.status === "annule" && <span className="tag tn-err">Annulé</span>}<span className="tag plain">{r.ref || ""}</span></div>
        <h3>{role === "etudiant" ? r.entreprise : r.student}</h3><small>{r.offer || ""}{role === "coordination" || role === "superadmin" ? " · " + r.entreprise : ""}</small>
        <p className="rdv-l">{r.mode === "visio" ? <><Icon name="ext" /><a href={r.lieu.lien} target="_blank" rel="noopener">{r.lieu.lien}</a></> : <><Icon name="home" />{r.lieu.adresse}{r.lieu.salle ? " · " + r.lieu.salle : ""}<br /><Icon name="user" />{r.lieu.contact}{r.lieu.contact_tel ? " · " + r.lieu.contact_tel : ""}</>}</p>
        <details><summary>Note de convocation</summary><p style={{ whiteSpace: "pre-wrap" }}>{r.note}</p></details>
        {r.status === "annule" ? <p style={{ fontSize: 13, color: "var(--err)" }}>Motif : {r.cancel_motif || ""}</p>
          : <div className="act"><Button variant="ghost" size="sm" icon="dl" onClick={() => downloadIcs(r.id)}>Ajouter à mon agenda (.ics)</Button>
            {role !== "etudiant" && r.date >= today && can(role === "entreprise" ? "ent.agenda.manage" : "coord.agenda.manage") && <Button variant="quiet" size="sm" onClick={() => onCancel(r.id)}>Annuler</Button>}
            {role === "entreprise" ? <Link className="btn btn-quiet btn-sm" to={`/candidatures?id=${r.application_id}`}>Candidature</Link> : role === "etudiant" ? <Link className="btn btn-quiet btn-sm" to="/emplois?tab=mine">Suivi</Link> : null}</div>}
      </div>
    </article>
  );
}
function RdvGroup({ L, ...p }) {
  const by = {}; L.forEach((r) => (by[r.date] = by[r.date] || []).push(r));
  return Object.entries(by).map(([d, rs]) => <div key={d} className="ag-day"><h4>{new Date(d + "T12:00").toLocaleDateString(LOC(), { weekday: "long", day: "numeric", month: "long", year: "numeric" })}</h4>{rs.map((r, i) => <RdvCard key={r.id} r={r} i={i} {...p} />)}</div>);
}
export function Agenda() {
  const SU = useSUData(), me = SU.current(), role = me.role;
  const all = SU.Agenda.mine().filter((r) => r.status !== "remplace"), today = isoDate(new Date());
  const [view, setView] = useState(() => { const f = all.find((r) => r.date >= today && r.status === "confirme"); return f ? new Date(f.date + "T12:00") : new Date(); });
  const [sel, setSel] = useState(null), [cancel, setCancel] = useState(null);
  const R = all.filter((r) => r.status === "confirme"), y = view.getFullYear(), mo = view.getMonth(), first = new Date(y, mo, 1), off = (first.getDay() + 6) % 7, nDays = new Date(y, mo + 1, 0).getDate();
  const A = all.filter((r) => !sel || r.date === sel), up = A.filter((r) => r.date >= today && r.status === "confirme"), past = A.filter((r) => r.date < today || r.status === "annule");
  const gp = { role, today, onCancel: setCancel };
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">{role === "etudiant" ? "Espace étudiant" : role === "entreprise" ? "Entreprise partenaire" : "Coordination"}</span><h1>{role === "etudiant" ? "Mes rendez-vous" : "Agenda des rendez-vous"}</h1>
        <p>{role === "etudiant" ? "Entretiens et convocations fixés par les entreprises." : role === "entreprise" ? "Rendez-vous planifiés avec vos candidats, partagés avec chacun." : "Tous les rendez-vous planifiés par les entreprises."}</p></div></div>
      <div className="ag">
        <aside className="ag-cal card"><div className="bk-mh"><button type="button" className="mini" aria-label="Mois précédent" onClick={() => setView(new Date(y, mo - 1, 1))}>‹</button><b>{first.toLocaleDateString(LOC(), { month: "long", year: "numeric" })}</b><button type="button" className="mini" aria-label="Mois suivant" onClick={() => setView(new Date(y, mo + 1, 1))}>›</button></div>
          <div className="bk-dow">{["L", "M", "M", "J", "V", "S", "D"].map((d, i) => <span key={i}>{d}</span>)}</div>
          <div className="bk-days">{[...Array(off)].map((_, i) => <span key={"o" + i} />)}{[...Array(nDays)].map((_, i) => {
            const ds = `${y}-${pad2(mo + 1)}-${pad2(i + 1)}`, k = R.filter((r) => r.date === ds);
            return <button key={ds} type="button" className={`${ds === sel ? "on" : ""} ${ds === today ? "today" : ""}`} aria-pressed={ds === sel} onClick={() => setSel(sel === ds ? null : ds)}>{i + 1}{k.length > 0 && <i className={k.some((r) => r.kind === "convocation") ? "c" : "e"} />}</button>;
          })}</div>
          {sel && <button type="button" className="lnk" style={{ marginTop: 12, fontSize: 13 }} onClick={() => setSel(null)}>Voir tous les rendez-vous</button>}</aside>
        <section>
          {up.length ? <RdvGroup L={up} {...gp} /> : <div className="empty"><Icon name="pulse" /><div>{sel ? "Aucun rendez-vous ce jour." : "Aucun rendez-vous à venir."}</div></div>}
          {past.length > 0 && <details className="ag-past"><summary>Rendez-vous passés ou annulés ({past.length})</summary><RdvGroup L={past.slice().reverse()} {...gp} /></details>}
        </section>
      </div>
      {cancel && <CancelModal id={cancel} onClose={() => setCancel(null)} />}
    </div>
  );
}
function CancelModal({ id, onClose }) {
  const [t, setT] = useState(""), [err, setErr] = useState("");
  return (
    <Modal onClose={onClose} label="Annuler ce rendez-vous">
      <h3>Annuler ce rendez-vous ?</h3><p>Le candidat est prévenu dans sa messagerie STEP-Up.</p>
      <div className="field" style={{ marginTop: 12 }}><label htmlFor="cM">Motif <span className="cb-req">*</span></label><textarea className="input" id="cM" rows={3} style={{ minHeight: 70 }} value={t} onChange={(e) => setT(e.target.value)} /></div>
      <ErrBox msg={err} style={{ marginTop: 10 }} />
      <div className="actions"><Button variant="quiet" onClick={onClose}>Retour</Button>
        <Button variant="danger" onClick={async () => { const r = await window.SU.Agenda.cancel(id, t); if (!r.ok) return setErr(r.err); onClose(); toast("Rendez-vous annulé · candidat prévenu"); refresh(); }}>Annuler le rendez-vous</Button></div>
    </Modal>
  );
}
