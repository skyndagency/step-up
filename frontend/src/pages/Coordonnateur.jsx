/* Parcours du coordonnateur d'université (backend/universites/parcours.py, docs/universites.md) :
   · /coordonnateur?code=… : inscription, ouverte seulement par une invitation personnelle envoyée par WhatsApp ;
   · /universite/fiche : « Mon université », à remplir en plusieurs fois, puis à tenir une fois validé ;
   · chefs de promotion : des étudiants déjà inscrits, choisis par leur matricule ;
   · liste des coordonnateurs à valider : numéro 1 (RENEC) et super administrateur. */
import React, { useEffect, useMemo, useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { Button, Empty, Field, Icon, LegalLinks, PasswordPair, PhoneInput, pwValid } from "../components/ui.jsx";
import { ErrBox, Modal } from "../components/overlay.jsx";
import { IncrementalSelect } from "../components/combo.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { ApiImg } from "../components/ActivityFeed.jsx";
import { fmt } from "../lib/format.js";
import { HOME } from "../routes.js";
import { Frame } from "./Auth.jsx";
import { Fiche, Images, Position } from "./Universites.jsx";

const api = () => window.SUApi;
const M = "/universites/mienne/", V = "/universites/coordonnateurs/";
const TON = { brouillon: "tn-info", envoyee: "tn-warn", validee: "tn-ok", refusee: "tn-err" };
const TITRES = [["president", "Président des étudiants"], ["coordonnateur", "Coordonnateur des étudiants"]];
const premier = (r) => Object.values((r.data && r.data.champs) || {})[0] || r.err;

/** Appel sans compte (inscription). */
async function publique(path, body) {
  try {
    const r = await fetch("/api" + path, body ? { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) } : {});
    const data = await r.json().catch(() => ({}));
    return { ok: r.ok, data, champs: data.champs || {}, err: r.ok ? "" : data.detail || "Le serveur n’a pas pu répondre. Réessayez." };
  } catch { return { ok: false, data: {}, champs: {}, err: "Serveur injoignable. Réessayez." }; }
}

/* ═════ Inscription, par invitation seulement ═════ */
export function InscriptionCoordonnateur() {
  const [sp, setSp] = useSearchParams(), code = sp.get("code") || "";
  const [i, setI] = useState(null), [saisi, setSaisi] = useState(""), [err, setErr] = useState("");
  useEffect(() => {
    if (!code) return setI(null);
    let vivant = true;
    publique("/universites/inscription/?code=" + encodeURIComponent(code)).then((r) => { if (!vivant) return; if (r.ok) { setI(r.data); setErr(""); } else { setI(null); setErr(r.err); } });
    return () => { vivant = false; };
  }, [code]);
  if (i) return <Inscrire code={code} invitation={i} />;
  return (
    <Frame title="Ouvrir mon université" sub="Cette page s’ouvre avec l’invitation reçue par WhatsApp, de STEP-Up ou du numéro 1 des coordonnateurs.">
      <form onSubmit={(x) => x.preventDefault()} noValidate className="auth-form">
        <Field label="Code d’invitation" id="coC" error={err}><input className="input" id="coC" dir="ltr" autoComplete="off" autoCapitalize="characters" maxLength={20} placeholder="ABCD-EFGH-JKLM" value={saisi} onChange={(x) => { setSaisi(x.target.value); setErr(""); }} /></Field>
        <Button type="submit" className="btn-block" onClick={() => (saisi.trim() ? setSp({ code: saisi.trim() }, { replace: true }) : setErr("Entrez le code reçu par WhatsApp."))}>Continuer</Button>
      </form>
      <p className="auth-alt">Déjà inscrit ? <Link to="/connexion" className="lnk">Se connecter</Link></p>
    </Frame>
  );
}

