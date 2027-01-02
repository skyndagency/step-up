/* Espace administrateur d'une université : vue d'ensemble, étudiants, auditoires, journal de l'équipe (backend/universites/administration.py).
   Les décisions restent dans leurs pages : chefs, équipe et fiche dans « Mon université », stages et rendez-vous dans leurs menus. */
import React, { useEffect, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { Button, Empty, Icon } from "../components/ui.jsx";
import { ErrBox } from "../components/overlay.jsx";
import { fmt } from "../lib/format.js";

const A = "/universites/administration/";

/** Lecture d'une adresse de l'espace ; la réponse précédente reste affichée pendant la suivante. */
function useLire(suite) {
  const [s, setS] = useState({ d: null, err: "" });
  useEffect(() => {
    let vivant = true;
    window.SUApi.get(A + suite).then((r) => vivant && setS((o) => (r.ok ? { d: r.data, err: "" } : { d: o.d, err: (r.data && r.data.detail) || "Serveur injoignable. Réessayez." })));
    return () => { vivant = false; };
  }, [suite]);
  return s;
}
const Attente = ({ err }) => (err ? <ErrBox msg={err} /> : <p className="muted">Chargement…</p>);
const Pages = ({ d, aller }) => d.pages > 1 && (
  <div className="ad-pages"><Button size="sm" variant="ghost" disabled={d.page <= 1} onClick={() => aller(d.page - 1)}>Précédent</Button>
    <span className="muted">{`Page ${d.page} sur ${d.pages}`}</span>
    <Button size="sm" variant="ghost" disabled={d.page >= d.pages} onClick={() => aller(d.page + 1)}>Suivant</Button></div>);

export default function Administration() {
  const [sp, setSp] = useSearchParams(), { d, err } = useLire("");
  const onglets = d ? [["vue", "Vue d’ensemble"], ["etudiants", "Étudiants"], ["auditoires", "Auditoires"], ["journal", "Journal"]].filter(([k]) => k === "vue" || d.droits[k]) : [];
  const tab = onglets.some(([k]) => k === sp.get("tab")) ? sp.get("tab") : "vue";
  return (
    <div className="view">
      <div className="ph"><div><h1>Administration</h1><p>Vos étudiants, vos auditoires et le travail de votre équipe.</p></div></div>
      {!d && <Attente err={err} />}
      {onglets.length > 1 && <div className="jtabs" role="tablist">{onglets.map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setSp(k === "vue" ? {} : { tab: k })}>{l}</button>)}</div>}
      {d && tab === "vue" && <Vue d={d} />}
      {d && tab === "etudiants" && <Etudiants depart={sp.get("etat") || "validee"} />}
      {d && tab === "auditoires" && <Auditoires />}
      {d && tab === "journal" && <Journal />}
    </div>
  );
}

function Vue({ d }) {
  const e = d.etudiants, a = d.auditoires, L = e ? [...e.promotions, ...(e.sans_promotion ? [{ id: "-", nom: "Promotion non indiquée", n: e.sans_promotion }] : [])] : [], max = Math.max(1, ...L.map((p) => p.n));
  const chiffre = (k, icone, n, l, h) => <a key={k} className="card" href={h}><div className="ci"><Icon name={icone} /></div><div className="n">{n}</div><div className="l">{l}</div></a>;
  return (
    <>
      <section className="card sect co-sect"><div className="card-h"><h2>À faire</h2></div>
        {d.a_faire.length ? <ul className="ad-faire">{d.a_faire.map((x) => <li key={x.texte}><a href={x.lien}><b>{x.n}</b><span>{x.texte}</span><i aria-hidden="true">›</i></a></li>)}</ul> : <p className="muted">Rien n’attend votre décision.</p>}</section>
      <div className="cards">
        {e && chiffre("v", "users", e.valides, "Étudiants validés", "#/universite/administration?tab=etudiants")}
        {e && chiffre("c", "check", e.confirmes, "Confirmés par leur chef de promotion", "#/universite/administration?tab=etudiants")}
        {e && chiffre("a", "pause", e.attente, "En attente de validation par STEP-Up", "#/universite/administration?tab=etudiants&etat=attente")}
        {a && chiffre("u", "board", a.total, `Auditoires ${d.annee}`, "#/universite/administration?tab=auditoires")}
      </div>
      {e && <section className="card sect co-sect"><div className="card-h"><h2>Étudiants validés par promotion</h2></div>
        {L.length ? <div className="funnel ad-promos">{L.map((p) => <div className="row" key={p.id}><span>{p.nom}</span><div className="bar"><i style={{ width: `${(p.n / max) * 100}%` }} /></div><b>{p.n}</b></div>)}</div> : <p className="muted">Aucun étudiant validé pour le moment.</p>}</section>}
    </>
  );
}

