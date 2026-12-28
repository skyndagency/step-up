/* « Mon auditoire » : valve d'une promotion, animée par son chef de promotion (API /api/auditoires, docs/auditoires.md).
   - Chaque année, l'étudiant confirme sa promotion (établissement, filière, promotion, groupe).
   - Il demande l'accès avec le MATRICULE de son chef ; l'application vérifie qu'ils sont de la même promotion.
   - Il peut aussi se porter candidat chef : la Coordination STEP-Up valide.
   - Membres : communiqués du chef (PDF, JPEG ou post-it). Chef / adjoint : demandes à valider, membres, publication. */
import React, { useEffect, useRef, useState } from "react";
import { Button, Icon, VACATIONS, VacationPick } from "../components/ui.jsx";
import { campaignLink, drawQr } from "./Campagnes.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { UniversityAutocomplete, AssistedInput } from "../components/combo.jsx";
import { day, fmt } from "../lib/format.js";
import { ActivationAsk } from "./Activations.jsx";

const api = () => window.SUApi;
const size = (b) => (b >= 1048576 ? (b / 1048576).toFixed(1).replace(".", ",") + " Mo" : Math.max(1, Math.round(b / 1024)) + " Ko");
const COLORS = { jaune: "Jaune", rose: "Rose", vert: "Vert", bleu: "Bleu", lilas: "Lilas" };

function useApi(path, deps = []) {
  const [st, setSt] = useState({ loading: true });
  const load = async () => { const r = await api().get(path); setSt(r.ok ? { data: r.data } : { err: (r.data && r.data.detail) || "Serveur injoignable.", status: r.status }); };
  useEffect(() => { load(); }, deps); // eslint-disable-line react-hooks/exhaustive-deps
  return [st, load];
}