function Inscrire({ code, invitation: i }) {
  const SU = window.SU, nav = useNavigate();
  const [f, setF] = useState({ titre: "president", prenom: "", nom: "", email: "" }), [pw, setPw] = useState(""), [pw2, setPw2] = useState("");
  const [cgu, setCgu] = useState(false), [e, setE] = useState({}), [err, setErr] = useState("");
  const set = (k) => (x) => { setF((o) => ({ ...o, [k]: x.target.value })); setE((o) => ({ ...o, [k]: undefined })); };
  const envoyer = async () => {
    setErr("");
    if (!pwValid(pw)) return setErr("Mot de passe : 8 caractères minimum, avec une lettre et un chiffre.");
    if (pw !== pw2) return setErr("Les mots de passe ne correspondent pas.");
    if (!cgu) return setErr("Acceptez les conditions d’utilisation.");
    const r = await publique("/universites/inscription/", { ...f, code, mot_de_passe: pw, conditions: true });
    if (!r.ok) { setE(r.champs); return setErr(r.champs.mot_de_passe || (Object.keys(r.champs).length ? "" : r.err)); }
    const l = await SU.login(f.email.trim(), pw, true);
    nav(l.ok ? HOME(l.user) : "/connexion", { replace: true });
  };
  return (
    <Frame title={i.numero1 ? "Devenir le numéro 1 des coordonnateurs" : "Ouvrir mon université"} sub="Créez votre compte, puis remplissez la fiche de votre université à votre rythme.">
      <dl className="co-dl"><dt>Invitation pour</dt><dd><b>{i.nom}</b></dd><dt>Envoyée par</dt><dd>{i.par}</dd><dt>WhatsApp</dt><dd dir="ltr">{i.telephone}</dd></dl>
      <form onSubmit={(x) => x.preventDefault()} noValidate className="auth-form">
        <Field label="Votre fonction" id="coT"><select className="input" id="coT" value={f.titre} onChange={set("titre")}>{TITRES.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></Field>
        <div className="g2"><Field label="Nom" id="coN" error={e.nom}><input className="input" id="coN" autoComplete="family-name" maxLength={80} value={f.nom} onChange={set("nom")} /></Field>
          <Field label="Prénom" id="coP" error={e.prenom}><input className="input" id="coP" autoComplete="given-name" maxLength={80} value={f.prenom} onChange={set("prenom")} /></Field></div>
        <Field label="E-mail" id="coE" error={e.email}><input className="input" id="coE" type="email" autoComplete="email" maxLength={150} value={f.email} onChange={set("email")} /></Field>
        <PasswordPair value={pw} confirm={pw2} onChange={setPw} onConfirm={setPw2} idp="coPw" />
        <label className="check"><input type="checkbox" checked={cgu} onChange={(x) => setCgu(x.target.checked)} />J’accepte les conditions d’utilisation.</label><LegalLinks />
        <ErrBox msg={err} />
        <Button type="submit" className="btn-block" onClick={envoyer} busyLabel="Création…">Créer mon compte</Button>
      </form>
    </Frame>
  );
}

/* ═════ Mon université ═════ */
export function MonUniversite() {
  const [sp, setSp] = useSearchParams(), [d, setD] = useState(null), [err, setErr] = useState("");
  const recu = (r, ok) => { if (!r.ok) { toast(premier(r), "err"); return false; } setD(r.data); if (ok) toast(ok); return true; };
  useEffect(() => { api().get(M).then((r) => (r.ok ? setD(r.data) : setErr((r.data && r.data.detail) || "Serveur injoignable. Réessayez."))); }, []);
  const c = d && d.coordination, valide = !!c && c.statut === "validee";
  useEffect(() => { // validé depuis l'ouverture de la page : le compte est relu, tous ses menus s'ouvrent
    const me = window.SU.current();
    if (!valide || !me || me.member || !(me.disabled_tasks || []).includes("uni.etu.view") || sessionStorage.getItem("su.valide")) return;
    sessionStorage.setItem("su.valide", "1"); location.reload();
  }, [valide]);
  if (!d) return <div className="view"><div className="ph"><div><h1>Mon université</h1></div></div><ErrBox msg={err} />{!err && <p className="muted">Chargement…</p>}</div>;
  if (!c) return (
    <div className="view"><div className="ph"><div><h1>Mon université</h1><p>Tenez la fiche de votre université, nommez votre équipe et validez vos chefs de promotion.</p></div></div>
      <section className="card sect"><p className="muted">{d.responsable ? "Cette fiche n’est pas encore ouverte. Vous pourrez la remplir en plusieurs fois." : "Le responsable de votre université n’a pas encore ouvert la fiche."}</p>
        {d.responsable && <div><Button onClick={async () => recu(await api().send("PATCH", M, {}))}>Ouvrir la fiche</Button></div>}</section></div>);
  const onglets = [...(valide ? [["cp", "Chefs de promotion"], ["equipe", "Équipe"], ["fiche", "Fiche"]] : c.sans_universite ? [] : [["preparer", "Ma demande"]]), ...(d.valideur ? [["valider", "Coordonnateurs"]] : [])];
  const tab = onglets.some(([k]) => k === sp.get("tab")) ? sp.get("tab") : onglets.length ? onglets[0][0] : "";
  return (
    <div className="view">
      <div className="ph"><div><h1>{c.nom || (c.sans_universite ? "Coordonnateurs" : "Mon université")}</h1>
        {!c.sans_universite && <p className="un-etat"><span className={`tag ${TON[c.statut]}`}>{c.statut_label}</span><span>{c.titre_label}</span>{c.numero1 && <b>Numéro 1</b>}</p>}</div></div>
      {onglets.length > 1 && <div className="jtabs" role="tablist">{onglets.map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setSp({ tab: k })}>{l}{k === "cp" && d.candidatures.length > 0 && <em className="hot">{d.candidatures.length}</em>}</button>)}</div>}
      {tab === "preparer" && <Preparer d={d} c={c} recu={recu} />}
      {tab === "cp" && <Chefs d={d} c={c} recu={recu} />}
      {tab === "equipe" && <Equipe d={d} c={c} recu={recu} />}
      {tab === "fiche" && d.fiche && <Fiche depart={d.fiche} limite base={M} lire={(x) => x.fiche} />}
      {tab === "valider" && <Coordonnateurs />}
    </div>
  );
}

