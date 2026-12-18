import React, { createContext, useContext, useEffect, useReducer, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { Avatar, Button, Icon, PhoneInput } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { AssistedInput, Combo, CountryCitySelect, IncrementalSelect, QuartierSelect, SubdivisionSelect, UniversityAutocomplete, rank } from "../components/combo.jsx";
import { CVFit } from "../lib/cvcore.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { LOC, compose, day, fmt, fmtLong, inDays, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { can, canAny } from "../lib/can.js";

/* Cohorte 1 (ex-js/cohorte.js) : formulaire officiel côté étudiant, sélection côté Coordination. */
const STEPS = [["deposee", "Dépôt"], ["preselection", "Présélection documentaire"], ["entretien", "Entretien & test pratique"], ["deliberation", "Délibération"]];
const ORDER = { brouillon: -1, deposee: 0, preselection: 1, entretien: 2, deliberation: 3, admis: 4, attente: 4, non_retenu: 4, elimine: 4 };
const TONE = { brouillon: "neutral", deposee: "info", preselection: "warn", entretien: "info", deliberation: "warn", admis: "ok", attente: "warn", non_retenu: "err", elimine: "err" };
const LV = { debutant: "Débutant", intermediaire: "Intermédiaire", avance: "Avancé", courant: "Courant", bases: "Bases", aucune: "Aucune notion" };
const STATUT = { en_cours: "Étudiant en cours de cursus", finaliste: "Étudiant finaliste", jeune_diplome: "Jeune diplômé (moins de 12 mois)" };
const PARCOURS_HINT = {
  en_cours: "En cours de cursus : choisissez votre promotion actuelle ; le niveau d’étude ne peut pas dépasser votre promotion.",
  finaliste: "Finaliste : seules les promotions de fin de cycle sont proposées (L2 / G2 sortant, L3 / G3, Master 2, doctorat).",
  jeune_diplome: "Jeune diplômé(e) : indiquez seulement le niveau d’étude obtenu. Ni promotion ni année académique en cours.",
};
const JOURS = { lun: "Lun", mar: "Mar", mer: "Mer", jeu: "Jeu", ven: "Ven", sam: "Sam" };
const LANGS = ["Lingala", "Swahili", "Kikongo", "Tshiluba", "Anglais", "Espagnol", "Portugais", "Arabe", "Allemand", "Chinois (mandarin)"];
const ZONES = ["Afrique", "Europe", "Amérique du Nord", "Amérique latine", "Asie", "Moyen-Orient", "Océanie"];
const COFI = { oui: "Oui", partiellement: "Partiellement", non: "Non" };
const SECTIONS = [["A", "Identité et coordonnées"], ["B", "Parcours académique"], ["C", "Volets visés"], ["D", "Compétences et expériences"], ["E", "Stage à l’étranger"], ["F", "Motivation et engagement"], ["P", "Pièces justificatives"], ["R", "Récapitulatif et dépôt"]];
const FINAL = ["admis", "attente", "non_retenu", "elimine"];
const getP = (o, p) => p.split(".").reduce((x, k) => (x == null ? x : x[k]), o);
const setP = (o, p, v) => { const k = p.split("."); let x = o; while (k.length > 1) x = x[k.shift()]; x[k[0]] = v; };
const clone = (x) => JSON.parse(JSON.stringify(x));

function Stepper({ d }) {
  const cur = ORDER[d.status], bad = ["non_retenu", "elimine"].includes(d.status);
  return <ol className="stp stp4">{STEPS.map(([k, l], i) => <li key={k} className={cur > i || (cur === 4 && !bad) ? "done" : cur === i ? "cur" : bad && i === (d.status === "elimine" ? 1 : 3) ? "bad" : ""}>{l}</li>)}</ol>;
}

const Row = ({ k, children }) => <div><dt>{k}</dt><dd>{children || <span className="muted">—</span>}</dd></div>;
/* lecture seule d'un formulaire (coordination + récapitulatif étudiant) */
function FormView({ form: f }) {
  const SU = window.SU, C = SU.Cohorte, R = SU.Ref, A = f.A, B = f.B, D = f.D, E = f.E, F = f.F;
  const cn = (iso) => { const c = R.country(iso); return c ? `${R.flag(iso)} ${c.name}` : iso || "—"; };
  const uni = R.university(B.university_id);
  return (
    <div className="fv">
      <section><h5>A · Identité et coordonnées</h5><dl>
        <Row k="Nom complet">{[A.nom, A.postnom, A.prenom].filter(Boolean).join(" ")}</Row><Row k="Sexe">{A.sexe === "F" ? "Féminin" : A.sexe === "M" ? "Masculin" : ""}</Row>
        <Row k="Naissance">{`${day(A.naissance_date)} · ${A.naissance_ville || ""}, ${cn(A.naissance_pays)}`}</Row><Row k="Nationalité(s)">{(A.nationalites || []).map(cn).join(", ")}</Row>
        <Row k="Adresse">{`${[A.adresse.avenue, A.adresse.numero && "n° " + A.adresse.numero, A.adresse.quartier, A.adresse.commune].filter(Boolean).join(", ")} · ${A.ville || ""}, ${cn(A.pays)}`}</Row>
        <Row k="Téléphone / WhatsApp">{A.tel}</Row><Row k="E-mail">{A.email}</Row><Row k="Liens">{A.liens}</Row></dl></section>
      <section><h5>B · Parcours académique</h5><dl>
        <Row k="Statut">{STATUT[B.statut] || ""}</Row>
        <Row k="Établissement">{uni && <>{uni.name}{uni.sigle ? ` (${uni.sigle})` : ""}{uni.status !== "validee" && <> <span className="tag tn-warn">En attente de validation</span></>}</>}</Row>
        <Row k="Faculté / département">{B.faculte}</Row><Row k="Filière">{B.filiere}</Row><Row k="Niveau">{(R.level(B.niveau) || {}).label || ""}</Row>
        <Row k="Promotion">{(R.promotions().find((p) => p.id === B.promotion) || {}).label || ""}</Row><Row k="Année académique">{B.annee_acad}</Row><Row k="Résultat / mention">{B.resultat}</Row>
        <Row k="Disponibilité">{B.dispo_heures ? `${B.dispo_heures} h / semaine · ${(B.dispo_jours || []).map((j) => JOURS[j]).join(", ")}` : ""}</Row></dl></section>
      <section><h5>C · Volets visés</h5><dl><Row k="Choix principal (1)">{f.C.volet1 ? C.VOLETS[f.C.volet1][0] : ""}</Row><Row k="Choix secondaire (2)">{f.C.volet2 ? C.VOLETS[f.C.volet2][0] : ""}</Row></dl></section>
      <section><h5>D · Compétences, langues et expériences</h5><dl>
        <Row k="Bureautique">{LV[D.bureautique]}</Row><Row k="Collaboratif / digital / IA">{LV[D.digital]}</Row><Row k="Français">{LV[D.francais]}</Row><Row k="Anglais">{LV[D.anglais]}</Row>
        <Row k="Autres langues">{(D.autres_langues || []).join(", ")}</Row><Row k="Expériences">{D.experiences && <span className="pre">{D.experiences}</span>}</Row></dl></section>
      {C.wantsAbroad(f) && <section><h5>E · Stage à l’étranger</h5><dl>
        <Row k="Destinations">{(E.zones || []).map((z) => (R.country(z) ? cn(z) : z)).join(", ")}</Row>
        <Row k="Passeport">{E.passeport === "oui" ? `Oui · n° ${E.passeport_num} · expire le ${day(E.passeport_exp)}` : E.passeport === "non" ? "Non (en cours / à faire)" : ""}</Row>
        <Row k="Cofinancement">{COFI[E.cofinancement]}</Row><Row k="Justification">{E.justification && <span className="pre">{E.justification}</span>}</Row></dl></section>}
      <section><h5>F · Motivation et engagement</h5><p className="letter">{F.motivation}</p>
        <p className="muted" style={{ fontSize: 13, marginTop: 8 }}>{F.honneur ? "✓ Déclaration sur l’honneur acceptée" : "Déclaration non acceptée"} · Fait à {F.fait_a} · Signé « Lu et approuvé » : {F.signature}</p></section>
    </div>
  );
}

/* ═════════════ ÉTUDIANT : formulaire officiel ═════════════ */
export function CohorteStudent() {
  const SU = useSUData(), d = SU.Cohorte.mine();
  if (!d) return <div className="view"><div className="ph"><div><span className="eyebrow">STEP-Up Program</span><h1>Candidature à la Cohorte</h1>
    <p>Les candidatures sont fermées pour le moment. La Coordination annonce l’ouverture de chaque cohorte : vous serez prévenu(e) dès que vous pourrez déposer votre dossier.</p></div></div></div>;
  return d.status === "brouillon" ? <StudentForm key={d.id} d={d} /> : <Summary d={d} />;
}

function Summary({ d }) {
  const SU = window.SU, C = SU.Cohorte;
  const msg = { deposee: "Dossier déposé. Il sera examiné lors de la présélection documentaire.", preselection: "Présélection documentaire en cours.",
    entretien: "Présélection réussie : vous serez convoqué(e) à un entretien et à un test pratique.", deliberation: "Le comité délibère. Résultats avant le lancement d’avril 2027.",
    admis: `Félicitations ! Vous êtes admis(e) en ${C.name}. Votre matricule : ${(d.student && (d.student.matricule_label || d.student.suId)) || SU.current().suId || ""}.`, attente: "Seuil atteint : vous êtes sur la liste d’attente (sous réserve des quotas).",
    non_retenu: `Votre dossier n’a pas été retenu pour la ${C.name}. Vous pourrez repostuler à la prochaine cohorte, avec votre formulaire déjà rempli.`, elimine: "Votre dossier ne remplit pas les critères de base du programme." }[d.status];
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">STEP-Up Program · {C.name}</span><h1>Ma candidature</h1><p>Dossier {d.ref} · déposé le {day(d.submitted_at)}</p></div><span className={`tag tn-${TONE[d.status]}`}>{C.STATUS[d.status]}</span></div>
      <section className="card"><Stepper d={d} />
        <div className={`alert ${d.status === "admis" ? "ok" : ["non_retenu", "elimine"].includes(d.status) ? "err" : "info"}`} style={{ marginTop: 16 }}><Icon name={d.status === "admis" ? "check" : "pulse"} />
          <span>{msg}{FINAL.includes(d.status) && d.decision && d.decision.motif && <><br />Motif : {d.decision.motif}</>}</span></div></section>
      <section className="card sect"><div className="card-h"><h2>Mon formulaire</h2></div><FormView form={d.form} /></section>
      <section className="card sect"><div className="card-h"><h2>Historique</h2></div><ol className="tline">{d.history.slice().reverse().map((h, i) => <li key={i} className={`r-${h.role}`}><b>{h.action}</b><span>{fmtLong(h.at)}</span>{h.detail && <p>{h.detail}</p>}</li>)}</ol></section>
    </div>
  );
}

