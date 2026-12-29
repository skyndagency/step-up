/* « Mon auditoire » : valve d'une promotion, animée par son chef de promotion (API /api/auditoires, docs/auditoires.md).
   - Chaque année, l'étudiant confirme sa promotion (établissement, filière, promotion, groupe).
   - Il demande l'accès avec le MATRICULE de son chef ; l'application vérifie qu'ils sont de la même promotion.
   - Il peut aussi se porter candidat chef : la Coordination STEP-Up valide.
   - Membres : communiqués du chef (PDF, JPEG ou post-it). Chef / adjoint : demandes à valider, membres, publication. */
import React, { useEffect, useRef, useState } from "react";
import { Button, Icon, VACATIONS, VacationPick } from "../components/ui.jsx";
import { campaignLink, drawQr } from "./Campagnes.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { UniversityAutocomplete, AssistedInput } from "../components/combo.jsx";
import { day, fmt } from "../lib/format.js";
import { ActivationAsk } from "./Activations.jsx";
import { StaffCard } from "./Staff.jsx";
import { Communiques, PublishDrawer } from "./Communiques.jsx";
import { CopiesCp } from "./RendezVous.jsx";
import { PhotoPick, Portrait } from "../components/Portrait.jsx";

const api = () => window.SUApi;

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

function Manage({ version, onChange }) {
  const [st, load] = useApi("/auditoires/manage/", [version]);
  const [open, setOpen] = useState(false), [copies, setCopies] = useState(false);
  useEffect(() => { const t = setInterval(() => !document.hidden && load(), 60000); return () => clearInterval(t); }, []); // eslint-disable-line react-hooks/exhaustive-deps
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
      <div className="aud-tuiles">
        <button type="button" className="aud-tuile" onClick={() => setOpen(true)}><Icon name="users" /><b>{members.length}</b><span>Liste des étudiants</span><small><i className="pt-dot" />{st.data.online} <span>en ligne</span></small></button>
        <button type="button" className="aud-tuile" onClick={() => setCopies(true)}><Icon name="ticket" /><b><Icon name="ext" /></b><span>Rendez-vous des étudiants</span><small>Copie de leurs demandes à la coordination</small></button>
      </div>
      {open && <Etudiants members={members} chef={role === "chef"} act={member} onClose={() => setOpen(false)} />}
      {copies && <CopiesCp onClose={() => setCopies(false)} />}
    </div>
  );
}

/** Tous les étudiants de l'auditoire : nom, matricule, présence. Réservé au CP et à son adjoint. */
function Etudiants({ members, chef, act, onClose }) {
  const [f, setF] = useState(""), [q, setQ] = useState(""), adjoint = members.find((m) => m.role === "adjoint");
  const n = { "": members.length, on: members.filter((m) => m.online).length }; n.off = n[""] - n.on;
  const s = q.trim().toLowerCase(), l = members.filter((m) => (!f || m.online === (f === "on")) && (!s || `${m.name} ${m.matricule}`.toLowerCase().includes(s))).sort((a, b) => a.name.localeCompare(b.name));
  return (
    <Drawer title="Liste des étudiants" className="wide" onClose={onClose}>
      <div className="cq-barre"><div className="ev-seg" role="group" aria-label="Présence">{[["", "Tous"], ["on", "En ligne"], ["off", "Hors ligne"]].map(([k, l]) => <button type="button" key={k} className={f === k ? "on" : ""} aria-pressed={f === k} onClick={() => setF(k)}>{l}<em>{n[k]}</em></button>)}</div><span className="sp" />
        <label className="nw-search"><Icon name="search" /><input className="input" type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Nom ou matricule" aria-label="Nom ou matricule" /></label></div>
      {!l.length ? <p className="sec-empty">Aucun étudiant ne correspond.</p> : <ol className="et-l">{l.map((m, i) => (
        <li key={m.id}><span className="et-n">{i + 1}</span><Portrait src={m.photo} name={m.name} size={40} online={m.online} />
          <div><b data-i18n-skip="">{m.name}</b><small className="mono">{m.matricule || "—"}</small></div>
          <span className="et-r">{m.role !== "membre" && <span className="tag plain role">{m.role === "chef" ? "CP" : "CP adjoint"}</span>}
            <small>{m.online ? "En ligne" : m.last_seen ? <><span>Dernière visite :</span> {fmt(m.last_seen)}</> : "Jamais connecté"}</small></span>
          {chef && m.role !== "chef" && <span className="et-a">{(!adjoint || adjoint === m) && <Button variant="quiet" size="sm" onClick={() => act(m, "adjoint")}>{m.role === "adjoint" ? "Retirer adjoint" : "Nommer adjoint"}</Button>}
            <button type="button" className="icon-btn" title="Retirer" aria-label={`Retirer ${m.name}`} onClick={() => act(m, "remove")}><Icon name="trash" /></button></span>}</li>))}</ol>}
      <p className="muted">« En ligne » : la personne a utilisé STEP-Up il y a moins de cinq minutes.</p>
    </Drawer>
  );
}