/* ── 1. Profil d'auditoire : confirmation annuelle de la promotion ── */
function ProfileForm({ me, onDone, second }) {
  const SU = window.SU, u = SU.current(), P = me.profile;
  const localUni = u.university_id && SU.Ref.university(u.university_id);
  const [promo, setPromo] = useState(P.suggestion || P.promotion || ""), [groupe, setGroupe] = useState(P.groupe || ""), [err, setErr] = useState("");
  const [vac, setVac] = useState(P.vacation || u.vacation || "");
  const [edit, setEdit] = useState(!P.promotion || P.missing.length > 0);
  const uni = useRef(null), fil = useRef(null);
  const save = async (promotion) => {
    setErr("");
    let university = P.university || (localUni && localUni.name) || "", filiere = P.filiere || u.filiere || "";
    if (edit) {
      const x = uni.current && uni.current.get();
      if (x) university = x.other ? x.other.name : ((SU.Ref.university(x.university_id) || {}).name || "");
      filiere = (fil.current && fil.current.get()) || filiere;
    }
    if (promotion !== "dip" && !vac) return setErr("Choisissez votre vacation : jour ou soir.");
    const r = await api().send("POST", "/auditoires/profile/", { university, filiere, promotion: promotion || promo, groupe, vacation: vac });
    if (!r.ok) return setErr(r.err);
    toast(promotion === "dip" ? "Bonne continuation !" : `Promotion confirmée pour ${me.year}`); onDone();
  };
  const label = (k) => me.promotions[k] || k;
  return (
    <section className="aud-card">
      <div className="aud-t"><span className="eyebrow">Année académique {me.year}</span><h2>{second ? "Votre CP n’est pas encore sur STEP-Up ?" : "Confirmez votre promotion"}</h2>
        <p>{second ? "Remplissez vous-même votre promotion. Elle sera corrigée plus tard comme celle de votre CP. " : ""}Votre auditoire dépend de votre promotion exacte. L’application l’utilise pour vérifier que vous rejoignez bien la valve de votre promotion.</p></div>
      {P.promotion && !edit && (
        <div className="aud-choice">
          <p className="muted">Profil de l’an passé : <b>{label(P.promotion)} {P.filiere}</b>{P.vacation ? ` · ${VACATIONS[P.vacation]}` : ""}{P.groupe ? ` · ${P.groupe}` : ""} — {P.university}</p>
          <div className="aud-row">
            {P.suggestion && P.suggestion !== P.promotion && <Button onClick={() => save(P.suggestion)}>Je passe en {label(P.suggestion)}</Button>}
            <Button variant="ghost" onClick={() => save(P.promotion)}>{P.suggestion !== P.promotion ? `Je redouble (${label(P.promotion)})` : `Je reste en ${label(P.promotion)}`}</Button>
            <Button variant="quiet" onClick={() => save("dip")}>J’ai terminé mes études</Button>
            <Button variant="quiet" onClick={() => setEdit(true)}>Corriger mon profil</Button>
          </div>
        </div>)}
      {edit && (
        <div className="aud-form">
          <UniversityAutocomplete ref={uni} value={u.university_id || null} required />
          <AssistedInput ref={fil} label="Filière" required value={P.filiere || u.filiere || ""} source={() => SU.Ref.fields().map((x) => x.name)} createHint="Nouvelle filière" />
          <div className="g2">
            <div className="field"><label htmlFor="audPromo">Promotion <span className="cb-req">*</span></label>
              <select id="audPromo" className="input" value={promo} onChange={(e) => setPromo(e.target.value)}>
                <option value="">Choisir…</option>{Object.entries(me.promotions).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></div>
            <div className="field"><label htmlFor="audGrp">Groupe <span className="muted">(facultatif)</span></label>
              <input id="audGrp" className="input" value={groupe} maxLength={40} onChange={(e) => setGroupe(e.target.value)} placeholder="Ex. Groupe A" /></div>
          </div>
          <VacationPick id="audVac" value={vac} onChange={setVac} />
          <div><Button onClick={() => save()} disabled={!promo}>Confirmer ma promotion</Button></div>
        </div>)}
      <ErrBox msg={err} />
    </section>
  );
}

/* ── 2. Sans auditoire : demande par matricule du chef, ou candidature de chef ── */
/** Mon CP est la référence : son matricule ou son numéro remplit et corrige la promotion de l'étudiant. */
function CpCard({ me, onDone }) {
  const [mat, setMat] = useState(""), [err, setErr] = useState(""), P = me.profile;
  const [prev, setPrev] = useState(null);
  const look = async () => { setErr(""); setPrev(null); const r = await api().send("POST", "/auditoires/lookup/", { q: mat.trim() }); if (!r.ok) return setErr(r.err); setPrev(r.data); };
  const ask = async () => { setErr(""); const r = await api().send("POST", "/auditoires/requests/", { q: mat.trim(), confirm: true }); if (!r.ok) return setErr(r.err); toast(`Demande envoyée à ${r.data.chef}`); setMat(""); setPrev(null); onDone(); };
  return (
    <section className="card">
      <div className="ci"><Icon name="users" /></div>
      <h2>Rejoindre l’auditoire de ma promotion</h2>
      {me.pending_request ? <>
        <p className="muted">Votre demande est en attente de validation par <b>{me.pending_request.chef}</b> (envoyée le {day(me.pending_request.created_at)}).</p>
        <span className="tag tn-warn">Demande en attente</span></> : <>
        <p className="muted">Saisissez le matricule STEP-Up de votre CP (chef de promotion) ou son numéro de téléphone. Votre promotion, votre filière et votre niveau suivront les siens, puis il valide votre entrée. S’il affiche un QR code, scannez-le avec votre téléphone.</p>
        <div className="field"><label htmlFor="audMat">Matricule STEP-Up ou téléphone du CP</label>
          <div className="aud-row"><input id="audMat" className="input mono" value={mat} onChange={(e) => { setMat(e.target.value.toUpperCase()); setPrev(null); }} placeholder="ETU-27-12345 ou 0820 000 000" />
            <Button onClick={look} disabled={mat.trim().length < 6}>Rechercher mon CP</Button></div></div>
        {prev && <div className="aud-prev" role="dialog" aria-label="Confirmer votre CP">
          <p>Le CP que vous avez demandé s’appelle <b>{prev.chef}</b> ({prev.role.toLowerCase()}), de la promotion <b>{prev.promotion} {prev.filiere}</b>{prev.vacation ? ` · ${prev.vacation}` : ""}{prev.groupe ? ` · ${prev.groupe}` : ""}, à <b>{prev.university}</b> · {prev.members} membre{prev.members > 1 ? "s" : ""}.</p>
          {!prev.same_university ? <div className="alert warn"><Icon name="shield" /><span>Ce CP est d’un autre établissement que le vôtre ({P.university}). Vérifiez le matricule ou le numéro.</span></div> : <>
            {prev.corrections.length > 0 && <div className="aud-fix"><b>Votre profil sera corrigé comme celui de votre CP :</b>
              <ul>{prev.corrections.map((c) => <li key={c.field}>{c.field} : <s>{c.mine}</s> → <b>{c.his}</b></li>)}</ul></div>}
            <p style={{ margin: "8px 0" }}><b>Voulez-vous confirmer ?</b></p>
            <div className="aud-row"><Button onClick={ask} busyLabel="Envoi…">Oui, c’est mon CP</Button><Button variant="quiet" onClick={() => setPrev(null)}>Non</Button></div></>}
        </div>}
        <ErrBox msg={err} /></>}
    </section>
  );
}

function Join({ me, onDone }) {
  const [motiv, setMotiv] = useState(""), [err2, setErr2] = useState("");
  const P = me.profile, label = me.promotions[P.promotion] || P.promotion;
  const apply = async () => { setErr2(""); const r = await api().send("POST", "/auditoires/candidature/", { motivation: motiv }); if (!r.ok) return setErr2(r.err); toast("Candidature envoyée à la Coordination STEP-Up"); onDone(); };
  return (
    <>
      <div className="aud-me"><Icon name="id" /><span>Votre promotion {me.year} : <b>{label} {P.filiere}</b>{P.vacation ? ` · ${VACATIONS[P.vacation]}` : ""}{P.groupe ? ` · ${P.groupe}` : ""} — {P.university} · votre matricule : <b className="mono">{me.matricule}</b></span></div>
      {me.last_declined && <div className="alert err" role="alert">Votre demande pour « {me.last_declined.auditoire} » a été refusée. Motif : {me.last_declined.motif}</div>}
      <div className="aud-on">
        <CpCard me={me} onDone={onDone} />
        <section className="card">
          <div className="ci"><Icon name="shield" /></div>
          <h2>Devenir chef de promotion</h2>
          {me.candidature && me.candidature.status === "pending" ? <><p className="muted">Votre candidature est en cours d’examen par la Coordination STEP-Up.</p><span className="tag tn-warn">En attente</span></>
            : <>
              {me.candidature && me.candidature.status === "rejected" && <div className="alert err">Candidature refusée{me.candidature.note ? ` : ${me.candidature.note}` : ""}.</div>}
              <p className="muted">Le chef valide les demandes de ses camarades et publie les communiqués de la promotion. La Coordination STEP-Up valide chaque chef, pour une année.</p>
              <div className="field"><label htmlFor="audMot">Motivation <span className="muted">(facultative)</span></label><textarea id="audMot" className="input" rows={2} maxLength={500} value={motiv} onChange={(e) => setMotiv(e.target.value)} /></div>
              <ErrBox msg={err2} />
              <div><Button variant="ghost" onClick={apply}>Me porter candidat</Button></div></>}
        </section>
        <ActivationAsk kinds={["auditoire"]} />
      </div>
    </>
  );
}

/* ── 3. Chef / adjoint : demandes à valider et membres ── */
/** Chef / adjoint : campagne de 72 heures (lien + QR code à afficher dans l'auditoire). Les étudiants qui scannent
    s'inscrivent avec les informations de la promotion déjà remplies ; leurs demandes arrivent ici, à valider. */
function ChefCampaign() {
  const [st, load] = useApi("/auditoires/campagne/");
  const [now, setNow] = useState(Date.now()), cnv = useRef(null), [qrErr, setQrErr] = useState("");
  const c = st.data && st.data.campaign, open = c && c.state === "open";
  useEffect(() => { const t = setInterval(() => setNow(Date.now()), 30000); return () => clearInterval(t); }, []);
  useEffect(() => { if (open && cnv.current) drawQr(cnv.current, campaignLink(c.code)).catch(() => setQrErr("QR code indisponible hors ligne : le lien reste utilisable.")); }, [open, c && c.code]);
  if (!st.data) return null;
  const start = async () => { const r = await api().send("POST", "/auditoires/campagne/", {}); if (!r.ok) return toast(r.err, "err"); toast("Campagne lancée pour 72 heures"); load(); };
  const left = open ? Math.max(0, new Date(c.ends_at) - now) : 0, h = Math.floor(left / 36e5), mn = Math.floor((left % 36e5) / 6e4);
  const link = c ? campaignLink(c.code) : "";
  const poster = () => {
    const w = window.open("", "_blank"); if (!w) return toast("Autorisez les fenêtres pour imprimer l’affiche.", "err");
    const img = cnv.current.toDataURL("image/png");
    w.document.write(`<!doctype html><meta charset="utf-8"><title>Campagne d’auditoire · STEP-Up</title><style>body{font-family:system-ui,sans-serif;color:#061b31;text-align:center;margin:48px;font-weight:300}h1{font-weight:300;font-size:34px;margin:0 0 8px}p{font-size:18px;margin:6px 0}img{width:320px;height:320px;margin:24px auto;display:block}.c{font-family:monospace;font-size:22px;letter-spacing:.15em}</style>
      <p style="color:#533afd;letter-spacing:.12em">STEP-UP · MON AUDITOIRE</p><h1>Rejoignez l’auditoire de votre promotion</h1><p>Scannez avec votre téléphone : inscription en une minute, votre CP valide votre entrée.</p>
      <img src="${img}" alt=""><p>${link}</p><p class="c">${c.code}</p><p>Valable jusqu’au ${new Date(c.ends_at).toLocaleString("fr-FR", { dateStyle: "long", timeStyle: "short" })}</p><script>onload=()=>print()<\/script>`);
    w.document.close();
  };
  return (
    <div className="aud-req aud-camp">
      <b>Campagne de l’auditoire (72 heures)</b>
      {!open ? <>
        <p className="muted" style={{ margin: 0 }}>Affichez un QR code dans l’auditoire : vos camarades scannent, s’inscrivent avec les informations de la promotion déjà remplies, et leurs demandes arrivent ici pour validation.{c ? ` Dernière campagne terminée le ${day(c.ends_at)} (${c.signups} étudiant${c.signups > 1 ? "s" : ""}).` : ""}</p>
        <div><Button icon="send" onClick={start} busyLabel="Lancement…">Lancer une campagne de 72 heures</Button></div></> : <>
        <p className="muted" style={{ margin: 0 }}>En cours · encore <b>{h} h {String(mn).padStart(2, "0")}</b> · {c.signups} étudiant{c.signups > 1 ? "s" : ""} identifié{c.signups > 1 ? "s" : ""} · {c.pending} demande{c.pending > 1 ? "s" : ""} à valider</p>
        <div className="aud-camp-qr"><canvas ref={cnv} width="220" height="220" aria-label="QR code de la campagne de l’auditoire" />
          <div><input className="input mono" value={link} readOnly onFocus={(e) => e.target.select()} aria-label="Lien de la campagne" />
            <div className="aud-row"><Button size="sm" onClick={() => navigator.clipboard.writeText(link).then(() => toast("Lien copié"))}>Copier le lien</Button>
              <Button size="sm" variant="quiet" icon="book" onClick={poster} disabled={!!qrErr}>Imprimer l’affiche</Button></div>
            <ErrBox msg={qrErr} /></div></div></>}
    </div>
  );
}

function Manage({ onChange }) {
  const [st, load] = useApi("/auditoires/manage/");
  const [open, setOpen] = useState(false);
  if (!st.data) return null;
  const { requests, members, role } = st.data;
  const decide = async (r, accept) => {
    let motif = "";
    if (!accept) { motif = window.prompt(`Motif du refus pour ${r.name} :`, "") || ""; if (!motif.trim()) return toast("Indiquez un motif de refus.", "err"); }
    const x = await api().send("POST", `/auditoires/requests/${r.id}/decide/`, { accept, motif });
    if (!x.ok) return toast(x.err, "err");
    toast(accept ? `${r.name} a rejoint l’auditoire` : "Demande refusée"); load(); onChange();
  };
  const member = async (m, action) => {
    const ok = action === "remove" ? await confirmBox("Retirer ce membre ?", `${m.name} n’aura plus accès à l’auditoire.`, "Retirer", true) : true;
    if (!ok) return;
    const x = await api().send("POST", `/auditoires/members/${m.id}/${action}/`, {});
    if (!x.ok) return toast(x.err, "err"); toast(action === "remove" ? "Membre retiré" : "Rôle mis à jour"); load(); onChange();
  };
  return (
    <div className="aud-req">
      <b>Demandes à valider {requests.length > 0 && <span className="count">{requests.length}</span>}</b>
      {requests.length === 0 ? <p className="muted" style={{ margin: 0 }}>Aucune demande en attente.</p> : requests.map((r) => (
        <div key={r.id} className="aud-li"><span><b>{r.name}</b> <span className="mono muted">{r.matricule}</span><small className="muted"> · {fmt(r.created_at)}</small></span><span className="sp" />
          <Button size="sm" onClick={() => decide(r, true)}>Accepter</Button><Button variant="quiet" size="sm" onClick={() => decide(r, false)}>Refuser</Button></div>))}
      <button type="button" className="lnk aud-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>{open ? "Masquer les membres" : `Voir les membres (${members.length})`}</button>
      {open && <ul className="aud-members">{members.map((m) => (
        <li key={m.id}><span className="av">{m.name.split(" ").map((x) => x[0]).join("").slice(0, 2).toUpperCase()}</span>
          <div><b>{m.name}{m.role !== "membre" ? ` · ${m.role === "chef" ? "chef de promotion" : "chef adjoint"}` : ""}</b><small className="mono">{m.matricule}</small></div><span className="sp" />
          {role === "chef" && m.role !== "chef" && <><Button variant="quiet" size="sm" onClick={() => member(m, "adjoint")}>{m.role === "adjoint" ? "Retirer adjoint" : "Nommer adjoint"}</Button>
            <Button variant="quiet" size="sm" onClick={() => member(m, "remove")}>Retirer</Button></>}</li>))}</ul>}
    </div>
  );
}

/* ── 4. Communiqués : PDF, JPEG, post-it ── */
function useFileUrl(c) {
  const [u, setU] = useState(null);
  useEffect(() => {
    if (c.kind !== "file" || c.file_kind !== "jpeg") return;
    let alive = true, url;
    api().blob(`/auditoires/communiques/${c.id}/`).then((r) => { if (alive && r.ok) { url = URL.createObjectURL(r.blob); setU(url); } });
    return () => { alive = false; if (url) URL.revokeObjectURL(url); };
  }, [c.id]); // eslint-disable-line react-hooks/exhaustive-deps
  return u;
}
async function openFile(c, download) {
  const r = await api().blob(`/auditoires/communiques/${c.id}/${download ? "?download=1" : ""}`);
  if (!r.ok) return toast(r.err, "err");
  const url = URL.createObjectURL(r.blob);
  if (download) { const a = document.createElement("a"); a.href = url; a.download = c.file_name; document.body.appendChild(a); a.click(); a.remove(); }
  else window.open(url, "_blank", "noopener");
  setTimeout(() => URL.revokeObjectURL(url), 60000);
}
function FileCard({ c, manager, members, onChange }) {
  const thumb = useFileUrl(c);
  return (
    <article className={`vl-n${c.pinned ? " pin" : ""}`}>
      <button type="button" className="vl-th" aria-label={`Aperçu de « ${c.title} »`} onClick={() => openFile(c)}>
        {c.file_kind === "jpeg" ? <img alt="" src={thumb || undefined} /> : <span className="vl-pdf"><i /><i /><i /><i /><i /><i /><i /></span>}
        {!c.read && <span className="vl-new">Nouveau</span>}<span className={`vl-fmt ${c.file_kind}`}>{c.file_kind === "pdf" ? "PDF" : "JPEG"}</span></button>
      <div className="vl-bd"><h3>{c.title}</h3>{c.text && <p>{c.text}</p>}
        <span className="who">{c.author} · {day(c.created_at)} · {size(c.file_size)}{manager ? ` · lu par ${c.reads}/${members}` : ""}</span>
        <div className="acts"><Button variant="ghost" size="sm" icon="eye" onClick={() => openFile(c)}>Aperçu</Button><Button variant="quiet" size="sm" icon="dl" onClick={() => openFile(c, true)}>Télécharger</Button><span className="sp" />
          {manager && <ComActions c={c} onChange={onChange} />}</div></div>
    </article>
  );
}
function Postit({ c, manager, members, onChange }) {
  useEffect(() => { if (!c.read) api().send("POST", `/auditoires/communiques/${c.id}/`, { action: "read" }); }, [c.id]); // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <article className={`aud-postit c-${c.color}${c.pinned ? " pin" : ""}`}>
      {c.title && <h3>{c.title}</h3>}<p>{c.text}</p>
      <footer><span>{c.author} · {fmt(c.created_at)}{c.expires_at ? ` · jusqu’au ${day(c.expires_at)}` : ""}{manager ? ` · lu par ${c.reads}/${members}` : ""}</span>
        {manager && <ComActions c={c} onChange={onChange} />}</footer>
    </article>
  );
}
function ComActions({ c, onChange }) {
  const pin = async () => { const r = await api().send("POST", `/auditoires/communiques/${c.id}/`, { action: "pin" }); if (r.ok) { toast(r.data.pinned ? "Épinglé en tête" : "Désépinglé"); onChange(); } };
  const del = async () => { if (!(await confirmBox("Retirer ce communiqué ?", "Il sera supprimé pour tous les membres.", "Retirer", true))) return; const r = await api().send("DELETE", `/auditoires/communiques/${c.id}/`); if (r.ok || r.status === 204) { toast("Communiqué retiré"); onChange(); } };
  return <><button type="button" className="icon-btn" title={c.pinned ? "Désépingler" : "Épingler en tête"} aria-label={c.pinned ? "Désépingler" : "Épingler en tête"} onClick={pin}><Icon name="pause" /></button>
    <button type="button" className="icon-btn" title="Retirer le communiqué" aria-label="Retirer le communiqué" onClick={del}><Icon name="trash" /></button></>;
}