/* champs liés au brouillon (composants stables : pas de remontage à chaque frappe) */
const FormCtx = createContext(null);
function T({ path, label, req, full, area, rows = 4, ph = "", type = "text", max, minv, min, hint }) {
  const { f, upd } = useContext(FormCtx), val = getP(f, path) || "", n = String(val).trim().length;
  if (type === "tel") return <div className={full ? "full" : ""}><PhoneInput id={"f_" + path} label={label} required={req} value={val} onChange={(v) => upd(path, v)} country={f.A.pays || undefined} hint={hint} /></div>;
  return (
    <div className={`field${full ? " full" : ""}`}>
      <label htmlFor={"f_" + path}>{label}{req && <> <span className="cb-req">*</span></>}</label>
      {area ? <textarea className="input" id={"f_" + path} rows={rows} placeholder={ph} value={val} onChange={(e) => upd(path, e.target.value)} />
        : <input className="input" id={"f_" + path} type={type} value={val} placeholder={ph} max={max} min={minv} onChange={(e) => upd(path, e.target.value)} />}
      {min && <span className={`counter${n >= min ? " ok" : ""}`}>{n < min ? `${n} / ${min} caractères minimum` : `${n} caractères`}</span>}
      {hint && <span className="hint">{hint}</span>}
    </div>
  );
}
function RAD({ path, label, opts, req, full }) {
  const { f, upd } = useContext(FormCtx);
  return (
    <div className={`field${full ? " full" : ""}`}><span className="flabel">{label}{req && <> <span className="cb-req">*</span></>}</span>
      <div className="seg-r" role="radiogroup">{Object.entries(opts).map(([k, l]) => <label key={k}><input type="radio" name={"r_" + path} value={k} checked={getP(f, path) === k} onChange={() => upd(path, k)} />{l}</label>)}</div></div>
  );
}