/** Le CP et son adjoint : visage, nom, matricule, et les moyens de les joindre. */
function Visages({ m, onChange }) {
  const [to, setTo] = useState(null), [fiche, setFiche] = useState(false);
  const Un = ({ p, titre, a }) => (
    <figure className="pvis"><Portrait src={p.photo} name={p.name} size={104} online={p.online} />
      <figcaption><small>{titre}</small><b data-i18n-skip="">{p.name}</b><span className="mono">{p.matricule}</span>
        <span className="vis-a">{p.me ? <Button variant="ghost" size="sm" icon="pen" onClick={() => setFiche(true)}>Ma photo et mon numéro</Button> : <>
          <Button size="sm" icon="mail" onClick={() => setTo({ ...p, a })}>Écrire</Button>
          {p.phone && <a className="btn btn-ghost btn-sm" href={`tel:${p.phone.replace(/[^\d+]/g, "")}`} dir="ltr">{p.phone}</a>}</>}</span></figcaption></figure>);
  return (
    <div className="vis-l">
      {m.cp && <Un p={m.cp} titre="Chef de promotion" />}
      {m.cpa ? <Un p={m.cpa} titre="Chef de promotion adjoint" a="adjoint" /> : <figure className="pvis"><Portrait empty size={104} /><figcaption><small>Chef de promotion adjoint</small><span className="muted">{m.role === "chef" ? "À désigner dans « Staff du CP »" : "Pas encore désigné"}</span></figcaption></figure>}
      {to && <Ecrire p={to} onClose={() => setTo(null)} />}
      {fiche && <Fiche m={m} onClose={() => setFiche(false)} onChange={onChange} />}
    </div>
  );
}
function Ecrire({ p, onClose }) {
  const [subject, setSubject] = useState(""), [text, setText] = useState(""), [err, setErr] = useState("");
  const send = async () => { setErr(""); const r = await api().send("POST", "/auditoires/ecrire/", { subject, text, ...(p.a ? { a: p.a } : {}) }); if (!r.ok) return setErr(r.err); toast("Message envoyé. La réponse arrivera dans votre messagerie."); onClose(); };
  return (
    <Drawer title={p.a ? "Écrire au CP adjoint" : "Écrire au CP"} onClose={onClose} foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="send" disabled={!text.trim()} onClick={send} busyLabel="Envoi…">Envoyer</Button></>}>
      <div className="vis-to"><Portrait src={p.photo} name={p.name} size={52} online={p.online} /><div><b data-i18n-skip="">{p.name}</b><small className="mono">{p.matricule}</small></div></div>
      <div className="field"><label htmlFor="ecS">Objet <span className="muted">(facultatif)</span></label><input id="ecS" className="input" maxLength={120} value={subject} onChange={(e) => setSubject(e.target.value)} placeholder="Ex. Horaire de demain" /></div>
      <div className="field"><label htmlFor="ecT">Message</label><textarea id="ecT" className="input" rows={7} maxLength={2000} value={text} onChange={(e) => setText(e.target.value)} /></div>
      <p className="muted">Votre nom et votre matricule accompagnent le message.</p><ErrBox msg={err} />
    </Drawer>
  );
}
function Fiche({ m, onClose, onChange }) {
  const p = m.cp && m.cp.me ? m.cp : m.cpa, u = window.SU.current(), [vis, setVis] = useState(m.tel_visible);
  const tel = async (v) => { setVis(v); const r = await api().send("POST", "/auditoires/contact/", { tel_visible: v }); if (!r.ok) { setVis(!v); return toast(r.err, "err"); } toast(v ? "Votre numéro est visible" : "Votre numéro est masqué"); onChange(); };
  return (
    <Drawer title="Ma photo et mon numéro" onClose={onClose} foot={<Button variant="quiet" onClick={onClose}>Fermer</Button>}>
      <p className="muted">Vos camarades vous reconnaissent et savent comment vous joindre. Seuls les membres de l’auditoire voient cette fiche.</p>
      <PhotoPick src={p.photo} name={p.name} send={(b) => { const f = new FormData(); f.append("photo", b, "photo.jpg"); return api().upload("/auditoires/contact/", f); }}
        remove={() => api().send("POST", "/auditoires/contact/", { retirer: true })} onDone={onChange} />
      <label className="switch"><div><b>Montrer mon numéro</b><small>{u.telephone || "Aucun numéro dans votre profil."}</small></div><input type="checkbox" className="tg" checked={!!vis} onChange={(e) => tel(e.target.checked)} aria-label="Montrer mon numéro" /></label>
    </Drawer>
  );
}

function Board({ me, onChange }) {
  const m = me.membership, manager = m.role === "chef" || m.role === "adjoint";
  const [pub, setPub] = useState(null), [v, setV] = useState(0);
  const leave = async () => { if (!(await confirmBox("Quitter l’auditoire ?", "Vous n’aurez plus accès aux communiqués de votre promotion.", "Quitter", true))) return; const r = await api().send("POST", "/auditoires/leave/", {}); if (!r.ok) return toast(r.err, "err"); toast("Vous avez quitté l’auditoire"); onChange(); };
  return (
    <>
      <section className="aud-tete">
        <div className="aud-t"><span className="eyebrow">Auditoire · {m.university}</span><h2>{m.name}</h2>
          <p><span>Année {m.year}</span> · <span>{`${m.members} membre${m.members > 1 ? "s" : ""}`}</span></p>
          {!manager && <Button variant="quiet" size="sm" onClick={leave}>Quitter l’auditoire</Button>}</div>
        <Visages m={m} onChange={onChange} />
      </section>
      {manager && <section className="aud-card"><Manage version={me} onChange={onChange} /></section>}
      {manager && <div className="cq-pub"><div><b>Publier pour la promotion</b><small>Vous choisissez combien de temps le communiqué reste à l’affiche.</small></div>
        <Button icon="pen" onClick={() => setPub("postit")}>Nouveau post-it</Button><Button variant="ghost" icon="plus" onClick={() => setPub("file")}>Publier un fichier</Button></div>}
      <Communiques manager={manager} version={v} />
      {manager && <section className="aud-card"><ChefCampaign /></section>}
      <div style={{ marginTop: 32 }}><StaffCard version={me} onChange={onChange} /></div>
      {pub && <PublishDrawer kind={pub} onClose={() => setPub(null)} onDone={() => setV((x) => x + 1)} />}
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
