import React, { forwardRef, useEffect, useImperativeHandle, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { Button, Icon, PhoneInput } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { AssistedInput, IncrementalSelect } from "../components/combo.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { LOC, DAY, day, fmt, fmtLong, inDays, pl, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { printNode } from "../lib/print.jsx";
import { can, canAny } from "../lib/can.js";
import { ActivationAsk } from "./Activations.jsx";

/* Stages académiques, cotations et messagerie maître de stage (ex-js/stages.js).
     Étudiant : StudentStage, StudentCodePanel, CodeField · Université : UniHome, UniCodes, UniCotations
     Entreprise : EntInterns, CompanyAvailability · Les deux : Threads */
const ST_TONE = { active: "ok", validated_and_locked: "info", revoked: "err", expired: "neutral" };
const COT_TONE = { a_faire: "warn", brouillon: "neutral", transmitted_locked: "info", unlocked: "warn" };
const MEN_TONE = (t) => (t >= 14 ? "ok" : t >= 10 ? "info" : "err");
const RESP = { en_attente: ["En attente de réponse", "neutral"], validee: ["Stage validé", "ok"], declinee: ["Déclinée", "err"], cloturee: ["Clôturée (validé ailleurs)", "neutral"] };
const Lock = () => <svg className="ico" viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="1" /><path d="M8 11V7a4 4 0 0 1 8 0v4" /></svg>;
const Unlock = () => <svg className="ico" viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="1" /><path d="M8 11V7a4 4 0 0 1 7.5-2" /></svg>;
async function copy(code) { try { await navigator.clipboard.writeText(code); toast("Code copié"); } catch (_) { toast(code); } }
function csv(name, rows) {
  // Anti-injection de formules (Excel/LibreOffice) : une cellule commençant par = + - @ tab ou CR est préfixée d'une apostrophe.
  const cell = (c) => { let s = String(c ?? ""); if (/^[=+\-@\t\r]/.test(s)) s = "'" + s; return s.replace(/"/g, '""'); };
  const s = rows.map((r) => r.map((c) => `"${cell(c)}"`).join(";")).join("\r\n");
  const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob(["﻿" + s], { type: "text/csv;charset=utf-8" })); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}
function CountUp({ to }) {
  const [v, setV] = useState(0);
  useEffect(() => { let raf; const t0 = performance.now(); const f = (t) => { const p = Math.min(1, (t - t0) / 900); setV(Math.round(to * (1 - Math.pow(1 - p, 4)))); if (p < 1) raf = requestAnimationFrame(f); }; raf = requestAnimationFrame(f); return () => cancelAnimationFrame(raf); }, [to]);
  return <div className="n">{v}</div>;
}
const Uses = ({ c, label }) => <div className="uses" title="Utilisations">{[...Array(c.max_uses)].map((_, i) => <i key={i} className={i < c.current_uses ? "on" : ""} />)}<em>{c.current_uses}/{c.max_uses}{label}</em></div>;
function useForm(init) { const [f, setF] = useState(init); return [f, (k) => (e) => { const v = e.target.value; setF((x) => ({ ...x, [k]: v })); }]; }

/* ═════ Lettre officielle (A4, impression / PDF) ═════ */
export function Letter({ c }) {
  const s = c.student || {}, u = c.university || {}, L = c.letter, co = c.companies || [];
  return (
    <article className="lsa">
      <header><div><b>{u.name || ""}</b>{u.sigle && <span>{u.sigle}</span>}<small>{[u.address && u.address.avenue, u.address && u.address.numero, u.address && u.address.commune, u.city].filter(Boolean).join(", ")}</small></div>
        <div className="lsa-ref">Coordination des stages<br />Réf. {L.ref}</div></header>
      <h1>Lettre d’autorisation de stage académique</h1>
      <p>Nous, Coordination des stages de {u.name || "l’établissement"}, certifions que <b>{s.prenom || ""} {(s.nom || "").toUpperCase()}</b>{s.suId ? ` (identifiant STEP-Up ${s.suId})` : ""}, étudiant(e) régulièrement inscrit(e) en <b>{L.promotion || "—"}</b>, {L.faculte || s.filiere || ""}, est autorisé(e) à effectuer un <b>stage académique</b>{L.duree ? ` d’une durée de ${L.duree}` : ""}, du <b>{day(L.debut)}</b> au <b>{day(L.fin)}</b>, dans le cadre de la validation de son cursus.</p>
      {L.objet && <p>Objet du stage : {L.objet}.</p>}
      {co.length > 0 && <><p>Cette autorisation est valable <b>uniquement</b> auprès des structures d’accueil suivantes :</p><ol className="lsa-co">{co.map((x, i) => <li key={i}><b>{x.name}</b>{x.adresse || x.ville ? ` — ${x.adresse || x.ville}` : ""}</li>)}</ol></>}
      <p>Encadreur académique : <b>{L.encadreur}</b>.</p>
      <div className="lsa-code"><span>Code d’autorisation</span><b>{c.code}</b><small>{co.length ? `Valable uniquement auprès des ${co.length} structures ci-dessus` : "Valable pour 2 structures d’accueil au maximum"} · définitivement verrouillé dès qu’une structure valide le stage · vérifiable sur STEP-Up</small></div>
      <p>Le présent code vaut lettre officielle de stage académique. Nous remercions la structure d’accueil de bien vouloir encadrer l’étudiant(e) et de transmettre sa cotation de fin de stage à l’établissement par la plateforme STEP-Up.</p>
      <footer><div>Fait à {u.city || "Kinshasa"}, le {day(c.created_at)}</div><div className="sig">Pour la Coordination de l’établissement<br /><b>{L.signataire}</b><i>Signature et cachet</i></div></footer>
      <div className="lsa-foot">Document généré par la plateforme STEP-Up · {c.code}</div>
    </article>
  );
}
export function printLetter(id) {
  const c = window.SU.Stage.letterFor(id); if (!c) return toast("Lettre indisponible", "err");
  printNode(<Letter c={c} />, `Lettre de stage académique - ${c.code}`);
}
export function LetterModal({ id, onClose }) {
  const c = window.SU.Stage.letterFor(id);
  useEffect(() => { if (!c) onClose(); }, []); // eslint-disable-line
  if (!c) return null;
  return (
    <Modal className="lsa-modal" onClose={onClose} label="Lettre de stage académique">
      <div className="lsa-prev"><Letter c={c} /></div>
      <div className="actions"><Button variant="quiet" onClick={onClose}>Fermer</Button><Button icon="dl" onClick={() => printLetter(id)}>Télécharger en PDF</Button></div>
    </Modal>
  );
}

/** Boîte « motif » réutilisée (refus, révocation, déclin) : onSubmit(texte) → { ok, err }. */
function ReasonModal({ title, text, presets = [], ok = "Confirmer", onSubmit, onClose }) {
  const [t, setT] = useState(""), [err, setErr] = useState("");
  return (
    <Modal onClose={onClose} label={title}>
      <h3>{title}</h3><p>{text}</p>
      <div className="field" style={{ marginTop: 12 }}><label htmlFor="rsM">Motif <span className="cb-req">*</span></label><textarea className="input" id="rsM" rows={3} style={{ minHeight: 70 }} value={t} onChange={(e) => setT(e.target.value)} />
        {presets.length > 0 && <div className="presets">{presets.map((p) => <button key={p} type="button" onClick={() => setT(p)}>{p}</button>)}</div>}</div>
      <ErrBox msg={err} style={{ marginTop: 10 }} />
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button variant="danger" onClick={async () => { const r = await onSubmit(t); if (!r.ok) setErr(r.err); else onClose(); }}>{ok}</Button></div>
    </Modal>
  );
}

/* ═════ ÉTUDIANT : panneau « Mon code de stage » (page Offres) + champ à vérification incrémentale ═════ */
export function StudentCodePanel() {
  const SU = window.SU, L = SU.Stage.mine(), [letter, setLetter] = useState(null);
  if (!L.length) return <div className="scode empty-c"><Icon name="key" /><div><b>Stage académique</b><span>Pour postuler à un stage académique, demandez votre code d’autorisation à votre établissement. Il vaut lettre officielle de stage.</span></div></div>;
  return <>
    {L.map((c) => (
      <div key={c.id} className={`scode st-${c.status}`}>
        <div className="scode-l">{c.status === "validated_and_locked" ? <Lock /> : <Icon name="key" />}<div><span>Code d’autorisation de stage académique · {c.university.sigle || c.university.name}</span><b className="mono">{c.code}</b>
          <small>Du {day(c.letter.debut)} au {day(c.letter.fin)} · encadreur : {c.letter.encadreur}</small></div></div>
        <div className="scode-r"><span className={`tag tn-${ST_TONE[c.status]}`}>{SU.Stage.CODE_ST[c.status]}</span><Uses c={c} label=" entreprises" />
          <div className="acts"><Button variant="ghost" size="sm" icon="dl" onClick={() => setLetter(c.id)}>Lettre de stage (PDF)</Button>{c.status === "active" && <Button variant="quiet" size="sm" onClick={() => copy(c.code)}>Copier le code</Button>}</div></div>
      </div>
    ))}
    {letter && <LetterModal id={letter} onClose={() => setLetter(null)} />}
  </>;
}

/** Champ « code d'autorisation » (candidature à un stage académique). ref : get(), ok(), focus(). */
export const CodeField = forwardRef(function CodeField({ offer }, ref) {
  const SU = window.SU, mine = SU.Stage.mine().filter((c) => c.status === "active");
  const [val, setVal] = useState(""), inp = useRef(null);
  const HINT = "Le code remis par votre établissement vaut lettre de stage : l’étape Coordination est validée automatiquement.";
  const v = SU.Stage.verify(val, offer.entreprise_id);
  const partial = val && /^S?A?-?/.test(val) && v.state === "format" && val.length < 18;
  // En ligne, les codes délivrés à l'étudiant viennent du serveur, qui revérifie le code à l'envoi de la candidature.
  const good = v.state === "ok";
  useImperativeHandle(ref, () => ({ get: () => val.trim(), ok: () => good, focus: () => inp.current && inp.current.focus() }));
  return (
    <div className={`field cf ${good ? "ok" : !val || partial ? "" : "bad"}`}>
      <label htmlFor="scIn">Code d’autorisation de stage académique <span className="cb-req">*</span></label>
      <div className="cf-box"><input ref={inp} className="input mono" id="scIn" autoComplete="off" spellCheck="false" placeholder="SA-SIGLE-27XXXXXX-X" maxLength={24} aria-describedby="scSt" value={val}
        onChange={(e) => setVal(e.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, ""))} /><span className="cf-ic" aria-hidden="true" /></div>
      <span className="cf-st" id="scSt" role="status">{!val ? HINT : partial ? "Saisie en cours…" : v.msg}</span>
      {mine.length > 0 && <button type="button" className="lnk" style={{ fontSize: 12, justifySelf: "start" }} onClick={() => setVal(mine[0].code)}>Utiliser mon code {mine[0].code}</button>}
    </div>
  );
});

/* ═════ UNIVERSITÉ · tableau de bord (sous les indicateurs) ═════ */
export function UniHome() {
  const SU = useSUData(), me = SU.current(), uni = SU.Ref.university(me.university_id) || {};
  const students = SU.Stage.students(), rec = SU.Interns.received(), rect = SU.Interns.rectifications().filter((r) => r.status === "en_attente"), on = SU.Interns.ongoing(), lots = SU.Interns.batches();
  const toVal = rec.filter((x) => !(x.cotation.univ && x.cotation.univ.status === "validee"));
  return <>
    <div className="ph"><div><span className="eyebrow">Université / Institut · Coordination des stages</span><h1>{uni.name || me.org}</h1><p>{uni.sigle || ""}{uni.city ? " · " + uni.city : ""} · codes, stages, cotations et maîtres de stage.</p></div>
      <Link className="btn btn-primary" to="/universite/codes"><Icon name="key" />Générer un code de stage</Link></div>
    <div className="cards">{[["Étudiants rattachés", students.length, "users", "/universite/codes"], ["Demandes d’autorisation à valider", SU.Requests.pendingCount(), "key", "/universite/codes"], ["Cotations à valider", toVal.length, "check", "/universite/cotations"], ["Rectifications en attente", rect.length, "pen", "/universite/cotations?tab=rect"]]
      .map(([l, n, i, h]) => <Link key={l} className="card" to={h}><div className="ci"><Icon name={i} /></div><CountUp to={n} /><div className="l">{l}</div></Link>)}</div>
    <div className="two">
      <section className="card"><div className="card-h"><h2>Stages de vos étudiants</h2><Link className="lnk" to="/stages/messages">Messagerie maîtres de stage</Link></div>
        {on.length ? <div className="mlist">{on.map((it) => <Link key={it.id} to={`/universite/cotations?id=${it.id}`}><span className="av">{(it.student.prenom || "?")[0] + (it.student.nom || "")[0]}</span><div style={{ minWidth: 0 }}><b>{it.student.name}</b><small>{it.entreprise.name} · {it.intitule}</small></div><span className={`tag tn-${COT_TONE[it.cotation.status]}`}>{SU.Interns.COT_ST[it.cotation.status]}</span></Link>)}</div>
          : <div className="empty">Aucun stage pour le moment.</div>}</section>
      <section className="card"><div className="card-h"><h2>Derniers lots reçus</h2></div>
        {lots.length ? lots.slice(0, 5).map((b) => <div key={b.id || b.ref} className="lot-row"><b>{b.ref}</b><span>{b.entreprise} · {b.count} cotation{pl(b.count)}</span><time>{fmt(b.sent_at)}</time></div>) : <div className="empty">Aucun lot reçu.</div>}</section>
    </div>
  </>;
}

/* sélecteur d'entreprise disponible pour le stage académique (badges « Ouvert aux demandes » / « Offre active ») */
const CompanyPicker = forwardRef(function CompanyPicker({ exclude, ...o }, ref) {
  const SU = window.SU;
  return <IncrementalSelect ref={ref} required requiredMsg="Choisissez une entreprise." strictMsg="Choisissez une entreprise dans la liste." placeholder="Rechercher une entreprise…" {...o}
    items={() => SU.Companies.available().filter((c) => !exclude || c.id !== exclude).map((c) => ({ value: c.id, label: c.name, hint: [c.ville, c.capacity ? `${c.capacity} place${pl(c.capacity)}` : "", (c.fields || []).slice(0, 3).join(", ")].filter(Boolean).join(" · "), badge: c.badges.join(" · "), keys: c.ville }))} />;
});

/* ═════ UNIVERSITÉ · codes d'autorisation ═════ */
function CoLine({ c, i }) {
  return <div className={`rq-co${c.available ? "" : " off"}`}><span className="rk">{i}</span><div><b>{c.name}</b><small>{c.ville || ""}{c.badges.map((b) => <React.Fragment key={b}> <em className="cb-badge ok">{b}</em></React.Fragment>)}{!c.available && <> <em className="cb-badge">Plus disponible</em></>}</small></div>
    {c.response && <span className={`tag tn-${RESP[c.response][1]}`}>{RESP[c.response][0]}</span>}</div>;
}
export function UniCodes() {
  const SU = useSUData(), R = SU.Requests;
  const [sp] = useSearchParams();
  const canDem = canAny("uni.dem.view", "uni.dem.approve", "uni.dem.reject"), canCodes = canAny("uni.etu.view", "uni.codes.generate", "uni.codes.revoke", "uni.codes.letters");
  const [tab, setTab] = useState(sp.get("tab") || (canDem ? "demandes" : "codes")), [letter, setLetter] = useState(null), [rej, setRej] = useState(null), [appr, setAppr] = useState(null);
  const n = R.pendingCount(), L = R.forUniversity();
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Département des stages</span><h1>Codes de stage académique</h1><p>Les étudiants choisissent 2 entreprises ; vous validez, le code et la lettre partent en une fois.</p></div></div>
      <div className="jtabs" role="tablist">{[["demandes", "Demandes d’autorisation", n, true], ["codes", "Étudiants et codes", SU.Stage.list().length]].filter(([k]) => (k === "demandes" ? canDem : canCodes)).map(([k, l, c, hot]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em className={hot && c && tab !== k ? "hot" : ""}>{c}</em></button>)}</div>
      {tab === "demandes" ? (L.length ? L.map((r, i) => (
        <article key={r.id} className={`rq req st-${r.status}`} style={{ animationDelay: `${i * 40}ms` }}>
          <div className="rq-h"><div><b>{r.student.name}</b><span>{r.student.filiere || "—"} · {(SU.Ref.level(r.student.niveau) || {}).label || ""}{r.student.suId ? " · " + r.student.suId : ""} · demande du {fmtLong(r.created_at)}</span></div><span className={`tag tn-${r.status === "approved" ? "ok" : r.status === "rejected" ? "err" : "warn"}`}>{r.status_label}</span></div>
          <div className="req-g"><div><span className="lbl2">Entreprises choisies</span><CoLine c={r.company_1} i={1} /><CoLine c={r.company_2} i={2} /></div>
            <div><span className="lbl2">Période souhaitée</span><p className="per">du <b>{day(r.desired_period.debut)}</b> au <b>{day(r.desired_period.fin)}</b><br /><small>Année académique {r.academic_year}</small></p>{r.motivation && <><span className="lbl2">Motivation</span><p className="per">{r.motivation}</p></>}</div></div>
          {r.status === "pending_department" ? <div className="acts">{can("uni.dem.approve") && <Button size="sm" icon="key" onClick={() => setAppr(r)}>Valider &amp; générer le code</Button>}{can("uni.dem.reject") && <Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={() => setRej(r.id)}>Refuser</Button>}</div>
            : r.status === "approved" ? <div className="acts"><span className="mono code-chip">{r.generated_code}</span><span className="muted" style={{ fontSize: 13 }}>Validée par {r.validated_by || ""} le {fmtLong(r.validated_at)}</span>{can("uni.codes.letters") && <Button variant="ghost" size="sm" icon="dl" onClick={() => setLetter(r.code_id)}>Lettre</Button>}</div>
            : <p className="muted" style={{ fontSize: 13, margin: 0 }}>Refusée le {fmtLong(r.validated_at)} · {r.rejection_reason}</p>}
        </article>)) : <div className="empty"><Icon name="inbox" /><div>Aucune demande pour le moment.</div></div>)
        : <CodesTab onLetter={setLetter} />}
      {rej && <ReasonModal title="Refuser la demande ?" text="L’étudiant est prévenu par e-mail et pourra déposer une nouvelle demande." ok="Refuser"
        presets={["Inscription non à jour pour l’année académique.", "Période incompatible avec le calendrier académique.", "Entreprises sans lien avec la filière : proposez d’autres structures."]}
        onSubmit={async (t) => { const r = await R.reject(rej, t); if (r.ok) { toast("Demande refusée · étudiant prévenu"); refresh(); } return r; }} onClose={() => setRej(null)} />}
      {appr && <ApproveDrawer r={appr} onClose={() => setAppr(null)} onDone={(codeId) => { setAppr(null); refresh(); setTimeout(() => setLetter(codeId), 400); }} />}
      {letter && <LetterModal id={letter} onClose={() => setLetter(null)} />}
    </div>
  );
}

function ApproveDrawer({ r, onClose, onDone }) {
  const SU = window.SU, months = Math.max(1, Math.round((new Date(r.desired_period.fin) - new Date(r.desired_period.debut)) / (30.4 * DAY)));
  const [f, set] = useForm({ debut: r.desired_period.debut, fin: r.desired_period.fin, duree: `${months} mois`, promotion: (SU.Ref.level(r.student.niveau) || {}).label || "", faculte: r.student.filiere ? "Filière " + r.student.filiere : "", encadreur: "", objet: "" });
  const [err, setErr] = useState("");
  async function go() { const res = await SU.Requests.approve(r.id, f); if (!res.ok) return setErr(res.err); toast(`Code ${res.code.code} généré · lettre envoyée à l’étudiant`); onDone(res.code.id); }
  return (
    <Drawer title="Valider & générer le code" onClose={onClose} foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="check" onClick={go}>Valider &amp; générer</Button></>}>
      <div className="offer-mini"><b>{r.student.name}</b><span>{r.student.filiere || ""} · {r.company_1.name} / {r.company_2.name}</span></div>
      <div className="grid2"><div className="field"><label htmlFor="aD">Début du stage</label><input className="input" type="date" id="aD" value={f.debut} onChange={set("debut")} /></div><div className="field"><label htmlFor="aF">Fin du stage</label><input className="input" type="date" id="aF" value={f.fin} onChange={set("fin")} /></div></div>
      <div className="grid2"><div className="field"><label htmlFor="aDu">Durée (texte de la lettre)</label><input className="input" id="aDu" value={f.duree} onChange={set("duree")} /></div><div className="field"><label htmlFor="aP">Promotion</label><input className="input" id="aP" value={f.promotion} onChange={set("promotion")} /></div></div>
      <div className="field"><label htmlFor="aFa">Faculté / département</label><input className="input" id="aFa" value={f.faculte} onChange={set("faculte")} /></div>
      <div className="field"><label htmlFor="aE">Encadreur académique <span className="cb-req">*</span></label><input className="input" id="aE" placeholder="Ex. Prof. Kabasele" value={f.encadreur} onChange={set("encadreur")} data-autofocus /></div>
      <div className="field"><label htmlFor="aO">Objet du stage <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label><input className="input" id="aO" value={f.objet} onChange={set("objet")} /></div>
      <div className="alert info"><Icon name="key" /><span>Code valable <b>uniquement</b> chez {r.company_1.name} et {r.company_2.name}, lettre officielle et e-mail à l’étudiant ; les 2 entreprises sont informées.</span></div>
      <ErrBox msg={err} />
    </Drawer>
  );
}