function Etudiants({ depart }) {
  const [f, setF] = useState({ etat: depart === "attente" ? "attente" : "validee", promotion: "", filiere: "", page: 1 }), [q, setQ] = useState(""), [mots, setMots] = useState("");
  useEffect(() => { const t = setTimeout(() => { setMots(q.trim()); setF((o) => ({ ...o, page: 1 })); }, 300); return () => clearTimeout(t); }, [q]);
  useEffect(() => { setF((o) => ({ ...o, etat: depart === "attente" ? "attente" : "validee", page: 1 })); }, [depart]);
  const { d, err } = useLire("etudiants/?" + new URLSearchParams(Object.entries({ ...f, q: mots }).filter(([, v]) => v)).toString());
  const mettre = (o) => setF((a) => ({ ...a, page: 1, ...o }));
  if (!d) return <Attente err={err} />;
  const attente = f.etat === "attente";
  return (
    <section className="card sect co-sect">
      <div className="ad-filtres">
        <select className="input" aria-label="État" value={f.etat} onChange={(x) => mettre({ etat: x.target.value, filiere: "" })}><option value="validee">{`Validés (${d.comptes.validee})`}</option><option value="attente">{`En attente (${d.comptes.attente})`}</option></select>
        <select className="input" aria-label="Promotion" value={f.promotion} onChange={(x) => mettre({ promotion: x.target.value })}><option value="">Toutes les promotions</option>{d.promotions.map((p) => <option key={p.id} value={p.id}>{p.nom}</option>)}</select>
        <select className="input" aria-label="Filière" value={f.filiere} onChange={(x) => mettre({ filiere: x.target.value })}><option value="">Toutes les filières</option>{d.filieres.map((n) => <option key={n}>{n}</option>)}</select>
        <input className="input" type="search" placeholder={attente ? "Nom" : "Nom ou matricule"} aria-label="Chercher un étudiant" value={q} onChange={(x) => setQ(x.target.value)} />
      </div>
      {attente && <p className="muted">Ces étudiants ont indiqué votre université. STEP-Up vérifie leur inscription, puis leur donne un matricule.</p>}
      <ErrBox msg={err} />
      {!d.etudiants.length ? <Empty>Aucun étudiant ne correspond.</Empty> : <ul className="co-liste">{d.etudiants.map((e) => (
        <li key={e.id}><span className="co-qui"><b translate="no">{e.nom}</b><small>{[e.promotion, e.filiere].filter(Boolean).join(", ") || "Promotion non indiquée"}</small>{e.matricule && <small className="mono" translate="no">{e.matricule}</small>}</span>
          <span className="co-droite">{e.role && <span className="tag tn-info">{e.role}</span>}{e.suspendu && <span className="tag tn-err">Suspendu</span>}
            {!attente && <span className={`tag ${e.confirme ? "tn-ok" : "tn-warn"}`}>{e.confirme ? "Confirmé par le CP" : "À confirmer par le CP"}</span>}</span></li>))}</ul>}
      <Pages d={d} aller={(page) => setF((o) => ({ ...o, page }))} />
    </section>
  );
}

function Auditoires() {
  const { d, err } = useLire("auditoires/");
  if (!d) return <Attente err={err} />;
  return (
    <section className="card sect co-sect"><div className="card-h"><h2>{`Auditoires ${d.annee}`}</h2><a className="lnk" href="#/universite/fiche?tab=cp">Nommer un chef de promotion</a></div>
      {!d.auditoires.length ? <Empty>Aucun auditoire pour le moment. Ils apparaissent avec leur chef de promotion.</Empty> : <ul className="co-liste">{d.auditoires.map((a) => (
        <li key={a.id}><span className="co-qui"><b translate="no">{a.nom}</b><small>{a.chef ? <><span>Chef :</span> <span translate="no">{a.chef}</span></> : "Sans chef de promotion"}</small>{a.adjoint && <small><span>Adjoint :</span> <span translate="no">{a.adjoint}</span></small>}</span>
          <span className="co-droite"><span className="muted"><b>{a.membres}</b> <span>{a.membres > 1 ? "membres" : "membre"}</span></span>{a.attente > 0 && <span className="tag tn-warn">{`${a.attente} en attente`}</span>}{!a.chef && <span className="tag tn-warn">À nommer</span>}</span></li>))}</ul>}
    </section>
  );
}

function Journal() {
  const [page, setPage] = useState(1), { d, err } = useLire(`journal/?page=${page}`);
  if (!d) return <Attente err={err} />;
  return (
    <section className="card sect co-sect"><p className="muted">Les actions de votre compte et de votre équipe, de la plus récente à la plus ancienne.</p>
      {!d.lignes.length ? <Empty>Aucune action pour le moment.</Empty> : <ul className="co-liste">{d.lignes.map((x) => (
        <li key={x.id}><span className="co-qui"><b>{x.action}</b>{x.cible && <small translate="no">{x.cible}</small>}{x.detail && <small translate="no">{x.detail}</small>}</span><span className="ad-qui"><span translate="no">{x.par}</span><time>{fmt(x.le)}</time></span></li>))}</ul>}
      <Pages d={d} aller={setPage} />
    </section>
  );
}