function StudentForm({ d }) {
  const SU = window.SU, C = SU.Cohorte;
  const [sp] = useSearchParams();
  const f = useRef(clone(d.form)).current, pieces = useRef(clone(d.pieces || {})).current;
  const [, bump] = useReducer((x) => x + 1, 0);
  const [sec, setSec] = useState(sp.get("s") || "A"), [st, setSt] = useState(["", "Brouillon"]), [pcErr, setPcErr] = useState("");
  const timer = useRef(0), uniRef = useRef(null), mainRef = useRef(null), alive = useRef(true), submitted = useRef(false);
  const abroad = () => C.wantsAbroad(f);
  function persist() {
    clearTimeout(timer.current); timer.current = 0;
    const r = C.saveDraft(f, pieces);
    if (!alive.current) return;
    if (r.ok) setSt(["saved", "Brouillon enregistré à " + new Date(r.updated_at).toLocaleTimeString(LOC(), { hour: "2-digit", minute: "2-digit" })]); else setSt(["error", r.err]);
  }
  function changed() { setSt(["dirty", "Modifications non enregistrées"]); clearTimeout(timer.current); timer.current = setTimeout(persist, 700); bump(); }
  const upd = (path, v) => {
    setP(f, path, v);
    if (path === "B.statut") { const cl = C.fixParcours ? C.fixParcours(f.B) : []; if (cl.length) toast(`Statut modifié : ${cl.map((x) => (x === "niveau" ? "niveau d’étude" : "promotion")).join(" et ")} à choisir à nouveau.`); }
    changed();
  };
  const updB = (k, v) => { f.B[k] = v; const cl = C.fixParcours ? C.fixParcours(f.B) : []; if (cl.includes("niveau") && k === "promotion") toast("Niveau d’étude supérieur à cette promotion : choisissez-le à nouveau."); changed(); };
  const P = C.parcours ? C.parcours(f.B) : { diplome: false, proms: SU.Ref.promotions(), levels: SU.Ref.levels(), year: "2026-2027" };
  useEffect(() => {
    alive.current = true;
    const flush = () => { if (timer.current && !submitted.current) { clearTimeout(timer.current); timer.current = 0; C.saveDraft(f, pieces); } };
    addEventListener("beforeunload", flush);
    return () => { removeEventListener("beforeunload", flush); alive.current = false; flush(); };
  }, []); // eslint-disable-line
  function commitUni() { // « Autre » : on enregistre l'établissement proposé (en attente de validation)
    const u = uniRef.current; if (!u) return;
    const x = u.get(); if (x.other && !u.validate()) { const r = u.commit(); if (r.ok) { f.B.university_id = r.id; toast(r.existing ? "Établissement déjà référencé : sélectionné." : "Établissement ajouté · en attente de validation"); } }
  }
  function go(s) { commitUni(); persist(); setSec(s); bump(); setTimeout(() => mainRef.current && mainRef.current.scrollIntoView({ block: "start", behavior: "smooth" }), 0); }
  const issues = C.formIssues(f, pieces);
  const countries = () => SU.Ref.countries().map((c) => ({ value: c.iso, label: c.name, icon: SU.Ref.flag(c.iso), keys: c.iso + " " + (c.alias || "") }));
  const cLabel = (iso) => { const c = SU.Ref.country(iso); return c ? `${SU.Ref.flag(iso)} ${c.name}` : iso; };
  async function submit() {
    if (!(await confirmBox("Déposer votre dossier ?", "Il sera transmis au comité de sélection et ne pourra plus être modifié.", "Déposer"))) return;
    persist(); const r = await C.submit(); if (!r.ok) { toast(r.issues ? "Dossier incomplet" : r.err, "err"); bump(); return; }
    submitted.current = true; toast("Dossier déposé · accusé de réception envoyé"); refresh();
  }

  const SECT = {
    A: () => <div className="wz-g">
      <T path="A.nom" label="Nom (en capitales)" req /><T path="A.postnom" label="Postnom" /><T path="A.prenom" label="Prénom" req />
      <RAD path="A.sexe" label="Sexe" opts={{ M: "Masculin", F: "Féminin" }} req />
      <T path="A.naissance_date" label="Date de naissance" req type="date" max={inDays(-15 * 365)} /><div />
      <div className="full"><CountryCitySelect country={f.A.naissance_pays} city={f.A.naissance_ville} required autoFocusCity={false} labels={{ country: "Pays de naissance", city: "Lieu (ville) de naissance" }} onChange={(x) => { f.A.naissance_pays = x.country; f.A.naissance_ville = x.city; changed(); }} /></div>
      <div className="full"><Combo label="Nationalité(s)" required multiple strict value={f.A.nationalites} placeholder="Ajouter une nationalité…" items={(q) => rank(countries(), q, 30)} labelOf={cLabel} onChange={(x) => upd("A.nationalites", x)} /></div>
      <div className="full sub"><b>Adresse physique complète</b></div>
      <div className="full"><CountryCitySelect country={f.A.pays} city={f.A.ville} required autoFocusCity={false} labels={{ country: "Pays de résidence", city: "Ville" }} onChange={(x) => { f.A.pays = x.country; f.A.ville = x.city; changed(); }} /></div>
      <div><SubdivisionSelect country={f.A.pays} city={f.A.ville} value={(f.A.adresse || {}).commune || ""} required onChange={(x) => { if (x !== (f.A.adresse || {}).commune) setP(f, "A.adresse.quartier", ""); upd("A.adresse.commune", x); }} /></div>
      <div><QuartierSelect city={f.A.ville} commune={(f.A.adresse || {}).commune} label="Quartier / localité" value={(f.A.adresse || {}).quartier || ""} onChange={(x) => upd("A.adresse.quartier", x)} /></div><T path="A.adresse.avenue" label="Avenue" req /><T path="A.adresse.numero" label="N°" />
      <T path="A.tel" label="Téléphone principal (appel & WhatsApp)" req type="tel" /><T path="A.email" label="Adresse e-mail active" req type="email" />
      <T path="A.liens" label="Liens professionnels / portfolio" full ph="LinkedIn, GitHub, site web… (facultatif)" />
    </div>,
    B: () => <div className="wz-g">
      <RAD path="B.statut" label="Statut actuel" opts={STATUT} req full />
      {f.B.statut && <div className="alert info full" style={{ margin: 0 }}><Icon name="pulse" /><span>{PARCOURS_HINT[f.B.statut]}</span></div>}
      <div className="full"><UniversityAutocomplete ref={uniRef} label="Université / Institut supérieur" required value={f.B.university_id} onChange={(x) => upd("B.university_id", x.university_id)} /></div>
      <T path="B.faculte" label="Faculté / département" ph="Ex. Faculté des sciences économiques et de gestion" />
      <div><AssistedInput label="Filière" required value={f.B.filiere || null} source={() => SU.Ref.fields().map((x) => x.name)} onChange={(x) => upd("B.filiere", x || "")} /></div>
      <div><IncrementalSelect key={"lv-" + f.B.statut + f.B.promotion + f.B.niveau} label={P.diplome ? "Niveau d’étude (diplôme obtenu)" : "Niveau d’étude"} required value={f.B.niveau || null}
        items={P.levels.map((l) => ({ value: l.id, label: l.label, hint: l.hint, keys: l.keys }))} onChange={(x) => updB("niveau", x || "")} /></div>
      {P.diplome
        ? <div className="field"><span className="flabel">Promotion / année d’études</span><input className="input" disabled value="Sans objet : jeune diplômé(e)" aria-label="Promotion / année d’études" /></div>
        : <div><IncrementalSelect key={"pr-" + f.B.statut + f.B.niveau + f.B.promotion} label={f.B.statut === "finaliste" ? "Promotion de fin de cycle" : "Promotion / année d’études"} required value={f.B.promotion || null}
          items={P.proms.map((p) => ({ value: p.id, label: p.label }))} onChange={(x) => updB("promotion", x || "")}
          hint={f.B.statut === "finaliste" ? "Finaliste : L2 / G2 sortant, L3 / G3, Master 2 ou doctorat." : f.B.niveau ? "Promotions compatibles avec votre niveau d’étude." : ""} /></div>}
      <div className="field"><label htmlFor="f_B.annee_acad">Année académique en cours</label>
        <select className="input" id="f_B.annee_acad" disabled={P.diplome || !f.B.statut} value={P.diplome ? "" : f.B.annee_acad || P.year} onChange={(e) => upd("B.annee_acad", e.target.value)}>
          {P.diplome ? <option value="">Sans objet : jeune diplômé(e)</option> : <option value={P.year}>{P.year}</option>}</select></div>
      <T path="B.resultat" label="Résultat / mention de la dernière année validée" req ph="Ex. 72 % · Distinction" />
      <T path="B.dispo_heures" label="Disponibilité hebdomadaire (heures)" req type="number" minv={1} max={60} />
      <div className="field"><span className="flabel">Jours disponibles</span><div className="seg-r">{Object.entries(JOURS).map(([k, l]) => <label key={k}><input type="checkbox" checked={(f.B.dispo_jours || []).includes(k)} onChange={(e) => upd("B.dispo_jours", Object.keys(JOURS).filter((j) => (j === k ? e.target.checked : (f.B.dispo_jours || []).includes(j))))} />{l}</label>)}</div></div>
    </div>,
    C: () => <>
      <p className="wz-p">Choix principal (1) et, si besoin, choix secondaire (2).</p>
      <div className="volets">{Object.entries(C.VOLETS).map(([k, [l, dsc]]) => (
        <div key={k} className={`volet ${f.C.volet1 === k ? "v1" : f.C.volet2 === k ? "v2" : ""}`}><div><b>{l}</b><small>{dsc}</small></div>
          <div className="volet-b">{["1", "2"].map((n) => <button key={n} type="button" aria-pressed={f.C["volet" + n] === k} onClick={() => {
            const key = "volet" + n, other = "volet" + (n === "1" ? "2" : "1");
            f.C[key] = f.C[key] === k ? "" : k; if (f.C[other] === f.C[key]) f.C[other] = ""; changed();
          }}>Choix {n}</button>)}</div></div>))}</div>
      {abroad() && <div className="alert info" style={{ marginTop: 14 }}><Icon name="pulse" /><span>Stage à l’étranger : section E obligatoire, score minimal {C.seuil_etranger}/100, passeport et faisabilité financière.</span></div>}
    </>,
    D: () => <div className="wz-g">
      <RAD path="D.bureautique" label="Bureautique (Word, Excel, PowerPoint)" opts={{ debutant: "Débutant", intermediaire: "Intermédiaire", avance: "Avancé" }} req />
      <RAD path="D.digital" label="Outils collaboratifs / digital / IA / réseaux sociaux" opts={{ debutant: "Débutant", intermediaire: "Intermédiaire", avance: "Avancé" }} req />
      <RAD path="D.francais" label="Français" opts={{ courant: "Courant", intermediaire: "Intermédiaire", bases: "Bases" }} req />
      <RAD path="D.anglais" label="Anglais" opts={{ courant: "Courant", intermediaire: "Intermédiaire", bases: "Bases", aucune: "Aucune notion" }} req />
      <div className="full"><AssistedInput label="Langues nationales / autres" multiple value={f.D.autres_langues || []} source={LANGS} onChange={(x) => upd("D.autres_langues", x)} /></div>
      <T path="D.experiences" label="Expériences antérieures (stages, bénévolat, jobs, vie associative, projets)" area full rows={5} />
    </div>,
    E: () => (abroad() ? <>
      <p className="wz-p">Critères renforcés : {C.seuil_etranger}/100 minimum, passeport, conformité de voyage, faisabilité financière.</p>
      <div className="wz-g">
        <div className="full"><Combo label="Pays ou zones géographiques souhaités" required multiple strict value={f.E.zones || []} placeholder="Zone ou pays…"
          items={(q) => rank([...ZONES.map((z) => ({ value: z, label: z, hint: "Zone" })), ...SU.Ref.countries().filter((c) => c.iso !== "CD").map((c) => ({ value: c.iso, label: c.name, icon: SU.Ref.flag(c.iso), keys: c.iso }))], q, 30)}
          labelOf={cLabel} onChange={(x) => upd("E.zones", x)} /></div>
        <RAD path="E.passeport" label="Passeport national valide ?" opts={{ oui: "Oui", non: "Non (en cours / à faire)" }} req full />
        {f.E.passeport === "oui" && <div className="full wz-g" style={{ padding: 0 }}><T path="E.passeport_num" label="N° de passeport" req /><T path="E.passeport_exp" label="Date d’expiration" req type="date" minv={new Date().toISOString().slice(0, 10)} /></div>}
        <RAD path="E.cofinancement" label="Pouvez-vous couvrir ou mobiliser un cofinancement (voyage, visa, assurance, séjour) ?" opts={COFI} req full />
        <T path="E.justification" label="Justification de votre candidature à la mobilité internationale (4 à 6 lignes)" area full rows={5} min={200} req />
      </div></> : <div className="empty">Section non requise : le stage à l’étranger (2C) n’est pas coché.</div>),
    F: () => <div className="wz-g">
      <T path="F.motivation" label="Ce que vous attendez du STEP-Up Program et ce que vous apporterez à votre structure d’accueil ou à votre cohorte" area full rows={7} min={300} req />
      <div className="full honor"><label className="check"><input type="checkbox" checked={!!f.F.honneur} onChange={(e) => upd("F.honneur", e.target.checked)} /><span><b>Déclaration sur l’honneur.</b> Je certifie l’exactitude des renseignements fournis et m’engage à respecter le règlement intérieur du STEP-Up Program, la charte de confidentialité des entreprises partenaires et l’éthique professionnelle.</span></label></div>
      <T path="F.fait_a" label="Fait à" req /><div className="field"><span className="flabel">Le</span><input className="input" value={new Date().toLocaleDateString(LOC())} disabled aria-label="Date" /></div>
      <T path="F.signature" label="Signature : tapez votre nom complet (mention « Lu et approuvé »)" req full ph={`${f.A.prenom} ${f.A.nom}`} hint="Doit correspondre au nom indiqué en section A." />
    </div>,
    P: () => {
      const cv = SU.CV.mine(), cvOk = !!(cv.updated_at && cv.personal.title);
      const P = [["identite", "Pièce d’identité (carte, passeport…)", true], ["statut_acad", "Statut académique : carte d’étudiant, attestation d’inscription ou relevé de notes", true], ["releve", "Relevé de notes de la dernière année (facultatif)", false], ...(abroad() ? [["passeport", "Copie du passeport (stage à l’étranger)", false]] : [])];
      const onFile = (k) => (e) => {
        const fl = e.target.files[0]; e.target.value = ""; if (!fl) return;
        const okType = /\.(pdf|jpe?g|png)$/i.test(fl.name) && (k !== "cv" || /\.pdf$/i.test(fl.name));
        if (!okType) return setPcErr(`Format non accepté : ${fl.name}.`);
        if (fl.size > 5 * 1048576) return setPcErr(`${fl.name} dépasse 5 Mo.`);
        setPcErr("");
        if (C.putPiece) { // en ligne : le fichier part au serveur (lu ensuite par la Coordination)
          C.putPiece(k, fl).then((r) => { if (!r.ok) return setPcErr(r.err); pieces[k] = r.piece; changed(); toast(`${fl.name} joint au dossier`); });
          return;
        }
        pieces[k] = { name: fl.name, size: fl.size, type: fl.type }; changed();
      };
      return <>
        <p className="wz-p">PDF, JPG ou PNG · 5 Mo maximum par fichier.{C.putPiece ? "" : " (Prototype : seuls le nom et la taille sont conservés.)"}</p>
        <div className="pcs">
          {P.map(([k, l, req]) => <div key={k} className={`pc${pieces[k] ? " ok" : ""}`}><div><b>{l}{req && <> <span className="cb-req">*</span></>}</b><small>{pieces[k] ? `${pieces[k].name} · ${Math.round(pieces[k].size / 1024)} Ko` : "Aucun fichier"}</small></div>
            <label className="btn btn-ghost btn-sm"><Icon name="dl" />{pieces[k] ? "Remplacer" : "Joindre"}<input type="file" accept=".pdf,.jpg,.jpeg,.png" hidden onChange={onFile(k)} /></label>
            {pieces[k] && <button type="button" className="mini" aria-label="Retirer" onClick={() => { delete pieces[k]; changed(); }}><Icon name="x" /></button>}</div>)}
          <div className={`pc${pieces.cv ? " ok" : ""}`}><div><b>CV <span className="cb-req">*</span></b><small>{pieces.cv ? (pieces.cv.online ? "CV STEP-Up en ligne (dernière version transmise)" : pieces.cv.name) : cvOk ? "Votre CV en ligne est prêt à être joint" : "Complétez votre CV en ligne ou joignez un fichier"}</small></div>
            {cvOk ? <Button variant={pieces.cv && pieces.cv.online ? "quiet" : "primary"} size="sm" onClick={() => { pieces.cv = { name: "CV STEP-Up en ligne", online: true, size: 0 }; changed(); }}>{pieces.cv && pieces.cv.online ? "CV en ligne joint" : "Joindre mon CV en ligne"}</Button>
              : <Link className="btn btn-quiet btn-sm" to="/cv">Compléter mon CV</Link>}
            <label className="btn btn-ghost btn-sm"><Icon name="dl" />Fichier<input type="file" accept=".pdf" hidden onChange={onFile("cv")} /></label></div>
        </div>
        {pcErr && <div className="alert err">{pcErr}</div>}
      </>;
    },
    R: () => <>
      {issues.length ? <div className="alert warn"><Icon name="pen" /><span><b style={{ fontWeight: 400 }}>Avant de déposer, complétez :</b><ul className="iss">{issues.map((x) => <li key={x}><button type="button" className="lnk" onClick={() => go(x[0] === "P" ? "P" : x[0])}>{x}</button></li>)}</ul></span></div>
        : <div className="alert ok"><Icon name="check" /><span>Dossier complet. Vérifiez le récapitulatif puis déposez-le.</span></div>}
      <div style={{ marginTop: 16 }}><FormView form={f} /></div>
      <div className="wz-sub"><p>Après le dépôt, le dossier n’est plus modifiable. Étapes : présélection, entretien et test pratique{abroad() ? " (et entretien mobilité internationale)" : ""}, délibération.</p>
        <Button icon="send" disabled={issues.length > 0} onClick={submit}>Déposer mon dossier</Button></div>
    </>,
  };
  const i = SECTIONS.findIndex((x) => x[0] === sec);
  const prevS = SECTIONS.slice(0, i).reverse().find(([k]) => k !== "E" || abroad()), nextS = SECTIONS.slice(i + 1).find(([k]) => k !== "E" || abroad());
  return (
    <FormCtx.Provider value={{ f, upd }}>
      <div className="view">
        <div className="ph"><div><span className="eyebrow">STEP-Up Program · {C.name} · {C.annee}</span><h1>Formulaire de candidature</h1><p>Brouillon enregistré automatiquement. Seuil : {C.seuil}/100 ({C.seuil_etranger}/100 à l’étranger).</p></div>
          <span className={`status ${st[0]}`}><i /><span>{st[1]}</span></span></div>
        <div className="wz">
          <nav className="wz-nav" aria-label="Sections du formulaire">{SECTIONS.map(([k, l]) => {
            const off = k === "E" && !abroad(), n = issues.filter((x) => x.startsWith(k === "P" ? "Pièce" : k + " ·")).length;
            return <button key={k} type="button" className={`${sec === k ? "on" : ""} ${off ? "off" : ""}`} aria-disabled={off || undefined}
              onClick={() => (off ? toast("Section E : uniquement si le « Stage à l’étranger » (2C) est coché en section C.") : go(k))}>
              <span className="wz-k">{k === "P" ? <Icon name="dl" /> : k === "R" ? <Icon name="check" /> : k}</span><span>{l}{off && <small>Si volet 2C</small>}</span>
              {k !== "R" && !off && (n ? <em>{n}</em> : <i className="ok"><Icon name="check" /></i>)}</button>;
          })}</nav>
          <section className="wz-main card" ref={mainRef}>
            <div className="wz-h"><span className="wz-big">{sec === "P" || sec === "R" ? "" : "Section " + sec}</span><h2>{SECTIONS[i][1]}</h2></div>
            <form className="wz-f" noValidate onSubmit={(e) => e.preventDefault()} key={sec}>{SECT[sec]()}</form>
            <div className="wz-foot">{prevS ? <Button variant="quiet" onClick={() => go(prevS[0])}>‹ {prevS[1]}</Button> : <span />}{nextS && <Button onClick={() => go(nextS[0])}>{nextS[1]} ›</Button>}</div>
          </section>
        </div>
      </div>
    </FormCtx.Provider>
  );
}