function CodesTab({ onLetter }) {
  const SU = useSUData(); const [qs, setQs] = useState(""), [gen, setGen] = useState(null), [rev, setRev] = useState(null);
  const q = qs.toLowerCase(), S = SU.Stage.students().filter((s) => !q || [s.name, s.filiere, ...s.codes.map((c) => c.code)].join(" ").toLowerCase().includes(q));
  return <>
    <div className="jtools"><div className="search"><Icon name="search" /><input className="input" placeholder="Étudiant, filière, code" aria-label="Rechercher un étudiant" value={qs} onChange={(e) => setQs(e.target.value)} /></div><span className="hint">{S.length} étudiant{pl(S.length)} rattaché{pl(S.length)}</span></div>
    <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Étudiant</th><th>Filière</th><th>Code</th><th>Utilisations</th><th>Statut</th><th /></tr></thead><tbody>
      {S.length ? S.map((s, i) => {
        const c = s.codes.find((x) => x.status === "active") || s.codes[0];
        return (
          <tr key={s.id} style={{ animationDelay: `${i * 30}ms` }}>
            <td><b style={{ fontWeight: 400 }}>{s.name}</b><span className="t2">{s.email}{s.suId ? " · " + s.suId : ""}</span></td><td>{s.filiere || "—"}<span className="t2">{(SU.Ref.level(s.niveau) || {}).label || ""}</span></td>
            <td>{c ? <><span className="mono">{c.code}</span><span className="t2">du {day(c.letter.debut)} au {day(c.letter.fin)}</span></> : <span className="muted">Aucun code</span>}</td>
            <td>{c ? <><Uses c={c} label="" />{c.uses_detail.length > 0 && <span className="t2">{c.uses_detail.map((x) => `${x.entreprise} (${x.statut})`).join(" · ")}</span>}</> : "—"}</td>
            <td>{c && <span className={`tag tn-${ST_TONE[c.status]}`}>{SU.Stage.CODE_ST[c.status]}</span>}</td>
            <td style={{ whiteSpace: "nowrap" }}>{c && can("uni.codes.letters") && <Button variant="quiet" size="sm" onClick={() => onLetter(c.id)}>Lettre</Button>}
              {c && c.status === "active" ? (can("uni.codes.revoke") && <Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={() => setRev(c.id)}>Révoquer</Button>) : (can("uni.codes.generate") && <Button size="sm" onClick={() => setGen(s)}>{c ? "Nouveau code" : "Générer"}</Button>)}</td>
          </tr>);
      }) : <tr><td colSpan="6"><div className="empty">Aucun étudiant de votre établissement n’est inscrit sur STEP-Up.</div></td></tr>}
    </tbody></table></div>
    {rev && <ReasonModal title="Révoquer ce code ?" text="Il ne pourra plus servir à postuler ; les candidatures envoyées restent en cours. L’étudiant est prévenu." ok="Révoquer"
      onSubmit={async (t) => { const r = await SU.Stage.revoke(rev, t); if (r.ok) { toast("Code révoqué · étudiant prévenu"); refresh(); } return r; }} onClose={() => setRev(null)} />}
    {gen && <GenDrawer s={gen} onClose={() => setGen(null)} onDone={(id) => { setGen(null); refresh(); setTimeout(() => onLetter(id), 400); }} />}
  </>;
}