const CHAMPS = ["nom", "sigle", "annuaire", "adresse", "ville", "province", "latitude", "longitude"];
function Preparer({ d, c, recu }) {
  const Ref = window.SU.Ref, annuaire = useMemo(() => Ref.universities(), []); // eslint-disable-line
  const choix = useMemo(() => annuaire.map((u) => ({ value: u.id, label: u.name, hint: [u.sigle, u.city].filter(Boolean).join(", "), keys: [u.sigle, u.city, u.keys].filter(Boolean).join(" ") })), [annuaire]);
  const [v, setV] = useState(() => ({ ...Object.fromEntries(CHAMPS.map((k) => [k, c[k] ?? ""])), telephone: c.telephone || "" })), [e, setE] = useState({}), [main, setMain] = useState(!!c.nom && !c.annuaire);
  const change = [...CHAMPS, "telephone"].filter((k) => v[k] !== (c[k] ?? "")), examen = c.statut === "envoyee";
  const mettre = (o) => { setV((a) => ({ ...a, ...o })); setE({}); };
  const enregistrer = async (muet) => {
    if (!change.length) return true;
    const r = await api().send("PATCH", M, Object.fromEntries(change.map((k) => [k, v[k]])));
    if (!r.ok) setE((r.data && r.data.champs) || {});
    return recu(r, muet ? "" : "Enregistré. Vous pouvez continuer un autre jour.");
  };
  const envoyer = async () => {
    if (!(await enregistrer(true))) return;
    if (!(await confirmBox("Envoyer votre demande ?", "Le numéro 1 des coordonnateurs ou STEP-Up va la vérifier. Vous recevrez une notification.", "Envoyer"))) return;
    recu(await api().send("POST", M + "envoyer/"), "Demande envoyée");
  };
  const prendre = (x) => { const u = x && Ref.university(x); mettre(u ? { annuaire: u.id, nom: u.name, sigle: u.sigle || "", ville: u.city || "", province: u.province || "" } : { annuaire: "", nom: "", sigle: "" }); };
  const txt = (k, l, maxi) => <Field label={l} id={"co-" + k} error={e[k]}><input className="input" id={"co-" + k} maxLength={maxi} value={v[k]} onChange={(x) => mettre({ [k]: x.target.value })} /></Field>;
  return (
    <>
      {c.statut === "refusee" && <div className="alert err" role="alert"><Icon name="x" /><span><span>Demande à corriger :</span> {c.motif}</span></div>}
      {examen ? <div className="alert info"><span>Votre demande est en cours d’examen. Vous pouvez encore compléter votre équipe et vos chefs de promotion.</span></div>
        : c.manque.length > 0 && <div className="alert info"><span><span>Pour envoyer votre demande, il reste à indiquer :</span> {c.manque.map((m, i) => <React.Fragment key={m}>{i > 0 && ", "}<b>{m}</b></React.Fragment>)}.</span></div>}
      <section className="card sect co-sect"><div className="card-h"><h2>L’université</h2></div>
        {examen ? <p><b>{c.nom}</b>{c.sigle && `, ${c.sigle}`}</p> : main ? <>
          {txt("nom", "Nom officiel", 160)}<button type="button" className="lnk" onClick={() => { setMain(false); prendre(null); }}>Choisir dans la liste</button></>
          : v.annuaire ? <div className="un-choix"><span><b>{v.nom}</b>{v.sigle && `, ${v.sigle}`}</span><button type="button" className="lnk" onClick={() => prendre(null)}>Choisir une autre</button></div>
          : <><IncrementalSelect label="Université" required placeholder="Nom ou sigle" items={choix} value={v.annuaire || null} onChange={prendre} error={e.nom} />
            <button type="button" className="lnk" onClick={() => { setMain(true); mettre({ annuaire: "" }); }}>Elle n’est pas dans la liste</button></>}
        {!examen && main && txt("sigle", "Sigle", 20)}
        <Images f={c} base={M} recu={recu} seulLogo />
        {txt("adresse", "Adresse", 200)}
        <div className="un-g2">{txt("ville", "Ville", 80)}{txt("province", "Province", 80)}</div>
        <Position lat={v.latitude} lon={v.longitude} error={e.latitude} onChange={([a, b]) => mettre({ latitude: a ?? "", longitude: b ?? "" })} />
        {!c.telephone && <PhoneInput id="co-tel" country="CD" required value={v.telephone} onChange={(x) => mettre({ telephone: x })} hint={e.telephone} />}
        <div><Button disabled={!change.length} onClick={() => enregistrer()} busyLabel="Enregistrement…">Enregistrer</Button></div>
      </section>
      <Equipe d={d} c={c} recu={recu} />
      <Nommes d={d} c={c} recu={recu} />
      {!examen && <section className="card sect co-sect"><div className="card-h"><h2>Envoyer la demande</h2></div>
        <p className="muted">Une fois validé, votre université s’ouvre : votre équipe reçoit ses liens d’accès et vos chefs de promotion entrent en fonction.</p>
        <div><Button disabled={c.manque.some((m) => m !== "l’université" || !v.nom) && !(c.manque.length === 1 && v.telephone && c.manque[0] === "votre téléphone")} onClick={envoyer}>Envoyer ma demande</Button></div></section>}
    </>
  );
}

const ETATS = { prevu: ["Accès après validation", "tn-info"], invite: ["Lien prêt", "tn-warn"], expire: ["Lien expiré", "tn-err"], actif: ["En fonction", "tn-ok"], sans_acces: ["Sans accès", "tn-err"],
  poste_attente: ["Poste à valider par STEP-Up", "tn-warn"], poste_refuse: ["Poste refusé", "tn-err"] };