function PublishDrawer({ kind, onClose, onDone }) {
  const [title, setTitle] = useState(""), [text, setText] = useState(""), [color, setColor] = useState("jaune"), [exp, setExp] = useState(""), [pinned, setPinned] = useState(false);
  const [file, setFile] = useState(null), [err, setErr] = useState("");
  const pick = async (f) => { setErr(""); setFile(null); if (!f) return; const c = await window.SU.Valve.check(f); if (!c.ok) return setErr(c.err); setFile(f); setTitle((t) => t || f.name.replace(/\.[^.]+$/, "").replace(/[-_]+/g, " ")); };
  const publish = async () => {
    setErr("");
    let r;
    if (kind === "postit") r = await api().send("POST", "/auditoires/communiques/", { kind, title, text, color, pinned, expires_at: exp ? new Date(exp + "T23:59").toISOString() : null });
    else { const fd = new FormData(); fd.append("kind", "file"); fd.append("title", title); fd.append("text", text); fd.append("pinned", pinned ? "1" : ""); fd.append("file", file); r = await api().upload("/auditoires/communiques/", fd); }
    if (!r.ok) return setErr(r.err);
    toast("Communiqué publié"); onDone(); onClose();
  };
  return (
    <Drawer title={kind === "postit" ? "Nouveau post-it" : "Publier un fichier (PDF ou JPEG)"} onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="send" onClick={publish} disabled={kind === "postit" ? !text.trim() : !file} busyLabel="Publication…">Publier</Button></>}>
      <div className="vl-scope st"><Icon name="users" /><span>Visible <b>uniquement</b> par les membres de votre auditoire.</span></div>
      <div className="field"><label htmlFor="cT">Titre {kind === "postit" && <span className="muted">(facultatif)</span>}</label><input id="cT" className="input" maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} placeholder={kind === "postit" ? "Ex. Rappel" : "Ex. Horaire des cours · semestre 1"} /></div>
      <div className="field"><label htmlFor="cX">{kind === "postit" ? "Texte du post-it" : "Description"} {kind !== "postit" && <span className="muted">(facultative)</span>}</label>
        <textarea id="cX" className="input" rows={4} maxLength={500} value={text} onChange={(e) => setText(e.target.value)} placeholder={kind === "postit" ? "Ex. Cours de statistique annulé demain, 8 h." : ""} /><small className="muted">{text.length}/500</small></div>
      {kind === "postit" ? <>
        <div className="field"><span className="flabel">Couleur</span><div className="aud-colors">{Object.entries(COLORS).map(([k, l]) => <label key={k} className={`c-${k}`}><input type="radio" name="pc" checked={color === k} onChange={() => setColor(k)} aria-label={l} /></label>)}</div></div>
        <div className="field"><label htmlFor="cE">Expire le <span className="muted">(facultatif)</span></label><input id="cE" type="date" className="input" min={new Date().toISOString().slice(0, 10)} value={exp} onChange={(e) => setExp(e.target.value)} /></div>
      </> : <div className="field"><span className="flabel">Fichier <span className="cb-req">*</span></span>
        <label className="vl-drop"><Icon name="dl" /><span>{file ? file.name : <>Choisissez un fichier <u>PDF ou JPEG</u></>}</span><small>.pdf, .jpg, .jpeg · 10 Mo maximum</small>
          <input type="file" accept=".jpg,.jpeg,.pdf,image/jpeg,application/pdf" onChange={(e) => pick(e.target.files[0])} aria-label="Choisir le fichier" /></label></div>}
      <label className="switch"><div><b>Épingler en tête</b><small>Reste affiché en premier.</small></div><input type="checkbox" className="tg" checked={pinned} onChange={(e) => setPinned(e.target.checked)} aria-label="Épingler en tête" /></label>
      <ErrBox msg={err} />
    </Drawer>
  );
}