function GenDrawer({ s, onClose, onDone }) {
  const SU = window.SU;
  const [f, set] = useForm({ debut: inDays(14), fin: inDays(75), duree: "deux mois", promotion: "", faculte: s.filiere ? "Filière " + s.filiere : "", encadreur: "", objet: "" });
  const [c1, setC1] = useState(null), [c2, setC2] = useState(null), [err, setErr] = useState(""), p1 = useRef(null), p2 = useRef(null);
  async function go() {
    if (p1.current.validate() || p2.current.validate()) return;
    const r = await SU.Stage.generate(s.id, { ...f, companies: [p1.current.get(), p2.current.get()] });
    if (!r.ok) return setErr(r.err);
    toast("Code généré · envoyé par e-mail à l’étudiant"); onDone(r.code.id);
  }
  return (
    <Drawer title="Générer un code de stage académique" onClose={onClose} foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="send" onClick={go}>Générer et envoyer</Button></>}>
      <div className="offer-mini"><b>{s.name}</b><span>{s.email} · {s.filiere || ""}</span></div>
      <div className="grid2"><div className="field"><label htmlFor="gD">Début du stage <span className="cb-req">*</span></label><input className="input" type="date" id="gD" value={f.debut} onChange={set("debut")} /></div><div className="field"><label htmlFor="gF">Fin du stage <span className="cb-req">*</span></label><input className="input" type="date" id="gF" value={f.fin} onChange={set("fin")} /></div></div>
      <div className="grid2"><div className="field"><label htmlFor="gDu">Durée (texte de la lettre)</label><input className="input" id="gDu" value={f.duree} onChange={set("duree")} /></div><div className="field"><label htmlFor="gP">Promotion</label><input className="input" id="gP" placeholder="Ex. L3 Gestion financière" value={f.promotion} onChange={set("promotion")} /></div></div>
      <div className="field"><label htmlFor="gFa">Faculté / département</label><input className="input" id="gFa" value={f.faculte} onChange={set("faculte")} /></div>
      <div className="field"><label htmlFor="gE">Encadreur académique <span className="cb-req">*</span></label><input className="input" id="gE" placeholder="Ex. Prof. Kabasele" value={f.encadreur} onChange={set("encadreur")} /></div>
      <div className="field"><label htmlFor="gO">Objet du stage <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label><input className="input" id="gO" value={f.objet} onChange={set("objet")} /></div>
      <div className="grid2"><CompanyPicker ref={p1} label="Entreprise n° 1" exclude={c2} onChange={setC1} /><CompanyPicker ref={p2} label="Entreprise n° 2" exclude={c1} onChange={setC2} /></div>
      <div className="alert info"><Icon name="key" /><span>Code valable seulement chez ces 2 entreprises, envoyé avec la lettre officielle ; il expire à la fin du stage.</span></div>
      <ErrBox msg={err} />
    </Drawer>
  );
}