const copier = async (lien) => { try { await navigator.clipboard.writeText(lien); toast("Lien copié. Envoyez-le à cette personne seulement."); } catch { toast("Copie impossible sur cet appareil.", "err"); } };

/** Une personne nommée : son poste, son état, son lien. */
function Personne({ x, titre, actions }) {
  const [l, t] = ETATS[x.etat];
  return (
    <li><span className="co-qui"><b>{x.nom}</b><small>{titre}</small><small>{[x.email, x.telephone].filter(Boolean).join(", ")}</small></span>
      <span className="co-droite"><span className={`tag ${t}`}>{l}</span>{actions}</span></li>
  );
}

function Equipe({ d, c, recu }) {
  const [ajout, setAjout] = useState(null), moi = d.responsable, staff = c.membres.filter((m) => m.poste !== "adjoint").length;
  const libre = (id) => !c.membres.some((m) => m.poste === id);
  const retirer = async (m) => {
    if (await confirmBox("Retirer cette personne ?", m.etat === "actif" ? "Son compte d’équipe est supprimé : elle n’aura plus accès à l’espace de l’université." : "Vous pourrez la nommer de nouveau.", "Retirer", true)) recu(await api().send("DELETE", `${M}membres/${m.id}/`), "Personne retirée");
  };
  return (
    <section className="card sect co-sect"><div className="card-h"><h2>L’équipe</h2><span className="muted">{staff} / {d.staff_max}</span></div>
      <p className="muted">Vous nommez votre adjoint et votre staff, 10 personnes au plus. Le responsable des stages est obligatoire.</p>
      <ul className="co-liste">
        {c.membres.map((m) => <Personne key={m.id} x={m} titre={m.intitule} actions={moi && <>
          {m.lien && <Button size="sm" variant="ghost" onClick={() => copier(m.lien)}>Copier le lien</Button>}
          {(m.etat === "expire" || m.etat === "sans_acces") && <Button size="sm" variant="ghost" onClick={async () => recu(await api().send("POST", `${M}membres/${m.id}/`), "Nouveau lien prêt")}>Nouveau lien</Button>}
          <button type="button" className="icon-btn" aria-label={`Retirer ${m.nom}`} onClick={() => retirer(m)}><Icon name="trash" /></button></>} />)}
        {moi && d.postes.filter((p) => p.id !== "autre" && libre(p.id)).map((p) => <li key={p.id} className="co-vide"><span className="co-qui"><b>{p.nom}</b><small>{p.obligatoire ? "Obligatoire" : "Facultatif"}</small></span>
          <span className="co-droite"><Button size="sm" variant={p.obligatoire ? "primary" : "ghost"} onClick={() => setAjout(p.id)}>Nommer</Button></span></li>)}
      </ul>
      {moi && staff < d.staff_max && <div><Button variant="ghost" icon="plus" onClick={() => setAjout("autre")}>Ajouter une personne</Button></div>}
      {ajout && <Nommer d={d} c={c} poste={ajout} recu={recu} onClose={() => setAjout(null)} />}
    </section>
  );
}

function usePersonne(plus) {
  const [f, setF] = useState({ prenom: "", nom: "", email: "", telephone: "", ...plus }), [e, setE] = useState({}), [err, setErr] = useState("");
  const set = (k) => (x) => { setF((o) => ({ ...o, [k]: x && x.target ? x.target.value : x })); setE((o) => ({ ...o, [k]: undefined })); setErr(""); };
  const echec = (r) => { const c = (r.data && r.data.champs) || {}; setE(c); setErr(c.telephone || (Object.keys(c).length ? "" : r.err)); };
  const champs = <><div className="un-g2"><Field label="Nom" id="pN" error={e.nom}><input className="input" id="pN" maxLength={80} value={f.nom} onChange={set("nom")} /></Field>
    <Field label="Prénom" id="pP" error={e.prenom}><input className="input" id="pP" maxLength={80} value={f.prenom} onChange={set("prenom")} /></Field></div>
    <Field label="E-mail" id="pE" error={e.email} hint="Son lien d’accès arrivera à cette adresse."><input className="input" id="pE" type="email" maxLength={150} value={f.email} onChange={set("email")} /></Field>
    <PhoneInput id="pT" country="CD" optional value={f.telephone} onChange={set("telephone")} /></>;
  return { f, e, err, set, echec, champs };
}

function Nommer({ d, c, poste, recu, onClose }) {
  const p = usePersonne({ poste, titre: "" }), fixe = poste !== "autre";
  const postes = d.postes.filter((x) => !x.unique || !c.membres.some((m) => m.poste === x.id));
  const valider = async () => { const r = await api().send("POST", M + "membres/", p.f); if (!r.ok) return p.echec(r); recu(r, "Personne nommée"); onClose(); };
  return (
    <Modal className="un-modal" label="Nommer une personne" onClose={onClose}>
      <h3>{fixe ? d.postes.find((x) => x.id === poste).nom : "Ajouter une personne"}</h3>
      <div className="auth-form">
        {!fixe && <Field label="Poste" id="pPo" error={p.e.poste}><select className="input" id="pPo" value={p.f.poste} onChange={p.set("poste")}>{postes.map((x) => <option key={x.id} value={x.id}>{x.nom}</option>)}</select></Field>}
        {p.f.poste === "autre" && <Field label="Nom du poste" id="pTi" error={p.e.titre} hint="STEP-Up doit accepter ce poste avant d’ouvrir son accès."><input className="input" id="pTi" maxLength={80} value={p.f.titre} onChange={p.set("titre")} /></Field>}
        {fixe && <ErrBox msg={p.e.poste} />}
        {p.champs}<ErrBox msg={p.err} />
        <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={valider} busyLabel="Enregistrement…">Nommer</Button></div>
      </div>
    </Modal>
  );
}

