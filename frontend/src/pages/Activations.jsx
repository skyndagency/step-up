/* Demandes d'activation (backend/campagnes) :
   · étudiant : bouton « Demander l'activation » quand le Département des stages de son établissement
     n'est pas encore sur STEP-Up, ou quand l'e-Valve de sa promotion n'existe pas encore ;
   · Coordination : demandes regroupées par établissement / promotion, « Marquer comme traitée » (les étudiants sont prévenus). */
import React, { useEffect, useState } from "react";
import { Button, Icon } from "../components/ui.jsx";
import { ErrBox } from "../components/overlay.jsx";
import { toast } from "../components/feedback.jsx";
import { day, fmt } from "../lib/format.js";
import { can } from "../lib/can.js";
import { trouve } from "../lib/recherche.js";

const api = () => window.SUApi;
const TEXT = {
  universite: { btn: "Mon université n’est pas sur STEP-Up", short: "Université absente de STEP-Up" },
  stage: { btn: "Pas de représentant des stages", short: "Pas de représentant des stages" },
  auditoire: { btn: "Notre CP n’est pas encore enregistré", short: "CP pas encore enregistré" },
};
const INTRO = {
  stage: { title: "Votre établissement n’est pas encore prêt sur STEP-Up ?", body: "Prévenez la Coordination STEP-Up et l’administration : un message est envoyé en votre nom. Elles se renseignent et préparent l’inscription de votre université ou de son Département des stages. Vous serez prévenu." },
  auditoire: { title: "Votre CP n’est pas encore sur STEP-Up ?", body: "Prévenez la Coordination STEP-Up : un message est envoyé en votre nom. Elle se renseigne et prépare la désignation du chef de promotion. Vous serez prévenu." },
};

/** Boutons étudiant : kinds = ["universite", "stage"] (stage académique) ou ["auditoire"] (e-Valve).
    Le message générique (« Je vous informe que je suis… ») est affiché avant l'envoi ; une précision est possible. */
export function ActivationAsk({ kinds = ["stage"], university, compact }) {
  const [mine, setMine] = useState(null), [open, setOpen] = useState(""), [prev, setPrev] = useState(""), [detail, setDetail] = useState(""), [err, setErr] = useState("");
  const load = () => api() && api().get("/campagnes/activation/").then((r) => r.ok && setMine(r.data.requests || []));
  useEffect(() => { load(); }, [kinds.join()]); // eslint-disable-line
  useEffect(() => {
    if (!open) return undefined;
    const t = setTimeout(() => api().send("POST", "/campagnes/activation/", { kind: open, university: university || "", detail, preview: true })
      .then((r) => setPrev(r.ok ? r.data.message : "")), 250);
    return () => clearTimeout(t);
  }, [open, detail]); // eslint-disable-line
  if (mine === null) return null;
  const I = INTRO[kinds.includes("auditoire") ? "auditoire" : "stage"];
  const send = async () => {
    setErr("");
    const r = await api().send("POST", "/campagnes/activation/", { kind: open, university: university || "", detail });
    if (!r.ok) return setErr(r.err);
    toast("Message envoyé à la Coordination STEP-Up"); setOpen(""); setDetail(""); load();
  };
  const cur = (k) => mine.find((a) => a.kind === k && a.status === "open"), last = (k) => mine.find((a) => a.kind === k);
  return (
    <section className={`card act-ask${compact ? " compact" : ""}`}>
      <div className="ci"><Icon name="send" /></div>
      <h2>{I.title}</h2>
      <p className="muted">{I.body}</p>
      <div className="act-kinds">{kinds.map((k) => cur(k)
        ? <div key={k} className="act-sent"><span className="tag tn-warn">Message envoyé</span> <span className="muted">{TEXT[k].short} · le {day(cur(k).created_at)}. La Coordination s’en occupe.</span></div>
        : <Button key={k} variant={open === k ? "primary" : "ghost"} icon="send" onClick={() => { setOpen(open === k ? "" : k); setErr(""); }}>{TEXT[k].btn}</Button>)}</div>
      {kinds.map((k) => { const l = last(k); return l && l.status === "done" && !cur(k) ? <p key={"d" + k} className="muted" style={{ fontSize: 13 }}>{TEXT[k].short} : traité le {day(l.done_at)}{l.note ? ` — ${l.note}` : ""}.</p> : null; })}
      {open && <div className="act-compose">
        <span className="eyebrow">Message envoyé en votre nom</span>
        <blockquote className="act-msg">{prev || "…"}</blockquote>
        <div className="field"><label htmlFor="actDetail">Précision <span className="muted">(facultatif)</span></label>
          <input id="actDetail" className="input" maxLength={400} value={detail} onChange={(e) => setDetail(e.target.value)} placeholder={open === "auditoire" ? "Ex. nom ou téléphone du CP pressenti" : "Ex. nom ou contact du responsable des stages"} /></div>
        <div className="aud-row"><Button onClick={send} busyLabel="Envoi…">Envoyer à la Coordination</Button><Button variant="quiet" onClick={() => setOpen("")}>Annuler</Button></div>
      </div>}
      <ErrBox msg={err} />
    </section>
  );
}