/* ═════════════ COORDINATION : sélection ═════════════ */
const TABS = [["traiter", "À traiter", ["deposee", "preselection"]], ["entretien", "Entretien & test", ["entretien"]], ["deliberation", "Délibération", ["deliberation"]], ["admis", "Admis", ["admis"]], ["attente", "Liste d’attente", ["attente"]], ["sortis", "Non retenus", ["non_retenu", "elimine"]], ["all", "Tous", null]];

function CountUp({ to }) {
  const [v, setV] = useState(0);
  useEffect(() => { let raf; const t0 = performance.now(); const st = (t) => { const p = Math.min(1, (t - t0) / 900); setV(Math.round(to * (1 - Math.pow(1 - p, 4)))); if (p < 1) raf = requestAnimationFrame(st); }; raf = requestAnimationFrame(st); return () => cancelAnimationFrame(raf); }, [to]);
  return <div className="n">{v}</div>;
}
function Gauge({ s, seuil, seuilE }) {
  return <><div className="gauge" title={`${s.total}/100`}><i style={{ width: `${Math.min(100, s.total)}%` }} className={s.total >= seuilE ? "hi" : s.total >= seuil ? "ok" : "lo"} /><span className="m65" /><span className="m80" /></div>
    <span className="gv">{s.complete || s.total ? s.total : "—"}<small>/100</small></span></>;
}

