/* Module Sondages (backend/sondages, docs/sondages.md), repris de ProSurci et adapté à STEP-Up.
   · Étudiant (/sondages) : répond une seule fois à toutes les questions, gagne les points prévus,
     voit les résultats à la clôture (ou en direct si la Coordination l'a choisi).
   · Coordination (/coord/sondages) : création, portée (tous, université, auditoire), dates, points
     (validés en conseil comme le reste du module Points), publication, clôture, résultats.
   Réponses anonymes : le serveur ne garde que des compteurs, sans lien avec le compte. */
import React, { useEffect, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { Button, Field, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { fmtLong } from "../lib/format.js";
import { can } from "../lib/can.js";

const api = () => window.SUApi;
const errOf = (r) => r.err || (r.data && r.data.detail) || "Serveur injoignable.";
const TONE = { ouvert: "tn-ok", a_venir: "tn-info", clos: "tn-neutral", brouillon: "tn-warn", annule: "tn-err" };
const Etat = ({ s }) => <span className={`tag ${TONE[s.etat]}`}>{s.etat_label}</span>;
const periode = (s) => s.etat === "a_venir" ? `Ouvre le ${fmtLong(s.debut)}` : s.fin ? `${s.etat === "clos" ? "Fin" : "Jusqu’au"} ${fmtLong(s.fin)}` : "";

/** Lit une adresse de l'API : { loading } → { d } ou { err }, et de quoi recharger. */
function useGet(path) {
  const [st, setSt] = useState({ loading: true });
  const load = async () => { const r = await api().get(path); setSt(r.ok ? { d: r.data } : { err: errOf(r) }); };
  useEffect(() => { load(); }, [path]); // eslint-disable-line
  return [st, load, (d) => setSt({ d })];
}
const Attente = ({ st }) => <div className="view">{st.err ? <ErrBox msg={st.err} /> : <div className="nw-empty">Chargement…</div>}</div>;

function Hero({ admin, titre, texte, children, action }) {
  return (
    <header className={`el-hero home${admin ? " admin" : ""}`}>
      <div className="el-hero-bg" aria-hidden="true"><i /><i /><i /><i /></div>
      <div className="el-hero-in"><div><span className="el-badge"><Icon name="chart" />{admin ? "Coordination · Sondages" : "Sondages"}</span><h1>{titre}</h1><p>{texte}</p></div>{action}</div>
      {children}
    </header>
  );
}

/** Barres de résultats : part des participants pour chaque réponse. */
function Resultats({ s }) {
  return (
    <div className="el-results">{s.questions.map((q, i) => {
      const lignes = [...q.choix, ...(q.autre_resultat ? [{ id: "autre", texte: "Autre", ...q.autre_resultat }] : [])];
      return (
        <section key={q.id} className="card sect sd-q">
          <h2>{i + 1}. {q.texte}</h2>{q.multiple && <small className="muted">Plusieurs réponses possibles</small>}
          <ul className="nw-res sd-res">{lignes.map((c) => (
            <li key={c.id}><div><span>{c.texte}</span><b className="mono">{c.part}% · {c.voix}</b></div><span className="g"><i style={{ width: `${c.part}%` }} /></span></li>))}</ul>
          {q.textes && q.textes.length > 0 && <details className="sd-textes"><summary>Réponses « Autre » ({q.textes.length})</summary><ul>{q.textes.map((t, j) => <li key={j}>{t}</li>)}</ul></details>}
        </section>);
    })}</div>
  );
}

/* ───────────── Étudiant ───────────── */

export function SondagesStudent() {
  const [sp] = useSearchParams(), id = sp.get("id");
  return id ? <Repondre id={id} /> : <Liste />;
}

function Liste() {
  const [st] = useGet("/sondages/");
  if (!st.d) return <Attente st={st} />;
  const L = st.d.sondages;
  return (
    <div className="view el-view">
      <Hero titre="Donnez votre avis." texte="Vos réponses sont anonymes : STEP-Up sait que vous avez répondu, jamais ce que vous avez répondu." />
      {L.length === 0 ? <div className="nw-empty">Aucun sondage pour le moment. Vous serez prévenu dès qu’un sondage sera publié.</div> : (
        <div className="el-list">{L.map((s, i) => (
          <article key={s.id} className="el-card" style={{ animationDelay: `${i * 60}ms` }}>
            <div className="el-card-top"><Etat s={s} />{s.points > 0 && <span className="tag tn-info">+{s.points} point(s)</span>}</div>
            <h3>{s.titre}</h3><p className="muted">{s.scope_label} · {s.questions_count} question(s)</p>
            {periode(s) && <small className="muted">{periode(s)}</small>}
            {s.repondu && <small className="sd-ok"><Icon name="check" />Vous avez répondu</small>}
            <Link className={`btn btn-sm ${s.etat === "ouvert" && !s.repondu ? "btn-primary" : "btn-ghost"}`} to={`/sondages?id=${s.id}`}>{s.etat === "clos" ? "Voir les résultats" : s.etat === "ouvert" && !s.repondu ? "Répondre" : "Ouvrir"}</Link>
          </article>))}</div>)}
    </div>
  );
}

function Repondre({ id }) {
  const [st, load] = useGet(`/sondages/${id}/`);
  const [rep, setRep] = useState({}), [err, setErr] = useState(""), [champs, setChamps] = useState({});
  if (!st.d) return <Attente st={st} />;
  const s = st.d, de = (q) => rep[q.id] || { choix: [], autre: "", ouvert: false };
  const poser = (q, v) => { setRep((o) => ({ ...o, [q.id]: { ...de(q), ...v } })); setChamps((o) => ({ ...o, [`q${q.id}`]: "" })); setErr(""); };
  const choisir = (q, c) => {
    const r = de(q), on = r.choix.includes(c);
    poser(q, q.multiple ? { choix: on ? r.choix.filter((x) => x !== c) : [...r.choix, c] } : { choix: [c], autre: "", ouvert: false });
  };
  const ouvrirAutre = (q) => { const r = de(q); poser(q, r.ouvert ? { ouvert: false, autre: "" } : { ouvert: true, ...(q.multiple ? {} : { choix: [] }) }); };
  const manque = (q) => { const r = de(q); return !r.choix.length && !r.autre.trim(); };
  const faites = s.questions.filter((q) => !manque(q)).length;
  const envoyer = async () => {
    setErr("");
    const vides = s.questions.filter(manque);
    if (vides.length) {
      setChamps(Object.fromEntries(vides.map((q) => [`q${q.id}`, "Réponse obligatoire"]))); setErr("Répondez à toutes les questions.");
      const el = document.getElementById(`sd-q${vides[0].id}`); if (el) el.scrollIntoView({ behavior: "smooth", block: "center" });
      return;
    }
    const r = await api().send("POST", `/sondages/${id}/repondre/`, { reponses: s.questions.map((q) => ({ question: q.id, choix: de(q).choix, autre: de(q).autre })) });
    if (!r.ok) { setChamps((r.data && r.data.champs) || {}); setErr(errOf(r)); if (r.status === 409) load(); return; }
    toast(r.data.points ? `Merci ! +${r.data.points} point(s)` : r.data.points_en_attente ? `Merci ! ${r.data.points_en_attente} point(s) en attente du budget` : "Merci pour vos réponses.", "ok");
    load();
  };
  return (
    <div className="view el-view sd-view">
      <Link className="lnk" to="/sondages">← Tous les sondages</Link>
      <div className="ph"><div><span className="eyebrow">{s.scope_label}</span><h1>{s.titre}</h1>{s.description && <p className="sd-desc">{s.description}</p>}
        <p className="sd-meta"><Etat s={s} />{s.points > 0 && <span className="tag tn-info">+{s.points} point(s)</span>}{periode(s) && <span className="muted">{periode(s)}</span>}</p></div></div>
      {s.repondu && <div className="alert ok"><Icon name="check" /><span>Vos réponses sont enregistrées.{!s.resultats_visibles && " Les résultats seront publiés à la clôture."}</span></div>}
      {s.resultats_visibles ? <><p className="muted">{s.participants} participant(s)</p><Resultats s={s} /></>
        : s.repondu ? null
          : s.etat !== "ouvert" ? <div className="nw-empty">Ce sondage n’est pas encore ouvert.</div> : (<>
            {s.questions.map((q, i) => { const r = de(q), k = `q${q.id}`; return (
              <section key={q.id} id={`sd-${k}`} className={`card sect sd-q${champs[k] ? " bad" : ""}`} role="group" aria-labelledby={`sd-t${q.id}`}>
                <h2 id={`sd-t${q.id}`}><span className="mono muted">{i + 1}/{s.questions.length}</span> {q.texte}</h2>
                <small className="muted">{q.multiple ? "Plusieurs réponses possibles" : "Une seule réponse"}</small>
                <div className="nw-opts" role={q.multiple ? "group" : "radiogroup"} aria-labelledby={`sd-t${q.id}`}>
                  {q.choix.map((c) => { const on = r.choix.includes(c.id); return (
                    <button key={c.id} type="button" role={q.multiple ? "checkbox" : "radio"} aria-checked={on} className={on ? "on" : ""} onClick={() => choisir(q, c.id)}>
                      <span className={`nw-mark${q.multiple ? " sq" : ""}`}><Icon name="check" /></span><span>{c.texte}</span></button>); })}
                  {q.autre && <button type="button" role={q.multiple ? "checkbox" : "radio"} aria-checked={r.ouvert} className={r.ouvert ? "on" : ""} onClick={() => ouvrirAutre(q)}>
                    <span className={`nw-mark${q.multiple ? " sq" : ""}`}><Icon name="check" /></span><span>Autre</span></button>}
                </div>
                {r.ouvert && <Field label="Votre réponse" id={`sd-a${q.id}`} hint="N’écrivez pas votre nom : la Coordination lit ce texte sans savoir de qui il vient.">
                  <input className="input" id={`sd-a${q.id}`} value={r.autre} maxLength={300} onChange={(e) => poser(q, { autre: e.target.value })} autoFocus /></Field>}
                {champs[k] && <span className="err-msg" role="alert">{champs[k]}</span>}
              </section>); })}
            <ErrBox msg={err} />
            <div className="sd-envoi"><Button icon="send" onClick={envoyer} busyLabel="Envoi…">Envoyer mes réponses</Button>
              <span className="muted">{faites}/{s.questions.length} · Vous ne répondez qu’une seule fois.</span></div>
          </>)}
    </div>
  );
}

/* ───────────── Coordination ───────────── */

const localDT = (iso) => { if (!iso) return ""; const d = new Date(iso); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };
const iso = (v) => (v ? new Date(v).toISOString() : null);
let cle = 0;
const question = (q = {}) => ({ k: ++cle, texte: q.texte || "", multiple: !!q.multiple, autre: !!q.autre, choix: q.choix ? q.choix.map((c) => c.texte) : ["", ""] });

export function SondagesAdmin() {
  const [sp, setSp] = useSearchParams(), id = sp.get("id");
  const [st, load] = useGet("/sondages/admin/"), [form, setForm] = useState(false);
  if (!st.d) return <Attente st={st} />;
  const d = st.d, L = d.sondages, ouverts = L.filter((s) => s.etat === "ouvert").length;
  if (id) return <Fiche key={id} id={id} refs={d} onBack={() => { setSp({}); load(); }} />;
  return (
    <div className="view el-view">
      <Hero admin titre="Écouter les étudiants" texte="Plusieurs questions, une portée, des dates et des points si vous le souhaitez. Chaque étudiant répond une seule fois, anonymement."
        action={can("coord.sond.manage") && <Button icon="plus" onClick={() => setForm(true)}>Nouveau sondage</Button>}>
        <div className="el-hero-stats"><span><b>{L.length}</b> sondage(s)</span><span><b>{ouverts}</b> ouvert(s)</span><span><b>{L.reduce((a, s) => a + s.participants, 0)}</b> participation(s)</span></div>
      </Hero>
      {L.length === 0 ? <div className="nw-empty">Aucun sondage. Créez le premier : il reste en brouillon jusqu’à sa publication.</div> : (
        <div className="el-list">{L.map((s, i) => (
          <article key={s.id} className="el-card" style={{ animationDelay: `${i * 60}ms` }}>
            <div className="el-card-top">{s.conseil && s.conseil.conseil === "PROPOSE" && s.statut === "BROUILLON" ? <span className="tag tn-warn">Au conseil</span> : <Etat s={s} />}{s.points > 0 && <span className="tag tn-info">+{s.points} point(s)</span>}</div>
            <h3>{s.titre}</h3><p className="muted">{s.scope_label} · {s.questions_count} question(s)</p>
            {periode(s) && <small className="muted">{periode(s)}</small>}
            <div className="el-card-stats"><span><b>{s.participants}</b> participant(s)</span></div>
            <Button size="sm" onClick={() => setSp({ id: s.id })}>{s.statut === "BROUILLON" ? "Ouvrir" : "Résultats"}</Button>
          </article>))}</div>)}
      {form && <Formulaire refs={d} onClose={() => setForm(false)} onSaved={(x) => { setForm(false); setSp({ id: x.id }); }} />}
    </div>
  );
}

function Fiche({ id, refs, onBack }) {
  const [st, load, poser] = useGet(`/sondages/admin/${id}/`), [edit, setEdit] = useState(false);
  if (!st.d) return <Attente st={st} />;
  const s = st.d, c = s.conseil, gere = can("coord.sond.manage"), brouillon = s.statut === "BROUILLON", propose = brouillon && c && c.conseil === "PROPOSE";
  const agir = async (action, titre, texte, ok, danger) => {
    if (!(await confirmBox(titre, texte, ok, danger))) return;
    const r = await api().send("POST", `/sondages/admin/${id}/${action}/`, {});
    if (!r.ok) return toast(errOf(r), "err");
    toast(action === "publier" && s.points ? "Proposé au conseil" : { publier: "Sondage publié", clore: "Sondage clos", annuler: "Sondage annulé" }[action], "ok"); poser(r.data);
  };
  const signer = async () => {
    if (!(await confirmBox("Valider en conseil", `Donner votre accord pour « ${s.titre} » (${s.points} points par réponse) ? Il sera publié aussitôt.`, "Donner mon accord"))) return;
    const r = await api().send("POST", `/points/gestion/conseil/sondage/${id}/`, { action: "accorder" });
    if (!r.ok) return toast(errOf(r), "err");
    toast("Accord donné : le sondage est publié", "ok"); load();
  };
  const supprimer = async () => {
    if (!(await confirmBox("Supprimer ce brouillon ?", "Ses questions seront effacées.", "Supprimer", true))) return;
    const r = await api().send("DELETE", `/sondages/admin/${id}/`);
    if (!r.ok) return toast(errOf(r), "err");
    toast("Brouillon supprimé", "ok"); onBack();
  };
  return (
    <div className="view el-view">
      <button type="button" className="lnk sd-retour" onClick={onBack}>← Tous les sondages</button>
      <div className="ph"><div><span className="eyebrow">{s.scope_label}</span><h1>{s.titre}</h1>{s.description && <p className="sd-desc">{s.description}</p>}
        <p className="sd-meta">{propose ? <span className="tag tn-warn">Au conseil</span> : <Etat s={s} />}{s.points > 0 && <span className="tag tn-info">+{s.points} point(s)</span>}{periode(s) && <span className="muted">{periode(s)}</span>}</p></div>
        {gere && <div className="ph-act">
          {brouillon && <Button variant="quiet" icon="trash" onClick={supprimer}>Supprimer</Button>}
          {brouillon && <Button variant="ghost" icon="pen" onClick={() => setEdit(true)}>Modifier</Button>}
          {brouillon && !s.points && <Button icon="send" onClick={() => agir("publier", "Publier ce sondage ?", `${s.concernes} étudiant(s) seront prévenus. Un sondage publié ne se modifie plus.`, "Publier")}>Publier</Button>}
          {brouillon && c && c.a_proposer && <Button icon="send" onClick={() => agir("publier", "Proposer au conseil ?", "Ce sondage rapporte des points : il sera publié dès la seconde signature.", "Proposer")}>Proposer au conseil</Button>}
          {s.statut === "PUBLIE" && <Button variant="quiet" onClick={() => agir("annuler", "Annuler ce sondage ?", "Il disparaîtra chez les étudiants, sans résultats. Les points déjà gagnés restent.", "Annuler le sondage", true)}>Annuler le sondage</Button>}
          {s.statut === "PUBLIE" && <Button icon="lock" onClick={() => agir("clore", "Clore le sondage ?", "Plus personne ne pourra répondre et les étudiants verront les résultats.", "Clore")}>Clore et publier les résultats</Button>}
        </div>}</div>
      {propose && <div className="alert warn"><Icon name="clock" /><span>En attente : {c.accords.stepup ? "accord de la coordination" : "accord de STEP-Up"}. Le sondage sera publié à la seconde signature.</span>
        {c.a_signer && can("coord.points.manage") && <Button size="sm" onClick={signer}>Donner mon accord</Button>}</div>}
      {brouillon && c && c.refus_motif && !propose && <div className="alert err"><Icon name="x" /><span>À revoir : {c.refus_motif}</span></div>}
      {!s.budget_pret && ["brouillon", "a_venir", "ouvert"].includes(s.etat) && <div className="alert warn"><Icon name="star" /><span>Aucun budget ouvert n’a de règle « Réponse à un sondage » : les points attendront. Ajoutez cette règle dans <Link to="/coord/points?tab=budgets">Points, Budgets et barème</Link>.</span></div>}
      <div className="el-kpis"><div><b>{s.concernes}</b><span>étudiants concernés</span></div>
        {!brouillon && <><div><b>{s.participants}</b><span>participants</span></div><div><b>{s.concernes ? Math.min(100, Math.round(100 * s.participants / s.concernes)) : 0}%</b><span>participation</span></div></>}</div>
      {brouillon ? s.questions.map((q, i) => (
        <section key={q.id} className="card sect sd-q"><h2>{i + 1}. {q.texte}</h2><small className="muted">{q.multiple ? "Plusieurs réponses possibles" : "Une seule réponse"}</small>
          <ul className="sd-apercu">{q.choix.map((x) => <li key={x.id}>{x.texte}</li>)}{q.autre && <li><em>Autre (réponse libre)</em></li>}</ul></section>)) : <Resultats s={s} />}
      {edit && <Formulaire s={s} refs={refs} onClose={() => setEdit(false)} onSaved={(x) => { setEdit(false); poser(x); }} />}
    </div>
  );
}

function Formulaire({ s = {}, refs, onClose, onSaved }) {
  const [f, setF] = useState(() => ({ titre: s.titre || "", description: s.description || "", scope: s.scope || "tous", scope_value: s.scope_value || "", debut: localDT(s.debut), fin: localDT(s.fin),
    points: s.points || 0, resultats_direct: !!s.resultats_direct, questions: s.questions ? s.questions.map(question) : [question()] }));
  const [err, setErr] = useState(""), [champs, setChamps] = useState({}), [uq, setUq] = useState("");
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const setQ = (i, v) => setF((o) => ({ ...o, questions: o.questions.map((q, j) => (j === i ? { ...q, ...v } : q)) }));
  const bouger = (i, d) => setF((o) => { const L = [...o.questions]; [L[i], L[i + d]] = [L[i + d], L[i]]; return { ...o, questions: L }; });
  const unis = f.scope === "universite" && uq.trim().length >= 2 ? window.SU.Ref.universities().filter((u) => (u.name + " " + (u.sigle || "")).toLowerCase().includes(uq.trim().toLowerCase())).slice(0, 6) : [];
  const save = async () => {
    setErr(""); setChamps({});
    const body = { ...f, debut: iso(f.debut), fin: iso(f.fin), questions: f.questions.map(({ k, ...q }) => q) };
    const r = await api().send(s.id ? "PUT" : "POST", s.id ? `/sondages/admin/${s.id}/` : "/sondages/admin/", body);
    if (!r.ok) { setChamps((r.data && r.data.champs) || {}); return setErr(errOf(r)); }
    toast(s.id ? "Sondage enregistré" : "Brouillon créé", "ok"); onSaved(r.data);
  };
  return (
    <Drawer title={s.id ? "Modifier le sondage" : "Nouveau sondage"} className="wide sd-form" onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save} busyLabel="Enregistrement…">{s.id ? "Enregistrer" : "Créer le brouillon"}</Button></>}>
      {s.conseil && s.conseil.conseil === "PROPOSE" && <div className="alert warn"><Icon name="clock" /><span>Ce sondage est au conseil : le modifier efface les signatures, il faudra le proposer à nouveau.</span></div>}
      <Field label="Titre" id="sdT" error={champs.titre} hint="Ex. « Votre avis sur les stages »"><input className="input" id="sdT" value={f.titre} onChange={set("titre")} maxLength={150} autoFocus /></Field>
      <Field label="Présentation" id="sdD" optional><textarea className="input" id="sdD" rows={2} value={f.description} onChange={set("description")} maxLength={2000} /></Field>
      <div className="ev-section"><span className="eyebrow">Qui répond ?</span>
        <div className="ev-seg" role="radiogroup" aria-label="Qui répond ?">{Object.entries(refs.scopes).map(([k, l]) => <button key={k} type="button" role="radio" aria-checked={f.scope === k} className={f.scope === k ? "on" : ""} onClick={() => setF({ ...f, scope: k, scope_value: "" })}>{l}</button>)}</div>
        {f.scope === "universite" && <div style={{ marginTop: 10 }}>{f.scope_value ? <div className="ev-chips"><button type="button" aria-label={`Retirer ${f.scope_value}`} onClick={() => setF({ ...f, scope_value: "" })}>{f.scope_value}<Icon name="x" /></button></div>
          : <><input className="input" value={uq} onChange={(e) => setUq(e.target.value)} placeholder="Rechercher l’établissement…" aria-label="Établissement" />
            {unis.length > 0 && <ul className="ev-sugg">{unis.map((u) => <li key={u.id}><button type="button" onClick={() => { setF({ ...f, scope_value: u.name }); setUq(""); }}>{u.name}{u.sigle ? <small> · {u.sigle}</small> : null}</button></li>)}</ul>}</>}</div>}
        {f.scope === "auditoire" && <select className="input" style={{ marginTop: 10 }} value={f.scope_value} onChange={set("scope_value")} aria-label="Auditoire">
          <option value="">Choisir l’auditoire…</option>{refs.auditoires.map((a) => <option key={a.id} value={a.id}>{a.name} · {a.university}</option>)}</select>}
        {champs.scope_value && <span className="err-msg" role="alert">{champs.scope_value}</span>}
      </div>
      <div className="ev-section"><span className="eyebrow">Dates et points</span>
        <div className="g2">
          <Field label="Début" id="sdDeb" optional error={champs.debut} hint="Vide : dès la publication"><input className="input" id="sdDeb" type="datetime-local" value={f.debut} onChange={set("debut")} /></Field>
          <Field label="Fin" id="sdFin" optional error={champs.fin} hint="Vide : jusqu’à la clôture"><input className="input" id="sdFin" type="datetime-local" value={f.fin} onChange={set("fin")} /></Field>
        </div>
        <Field label="Points gagnés en répondant" id="sdP" error={champs.points} hint="0 : aucun point, publication directe. Avec des points : accord de STEP-Up et de la coordination."><input className="input mono" id="sdP" type="number" min="0" max="1000" value={f.points} onChange={set("points")} style={{ maxWidth: 160 }} /></Field>
        <label className="sd-chk"><input type="checkbox" checked={f.resultats_direct} onChange={(e) => setF({ ...f, resultats_direct: e.target.checked })} /><span>Montrer les résultats en direct à ceux qui ont déjà répondu</span></label>
      </div>
      <div className="ev-section"><span className="eyebrow">Questions</span>
        {f.questions.map((q, i) => (
          <div key={q.k} className={`sd-edit${champs[`q${i}`] ? " bad" : ""}`}>
            <div className="sd-edit-h"><b>Question {i + 1}</b><span className="sp" />
              <button type="button" className="icon-btn" aria-label="Monter la question" disabled={i === 0} onClick={() => bouger(i, -1)}>↑</button>
              <button type="button" className="icon-btn" aria-label="Descendre la question" disabled={i === f.questions.length - 1} onClick={() => bouger(i, 1)}>↓</button>
              <button type="button" className="icon-btn" aria-label="Retirer la question" disabled={f.questions.length === 1} onClick={() => setF({ ...f, questions: f.questions.filter((_, j) => j !== i) })}><Icon name="trash" /></button></div>
            <input className="input" value={q.texte} maxLength={400} placeholder="Votre question" aria-label={`Question ${i + 1}`} onChange={(e) => setQ(i, { texte: e.target.value })} />
            <div className="ev-seg" role="radiogroup" aria-label="Type de réponse">{[[false, "Une seule réponse"], [true, "Plusieurs réponses"]].map(([v, l]) => <button key={l} type="button" role="radio" aria-checked={q.multiple === v} className={q.multiple === v ? "on" : ""} onClick={() => setQ(i, { multiple: v })}>{l}</button>)}</div>
            {q.choix.map((c, j) => (
              <div key={j} className="sd-choix"><input className="input" value={c} maxLength={200} placeholder={`Réponse ${j + 1}`} aria-label={`Question ${i + 1}, réponse ${j + 1}`} onChange={(e) => setQ(i, { choix: q.choix.map((x, k) => (k === j ? e.target.value : x)) })} />
                <button type="button" className="icon-btn" aria-label="Retirer la réponse" disabled={q.choix.length === 1} onClick={() => setQ(i, { choix: q.choix.filter((_, k) => k !== j) })}><Icon name="x" /></button></div>))}
            <div className="sd-edit-f"><Button size="sm" variant="ghost" icon="plus" disabled={q.choix.length >= 20} onClick={() => setQ(i, { choix: [...q.choix, ""] })}>Ajouter une réponse</Button>
              <label className="sd-chk"><input type="checkbox" checked={q.autre} onChange={(e) => setQ(i, { autre: e.target.checked })} /><span>Ajouter « Autre » à écrire</span></label></div>
            {champs[`q${i}`] && <span className="err-msg" role="alert">{champs[`q${i}`]}</span>}
          </div>))}
        <Button size="sm" variant="ghost" icon="plus" disabled={f.questions.length >= 30} onClick={() => setF({ ...f, questions: [...f.questions, question()] })}>Ajouter une question</Button>
      </div>
      <ErrBox msg={err} />
    </Drawer>
  );
}