/** Coordination : demandes d'activation regroupées. */
export default function ActivationsAdmin() {
  const [st, setSt] = useState({ loading: true }), [notes, setNotes] = useState({}), [q, setQ] = useState(""), [type, setType] = useState(""), [univ, setUniv] = useState("");
  const load = async () => { const r = await api().get("/campagnes/activation/admin/"); setSt(r.ok ? { data: r.data } : { err: (r.data && r.data.detail) || "Serveur injoignable." }); };
  useEffect(() => { load(); }, []);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  // Un étudiant correspond par son nom, matricule, e-mail ou téléphone ; un groupe entier, par le nom de l'établissement ou de la promotion.
  const quiEst = (s) => trouve(q, [s.name, s.email, s.telephone], [s.matricule]);
  const garde = (g) => (type && g.kind !== type) || (univ && (g.university || g.label) !== univ) ? null
    : !q.trim() || trouve(q, [g.label, g.university]) ? g : g.students.some(quiEst) ? { ...g, trouves: g.students.filter(quiEst) } : null;
  const filtree = !!(q.trim() || type || univ), univs = [...new Set(st.data.open.map((g) => g.university || g.label))].sort((a, b) => a.localeCompare(b));
  const open = st.data.open.map(garde).filter(Boolean);
  const history = st.data.history.filter((h) => !univ && (!type || h.kind === type) && (trouve(q, [h.label, h.note]) || (h.students || []).some(quiEst)));
  const nb = open.reduce((n, g) => n + (g.trouves || g.students).length, 0), vide = filtree ? "Aucune demande ne correspond à votre recherche." : "Aucune demande en cours.";
  const uni = open.filter((g) => g.kind === "universite"), stage = open.filter((g) => g.kind === "stage"), aud = open.filter((g) => g.kind === "auditoire");
  const admin = window.SU.current().role === "superadmin";
  const resolve = async (g) => {
    const r = await api().send("POST", "/campagnes/activation/admin/", { kind: g.kind, key: g.key, note: (notes[g.kind + g.key] || "").trim() });
    if (!r.ok) return toast(r.err, "err");
    toast(`${r.data.done} étudiant(s) prévenu(s)`); load();
  };
  // Fonction de rendu (pas un composant) : le champ du message garde le curseur pendant la frappe.
  const group = (g) => (
    <div className="act-g" key={g.kind + g.key}>
      <div className="act-h"><div><b>{g.label}</b><span className="t2">{g.count} étudiant{g.count > 1 ? "s" : ""} · depuis le {day(g.since)}</span></div>
        <span className="tag tn-warn">{g.count}</span></div>
      <details key={g.trouves ? "r" : "t"} open={g.count <= 2 || !!g.trouves}><summary className="muted">{g.trouves ? `Résultats : ${g.trouves.length} sur ${g.count}` : `Messages des étudiants (${g.count})`}</summary>
        <ul className="act-msgs">{(g.trouves || g.students).map((s) => <li key={s.email}>
          <div className="t2">{s.name} · {s.email}{s.telephone ? ` · ${s.telephone}` : ""}{s.matricule ? ` · ${s.matricule}` : ""} · {fmt(s.at)}</div>
          {s.message && <blockquote className="act-msg">{s.message}</blockquote>}</li>)}</ul></details>
      {can("coord.act.resolve") && <div className="aud-row" style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 8 }}>
        <input className="input" style={{ flex: 1, minWidth: 220 }} placeholder={g.kind === "stage" ? "Message aux étudiants (ex. Département inscrit, demandez votre stage)" : "Message aux étudiants (ex. e-Valve créée, chef : …)"}
          value={notes[g.kind + g.key] || ""} onChange={(e) => setNotes({ ...notes, [g.kind + g.key]: e.target.value })} aria-label="Message aux étudiants" />
        <Button size="sm" onClick={() => resolve(g)} busyLabel="…">{g.trouves && g.count > 1 ? `Marquer comme traitée (${g.count} étudiants)` : "Marquer comme traitée"}</Button>
        {g.kind !== "auditoire" && admin && <a className="btn btn-quiet btn-sm" href={`#/admin/utilisateurs?create=universite&org=${encodeURIComponent(g.university || g.label)}`}>Créer le compte du Département des stages</a>}
        {g.kind !== "auditoire" && admin && <a className="btn btn-quiet btn-sm" href="#/admin/campagnes">Lancer une campagne</a>}
        {g.kind === "auditoire" && <a className="btn btn-quiet btn-sm" href="#/coord/auditoires">Désigner le CP</a>}
      </div>}
    </div>
  );
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination STEP-Up</span><h1>Demandes d’activation</h1><p>Les étudiants signalent une université absente, un Département des stages sans représentant ou un CP pas encore enregistré. Chaque message arrive ici et dans la cloche. Attribuez le rôle, puis marquez la demande comme traitée : les étudiants sont prévenus.</p></div></div>
      <div className="card filtres" role="search">
        <input className="input" type="search" placeholder="Nom, matricule, e-mail, téléphone ou université" aria-label="Rechercher un étudiant" value={q} onChange={(e) => setQ(e.target.value)} />
        <select className="input" aria-label="Type de demande" value={type} onChange={(e) => setType(e.target.value)}><option value="">Tous les types</option>{Object.entries(TEXT).map(([k, t]) => <option key={k} value={k}>{t.short}</option>)}</select>
        <select className="input" aria-label="Université" value={univ} onChange={(e) => setUniv(e.target.value)}><option value="">Toutes les universités</option>{univs.map((x) => <option key={x}>{x}</option>)}</select>
        {filtree && <div className="filtre-bilan" role="status"><span>{nb} étudiant{nb > 1 ? "s" : ""}</span><button type="button" onClick={() => { setQ(""); setType(""); setUniv(""); }}>Effacer les filtres</button></div>}
      </div>
      {!filtree && <div className="cards" style={{ marginBottom: 16 }}>
        <div className="card"><div className="ci"><Icon name="globe" /></div><div className="n">{uni.length}</div><div className="l">Universités absentes de STEP-Up</div></div>
        <div className="card"><div className="ci"><Icon name="key" /></div><div className="n">{stage.length}</div><div className="l">Sans représentant des stages</div></div>
        <div className="card"><div className="ci"><Icon name="board" /></div><div className="n">{aud.length}</div><div className="l">CP pas encore enregistrés</div></div>
      </div>}
      <section className="card sect"><div className="card-h"><h2>Universités pas encore sur STEP-Up</h2></div>
        {uni.length ? uni.map(group) : <p className="sec-empty">{vide}</p>}</section>
      <section className="card sect"><div className="card-h"><h2>Pas encore de représentant des stages</h2></div>
        {stage.length ? stage.map(group) : <p className="sec-empty">{vide}</p>}</section>
      <section className="card sect"><div className="card-h"><h2>CP pas encore enregistrés</h2></div>
        {aud.length ? aud.map(group) : <p className="sec-empty">{vide}</p>}</section>
      {history.length > 0 && <section className="card sect"><div className="card-h"><h2>Traitées récemment</h2></div>
        <ul className="todo">{history.map((h) => <li key={h.kind + h.key}><span>{h.kind_label} · <b>{h.label}</b> · {day(h.done_at)}{h.note ? ` — ${h.note}` : ""}</span></li>)}</ul></section>}
    </div>
  );
}