/* Calendrier de 12 mois de la cohorte affichée */
const STEPS_CAL = [["apply_open", "Candidatures"], ["apply_close", "Clôture des dépôts"], ["selection_end", "Fin de sélection"], ["launch", "Lancement"], ["journey_end", "Fin du parcours"], ["closing", "Clôture"]];
function CohortCalendar({ c }) {
  return <div className="coh-cal">{STEPS_CAL.map(([k, l]) => <div key={k}><span>{l}</span><b>{c[k] ? day(c[k]) : "—"}</b></div>)}<div className={`coh-st st-${c.state}`}><span>État</span><b>{c.state_label}</b></div></div>;
}
const NEXT_STATE = { preparation: ["candidatures", "Ouvrir les candidatures"], candidatures: ["selection", "Clôturer les dépôts · passer en sélection"], selection: ["parcours", "Lancer le parcours"], parcours: ["cloturee", "Clôturer la cohorte"] };
function CohortsDrawer({ onClose }) {
  const SU = window.SU, C = SU.Cohorte, L = C.cohorts();
  const [edit, setEdit] = useState(() => Object.fromEntries(L.map((c) => [c.id, Object.fromEntries([...STEPS_CAL.map(([k]) => [k, c[k] || ""]), ["seuil", c.seuil], ["seuil_etranger", c.seuil_etranger], ["places", c.places || ""]])])));
  const [err, setErr] = useState("");
  const set = (id, k) => (e) => setEdit((x) => ({ ...x, [id]: { ...x[id], [k]: e.target.value } }));
  async function save(c) { setErr(""); const r = await C.updateCohort(c.id, edit[c.id]); if (!r.ok) return setErr(r.err); toast(`${c.name} enregistrée`); }
  async function step(c) {
    const [to, label] = NEXT_STATE[c.state];
    const text = { candidatures: "Les étudiants pourront déposer leur dossier. Les non retenus des cohortes précédentes sont invités à repostuler, formulaire prérempli.", selection: "Plus aucun dépôt ne sera accepté. Le jury poursuit la sélection.", parcours: "Les admis entrent dans le parcours (Training, mentorat, stages).", cloturee: "La cohorte est archivée : les dossiers restent consultables." }[to];
    if (!(await confirmBox(`${label} · ${c.name} ?`, text, label))) return;
    setErr(""); const r = await C.updateCohort(c.id, { state: to }); if (!r.ok) return setErr(r.err); toast(`${c.name} · ${label.toLowerCase()}`);
  }
  async function create() { setErr(""); const r = await C.createNext(); if (!r.ok) return setErr(r.err); toast(`${r.cohort.name} créée · calendrier repris un an plus tard`); onClose(); }
  return (
    <Drawer className="wide" title="Gérer les cohortes" onClose={onClose} foot={<><Button variant="quiet" onClick={onClose}>Fermer</Button><Button icon="plus" onClick={create}>Préparer la cohorte suivante</Button></>}>
      <p className="muted" style={{ marginTop: 0 }}>Une cohorte dure 12 mois de parcours : candidatures (octobre-janvier), sélection (janvier-mars), lancement en avril, parcours jusqu’en décembre, bilan et clôture. Une seule cohorte accepte les dépôts à la fois ; les candidatures se ferment automatiquement à la date prévue.</p>
      <ErrBox msg={err} />
      {C.cohorts().map((c) => <section key={c.id} className="coh-ed">
        <div className="coh-ed-h"><b>{c.name} · {c.year}</b><span className={`tag ${c.state === "candidatures" ? "tn-ok" : c.state === "cloturee" ? "tn-neutral" : "tn-info"}`}>{c.state_label}</span><span className="muted">{c.dossiers} dossier{c.dossiers > 1 ? "s" : ""}</span><span style={{ flex: 1 }} />
          {NEXT_STATE[c.state] && <Button size="sm" variant={c.state === "preparation" ? "primary" : "ghost"} onClick={() => step(c)}>{NEXT_STATE[c.state][1]}</Button>}</div>
        <div className="coh-ed-g">{STEPS_CAL.map(([k, l]) => <label key={k} className="field"><span className="flabel">{l}</span><input className="input" type="date" value={edit[c.id] ? edit[c.id][k] || "" : ""} onChange={set(c.id, k)} /></label>)}
          <label className="field"><span className="flabel">Seuil d’admission</span><input className="input" type="number" min="0" max="100" value={edit[c.id] ? edit[c.id].seuil : ""} onChange={set(c.id, "seuil")} /></label>
          <label className="field"><span className="flabel">Seuil stage à l’étranger</span><input className="input" type="number" min="0" max="100" value={edit[c.id] ? edit[c.id].seuil_etranger : ""} onChange={set(c.id, "seuil_etranger")} /></label>
          <label className="field"><span className="flabel">Nombre de places</span><input className="input" type="number" min="1" placeholder="Illimité" value={edit[c.id] ? edit[c.id].places : ""} onChange={set(c.id, "places")} /></label></div>
        <div style={{ textAlign: "right" }}><Button size="sm" variant="quiet" onClick={() => save(c)}>Enregistrer le calendrier</Button></div>
      </section>)}
    </Drawer>
  );
}