/** Chefs de promotion choisis par le coordonnateur, parmi les étudiants déjà inscrits. */
function Nommes({ d, c, recu }) {
  const [ajout, setAjout] = useState(false), valide = c.statut === "validee", peut = valide ? d.peut_cp : d.responsable;
  const retirer = async (x) => { if (await confirmBox("Retirer ce chef de promotion ?", "Vous pourrez le nommer de nouveau.", "Retirer", true)) recu(await api().send("DELETE", `${M}cp/${x.id}/`), "Personne retirée"); };
  return (
    <section className="card sect co-sect"><div className="card-h"><h2>{valide ? "Nommer un chef de promotion" : "Chefs de promotion"}</h2></div>
      <p className="muted">{valide ? "Choisissez-le dans la liste des étudiants inscrits de votre université." : "Chaque chef s’inscrit d’abord comme étudiant. Une fois son inscription validée, il vous donne son matricule. Il en faut au moins un ; vous ajouterez les autres petit à petit."}</p>
      <ul className="co-liste">{c.chefs.map((x) => <li key={x.id}><span className="co-qui"><b>{x.nom}</b><small>{x.promotion}</small><small dir="ltr">{x.matricule}</small>{x.probleme && <small className="co-pb">{x.probleme}</small>}</span>
        <span className="co-droite"><span className={`tag ${x.etat === "probleme" ? "tn-err" : "tn-info"}`}>{x.etat === "probleme" ? "À régler" : "Chef après validation"}</span>
          {peut && <button type="button" className="icon-btn" aria-label={`Retirer ${x.nom}`} onClick={() => retirer(x)}><Icon name="trash" /></button>}</span></li>)}</ul>
      {peut && <div className="co-droite">{valide ? <Button icon="plus" onClick={() => setAjout(true)}>Choisir un étudiant</Button> : <ParMatricule recu={recu} sansUniversite={!c.nom} />}</div>}
      {!valide && peut && <div><Button size="sm" variant="ghost" onClick={async () => { try { await navigator.clipboard.writeText(location.origin + location.pathname + "#/inscription"); toast("Lien d’inscription copié. Envoyez-le à vos chefs de promotion."); } catch { toast("Copie impossible sur cet appareil.", "err"); } }}>Copier le lien d’inscription étudiant</Button></div>}
      {ajout && <ChoisirCP d={d} recu={recu} onClose={() => setAjout(false)} />}
    </section>
  );
}

function ParMatricule({ recu, sansUniversite }) {
  const [m, setM] = useState(""), [e, setE] = useState("");
  const ajouter = async () => {
    if (sansUniversite) return setE("Choisissez et enregistrez d’abord votre université.");
    if (!m.trim()) return setE("Entrez le matricule de l’étudiant.");
    const r = await api().send("POST", M + "cp/", { matricule: m });
    if (!r.ok) return setE(premier(r));
    setM(""); recu(r, "Chef de promotion ajouté");
  };
  return (
    <form className="co-mat" onSubmit={(x) => x.preventDefault()}><Field label="Matricule de l’étudiant" id="co-mat" error={e}><input className="input" id="co-mat" dir="ltr" autoComplete="off" autoCapitalize="characters" maxLength={40} placeholder="ETU-27-1234567-A" value={m} onChange={(x) => { setM(x.target.value); setE(""); }} /></Field>
      <Button type="submit" onClick={ajouter} busyLabel="Recherche…">Ajouter</Button></form>
  );
}