/* ═════ Cotation : résumé, journal, grille /20 ═════ */
function CotationSummary({ x }) {
  const I = window.SU.Interns, c = x.cotation;
  if (c.total == null) return <div className="empty">Cotation pas encore saisie par le maître de stage.</div>;
  return <>
    <div className="offer-mini"><b>{x.intitule}</b><span>{x.entreprise.name} · {day(x.debut)} → {day(x.fin)} · maître de stage : {x.maitre.nom}</span></div>
    <div className="cot-big"><div><span>Note</span><b>{c.total}<small>/20</small></b></div><div><span>Mention</span><b className="men">{c.mention}</b></div><div><span>Recommandation RH</span><b className="men">{I.RECO[c.recommandation] || "—"}</b></div></div>
    <div className="cbar">{I.CRIT.map((k) => <div key={k.id}><span>{k.label}</span><div className="bar2"><i style={{ width: `${((c.scores[k.id] || 0) / k.max) * 100}%` }} /></div><b>{c.scores[k.id] ?? "—"}/{k.max}</b></div>)}</div>
    <div className="fv"><section><h5>Appréciations</h5><dl><div><dt>Points forts</dt><dd>{c.appreciations.points_forts || "—"}</dd></div><div><dt>Axes d’amélioration</dt><dd>{c.appreciations.axes || "—"}</dd></div></dl><p style={{ margin: "10px 0 0" }}>{c.appreciations.commentaire}</p></section></div>
  </>;
}
function AuditTrail({ x }) {
  if (!x.audit.length) return null;
  return <div className="blk" style={{ marginTop: 16 }}><h5>Journal d’audit de la cotation</h5><ol className="tline">{x.audit.map((a, i) => <li key={i} className={`r-${a.role}`}><b>{a.action}</b><span>{a.actor} · {fmtLong(a.at)}</span>
    {a.before && a.after && a.before.total != null && a.after.total != null && a.before.total !== a.after.total && <p>{a.before.total}/20 → {a.after.total}/20</p>}{a.motif && <p>{a.motif}</p>}</li>)}</ol></div>;
}
function Grid({ sc, onChange }) {
  const I = window.SU.Interns, filled = I.CRIT.every((k) => sc[k.id] !== "" && sc[k.id] != null), t = I.totalOf(sc);
  const set = (k, v) => { let x = v; if (x !== "" && +x > k.max) x = k.max; if (x !== "" && +x < 0) x = 0; onChange({ ...sc, [k.id]: x === "" ? "" : String(x) }); };
  return <>
    <div className="cgrid">{I.CRIT.map((k) => (
      <div key={k.id} className="crit"><div className="crit-h"><b>{k.label}</b><span><input type="number" className="input" min="0" max={k.max} step="0.5" value={sc[k.id] ?? ""} aria-label={`${k.label} sur ${k.max}`} onChange={(e) => set(k, e.target.value)} /> / {k.max}</span></div>
        <input type="range" min="0" max={k.max} step="0.5" value={sc[k.id] === "" || sc[k.id] == null ? 0 : sc[k.id]} tabIndex={-1} aria-hidden="true" onChange={(e) => set(k, e.target.value)} /></div>))}</div>
    <div className="cot-live"><div><span>Total</span><b>{filled ? t : "—"}</b><small>/20</small></div><div><span>Mention automatique</span><b className={filled ? "men t-" + MEN_TONE(t) : ""}>{filled ? I.MENTION(t) : "—"}</b></div></div>
  </>;
}
const scoresOf = (sc) => Object.fromEntries(window.SU.Interns.CRIT.map((k) => [k.id, sc && sc[k.id] != null ? String(sc[k.id]) : ""]));