export function CohorteCoord() {
  const SU = useSUData(), C = SU.Cohorte;
  const [sp] = useSearchParams();
  const [tab, setTab] = useState(sp.get("tab") || "traiter"), [qs, setQs] = useState(""), [open, setOpen] = useState(sp.get("id") ? { id: sp.get("id"), k: 0 } : null), [manage, setManage] = useState(false);
  const all = C.list(), n = (st) => (st ? all.filter((d) => st.includes(d.status)).length : all.length);
  const st = TABS.find((t) => t[0] === tab)[2], q = qs.toLowerCase();
  const rows = all.filter((d) => (!st || st.includes(d.status)) && (!q || [d.ref, d.student && d.student.name, d.university && d.university.name, d.university && d.university.sigle].join(" ").toLowerCase().includes(q)));
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Comité de sélection · {C.name}{C.annee ? ` · ${C.annee}` : ""}</span><h1>Sélection {C.name}</h1><p>Dépôt, présélection, entretien, délibération. Seuil {C.seuil}/100 · mobilité {C.seuil_etranger}/100.</p></div>
        {C.cohorts && C.cohorts().length > 0 && can("coord.coh.decide") && <Button variant="ghost" icon="pen" onClick={() => setManage(true)}>Gérer les cohortes</Button>}</div>
      {C.cohorts && C.cohorts().length > 1 && <div className="coh-sw" role="tablist" aria-label="Cohortes">{C.cohorts().map((c) => <button key={c.id} type="button" role="tab" aria-selected={C.selected() === c.number} onClick={() => C.select(c.number)}>
        <b>{c.name}</b><small>{c.year} · {c.state_label} · {c.dossiers} dossier{c.dossiers > 1 ? "s" : ""}</small></button>)}</div>}
      {C.cohort && <CohortCalendar c={C.cohort} />}
      <div className="cards">{[["Dossiers déposés", all.length, "inbox"], ["À traiter", n(["deposee", "preselection"]), "pen"], ["En entretien / délibération", n(["entretien", "deliberation"]), "pulse"], [`Admis en ${C.name}`, n(["admis"]), "check"]].map(([l, k, ic]) => (
        <div className="card" key={l}><div className="ci"><Icon name={ic} /></div><CountUp to={k} /><div className="l">{l}</div></div>))}</div>
      <div className="jtabs" role="tablist" style={{ marginTop: 20 }}>{TABS.map(([k, l, s]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em className={k === "traiter" && n(s) && tab !== k ? "hot" : ""}>{n(s)}</em></button>)}</div>
      <div className="jtools"><div className="search"><Icon name="search" /><input className="input" placeholder="Nom, référence, établissement" aria-label="Rechercher un dossier" value={qs} onChange={(e) => setQs(e.target.value)} /></div><span className="hint">{rows.length} dossier{rows.length > 1 ? "s" : ""}</span></div>
      <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Dossier</th><th>Candidat</th><th>Volets</th><th>Étape</th><th>Score moyen</th><th>Déposé</th><th /></tr></thead><tbody>
        {rows.length ? rows.map((d, i) => (
          <tr key={d.id} style={{ animationDelay: `${i * 35}ms`, cursor: "pointer" }} onClick={() => setOpen({ id: d.id, k: Date.now() })}>
            <td className="mono">{d.ref}</td>
            <td><div className="who"><Avatar u={{ role: "etudiant", prenom: (d.student && d.student.prenom) || "?", nom: (d.student && d.student.nom) || "" }} /><div><b>{d.student ? d.student.name : "—"}</b><small>{d.university ? d.university.sigle || d.university.name : ""}{d.university && d.university.status !== "validee" ? " · établ. à valider" : ""}</small></div></div></td>
            <td><span className="tag role">{d.form.C.volet1}</span>{d.form.C.volet2 && <> <span className="tag plain">{d.form.C.volet2}</span></>}{d.abroad && <> <span className={`tag ${d.eligible_abroad ? "tn-ok" : "tn-warn"}`} title="Mobilité internationale">{d.eligible_abroad ? "2C éligible" : "2C à vérifier"}</span></>}</td>
            <td><span className={`tag tn-${TONE[d.status]}`}>{C.STATUS[d.status]}</span></td><td><div className="gwrap"><Gauge s={d.score} seuil={C.seuil} seuilE={C.seuil_etranger} /></div></td><td className="muted">{fmt(d.submitted_at)}</td>
            <td><Button variant={["deposee", "preselection", "deliberation"].includes(d.status) ? "primary" : "quiet"} size="sm">{d.status === "deliberation" ? "Délibérer" : ["deposee", "preselection", "entretien"].includes(d.status) ? "Évaluer" : "Ouvrir"}</Button></td>
          </tr>)) : <tr><td colSpan="7"><div className="empty"><Icon name="check" /><div>Aucun dossier dans cette vue.</div></div></td></tr>}
      </tbody></table></div>
      {open && <Dossier key={open.k} id={open.id} onClose={() => setOpen(null)} onReopen={() => { const id = open.id; setOpen(null); setTimeout(() => setOpen({ id, k: Date.now() }), 380); }} />}
      {manage && <CohortsDrawer onClose={() => setManage(false)} />}
    </div>
  );
}