/** Liste des étudiants inscrits de l'université : on la déroule, on cherche, on nomme. */
function ChoisirCP({ d, recu, onClose }) {
  const [q, setQ] = useState(""), [promo, setPromo] = useState(""), [L, setL] = useState(null), [err, setErr] = useState("");
  useEffect(() => {
    let vivant = true;
    const t = setTimeout(async () => { const r = await api().get(`${M}cp/?q=${encodeURIComponent(q)}&promotion=${promo}`); if (!vivant) return; if (r.ok) { setL(r.data.etudiants); setErr(""); } else setErr(r.err || "Serveur injoignable. Réessayez."); }, q ? 300 : 0);
    return () => { vivant = false; clearTimeout(t); };
  }, [q, promo]);
  const nommer = async (x, remplacer) => {
    const r = await api().send("POST", M + "cp/", { matricule: x.matricule, remplacer });
    if (r.data && r.data.conflit) { if (await confirmBox("Remplacer le chef actuel ?", r.data.detail, "Remplacer", true)) return nommer(x, true); return; }
    if (recu(r, "Chef de promotion nommé")) onClose();
  };
  return (
    <Modal label="Choisir un étudiant" onClose={onClose}><h3>Choisir un étudiant</h3>
      <div className="auth-form" style={{ marginTop: 18 }}>
        <div className="un-g2"><Field label="Matricule, nom ou filière" id="ch-q"><input className="input" id="ch-q" autoComplete="off" value={q} onChange={(e) => setQ(e.target.value)} /></Field>
          <Field label="Promotion" id="ch-p"><select className="input" id="ch-p" value={promo} onChange={(e) => setPromo(e.target.value)}><option value="">Toutes</option>{d.promotions.map((x) => <option key={x.id} value={x.id}>{x.nom}</option>)}</select></Field></div>
        <ErrBox msg={err} />
        {!L ? <p className="muted">Chargement…</p> : !L.length ? <p className="muted">Aucun étudiant inscrit ne correspond. Il doit d’abord s’inscrire comme étudiant et être validé.</p>
          : <ul className="co-liste co-choix">{L.map((x) => <li key={x.matricule}><span className="co-qui"><b dir="ltr">{x.matricule}</b><small>{x.nom}</small><small>{x.promotion}</small></span><Button size="sm" variant="ghost" onClick={() => nommer(x)}>Nommer</Button></li>)}</ul>}
        {L && L.length >= 60 && <p className="muted">Les 60 premiers sont affichés. Précisez votre recherche.</p>}
        <div className="actions"><Button variant="quiet" onClick={onClose}>Fermer</Button></div>
      </div></Modal>
  );
}

function Chefs({ d, c, recu }) {
  const [refus, setRefus] = useState(null);
  const decider = async (x, corps) => {
    const r = await api().send("POST", `${M}candidatures/${x.id}/`, corps);
    if (!r.ok && r.data && r.data.conflit) { if (await confirmBox("Remplacer le chef actuel ?", r.data.detail, "Remplacer", true)) return decider(x, { ...corps, remplacer: true }); return false; }
    return recu(r, corps.valider ? "Chef de promotion validé" : "Candidature refusée");
  };
  const avec = d.auditoires.filter((a) => a.chef).length;
  return (
    <>
      <section className="card sect co-sect"><div className="card-h"><h2>Candidatures à valider</h2></div>
        {!d.candidatures.length && <p className="muted">Aucune candidature en attente.</p>}
        <ul className="co-liste">{d.candidatures.map((x) => <li key={x.id}><span className="co-qui"><b>{x.nom}</b><small>{x.promotion}</small><small>{[x.matricule, fmt(x.le)].filter(Boolean).join(", ")}</small>{x.motivation && <p>{x.motivation}</p>}</span>
          {d.peut_cp && <span className="co-droite"><Button size="sm" onClick={() => decider(x, { valider: true })}>Valider</Button><Button size="sm" variant="ghost" onClick={() => setRefus(x)}>Refuser</Button></span>}</li>)}</ul></section>
      <Nommes d={d} c={c} recu={recu} />
      <section className="card sect co-sect"><div className="card-h"><h2>Promotions de l’université</h2><span className="muted">{avec} / {d.auditoires.length}</span></div>
        {!d.auditoires.length && <p className="muted">Aucune promotion pour le moment. Elles apparaissent avec leur chef.</p>}
        <ul className="co-liste">{d.auditoires.map((a) => <li key={a.id}><span className="co-qui"><b>{a.nom}</b><small>{a.chef || "Sans chef de promotion"}</small></span>{!a.chef && <span className="tag tn-warn">À nommer</span>}</li>)}</ul></section>
      {refus && <Motif titre="Refuser cette candidature" onClose={() => setRefus(null)} envoyer={(motif) => decider(refus, { valider: false, motif })} />}
    </>
  );
}

function Motif({ titre, envoyer, onClose }) {
  const [m, setM] = useState(""), [err, setErr] = useState("");
  return (
    <Modal label={titre} onClose={onClose}><h3>{titre}</h3>
      <div className="auth-form" style={{ marginTop: 18 }}><Field label="Motif" id="mo" error={err} hint="La personne le lira."><textarea className="input" id="mo" rows={3} maxLength={300} value={m} onChange={(e) => { setM(e.target.value); setErr(""); }} /></Field>
        <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button variant="danger" onClick={async () => { if (!m.trim()) return setErr("Indiquez le motif."); if (await envoyer(m)) onClose(); }}>Refuser</Button></div></div></Modal>
  );
}