/* ═════ UNIVERSITÉ · réception par lot, validation groupée, rectifications ═════ */
export function UniCotations() {
  const SU = useSUData(), I = SU.Interns;
  const [sp] = useSearchParams();
  const [tab, setTab] = useState(sp.get("tab") || "recues"), [f, setF] = useState({ q: "", ent: "", lot: "", st: "" }), [sel, setSel] = useState(() => new Set());
  const [detail, setDetail] = useState(sp.get("id")), [refuse, setRefuse] = useState(null), [hours, setHours] = useState({});
  const rec = I.received(), rqN = I.rectifications().filter((r) => r.status === "en_attente").length, toValN = rec.filter((x) => !(x.cotation.univ && x.cotation.univ.status === "validee")).length;
  const toggle = (id, on) => setSel((s) => { const n = new Set(s); on ? n.add(id) : n.delete(id); return n; });
  let body = null;
  if (tab === "recues") {
    const ents = [...new Set(rec.map((x) => x.entreprise.name))], lots = [...new Set(rec.map((x) => x.batch && x.batch.ref).filter(Boolean))];
    const L = rec.filter((x) => (!f.q || [x.student.name, x.entreprise.name, x.intitule].join(" ").toLowerCase().includes(f.q.toLowerCase())) && (!f.ent || x.entreprise.name === f.ent) && (!f.lot || (x.batch && x.batch.ref) === f.lot)
      && (!f.st || (f.st === "valider" ? !(x.cotation.univ && x.cotation.univ.status === "validee") && x.cotation.status === "transmitted_locked" : f.st === "validee" ? x.cotation.univ && x.cotation.univ.status === "validee" : x.cotation.status === "unlocked")));
    const selectable = L.filter((x) => x.cotation.status === "transmitted_locked" && !(x.cotation.univ && x.cotation.univ.status === "validee"));
    const S = [...sel].filter((id) => selectable.some((x) => x.id === id));
    const exp = () => { csv("stepup-cotations.csv", [["Étudiant", "Filière", "Entreprise", "Stage", "Début", "Fin", "Lot", "Savoir-être /8", "Compétences /8", "Initiative /4", "Total /20", "Mention", "Recommandation RH", "Version", "Statut", "Validée le"], ...L.map((x) => { const c = x.cotation; return [x.student.name, x.student.filiere, x.entreprise.name, x.intitule, x.debut, x.fin, x.batch ? x.batch.ref : "", c.scores.savoir_etre, c.scores.competences, c.scores.initiative, c.total, c.mention, I.RECO[c.recommandation] || "", c.version, c.univ && c.univ.status === "validee" ? "Validée" : c.status === "unlocked" ? "En rectification" : "À valider", c.univ && c.univ.validated_at ? c.univ.validated_at : ""]; })]); toast(`${L.length} ligne${pl(L.length)} exportée${pl(L.length)}`); };
    body = <>
      <div className="jtools"><div className="search"><Icon name="search" /><input className="input" placeholder="Étudiant, entreprise, stage" aria-label="Rechercher" value={f.q} onChange={(e) => setF({ ...f, q: e.target.value })} /></div>
        <select className="input" aria-label="Entreprise" value={f.ent} onChange={(e) => setF({ ...f, ent: e.target.value })}><option value="">Toutes les entreprises</option>{ents.map((e) => <option key={e}>{e}</option>)}</select>
        <select className="input" aria-label="Lot" value={f.lot} onChange={(e) => setF({ ...f, lot: e.target.value })}><option value="">Tous les lots</option>{lots.map((e) => <option key={e}>{e}</option>)}</select>
        <select className="input" aria-label="Statut" value={f.st} onChange={(e) => setF({ ...f, st: e.target.value })}><option value="">Tous les statuts</option><option value="valider">À valider</option><option value="validee">Validées</option><option value="unlocked">En rectification</option></select>
        <Button variant="ghost" size="sm" icon="dl" onClick={exp}>Exporter CSV</Button></div>
      {S.length > 0 && can("uni.cot.validate") && <div className="bulk"><span>{S.length} sélectionnée{pl(S.length)}</span><span style={{ flex: 1 }} />
        <Button icon="check" onClick={async () => { if (!(await confirmBox(`Valider ${S.length} cotation${pl(S.length)} ?`, "La validation académique est journalisée et chaque étudiant est prévenu.", "Valider"))) return; const r = await I.validate(S); if (!r.ok) return toast(r.err, "err"); setSel(new Set()); toast(`${r.n} cotation${pl(r.n)} validée${pl(r.n)}`); refresh(); }}>Valider académiquement</Button>
        <Button variant="quiet" onClick={() => setSel(new Set())}>Désélectionner</Button></div>}
      <div className="tbl-wrap"><table className="tbl"><thead><tr><th style={{ width: 40 }}><label className="check"><input type="checkbox" aria-label="Tout sélectionner" checked={selectable.length > 0 && selectable.every((x) => sel.has(x.id))} onChange={(e) => { const on = e.target.checked; setSel((s) => { const n = new Set(s); selectable.forEach((x) => (on ? n.add(x.id) : n.delete(x.id))); return n; }); }} /></label></th><th>Étudiant</th><th>Entreprise · stage</th><th>Lot</th><th>Note /20</th><th>Mention</th><th>Statut</th><th /></tr></thead><tbody>
        {L.length ? L.map((x, i) => { const c = x.cotation, val = c.univ && c.univ.status === "validee"; return (
          <tr key={x.id} style={{ animationDelay: `${i * 30}ms` }} className={sel.has(x.id) ? "sel" : ""}>
            <td><label className="check"><input type="checkbox" aria-label="Sélectionner" checked={sel.has(x.id)} disabled={val || c.status !== "transmitted_locked"} onChange={(e) => toggle(x.id, e.target.checked)} /></label></td>
            <td><b style={{ fontWeight: 400 }}>{x.student.name}</b><span className="t2">{x.student.filiere || ""}</span></td><td>{x.entreprise.name}<span className="t2">{x.intitule} · {day(x.debut)} → {day(x.fin)}</span></td>
            <td className="mono">{x.batch ? x.batch.ref : "—"}</td><td><b className="note">{c.total}</b>{c.version > 1 && <span className="t2">v{c.version} (rectifiée)</span>}</td><td><span className={`tag tn-${MEN_TONE(c.total)}`}>{c.mention}</span></td>
            <td>{c.status === "unlocked" ? <span className="tag tn-warn"><Unlock />En rectification</span> : val ? <span className="tag tn-ok"><Lock />Validée</span> : <span className="tag tn-info"><Lock />À valider</span>}{x.pending_rect && <span className="t2" style={{ color: "var(--warn)" }}>Demande de rectification</span>}</td>
            <td><Button variant="quiet" size="sm" onClick={() => setDetail(x.id)}>Détail</Button></td></tr>); })
          : <tr><td colSpan="8"><div className="empty"><Icon name="inbox" /><div>Aucune cotation ne correspond.</div></div></td></tr>}
      </tbody></table></div>
    </>;
  } else if (tab === "lots") {
    const B = I.batches();
    body = B.length ? <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Lot</th><th>Entreprise</th><th>Envoyé</th><th>Cotations</th><th>Validées</th><th /></tr></thead><tbody>{B.map((b) => {
      const its = rec.filter((x) => b.internship_ids.includes(x.id)), nv = its.filter((x) => x.cotation.univ && x.cotation.univ.status === "validee").length;
      return <tr key={b.id}><td className="mono">{b.ref}</td><td>{b.entreprise}<span className="t2">par {b.sent_by}</span></td><td className="muted">{fmtLong(b.sent_at)}</td><td>{b.count}</td><td>{nv}/{its.length}</td>
        <td style={{ whiteSpace: "nowrap" }}><Button variant="quiet" size="sm" onClick={() => { setF({ ...f, lot: b.ref }); setTab("recues"); }}>Voir</Button>
          {nv < its.length && can("uni.cot.validate") && <Button size="sm" onClick={async () => { if (!(await confirmBox(`Valider le lot ${b.ref} ?`, "Toutes les cotations verrouillées du lot sont validées académiquement.", "Valider le lot"))) return; const r = await I.validate(b.internship_ids); if (!r.ok) return toast(r.err, "err"); toast(`${r.n} cotation${pl(r.n)} validée${pl(r.n)}${r.skipped ? ` · ${r.skipped} ignorée(s)` : ""}`); refresh(); }}>Valider le lot</Button>}</td></tr>;
    })}</tbody></table></div> : <div className="empty">Aucun lot reçu.</div>;
  } else {
    const RQ = I.rectifications();
    body = RQ.length ? RQ.map((r) => {
      const it = r.internship, ST = { en_attente: ["En attente", "warn"], approuvee: ["Approuvée · déverrouillée", "info"], refusee: ["Refusée", "err"], appliquee: ["Appliquée · reverrouillée", "ok"], expiree: ["Expirée · reverrouillée", "neutral"] }[r.status];
      const h = hours[r.id] || 48;
      return (
        <article key={r.id} className="rq"><div className="rq-h"><div><b>{it.student.name}</b><span>{it.entreprise.name} · {it.intitule} · demandée par {r.requested_by} le {fmtLong(r.at)}</span></div><span className={`tag tn-${ST[1]}`}>{ST[0]}</span></div>
          <div className="rq-cmp"><div><span>Note transmise</span><b>{r.current.total}/20</b><small>{I.CRIT.map((c) => `${c.label.split(" /")[0]} ${r.current.scores[c.id]}`).join(" · ")}</small></div><i>→</i>
            <div className="new"><span>Note proposée</span><b>{r.proposed.total}/20</b><small>{r.proposed.mention} · {I.CRIT.map((c) => `${c.label.split(" /")[0]} ${r.proposed.scores[c.id]}`).join(" · ")}</small></div></div>
          <p><b style={{ fontWeight: 400 }}>{I.RECT_MOTIFS[r.motif]}</b> — {r.justification}</p>
          {r.status === "en_attente" ? <div className="acts">
            <select className="input" style={{ width: "auto", height: 36 }} aria-label="Durée du déverrouillage" value={h} onChange={(e) => setHours({ ...hours, [r.id]: +e.target.value })}>{[24, 48, 72].map((x) => <option key={x} value={x}>Déverrouiller {x} h</option>)}</select>
            {can("uni.cot.rectif") && <><Button size="sm" onClick={async () => { if (!(await confirmBox("Approuver la rectification ?", `La cotation est déverrouillée ${h} h pour le maître de stage, puis reverrouillée à la retransmission ou à l’expiration. Tout est journalisé.`, "Approuver"))) return; const x = await I.decideRectification(r.id, true, "", h); toast(x.ok ? "Approuvée · cotation déverrouillée temporairement" : x.err, x.ok ? "" : "err"); refresh(); }}><Unlock />Approuver</Button>
            <Button variant="danger" size="sm" onClick={() => setRefuse(r.id)}>Refuser</Button></>}</div>
            : <p className="muted" style={{ fontSize: 13 }}>{r.decided_by && `Décision de ${r.decided_by} le ${fmtLong(r.decided_at)}${r.decision_note ? " · " + r.decision_note : ""}`}{r.unlock_until && r.status === "approuvee" ? ` · déverrouillée jusqu’au ${fmtLong(r.unlock_until)}` : ""}</p>}
        </article>);
    }) : <div className="empty"><Icon name="check" /><div>Aucune demande de rectification.</div></div>;
  }
  const dx = detail && I.received().concat(I.ongoing()).find((y) => y.id === detail);
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination de l’établissement</span><h1>Cotations de stage reçues</h1><p>Cotations reçues par lots. Une cotation transmise est verrouillée : toute correction passe par une rectification.</p></div></div>
      <div className="jtabs" role="tablist">{[["recues", "Cotations", toValN], ["lots", "Lots reçus", I.batches().length], ["rect", "Rectifications", rqN]].map(([k, l, n]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em className={k !== "lots" && n && tab !== k ? "hot" : ""}>{n}</em></button>)}</div>
      {body}
      {refuse && <ReasonModal title="Refuser la rectification ?" text="La cotation reste verrouillée. Le maître de stage reçoit votre motif." ok="Refuser"
        onSubmit={async (t) => { const r = await I.decideRectification(refuse, false, t); if (r.ok) { toast("Rectification refusée"); refresh(); } return r; }} onClose={() => setRefuse(null)} />}
      {dx && <Drawer className="wide" title={`Cotation · ${dx.student.name}`} onClose={() => setDetail(null)}
        foot={<><Link className="btn btn-quiet" to="/stages/messages"><Icon name="mail" />Écrire au maître de stage</Link><Button onClick={() => setDetail(null)}>Fermer</Button></>}>
        <CotationSummary x={dx} /><AuditTrail x={dx} /></Drawer>}
    </div>
  );
}