function Board({ me, onChange }) {
  const m = me.membership, manager = m.role === "chef" || m.role === "adjoint";
  const [st, load] = useApi("/auditoires/communiques/");
  const [pub, setPub] = useState(null);
  const reload = () => { load(); onChange(); };
  const leave = async () => { if (!(await confirmBox("Quitter l’auditoire ?", "Vous n’aurez plus accès aux communiqués de votre promotion.", "Quitter", true))) return; const r = await api().send("POST", "/auditoires/leave/", {}); if (!r.ok) return toast(r.err, "err"); toast("Vous avez quitté l’auditoire"); onChange(); };
  const list = (st.data && st.data.results) || [], members = (st.data && st.data.members) || m.members;
  const postits = list.filter((c) => c.kind === "postit"), files = list.filter((c) => c.kind === "file");
  return (
    <>
      <section className="aud-card">
        <div className="aud-h">
          <div className="aud-t"><span className="eyebrow">Auditoire · {m.university}</span><h2>{m.name}</h2>
            <p>Année {m.year} · chef de promotion : <b>{m.role === "chef" ? "vous" : m.chef && m.chef.name}</b>{m.chef && <span className="mono"> ({m.chef.matricule})</span>} · {m.members} membre{m.members > 1 ? "s" : ""}{m.role === "adjoint" ? " · vous êtes chef adjoint" : ""}</p></div>
          <span className="aud-exp" title="À la clôture de l’année par la Coordination, la valve est vidée."><Icon name="pause" />Valve de l’année {m.year}</span>
        </div>
        {manager && <><Manage onChange={onChange} />
          <ChefCampaign />
          <div className="aud-row"><Button icon="plus" onClick={() => setPub("file")}>Publier un fichier</Button><Button variant="ghost" icon="pen" onClick={() => setPub("postit")}>Post-it</Button>
            <span className="muted aud-wait">Votre matricule à communiquer : <b className="mono">{me.matricule}</b></span></div></>}
        {!manager && <div className="aud-row"><Button variant="quiet" size="sm" onClick={leave}>Quitter l’auditoire</Button></div>}
      </section>
      <div className="vl-scope st"><Icon name="users" /><span><b>Réservé aux membres de l’auditoire « {m.name} ».</b> {manager ? "Vous publiez pour votre promotion." : "Seul le chef de promotion publie."}</span></div>
      {st.loading ? <div className="nw-empty">Chargement…</div> : st.err ? <ErrBox msg={st.err} /> : (
        list.length === 0 ? <div className="nw-empty">Aucun communiqué pour le moment.</div> : <>
          {postits.length > 0 && <div className="aud-postits">{postits.map((c) => <Postit key={c.id} c={c} manager={manager} members={members} onChange={reload} />)}</div>}
          {files.length > 0 && <div className="vl-board">{files.map((c) => <FileCard key={c.id} c={c} manager={manager} members={members} onChange={reload} />)}</div>}
        </>)}
      {pub && <PublishDrawer kind={pub} onClose={() => setPub(null)} onDone={reload} />}
    </>
  );
}