function MotifModal({ to, onDone }) {
  const [t, setT] = useState(""), ref = useRef(null);
  const presets = to === "elimine" ? ["Statut académique non vérifiable.", "Incohérences ou pièces non authentiques dans le dossier.", "Disponibilité insuffisante pour le programme."] : ["Score inférieur au seuil d’admission.", "Quotas atteints pour le volet choisi."];
  return (
    <Modal onClose={() => onDone(null)} label="Motif">
      <h3>{to === "elimine" ? "Éliminer ce dossier ?" : "Ne pas retenir ce candidat ?"}</h3><p>Le motif est communiqué au candidat.</p>
      <div className="field" style={{ marginTop: 12 }}><label htmlFor="mo">Motif <span className="cb-req">*</span></label><textarea ref={ref} className="input" id="mo" rows={3} style={{ minHeight: 80 }} value={t} onChange={(e) => setT(e.target.value)} />
        <div className="presets">{presets.map((p) => <button key={p} type="button" onClick={() => setT(p)}>{p}</button>)}</div></div>
      <div className="actions"><Button variant="quiet" onClick={() => onDone(null)}>Annuler</Button><Button variant="danger" onClick={() => { if (!t.trim()) return ref.current.focus(); onDone(t.trim()); }}>Confirmer</Button></div>
    </Modal>
  );
}