/* ═════ ENTREPRISE · stagiaires, cotation /20, envoi par lot, rectification ═════ */
export function EntInterns() {
  const SU = useSUData(), I = SU.Interns;
  const [sel, setSel] = useState(() => new Set()), [form, setForm] = useState(null), [view, setView] = useState(null), [rect, setRect] = useState(null);
  const L = I.mine(), S = [...sel].filter((id) => { const x = L.find((y) => y.id === id); return x && x.cotation.status === "brouillon"; });
  async function send() {
    const L2 = L.filter((x) => S.includes(x.id));
    if (!(await confirmBox(`Envoyer ${L2.length} cotation${pl(L2.length)} ?`, `Un lot par établissement (${[...new Set(L2.map((x) => x.university.sigle || x.university.name))].join(", ")}). Les cotations envoyées sont verrouillées : toute correction passera par une rectification.`, "Envoyer le lot"))) return;
    const r = await I.sendBatch(S); if (!r.ok) return toast(r.err, "err");
    setSel(new Set()); toast(`Lot${pl(r.refs.length)} envoyé${pl(r.refs.length)} : ${r.refs.join(", ")}`); refresh();
  }
  const vx = view && L.find((y) => y.id === view);
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Maître de stage</span><h1>Stagiaires et cotations</h1><p>Notez sur 20 (savoir-être /8, compétences /8, initiative /4), puis envoyez par lot. Une cotation transmise est verrouillée.</p></div>
        <Link className="btn btn-ghost" to="/stages/messages"><Icon name="mail" />Messagerie établissements</Link></div>
      <CompanyAuthorizations />
      {S.length > 0 && can("ent.stag.send") && <div className="bulk"><span>{S.length} cotation{pl(S.length)} prête{pl(S.length)}</span><span style={{ flex: 1 }} /><Button icon="send" onClick={send}>Envoyer le lot à l’établissement</Button><Button variant="quiet" onClick={() => setSel(new Set())}>Désélectionner</Button></div>}
      <div className="tbl-wrap"><table className="tbl"><thead><tr><th style={{ width: 40 }} /><th>Stagiaire</th><th>Établissement</th><th>Stage</th><th>Cotation</th><th>Statut</th><th /></tr></thead><tbody>
        {L.length ? L.map((x, i) => { const c = x.cotation, pr = x.pending_rect, ap = x.rectifications.find((r) => r.status === "approuvee"); return (
          <tr key={x.id} style={{ animationDelay: `${i * 30}ms` }} className={sel.has(x.id) ? "sel" : ""}>
            <td><label className="check"><input type="checkbox" aria-label="Ajouter au lot" checked={sel.has(x.id)} disabled={c.status !== "brouillon" || !can("ent.stag.send")} onChange={(e) => { const on = e.target.checked; setSel((s) => { const n = new Set(s); on ? n.add(x.id) : n.delete(x.id); return n; }); }} /></label></td>
            <td><b style={{ fontWeight: 400 }}>{x.student.name}</b><span className="t2">{x.student.filiere || ""}</span></td><td>{x.university.sigle || x.university.name || "—"}</td>
            <td>{x.intitule}<span className="t2">{day(x.debut)} → {day(x.fin)} · {SU.Jobs.CONTRATS[x.type] || ""}</span></td>
            <td>{c.total != null ? <><b className="note">{c.total}</b>/20<span className="t2">{c.mention}</span></> : <span className="muted">—</span>}</td>
            <td><span className={`tag tn-${COT_TONE[c.status]}`}>{c.status === "transmitted_locked" ? <Lock /> : c.status === "unlocked" ? <Unlock /> : null}{I.COT_ST[c.status]}</span>
              {pr && <span className="t2" style={{ color: "var(--warn)" }}>Rectification demandée</span>}{c.status === "unlocked" && c.unlock_until && <span className="t2" style={{ color: "var(--warn)" }}>jusqu’au {fmtLong(c.unlock_until)}</span>}
              {c.univ && c.univ.status === "validee" && <span className="t2" style={{ color: "var(--ok)" }}>Validée par l’établissement</span>}{x.batch && <span className="t2">{x.batch.ref}</span>}</td>
            <td style={{ whiteSpace: "nowrap" }}>{c.status === "transmitted_locked" ? <><Button variant="quiet" size="sm" onClick={() => setView(x.id)}>Voir</Button>{!pr && !ap && can("ent.stag.rectif") && <Button variant="ghost" size="sm" onClick={() => setRect(x.id)}>Demander une rectification</Button>}</>
              : can("ent.stag.cotation") && <Button variant={c.status === "a_faire" || c.status === "unlocked" ? "primary" : "ghost"} size="sm" onClick={() => setForm(x.id)}>{c.status === "a_faire" ? "Coter" : c.status === "unlocked" ? "Rectifier" : "Modifier"}</Button>}</td>
          </tr>); }) : <tr><td colSpan="7"><div className="empty"><Icon name="users" /><div>Aucun stagiaire. Ils apparaissent quand vous retenez un candidat sur une offre de stage.</div></div></td></tr>}
      </tbody></table></div>
      <p className="caption" style={{ fontSize: 12, color: "var(--slate)", marginTop: 10 }}>Mentions : ≥ 18 la plus grande distinction · ≥ 16 grande distinction · ≥ 14 distinction · ≥ 10 satisfaction · &lt; 10 ajourné.</p>
      {form && <CotForm id={form} onClose={() => setForm(null)} onSaved={(relocked) => { const id = form; setForm(null); if (!relocked) setSel((s) => new Set(s).add(id)); refresh(); }} />}
      {rect && <RectModal id={rect} onClose={() => setRect(null)} />}
      {vx && <Drawer className="wide" title={`Cotation · ${vx.student.name}`} onClose={() => setView(null)} foot={<Button onClick={() => setView(null)}>Fermer</Button>}>
        <div className="alert info"><Lock /><span>Transmise dans le lot {vx.batch ? vx.batch.ref : ""} et verrouillée{vx.cotation.univ && vx.cotation.univ.status === "validee" ? " · validée par l’établissement" : ""}.</span></div>
        <CotationSummary x={vx} /><AuditTrail x={vx} /></Drawer>}
    </div>
  );
}

function CotForm({ id, onClose, onSaved }) {
  const I = window.SU.Interns, x = I.mine().find((y) => y.id === id), c = x.cotation, unlocked = c.status === "unlocked";
  const ap = x.rectifications.find((r) => r.status === "approuvee");
  const [sc, setSc] = useState(() => scoresOf(unlocked && ap ? ap.proposed.scores : c.scores));
  const [f, set] = useForm({ points_forts: c.appreciations.points_forts || "", axes: c.appreciations.axes || "", commentaire: c.appreciations.commentaire || "", reco: c.recommandation || "" });
  const [err, setErr] = useState("");
  async function save() {
    const r = await I.saveCotation(id, { scores: sc, appreciations: { points_forts: f.points_forts, axes: f.axes, commentaire: f.commentaire }, recommandation: f.reco });
    if (!r.ok) return setErr(r.err);
    toast(r.relocked ? "Cotation rectifiée · retransmise et reverrouillée" : "Cotation enregistrée · cochez-la pour l’envoyer dans un lot"); onSaved(r.relocked);
  }
  return (
    <Drawer className="wide" title={`${unlocked ? "Rectifier" : "Coter"} · ${x.student.name}`} onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save}>{unlocked ? <><Lock />Enregistrer, retransmettre et reverrouiller</> : "Enregistrer la cotation"}</Button></>}>
      {unlocked && <div className="alert warn"><Unlock /><span>Déverrouillée par {ap ? ap.decided_by : "l’établissement"} jusqu’au {fmtLong(c.unlock_until)}. Note proposée pré-remplie ; l’enregistrement retransmet et reverrouille.</span></div>}
      <div className="offer-mini"><b>{x.intitule}</b><span>{x.university.name || ""} · {day(x.debut)} → {day(x.fin)} · maître de stage : {x.maitre.nom}</span></div>
      <div className="blk"><h5>Évaluation structurée sur 20</h5><Grid sc={sc} onChange={setSc} /></div>
      <div className="field"><label htmlFor="pf">Points forts</label><textarea className="input" id="pf" rows={2} style={{ minHeight: 60 }} value={f.points_forts} onChange={set("points_forts")} /></div>
      <div className="field"><label htmlFor="pa">Axes d’amélioration</label><textarea className="input" id="pa" rows={2} style={{ minHeight: 60 }} value={f.axes} onChange={set("axes")} /></div>
      <div className="field"><label htmlFor="pc">Appréciation générale <span className="cb-req">*</span></label><textarea className="input" id="pc" rows={3} style={{ minHeight: 80 }} value={f.commentaire} onChange={set("commentaire")} /></div>
      <div className="field"><label htmlFor="pr">Recommandation RH</label><select className="input" id="pr" value={f.reco} onChange={set("reco")}><option value="">—</option>{Object.entries(I.RECO).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></div>
      <ErrBox msg={err} />
    </Drawer>
  );
}