/** Onglet « Mon auditoire » de l'e-Valve. */
export function AuditoireSection() {
  const [st, load] = useApi("/auditoires/me/");
  if (st.loading) return <div className="nw-empty">Chargement…</div>;
  if (st.err) return <div className="vl-deny"><Icon name="users" /><h2 style={{ fontWeight: 300 }}>Valve indisponible</h2><p className="muted">{st.status === 401 ? "Reconnectez-vous pour accéder à votre auditoire." : st.err}</p></div>;
  const me = st.data;
  if (me.profile.confirmed && me.profile.promotion === "dip") return <div className="vl-deny"><Icon name="check" /><h2 style={{ fontWeight: 300 }}>Études terminées</h2><p className="muted">Vous avez indiqué avoir terminé vos études : vous n’êtes rattaché à aucun auditoire cette année.</p></div>;
  const insc = (window.SU.current() || {}).inscription;
  if (!me.membership && insc && insc !== "validee") return <div className="vl-deny"><Icon name="pause" /><h2 style={{ fontWeight: 300 }}>Inscription en attente de validation</h2><p className="muted">Pour rejoindre votre auditoire, il faut un matricule STEP-Up : il vous sera attribué dès que la Coordination aura validé votre inscription. Vous serez prévenu.</p></div>;
  // Le CP d'abord : son numéro remplit la promotion à la place de l'étudiant.
  if (!me.profile.confirmed || me.profile.missing.length) return <><div className="aud-on"><CpCard me={me} onDone={load} /></div><ProfileForm me={me} onDone={load} second /></>;
  return me.membership ? <Board me={me} onChange={load} /> : <Join me={me} onDone={load} />;
}