/* ═════ Validation des coordonnateurs ═════ */
export function Coordonnateurs() {
  const [d, setD] = useState(null), [err, setErr] = useState(""), [tab, setTab] = useState("envoyee"), [refus, setRefus] = useState(null);
  useEffect(() => { api().get(V).then((r) => (r.ok ? setD(r.data) : setErr((r.data && r.data.detail) || "Serveur injoignable. Réessayez."))); }, []);
  const recu = (r, ok) => { if (!r.ok) { toast(premier(r), "err"); return false; } setD(r.data); toast(ok); return true; };
  if (!d) return <>{err ? <ErrBox msg={err} /> : <p className="muted">Chargement…</p>}</>;
  const n1 = d.coordonnateurs.find((c) => c.numero1), L = d.coordonnateurs.filter((c) => c.statut === tab && !c.sans_universite), n = (s) => d.coordonnateurs.filter((c) => c.statut === s && !c.sans_universite).length;
  const valider = async (c) => { if (await confirmBox(`Valider ${c.responsable} ?`, `Cette personne ouvrira ${c.nom} sur STEP-Up, avec son équipe et ses chefs de promotion.`, "Valider")) recu(await api().send("POST", `${V}${c.id}/decision/`, { valider: true }), "Coordonnateur validé"); };
  const role = async (c) => { if (await confirmBox("Donner le rôle de numéro 1 ?", n1 ? `${c.responsable} validera les autres coordonnateurs à la place de ${n1.responsable}, qui garde son université.` : `${c.responsable} validera les autres coordonnateurs.`, "Donner le rôle")) recu(await api().send("POST", `${V}${c.id}/numero1/`), "Rôle de numéro 1 donné"); };
  return (
    <>
      <Invitations d={d} recu={recu} />
      <div className="jtabs" role="tablist">{[["envoyee", "À valider"], ["validee", "Validés"], ...(d.admin ? [["brouillon", "En préparation"]] : []), ["refusee", "Refusés"]].map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em className={k === "envoyee" && n(k) ? "hot" : ""}>{n(k)}</em></button>)}</div>
      {!L.length && <section className="card sect"><Empty>{tab === "envoyee" ? "Aucune demande à valider." : "Personne dans cette liste."}</Empty></section>}
      {L.map((c) => <section key={c.id} className="card sect co-sect">
        <div className="co-tete">{c.logo && <span className="co-logo"><ApiImg path={c.logo} alt="" /></span>}<div><h2>{c.nom || "Université à choisir"}</h2><p className="muted">{[c.adresse, c.ville].filter(Boolean).join(", ")}{typeof c.latitude === "number" && <> <a className="lnk" target="_blank" rel="noreferrer" href={`https://www.openstreetmap.org/?mlat=${c.latitude}&mlon=${c.longitude}#map=17/${c.latitude}/${c.longitude}`}>Voir sur la carte</a></>}</p></div></div>
        <dl className="co-dl"><dt>{c.titre_label}</dt><dd><b>{c.responsable}</b>{c.numero1 && <> <span className="tag tn-ok">Numéro 1</span></>}</dd><dt>Téléphone</dt><dd><a className="lnk" href={`tel:${c.telephone.replace(/\s/g, "")}`}>{c.telephone}</a></dd><dt>E-mail</dt><dd>{c.email}</dd>
          {c.envoyee_le && <><dt>Demande envoyée</dt><dd>{fmt(c.envoyee_le)}</dd></>}{c.decidee_par && <><dt>Décision</dt><dd>{c.decidee_par}, {fmt(c.decidee_le)}{c.motif && <><br />{c.motif}</>}</dd></>}</dl>
        {c.autres.length > 0 && <div className="alert info"><span>{`Cette université a déjà un compte ouvert : ${c.autres.join(", ")}. Vérifiez avant de valider.`}</span></div>}
        {c.manque.length > 0 && c.statut !== "validee" && <p className="muted"><span>Il manque encore :</span> {c.manque.map((m, i) => <React.Fragment key={m}>{i > 0 && ", "}<span>{m}</span></React.Fragment>)}</p>}
        <details className="co-plus"><summary>{`Équipe : ${c.membres.length}. Chefs de promotion : ${c.chefs.length}.`}</summary>
          <ul className="co-liste">{c.membres.map((m) => <li key={m.id}><span className="co-qui"><b>{m.nom}</b><small>{m.intitule}</small></span>
            {d.admin && c.statut === "validee" && <span className="co-droite">{m.accord === "attente" ? <><Button size="sm" onClick={async () => recu(await api().send("POST", `${V}postes/${m.id}/`, { accepter: true }), "Poste accepté")}>Accepter le poste</Button><Button size="sm" variant="ghost" onClick={async () => recu(await api().send("POST", `${V}postes/${m.id}/`, { accepter: false }), "Poste refusé")}>Refuser</Button></>
              : <Formation x={m} genre="membre" recu={recu} />}</span>}</li>)}
            {c.chefs.map((x) => <li key={"c" + x.id}><span className="co-qui"><b>{x.nom}</b><small>{x.promotion}</small><small dir="ltr">{x.matricule}</small></span></li>)}</ul></details>
        <div className="actions un-act">{c.peut_decider && <><Button onClick={() => valider(c)}>Valider</Button><Button variant="ghost" onClick={() => setRefus(c)}>Refuser</Button></>}
          {d.admin && c.statut === "validee" && <><Formation x={c} genre="coordonnateur" recu={recu} />{!c.numero1 && c.actif && <Button variant="ghost" onClick={() => role(c)}>Donner le rôle de numéro 1</Button>}</>}</div>
      </section>)}
      {refus && <Motif titre={`Refuser ${refus.responsable}`} onClose={() => setRefus(null)} envoyer={async (motif) => recu(await api().send("POST", `${V}${refus.id}/decision/`, { valider: false, motif }), "Demande refusée")} />}
    </>
  );
}