function Dossier({ id, onClose, onReopen }) {
  const SU = window.SU, C = SU.Cohorte, d = C.get(id), me = SU.current();
  const [tab, setTab] = useState(2), [err, setErr] = useState(""), [motif, setMotif] = useState(null), [, bump] = useReducer((x) => x + 1, 0);
  const mine = (d && (d.evals || {})[me.id]) || { scores: {}, comment: "" };
  const [scores, setScores] = useState(() => Object.fromEntries(C.CRITERIA.map((c) => [c.id, mine.scores[c.id] ?? ""])));
  const [comment, setComment] = useState(mine.comment || "");
  if (!d) return null;
  const final = FINAL.includes(d.status), locked = final || !can("coord.coh.eval"), others = Object.entries(d.evals || {}).filter(([k]) => k !== me.id), s = d.score;
  const myT = Math.round(C.CRITERIA.reduce((a, c) => a + (+scores[c.id] || 0), 0) * 10) / 10;
  const after = () => { refresh(); onReopen(); };
  const saveEv = async () => C.saveEval(id, scores, comment);
  const setScore = (c, v) => { let x = v; if (x !== "" && +x > c.max) x = c.max; if (x !== "" && +x < 0) x = 0; setScores({ ...scores, [c.id]: x === "" ? "" : String(x) }); };
  async function advance(to) {
    let m = "";
    if (!locked) { const r = await saveEv(); if (!r.ok) return setErr(r.err); }
    if (to === "elimine" || to === "non_retenu") { m = await new Promise((res) => setMotif({ to, res })); setMotif(null); if (!m) return; }
    else if (to === "admis" && !(await confirmBox("Admettre ce candidat ?", `Score moyen ${C.get(id).score.total}/100. Un identifiant STEP-Up lui sera attribué et il sera prévenu.`, "Admettre"))) return;
    const r = await C.advance(id, to, { motif: m });
    if (!r.ok) return setErr(r.err);
    toast(to === "admis" ? `Admis · identifiant ${r.suId}` : `${C.STATUS[to]} · candidat prévenu`); after();
  }
  const cv = d.cv || (d.student ? (SU.db.cvs || {})[d.student.id] : null); // en ligne : CV à jour fourni par le serveur
  const ACTS = {
    deposee: can("coord.coh.advance") && <Button onClick={() => advance("preselection")}>Ouvrir la présélection documentaire</Button>,
    preselection: <>{can("coord.coh.advance") && <Button onClick={() => advance("entretien")}>Valider la présélection · convoquer à l’entretien</Button>}{can("coord.coh.decide") && <Button variant="danger" onClick={() => advance("elimine")}>Éliminer (critères de base)</Button>}</>,
    entretien: can("coord.coh.advance") && <Button onClick={() => advance("deliberation")}>Passer en délibération</Button>,
    deliberation: <>{can("coord.coh.decide") && <><Button disabled={s.total < C.seuil} onClick={() => advance("admis")}>Admettre en {C.name}</Button><Button variant="ghost" disabled={s.total < C.seuil} onClick={() => advance("attente")}>Liste d’attente</Button><Button variant="danger" onClick={() => advance("non_retenu")}>Non retenu</Button></>}
      {s.total < C.seuil && <p className="muted" style={{ fontSize: 13, width: "100%", margin: "4px 0 0" }}>Score {s.total}/100 inférieur au seuil de {C.seuil} : admission impossible.</p>}</>,
  };
  const stu = { role: "etudiant", prenom: (d.student && d.student.prenom) || "?", nom: (d.student && d.student.nom) || "" };
  return (
    <Drawer className="wide" title={`Dossier ${d.ref}`} onClose={onClose}
      foot={<><Button variant="quiet" icon="mail" onClick={() => d.student && compose({ to: [d.student.email], subject: `Votre dossier ${C.name} · ${d.ref}` })}>Écrire au candidat</Button><Button onClick={onClose}>Fermer</Button></>}>
      <div className="cand-head"><Avatar u={stu} className="lg" /><div><h4>{d.student ? d.student.name : ""}</h4><small>{d.university ? d.university.name : ""} · {d.form.B.filiere}</small>
        <div className="tags"><span className={`tag tn-${TONE[d.status]}`}>{C.STATUS[d.status]}</span><span className="tag role">Volet {d.form.C.volet1}{d.form.C.volet2 ? " + " + d.form.C.volet2 : ""}</span></div></div></div>
      <div className="dtabs" role="tablist">{["Formulaire", "Pièces & CV", "Évaluation", `Historique (${d.history.length})`].map((l, i) => <button key={i} type="button" role="tab" aria-selected={i === tab} onClick={() => setTab(i)}>{l}</button>)}</div>
      {tab === 0 && <div className="dpanel"><FormView form={d.form} /></div>}
      {tab === 1 && <div className="dpanel">
        <ul className="pcl">{Object.entries({ identite: "Pièce d’identité", statut_acad: "Statut académique", releve: "Relevé de notes", passeport: "Passeport", cv: "CV" }).map(([k, l]) => (
          <li key={k} className={d.pieces[k] ? "ok" : ""}><Icon name={d.pieces[k] ? "check" : "x"} /><b>{l}</b><span>{d.pieces[k] ? d.pieces[k].name + (d.pieces[k].size ? ` · ${Math.round(d.pieces[k].size / 1024)} Ko` : "") : "non fourni"}</span>
            {d.pieces[k] && d.pieces[k].srv && C.pieceFile && <Button variant="quiet" size="sm" icon="eye" onClick={() => C.pieceFile(d.pieces[k].srv)}>Ouvrir</Button>}</li>))}</ul>
        {!C.pieceFile && <p className="muted" style={{ fontSize: 12 }}>Prototype : seuls les noms des fichiers sont conservés.</p>}
        {cv && cv.updated_at && <CVFit cv={cv} />}
      </div>}
      {tab === 2 && <div className="dpanel">
        <Stepper d={d} />
        {final && <div className={`decision-sum ${d.status === "admis" ? "ok" : d.status === "attente" ? "info" : "err"}`}><b>{C.STATUS[d.status]}</b>
          {d.decision && <> · {fmtLong(d.decision.at)} par {d.decision.by}{d.decision.score != null ? ` · score ${d.decision.score}/100` : ""}{d.decision.motif && <><br />Motif : {d.decision.motif}</>}</>}
          {d.status === "admis" && d.student && <><br />Identifiant attribué : <b>{d.student.suId || ""}</b></>}</div>}
        <div className="blk"><h5>1 · Critères éliminatoires (passage obligatoire)</h5><div className="chk">{Object.entries(C.ELIM).map(([k, l]) => (
          <label key={k} className="check"><input type="checkbox" defaultChecked={!!d.elim[k]} disabled={locked || !["deposee", "preselection"].includes(d.status)} onChange={(e) => C.setChecks(id, "elim", { [k]: e.target.checked })} />{l}</label>))}</div></div>
        <div className="blk"><h5>2 · Grille de notation générale (sur 100) · votre évaluation</h5>
          <div className="grid100">{C.CRITERIA.map((c) => (
            <div key={c.id} className="crit"><div className="crit-h"><b>{c.label}</b><span><input type="number" min="0" max={c.max} step="0.5" className="input" value={scores[c.id]} disabled={locked} aria-label={`${c.label}, sur ${c.max}`} onChange={(e) => setScore(c, e.target.value)} /> / {c.max}</span></div>
              <input type="range" min="0" max={c.max} step="0.5" value={scores[c.id] === "" ? 0 : scores[c.id]} disabled={locked} aria-hidden="true" tabIndex={-1} onChange={(e) => setScore(c, e.target.value)} />
              <small>{c.hint}{c.step === "entretien" && <> <em>Évalué lors de l’entretien.</em></>}</small></div>))}</div>
          <div className="total"><div><span>Votre total</span><b>{myT}</b><small>/100</small></div>
            <div className="gauge big"><i style={{ width: `${Math.min(100, myT)}%` }} className={myT >= C.seuil_etranger ? "hi" : myT >= C.seuil ? "ok" : "lo"} /><span className="m65" title={`Seuil ${C.seuil}`} /><span className="m80" title={`Seuil mobilité ${C.seuil_etranger}`} /></div>
            <div><span>Moyenne du jury ({s.jurors})</span><b>{s.complete || s.total ? s.total : "—"}</b><small>/100</small></div></div>
          <div className="field"><label htmlFor="cmt">Commentaire du juré</label><textarea className="input" id="cmt" rows={2} style={{ minHeight: 60 }} disabled={locked} value={comment} onChange={(e) => setComment(e.target.value)} /></div>
          {others.length > 0 && <div className="others">{others.map(([k, e]) => <span key={k}><b>{e.juror}</b> · {C.CRITERIA.reduce((a, c) => a + (+e.scores[c.id] || 0), 0)}/100{e.comment ? ` · « ${e.comment} »` : ""}</span>)}</div>}
          {!locked && <Button variant="ghost" size="sm" icon="check" onClick={async () => { const r = await saveEv(); if (!r.ok) return toast(r.err, "err"); toast(`Grille enregistrée · moyenne ${r.score.total}/100`); after(); }}>Enregistrer ma grille</Button>}
        </div>
        {d.abroad && <div className="blk"><h5>3 · Critères renforcés · stage à l’étranger</h5>
          <div className={`decision-sum ${d.eligible_abroad ? "ok" : "neutral"}`} style={{ marginBottom: 10 }}>{d.eligible_abroad ? "Éligible à la sélection internationale." : `Non éligible pour l’instant : score ≥ ${C.seuil_etranger}/100 et tous les critères ci-dessous requis.`} Score actuel : {s.total}/100.</div>
          <div className="chk">{Object.entries(C.MOBILITE).map(([k, l]) => <label key={k} className="check"><input type="checkbox" defaultChecked={!!d.mobilite[k]} disabled={locked} onChange={(e) => { C.setChecks(id, "mobilite", { [k]: e.target.checked }); refresh(); bump(); }} />{l}</label>)}</div></div>}
        {!final && canAny("coord.coh.advance", "coord.coh.decide") && <div className="blk"><h5>Décision · étape « {C.STATUS[d.status]} »</h5><div className="acts">{ACTS[d.status] || null}</div><ErrBox msg={err} style={{ marginTop: 10 }} /></div>}
      </div>}
      {tab === 3 && <div className="dpanel"><ol className="tline">{d.history.slice().reverse().map((h, i) => <li key={i} className={`r-${h.role}`}><b>{h.action}</b><span>{h.actor} · {fmtLong(h.at)}</span>{h.detail && <p>{h.detail}</p>}</li>)}</ol></div>}
      {motif && <MotifModal to={motif.to} onDone={motif.res} />}
    </Drawer>
  );
}