function RectModal({ id, onClose }) {
  const I = window.SU.Interns, x = I.mine().find((y) => y.id === id), c = x.cotation;
  const [sc, setSc] = useState(() => scoresOf(c.scores)), [motif, setMotif] = useState(""), [just, setJust] = useState(""), [err, setErr] = useState("");
  return (
    <Modal className="cot-modal" onClose={onClose} label="Demande de rectification">
      <h3>Demande de rectification</h3><p>{x.student.name} · note transmise <b style={{ fontWeight: 400 }}>{c.total}/20 ({c.mention})</b>. Elle reste verrouillée jusqu’à la décision de l’établissement.</p>
      <div style={{ display: "grid", gap: 14, marginTop: 14 }}>
        <div className="field"><label htmlFor="rm">Motif <span className="cb-req">*</span></label><select className="input" id="rm" value={motif} onChange={(e) => setMotif(e.target.value)}><option value="">—</option>{Object.entries(I.RECT_MOTIFS).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></div>
        <div className="field"><label htmlFor="rj">Justification <span className="cb-req">*</span></label><textarea className="input" id="rj" rows={3} style={{ minHeight: 80 }} placeholder="L’erreur ou l’élément nouveau (30 caractères minimum)." value={just} onChange={(e) => setJust(e.target.value)} /></div>
        <div className="blk"><h5>Nouvelle note proposée</h5><Grid sc={sc} onChange={setSc} /></div>
        <ErrBox msg={err} style={{ margin: 0 }} />
      </div>
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button>
        <Button onClick={async () => { const r = await I.requestRectification(id, { motif, justification: just, proposed: sc }); if (!r.ok) return setErr(r.err); onClose(); toast("Demande envoyée à l’établissement"); refresh(); }}>Envoyer la demande</Button></div>
    </Modal>
  );
}

/* ═════ ENTREPRISE · autorisations de stage académique reçues (validation directe du stage) ═════ */
function CompanyAuthorizations() {
  const SU = useSUData(), L = SU.Stage.forCompany();
  const [letter, setLetter] = useState(null), [dec, setDec] = useState(null), [val, setVal] = useState(null);
  if (!L.length) return null;
  const pending = L.filter((c) => c.status === "active" && !c.my_response).length, me = SU.current();
  return (
    <section className="card sect" style={{ marginBottom: 16 }}>
      <div className="card-h"><h2>Autorisations de stage académique</h2><span className={`tag ${pending ? "tn-warn" : "plain"}`}>{pending} en attente de votre réponse</span></div>
      <p className="muted" style={{ fontSize: 13, margin: "-6px 0 12px" }}>Votre entreprise fait partie des 2 choix de ces étudiants. Valider le stage verrouille définitivement le code.</p>
      {L.map((c) => { const resp = c.status === "validated_and_locked" ? (c.locked_by_company === me.id || c.my_response === "validee" ? "validee" : "cloturee") : c.my_response || "en_attente"; return (
        <div key={c.id} className="auth-row"><div><b>{c.student.name}</b><small>{c.student.filiere || ""} · {c.university.sigle || c.university.name} · du {day(c.letter.debut)} au {day(c.letter.fin)} · choix n° {c.my_rank}</small><small className="mono">{c.code}</small></div>
          <span className={`tag tn-${RESP[resp][1]}`}>{RESP[resp][0]}</span>
          <div className="acts"><Button variant="quiet" size="sm" onClick={() => setLetter(c.id)}>Lettre</Button>
            {c.status === "active" && !c.my_response && <><Button size="sm" icon="check" onClick={() => setVal(c)}>Valider le stage</Button><Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={() => setDec(c.id)}>Décliner</Button></>}</div></div>); })}
      {letter && <LetterModal id={letter} onClose={() => setLetter(null)} />}
      {dec && <ReasonModal title="Décliner ce stage ?" text="L’étudiant et son établissement sont prévenus. Le code reste valable chez l’autre entreprise." ok="Décliner"
        onSubmit={async (t) => { const r = await SU.Stage.companyDecline(dec, t); if (r.ok) { toast("Stage décliné · étudiant prévenu"); refresh(); } return r; }} onClose={() => setDec(null)} />}
      {val && <ValidateModal c={val} onClose={() => setVal(null)} />}
    </section>
  );
}
function ValidateModal({ c, onClose }) {
  const SU = window.SU, me = SU.current();
  const [f, set] = useForm({ intitule: `Stage académique · ${c.student.filiere || ""}`, debut: c.letter.debut, fin: c.letter.fin, maitre: `${me.prenom} ${me.nom}`, tel: me.tel || "" });
  const [err, setErr] = useState("");
  return (
    <Modal onClose={onClose} label="Valider le stage">
      <h3>Valider le stage de {c.student.name} ?</h3><p>Le code {c.code} sera <b style={{ fontWeight: 400 }}>définitivement verrouillé</b> ; l’autre entreprise et l’établissement sont prévenus. Le stage rejoint vos stagiaires à coter.</p>
      <div style={{ display: "grid", gap: 12, marginTop: 12 }}>
        <div className="field"><label htmlFor="vI">Intitulé du stage</label><input className="input" id="vI" value={f.intitule} onChange={set("intitule")} /></div>
        <div className="grid2"><div className="field"><label htmlFor="vD">Début</label><input className="input" type="date" id="vD" value={f.debut} onChange={set("debut")} /></div><div className="field"><label htmlFor="vF">Fin</label><input className="input" type="date" id="vF" value={f.fin} onChange={set("fin")} /></div></div>
        <div className="grid2"><div className="field"><label htmlFor="vM">Maître de stage <span className="cb-req">*</span></label><input className="input" id="vM" value={f.maitre} onChange={set("maitre")} /></div><PhoneInput id="vT" value={f.tel} onChange={(v) => set("tel")({ target: { value: v } })} /></div>
      </div>
      <ErrBox msg={err} style={{ marginTop: 10 }} />
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button>
        <Button onClick={async () => { const r = await SU.Stage.companyValidate(c.id, f); if (!r.ok) return setErr(r.err); onClose(); toast("Stage validé · code verrouillé"); refresh(); }}><Lock />Valider et verrouiller le code</Button></div>
    </Modal>
  );
}

/* ═════ ENTREPRISE · « Ouvert aux demandes de stage académique » (bloc de profil) ═════ */
export function CompanyAvailability() {
  const SU = window.SU, [a, setA] = useState(() => SU.Companies.availability()), [st, setSt] = useState(["", ""]), t = useRef(0);
  const save = async (patch) => { const r = await SU.Companies.setAvailability(patch); setSt(r.ok ? ["ok", "Enregistré à " + new Date().toLocaleTimeString(LOC(), { hour: "2-digit", minute: "2-digit" })] : ["err", r.err]); if (r.ok) setA(r.academic); return r; };
  const [cap, setCap] = useState(a.capacity ?? "");
  return (
    <section className="card sect" id="stageAca"><div className="card-h"><h2>Stage académique</h2><span className={`sv-st ${st[0]}`} role="status">{st[1]}</span></div>
      <label className="switch" style={{ borderTop: 0, paddingTop: 0 }}><div><b>Ouvert aux demandes de stage académique des étudiants</b><small>Badge « Ouvert aux demandes de stage » dans la recherche, même sans offre publiée.</small></div>
        <input type="checkbox" className="tg" checked={!!a.open} aria-label="Ouvert aux demandes de stage académique" onChange={(e) => { save({ open: e.target.checked }); toast(e.target.checked ? "Vous recevez désormais les demandes de stage académique" : "Demandes de stage académique fermées"); }} /></label>
      {a.open && <div className="av-more"><div className="grid2"><div className="field"><label htmlFor="avC">Nombre de places disponibles <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label>
        <input className="input" type="number" min="1" max="200" id="avC" placeholder="Ex. 3" value={cap} onChange={(e) => { const v = e.target.value; setCap(v); clearTimeout(t.current); t.current = setTimeout(() => save({ capacity: v }), 500); }} /></div><div /></div>
        <AssistedInput label="Filières souhaitées (facultatif)" multiple value={a.fields || []} source={() => SU.Ref.fields().map((f) => f.name)} placeholder="Ajouter une filière…" onChange={(v) => save({ fields: v })} /></div>}
    </section>
  );
}

/* ═════ MESSAGERIE Université ↔ Maître de stage (individuel par étudiant + groupe) ═════ */
export function Threads() {
  const SU = useSUData(), T = SU.Threads, me = SU.current(), uniSide = me.role === "universite";
  const [sp] = useSearchParams();
  const [cur, setCur] = useState(sp.get("t") || null), [filter, setFilter] = useState("all"), [tx, setTx] = useState("");
  const tmRef = useRef(null), txRef = useRef(null);
  const other = (t) => (uniSide ? t.entreprise : t.university_sigle || t.university);
  const all = T.list(), L = all.filter((t) => filter === "all" || t.type === filter);
  const curId = cur || (L[0] && L[0].id), t = all.find((x) => x.id === curId), nMsg = t ? t.messages.length : 0;
  useEffect(() => { if (t && t.unread) Promise.resolve(T.markRead(t.id)).then(refresh); }, [curId, nMsg]); // eslint-disable-line
  useEffect(() => { if (tmRef.current) tmRef.current.scrollTop = tmRef.current.scrollHeight; }, [curId, nMsg]);
  async function send(e) { if (e) e.preventDefault(); if (!t || !tx.trim()) return; const r = await T.send(t.id, tx); if (!r.ok) return toast(r.err, "err"); setTx(""); refresh(); setTimeout(() => txRef.current && txRef.current.focus(), 30); }
  return (
    <div className="view flush">
      <div className="thx">
        <aside className="thx-l"><div className="thx-h"><b>{uniSide ? "Maîtres de stage" : "Établissements"}</b>
          <div className="stseg">{[["all", "Tous"], ["groupe", "Groupes"], ["individuel", "Par étudiant"]].map(([k, l]) => <button key={k} type="button" aria-pressed={filter === k} onClick={() => setFilter(k)}>{l}</button>)}</div></div>
          {L.length ? L.map((x) => (
            <button key={x.id} type="button" className={`thi${x.id === curId ? " on" : ""}${x.unread ? " unr" : ""}`} onClick={() => setCur(x.id)}>
              <span className={`av${x.type === "groupe" ? " grp" : ""}`}>{x.type === "groupe" ? <Icon name="users" /> : (x.student || "?").split(" ").map((w) => w[0]).join("").slice(0, 2)}</span>
              <div><b>{x.type === "groupe" ? `${other(x)} · groupe` : x.student}</b><small>{x.type === "groupe" ? `${x.members.length} stagiaire${pl(x.members.length)} : ${x.members.join(", ")}` : `${other(x)} · ${x.stage || ""}`}</small><small className="last">{x.last ? `${x.last.from_name} : ${x.last.body.slice(0, 60)}` : "Aucun message"}</small></div>
              {x.unread > 0 && <em>{x.unread}</em>}</button>)) : <div className="empty">Aucun fil. Ils apparaissent avec les stages de vos étudiants.</div>}
        </aside>
        <section className="thx-r">
          {!t ? <div className="empty" style={{ paddingTop: "20vh" }}><Icon name="mail" /><div>Sélectionnez un fil.</div></div> : <>
            <header className="thx-ch"><div><b>{t.type === "groupe" ? `Groupe · ${other(t)}` : t.student}</b>
              <span>{t.type === "groupe" ? `${uniSide ? "Tous vos étudiants en stage chez" : "Tous les stagiaires de"} ${uniSide ? t.entreprise : t.university} : ${t.members.join(", ")}` : `${t.stage || ""} · ${uniSide ? t.entreprise : t.university}`}</span></div>
              <span className={`tag ${t.type === "groupe" ? "role" : "plain"}`}>{t.type === "groupe" ? "Groupe" : "Individuel"}</span></header>
            <div className="thx-m" ref={tmRef}>{t.messages.length ? t.messages.map((m, i) => <div key={m.id || i} className={`bub${m.from === me.id ? " me" : ""}`}><span>{m.from_name} · {fmtLong(m.at)}</span><p>{m.body}</p></div>)
              : <div className="empty">Démarrez l’échange : {t.type === "groupe" ? "message sur l’ensemble des stagiaires." : "message sur ce stagiaire."}</div>}</div>
            <form className="thx-f" onSubmit={send}><textarea ref={txRef} className="input" rows={2} aria-label="Votre message" placeholder="Votre message… (Entrée pour envoyer, Maj+Entrée pour un saut de ligne)" value={tx} onChange={(e) => setTx(e.target.value)}
              onKeyDown={(e) => { if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); send(); } }} /><Button type="submit" icon="send">Envoyer</Button></form>
          </>}
        </section>
      </div>
    </div>
  );
}