const Formation = ({ x, genre, recu }) => <label className="check"><input type="checkbox" checked={!!x.forme_le} onChange={async (e) => recu(await api().send("POST", V + "formation/", { genre, id: x.id, fait: e.target.checked }), "Formation mise à jour")} />Formation suivie</label>;

/** Invitations : un lien par personne, utilisable une fois. L'envoi part du WhatsApp de celui qui invite. */
function Invitations({ d, recu }) {
  const [modele, setModele] = useState(null), L = d.invitations, n1 = d.coordonnateurs.find((c) => c.numero1);
  const annuler = async (i) => { if (await confirmBox("Annuler cette invitation ?", "Le lien ne marchera plus.", "Annuler l’invitation", true)) recu(await api().send("DELETE", `${V}invitations/${i.id}/`), "Invitation annulée"); };
  return (
    <section className="card sect co-sect"><div className="card-h"><h2>Invitations</h2></div>
      {d.admin && <p className="muted">{n1 ? <><span>Numéro 1 :</span> <b>{n1.responsable}</b>, {n1.telephone}</> : "Le numéro 1 des coordonnateurs n’est pas encore inscrit."}</p>}
      <p className="muted">Chaque lien ouvre l’inscription pour une seule personne, une seule fois, pendant 7 jours.</p>
      <div className="co-droite"><Button icon="plus" onClick={() => setModele("coordonnateur")}>Inviter un coordonnateur</Button>
        {d.admin && <Button variant="ghost" icon="plus" onClick={() => setModele("numero1")}>Inviter le numéro 1</Button>}</div>
      {L.length > 0 && <ul className="co-liste">{L.map((i) => <li key={i.id}><span className="co-qui"><b>{i.nom}</b><small dir="ltr">{i.telephone}</small>{i.numero1 && <small>Numéro 1 des coordonnateurs</small>}</span>
        <span className="co-droite"><span className={`tag ${i.expiree ? "tn-err" : "tn-warn"}`}>{i.expiree ? "Lien expiré" : "Pas encore inscrit"}</span>
          {!i.expiree && <a className="btn btn-ghost btn-sm" href={i.whatsapp} target="_blank" rel="noreferrer">Renvoyer par WhatsApp</a>}
          <button type="button" className="icon-btn" aria-label={`Annuler l’invitation de ${i.nom}`} onClick={() => annuler(i)}><Icon name="trash" /></button></span></li>)}</ul>}
      {modele && <Inviter numero1={modele === "numero1"} n1={n1} recu={recu} onClose={() => setModele(null)} />}
    </section>
  );
}

function Inviter({ numero1, n1, recu, onClose }) {
  const [f, setF] = useState({ nom: "", telephone: "", sans_universite: false }), [e, setE] = useState({}), [i, setI] = useState(null);
  const set = (k) => (v) => { setF((o) => ({ ...o, [k]: v })); setE((o) => ({ ...o, [k]: undefined })); };
  const creer = async () => {
    const r = await api().send("POST", V + "invitations/", { ...f, numero1 });
    if (!r.ok) { setE((r.data && r.data.champs) || {}); if (!(r.data && r.data.champs && Object.keys(r.data.champs).length)) toast(r.err, "err"); return; }
    recu(r, "Invitation prête"); setI(r.data.invitation);
  };
  if (i) return (
    <Modal label="Invitation prête" onClose={onClose}><h3>Invitation prête</h3>
      <p>{`Il reste à l’envoyer à ${i.nom}. WhatsApp s’ouvre avec le message déjà écrit : appuyez sur Envoyer.`}</p>
      <dl className="co-dl"><dt>Code</dt><dd className="mono" dir="ltr">{i.code}</dd><dt>Valable jusqu’au</dt><dd>{new Date(i.expire_le).toLocaleDateString("fr-FR")}</dd></dl>
      <div className="actions un-act"><a className="btn btn-primary" href={i.whatsapp} target="_blank" rel="noreferrer">Envoyer par WhatsApp</a><Button variant="ghost" onClick={() => copier(i.lien)}>Copier le lien</Button><Button variant="quiet" onClick={onClose}>Fermer</Button></div></Modal>);
  const titre = numero1 ? "Inviter le numéro 1" : "Inviter un coordonnateur";
  return (
    <Modal label={titre} onClose={onClose}><h3>{titre}</h3>
      <div className="auth-form" style={{ marginTop: 18 }}>
        {numero1 && n1 && <p className="muted">{`Dès son inscription, cette personne remplacera ${n1.responsable}, qui garde son compte.`}</p>}
        <Field label="Nom de la personne" id="inN" error={e.nom}><input className="input" id="inN" maxLength={120} value={f.nom} onChange={(x) => set("nom")(x.target.value)} /></Field>
        <PhoneInput id="inT" country="CD" required label="Numéro WhatsApp" value={f.telephone} onChange={set("telephone")} /><ErrBox msg={e.telephone} />
        {numero1 && <Field label="A-t-il une université ?" id="inU"><select className="input" id="inU" value={f.sans_universite ? "non" : "oui"} onChange={(x) => set("sans_universite")(x.target.value === "non")}><option value="oui">Oui</option><option value="non">Non</option></select></Field>}
        <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={creer} busyLabel="Création…">Créer l’invitation</Button></div>
      </div></Modal>
  );
}