/* ═════ ÉTUDIANT · « Mon stage académique » : demande de code + suivi en temps réel ═════ */
export function StudentStage() {
  const SU = useSUData(), R = SU.Requests, ctxR = R.context(), L = R.mine(), last = L[0];
  const [letter, setLetter] = useState(null);
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Espace étudiant</span><h1>Mon stage académique</h1><p>Choisissez 2 entreprises et envoyez votre demande. Une fois validée, vous recevez votre code et votre lettre officielle.</p></div></div>
      {last && <Track r={last} onLetter={setLetter} />}
      {(!last || last.status !== "approved") && SU.Stage.mine().length > 0 && <StudentCodePanel />}
      {ctxR.can_request ? <RequestForm c={ctxR} /> : (!last || last.status !== "pending_department") && <div className={`alert ${ctxR.block.includes("actif") ? "info" : "warn"}`}><Icon name="key" /><span>{ctxR.block}</span></div>}
      {!ctxR.can_request && /pas encore inscrit/.test(ctxR.block || "") && <ActivationAsk kinds={["universite", "stage"]} university={ctxR.university && ctxR.university.name} />}
      {L.length > 1 && <details className="ag-past"><summary>Demandes précédentes ({L.length - 1})</summary>{L.slice(1).map((r) => <div key={r.id} className="lot-row"><b>{day(r.created_at)}</b><span>{r.company_1.name} / {r.company_2.name} · {r.status_label}{r.rejection_reason ? " · " + r.rejection_reason : ""}</span><time /></div>)}</details>}
      {letter && <LetterModal id={letter} onClose={() => setLetter(null)} />}
    </div>
  );
}
function TrackCo({ c, i }) { return <div className="rq-co"><span className="rk">{i}</span><div><b>{c.name}</b><small>{c.ville || ""}</small></div>{c.response && <span className={`tag tn-${RESP[c.response][1]}`}>{RESP[c.response][0]}</span>}</div>; }
function Track({ r, onLetter }) {
  const SU = window.SU, st = r.status, steps = [["Demande envoyée", true], ["Validation du Département des stages", st !== "pending_department"], ["Code généré · lettre disponible", st === "approved"]];
  return (
    <section className={`card trk st-${st}`}>
      <div className="card-h"><h2>Suivi de ma demande</h2><span className={`tag tn-${st === "approved" ? "ok" : st === "rejected" ? "err" : "warn"}`}><i className="live" />{r.status_label}</span></div>
      <ol className="stp stp3">{steps.map(([l, done], k) => <li key={l} className={st === "rejected" && k === 1 ? "bad" : done ? "done" : k === 1 && st === "pending_department" ? "cur" : ""}>{l}</li>)}</ol>
      <div className="req-g" style={{ marginTop: 16 }}><div><span className="lbl2">Entreprises demandées</span><TrackCo c={r.company_1} i={1} /><TrackCo c={r.company_2} i={2} /></div>
        <div><span className="lbl2">Période souhaitée</span><p className="per">du <b>{day(r.desired_period.debut)}</b> au <b>{day(r.desired_period.fin)}</b> · {r.academic_year}</p><p className="per"><small>Envoyée le {fmtLong(r.created_at)}</small></p></div></div>
      {st === "pending_department" && <div className="alert info" style={{ marginTop: 14 }}><Icon name="pulse" /><span>En attente du Département des stages de {r.university.name || "votre établissement"}. Cette page se met à jour dès sa réponse.</span></div>}
      {st === "rejected" && <div className="alert err" style={{ marginTop: 14 }}><Icon name="x" /><span>Demande refusée : {r.rejection_reason}. Vous pouvez en déposer une nouvelle ci-dessous.</span></div>}
      {st === "approved" && r.code && <>
        <div className={`scode st-${r.code.status}`} style={{ margin: "16px 0 0" }}><div className="scode-l">{r.code.status === "validated_and_locked" ? <Lock /> : <Icon name="key" />}<div><span>Code d’autorisation · valable uniquement chez ces 2 entreprises</span><b className="mono">{r.code.code}</b><small>Validé par {r.validated_by || ""} le {fmtLong(r.validated_at)}</small></div></div>
          <div className="scode-r"><span className={`tag tn-${ST_TONE[r.code.status]}`}>{SU.Stage.CODE_ST[r.code.status]}</span><div className="acts"><Button size="sm" icon="dl" onClick={() => onLetter(r.code.id)}>Télécharger la lettre d’autorisation</Button>{r.code.status === "active" && <Button variant="quiet" size="sm" onClick={() => copy(r.code.code)}>Copier le code</Button>}</div></div></div>
        <p className="muted" style={{ fontSize: 13, margin: "10px 0 0" }}>Présentez ce code et la lettre aux deux entreprises, ou postulez à leurs offres « Stage académique ». Il est verrouillé dès que l’une d’elles valide votre stage.</p>
      </>}
    </section>
  );
}
function RequestForm({ c }) {
  const SU = window.SU, R = SU.Requests, yr = new Date().getFullYear(), years = [`${yr - 1}-${yr}`, `${yr}-${yr + 1}`, `${yr + 1}-${yr + 2}`];
  const min = inDays(1);
  const [f, setF] = useState({ year: years[1], debut: inDays(30), fin: inDays(90), msg: "" });
  const set = (k) => (e) => { const v = e.target.value; setF((x) => ({ ...x, [k]: v })); };
  const [c1, setC1] = useState(null), [c2, setC2] = useState(null), [err, setErr] = useState(""), p1 = useRef(null), p2 = useRef(null);
  const n = f.debut && f.fin && f.fin > f.debut ? Math.round((new Date(f.fin) - new Date(f.debut)) / DAY) : 0;
  const addMonths = (m) => { const d = new Date((f.debut || new Date().toISOString().slice(0, 10)) + "T12:00"); d.setMonth(d.getMonth() + m); setF((x) => ({ ...x, fin: d.toISOString().slice(0, 10) })); };
  async function go() {
    const e1 = p1.current.validate(), e2 = p2.current.validate(); if (e1 || e2) return;
    if (p1.current.get() === p2.current.get()) { p2.current.setError("Choisissez une entreprise différente du choix n° 1."); return; }
    if (!(await confirmBox("Soumettre votre demande ?", "Elle sera examinée par le Département des stages de votre établissement. Vous serez prévenu(e) par e-mail.", "Soumettre"))) return;
    const r = await R.create({ company_choice_1_id: p1.current.get(), company_choice_2_id: p2.current.get(), academic_year: f.year, debut: f.debut, fin: f.fin, motivation: f.msg });
    if (!r.ok) return setErr(r.err);
    toast("Demande envoyée au Département des stages"); refresh(); scrollTo({ top: 0, behavior: "smooth" });
  }
  return (
    <section className="card sect"><div className="card-h"><h2>Demande de code d’autorisation de stage académique</h2></div>
      <div className="ro"><div><span>Université / Institut</span><b>{c.university.name}{c.university.sigle ? ` (${c.university.sigle})` : ""}</b></div><div><span>Filière</span><b>{c.filiere || "—"}</b></div><div><span>Niveau d’étude</span><b>{c.niveau || "—"}</b></div></div>
      <p className="muted" style={{ fontSize: 12, margin: "6px 0 16px" }}>Informations de votre profil, en lecture seule. <Link className="lnk" style={{ fontSize: 12 }} to="/profil">Les corriger</Link></p>
      <div className="grid2"><CompanyPicker ref={p1} label="Entreprise · choix n° 1" exclude={c2} onChange={setC1} /><CompanyPicker ref={p2} label="Entreprise · choix n° 2" exclude={c1} onChange={setC2} /></div>
      <p className="muted" style={{ fontSize: 12, margin: "6px 0 0" }}>Seules les entreprises ouvertes aux demandes ou ayant une offre « Stage académique » publiée sont proposées.</p>
      <div className="grid2" style={{ marginTop: 16 }}><div className="field"><label htmlFor="sY">Année académique</label><select className="input" id="sY" value={f.year} onChange={set("year")}>{years.map((y) => <option key={y}>{y}</option>)}</select></div><div />
        <div className="field"><label htmlFor="sD">Période souhaitée · début <span className="cb-req">*</span></label><input className="input" type="date" id="sD" min={min} value={f.debut} onChange={set("debut")} /></div>
        <div className="field"><label htmlFor="sF">Période souhaitée · fin <span className="cb-req">*</span></label><input className="input" type="date" id="sF" min={min} value={f.fin} onChange={set("fin")} /></div></div>
      <div className="dur-chips">{[[1, "1 mois"], [2, "2 mois"], [3, "3 mois"]].map(([m, l]) => <button key={m} type="button" onClick={() => addMonths(m)}>{l}</button>)}<span className="muted" style={{ fontSize: 12 }}>{n ? `${n} jours (≈ ${Math.round(n / 7)} semaines)` : "La fin doit être après le début."}</span></div>
      <div className="field" style={{ marginTop: 14 }}><label htmlFor="sM">Message au Département des stages <span style={{ color: "var(--smoke)" }}>(facultatif)</span></label><textarea className="input" id="sM" rows={2} style={{ minHeight: 60 }} placeholder="Objectif du stage, contraintes de calendrier…" value={f.msg} onChange={set("msg")} /></div>
      <ErrBox msg={err} />
      <div style={{ marginTop: 16 }}><Button icon="send" onClick={go}>Soumettre ma demande au Département des stages</Button></div>
    </section>
  );
}
