/* Super administrateur · fiches des universités : identité, apparence, noms reliés (backend/universites, docs/universites.md). */
import React, { useEffect, useMemo, useRef, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { Button, Empty, Field, Icon } from "../components/ui.jsx";
import { ErrBox, Modal } from "../components/overlay.jsx";
import { IncrementalSelect } from "../components/combo.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { ApiImg } from "../components/ActivityFeed.jsx";
import { norm, trouve } from "../lib/recherche.js";
import { pl } from "../lib/format.js";
import { DEFAUT, relireApparence, teintes } from "../lib/apparence.js";
import { Coordonnateurs } from "./Coordonnateur.jsx";

const api = () => window.SUApi;
const MODULES = {
  stage: "Demandes, codes, suivi et cotes de stage.", rendezvous: "Rendez-vous avec la direction, les CP et la Coordination STEP-Up.",
  elections: "Toutes les élections, y compris celles de STEP-Up.", sondages: "Tous les sondages, y compris ceux de STEP-Up.", points: "Mes points, missions et échanges.",
};
const TON = { preparation: "tn-warn", active: "tn-ok", suspendue: "tn-err", archivee: "tn-info" };
const ACTIONS = {
  active: ["Activer", "Activer cette université ?", "Ses étudiants validés verront son logo et ses couleurs sur tous leurs écrans."],
  suspendue: ["Suspendre", "Suspendre cette université ?", "Ses informations restent enregistrées. Vous pourrez la réactiver."],
  archivee: ["Archiver", "Archiver cette université ?", "Sa fiche est mise de côté, sans rien effacer. Les comptes ne changent pas."],
  preparation: ["Remettre en préparation", "Remettre en préparation ?", "Vous pourrez compléter la fiche, puis l’activer."],
};
async function ouvrir(source) {
  const u = URL.createObjectURL(source);
  try { return await new Promise((ok, ko) => { const i = new Image(); i.onload = () => ok(i); i.onerror = ko; i.src = u; }); } finally { setTimeout(() => URL.revokeObjectURL(u), 0); }
}
function dessiner(img, maxi) {
  const k = Math.min(1, maxi / Math.max(img.naturalWidth, img.naturalHeight)), c = document.createElement("canvas");
  c.width = Math.max(1, Math.round(img.naturalWidth * k)); c.height = Math.max(1, Math.round(img.naturalHeight * k));
  const x = c.getContext("2d", { willReadFrequently: true }); x.drawImage(img, 0, 0, c.width, c.height);
  return [c, x];
}
/** Trois couleurs bien présentes et bien distinctes du logo ; blanc, gris et transparent ignorés. */
function couleursDe(img) {
  const [c, x] = dessiner(img, 96), d = x.getImageData(0, 0, c.width, c.height).data, tas = new Map();
  for (let i = 0; i < d.length; i += 4) {
    const [r, g, b, a] = [d[i], d[i + 1], d[i + 2], d[i + 3]], ecart = Math.max(r, g, b) - Math.min(r, g, b);
    if (a < 200 || ecart < 28) continue;
    const k = [r, g, b].map((v) => v >> 5).join(), t = tas.get(k) || [0, 0, 0, 0];
    t[0]++; t[1] += r; t[2] += g; t[3] += b; tas.set(k, t);
  }
  const total = [...tas.values()].reduce((n, t) => n + t[0], 0); // les mélanges de bord (moins de 4 %) ne sont pas des couleurs du logo
  const moy = [...tas.values()].filter((t) => t[0] > total * 0.04).sort((a, b) => b[0] - a[0]).map(([n, r, g, b]) => [r / n, g / n, b / n].map(Math.round)), gardees = [];
  for (const m of moy) { if (gardees.every((q) => Math.hypot(...q.map((v, i) => v - m[i])) > 90)) gardees.push(m); if (gardees.length === 3) break; }
  return gardees.map((m) => "#" + m.map((v) => v.toString(16).padStart(2, "0")).join("").toUpperCase());
}

/** Logo sur fond blanc (les logos sont dessinés pour le papier), ou le sigle en attendant. */
const Embleme = ({ f, src, className = "" }) => {
  const sigle = <span className="un-sig">{(f.sigle || f.nom || "?").slice(0, 7)}</span>;
  return <span className={`un-logo ${className}${src ? " has" : ""}`}>{src ? <ApiImg path={src} alt="" fallback={sigle} /> : sigle}</span>;
};

export default function Universites() {
  const [sp, setSp] = useSearchParams(), id = Number(sp.get("id")) || 0;
  const [d, setD] = useState(null), [err, setErr] = useState(""), [q, setQ] = useState(""), [creer, setCreer] = useState(null), [lier, setLier] = useState(null);
  const lire = async () => { const r = await api().get("/universites/"); if (r.ok) { setD(r.data); setErr(""); } else setErr((r.data && r.data.detail) || "Serveur injoignable. Réessayez."); };
  useEffect(() => { lire(); }, [id]);
  const aller = (x) => { setSp(x ? { id: String(x) } : {}); window.scrollTo(0, 0); };
  if (id) {
    const f = d && d.fiches.find((x) => x.id === id);
    return f ? <Fiche key={f.id} depart={f} retour={() => aller(0)} /> : <div className="view"><ErrBox msg={err || (d ? "Université introuvable." : "")} />{!d && !err && <p className="muted">Chargement…</p>}{d && <div><Button variant="ghost" icon="back" onClick={() => aller(0)}>Toutes les universités</Button></div>}</div>;
  }
  const onglets = <div className="jtabs" role="tablist">{[["", "Fiches"], ["coordonnateurs", "Coordonnateurs"]].map(([k, l]) => <button key={k} type="button" role="tab" aria-selected={(sp.get("tab") || "") === k} onClick={() => setSp(k ? { tab: k } : {})}>{l}</button>)}</div>;
  if (sp.get("tab") === "coordonnateurs") return <div className="view"><div className="ph"><div><h1>Universités</h1><p>Invitez le numéro 1. Il invite et valide les autres coordonnateurs ; vous pouvez aussi le faire.</p></div></div>{onglets}<Coordonnateurs /></div>;
  const fiches = d ? d.fiches.filter((f) => trouve(q, [f.nom, f.sigle, f.ville, ...f.appellations.map((a) => a.nom)])) : [];
  return (
    <div className="view">
      <div className="ph"><div><h1>Universités</h1><p>Le logo, les couleurs et les coordonnées de chaque université. Les étudiants validés voient cette apparence dès que la fiche est active.</p></div>
        <Button icon="plus" onClick={() => setCreer({})}>Ajouter une université</Button></div>
      {onglets}
      <ErrBox msg={err} />
      {!d && !err && <p className="muted">Chargement…</p>}
      {d && d.fiches.length > 5 && <input className="input" type="search" placeholder="Nom, sigle ou ville" aria-label="Chercher une université" value={q} onChange={(e) => setQ(e.target.value)} />}
      {d && !d.fiches.length && <section className="card sect"><Empty>Aucune fiche pour le moment. Ajoutez une université, ou partez d’un nom ci-dessous.</Empty></section>}
      {d && d.fiches.length > 0 && !fiches.length && <p className="muted">Aucune université ne correspond.</p>}
      {fiches.length > 0 && <ul className="un-liste">{fiches.map((f) => (
        <li key={f.id} style={teintes(f)}><button type="button" onClick={() => aller(f.id)}>
          <Embleme f={f} src={f.logo} />
          <span className="un-txt"><b>{f.nom}</b><small>{[f.sigle, f.ville].filter(Boolean).join(", ")}</small>
            <span className="un-nb"><span><b>{f.etudiants}</b> <span>{f.etudiants > 1 ? "étudiants" : "étudiant"}</span></span><span><b>{f.auditoires}</b> <span>{f.auditoires > 1 ? "auditoires" : "auditoire"}</span></span></span></span>
          <span className={`tag ${TON[f.statut]}`}>{f.statut_label}</span></button></li>))}</ul>}
      {d && d.sans_fiche.length > 0 && <section className="card sect">
        <div className="card-h"><h2>Noms sans fiche</h2></div>
        <p className="muted">Ces noms sont écrits dans des comptes ou des auditoires. Créez la fiche, ou reliez le nom à une fiche existante s’il s’agit de la même université.</p>
        <ul className="un-sans">{d.sans_fiche.map((x) => <li key={x.nom}><span><b>{x.nom}</b><small>{x.etudiants + x.comptes} <span>compte{pl(x.etudiants + x.comptes)}</span></small></span>
          <span className="actions"><Button size="sm" onClick={() => setCreer({ nom: x.nom })}>Créer la fiche</Button>{d.fiches.length > 0 && <Button size="sm" variant="ghost" onClick={() => setLier(x)}>Relier</Button>}</span></li>)}</ul>
      </section>}
      {creer && <Creer depart={creer} pris={d ? d.fiches : []} onClose={(f) => { setCreer(null); if (f) aller(f.id); }} />}
      {lier && <Relier nom={lier.nom} fiches={d.fiches} onClose={(ok) => { setLier(null); if (ok) lire(); }} />}
    </div>
  );
}

function Creer({ depart, pris, onClose }) {
  const Ref = window.SU.Ref, annuaire = useMemo(() => Ref.universities(), []); // eslint-disable-line
  const choix = useMemo(() => annuaire.map((u) => ({ value: u.id, label: u.name, hint: [u.sigle, u.city, u.province !== u.city && u.province].filter(Boolean).join(", "), keys: [u.sigle, u.city, u.keys].filter(Boolean).join(" ") })), [annuaire]);
  const du = depart.nom ? annuaire.find((u) => norm(u.name) === norm(depart.nom)) || (depart.nom.length > 2 && annuaire.filter((u) => norm(u.sigle) === norm(depart.nom)).length === 1 && annuaire.find((u) => norm(u.sigle) === norm(depart.nom))) : null;
  const [ref, setRef] = useState(du ? du.id : null), [nom, setNom] = useState(du ? du.name : depart.nom || ""), [sigle, setSigle] = useState(du ? du.sigle : ""), [main, setMain] = useState(!!depart.nom && !du), [trouvee, setTrouvee] = useState(!!du), [err, setErr] = useState("");
  const prendre = (x) => { const u = x && Ref.university(x); setRef(x || null); setErr(""); if (u) { setNom(u.name); setSigle(u.sigle || ""); } };
  const valider = async () => {
    const u = !main && ref ? Ref.university(ref) : null;
    if (!nom.trim()) return setErr(main ? "Écrivez le nom de l’université." : "Choisissez une université dans la liste.");
    if (pris.some((f) => f.appellations.some((a) => norm(a.nom) === norm(nom)))) return setErr("Cette université a déjà une fiche.");
    const r = await api().send("POST", "/universites/", { nom, sigle, annuaire: u ? u.id : "", ville: u ? u.city || "" : "", province: u ? u.province || "" : "", relier: depart.nom || "",
      adresse: u && u.address ? [u.address.avenue, u.address.numero, u.address.commune].filter(Boolean).join(", ") : "" });
    if (!r.ok) return setErr(Object.values((r.data && r.data.champs) || {})[0] || r.err);
    toast("Fiche créée"); onClose(r.data);
  };
  return (
    <Modal className="un-modal" label="Ajouter une université" onClose={() => onClose(null)}>
      <h3>Ajouter une université</h3>
      <div className="auth-form">
        {depart.nom && <p className="muted"><span>Nom écrit dans les comptes :</span> <b>{depart.nom}</b></p>}
        {trouvee ? <p className="un-choix"><b>{nom}</b><button type="button" className="lnk" onClick={() => { setTrouvee(false); prendre(null); }}>Choisir une autre</button></p> : !main ? <><IncrementalSelect label="Université" placeholder="Nom ou sigle" items={choix} value={ref} onChange={prendre} />
          <button type="button" className="lnk" onClick={() => { setMain(true); setRef(null); }}>Elle n’est pas dans la liste</button></>
          : <><Field label="Nom officiel" id="unNom"><input className="input" id="unNom" maxLength={160} value={nom} onChange={(e) => { setNom(e.target.value); setErr(""); }} /></Field>
            <button type="button" className="lnk" onClick={() => { setMain(false); setNom(""); setSigle(""); }}>Choisir dans la liste</button></>}
        <Field label="Sigle" id="unSigle"><input className="input" id="unSigle" maxLength={20} value={sigle} onChange={(e) => setSigle(e.target.value)} /></Field>
        <ErrBox msg={err} />
        <div className="actions"><Button variant="quiet" onClick={() => onClose(null)}>Annuler</Button><Button onClick={valider} busyLabel="Création…">Créer la fiche</Button></div>
      </div>
    </Modal>
  );
}

function Relier({ nom, fiches, onClose }) {
  const [vers, setVers] = useState(null), [err, setErr] = useState("");
  const valider = async () => {
    if (!vers) return setErr("Choisissez une fiche.");
    const r = await api().send("POST", `/universites/${vers}/appellations/`, { nom });
    if (!r.ok) return setErr(r.err);
    toast("Nom relié à la fiche"); onClose(true);
  };
  return (
    <Modal className="un-modal" label="Relier un nom" onClose={() => onClose(false)}>
      <h3>Relier un nom</h3>
      <div className="auth-form">
        <p className="muted"><span>Les comptes qui écrivent ce nom compteront dans la fiche choisie. Leur profil ne change pas.</span> <b>{nom}</b></p>
        <IncrementalSelect label="Fiche de l’université" placeholder="Nom ou sigle" value={vers} onChange={(v) => { setVers(v); setErr(""); }} items={fiches.map((f) => ({ value: f.id, label: f.nom, hint: f.sigle, keys: f.sigle }))} />
        <ErrBox msg={err} />
        <div className="actions"><Button variant="quiet" onClick={() => onClose(false)}>Annuler</Button><Button onClick={valider}>Relier</Button></div>
      </div>
    </Modal>
  );
}

/** Position sur la carte : celle de l'appareil, ou collée depuis une carte (« -4.4194, 15.3100 »). */
export function Position({ lat, lon, onChange, error }) {
  const [txt, setTxt] = useState(null), [busy, setBusy] = useState(false);
  const vu = txt ?? (lat === null || lat === undefined || lat === "" ? "" : `${lat}, ${lon}`);
  const lire = (v) => { setTxt(v); const m = v.trim().match(/^(-?\d+(?:\.\d+)?)[\s,;]+(-?\d+(?:\.\d+)?)$/); onChange(!v.trim() ? [null, null] : m ? [Number(m[1]), Number(m[2])] : ["?", "?"]); };
  const ici = () => {
    if (!navigator.geolocation) return toast("Cet appareil ne donne pas sa position.", "err");
    setBusy(true);
    navigator.geolocation.getCurrentPosition((p) => { setBusy(false); setTxt(null); onChange([Number(p.coords.latitude.toFixed(6)), Number(p.coords.longitude.toFixed(6))]); },
      () => { setBusy(false); toast("Position refusée ou introuvable. Autorisez la localisation, ou collez les coordonnées.", "err"); }, { enableHighAccuracy: true, timeout: 15000 });
  };
  return (
    <Field label="Position sur la carte" id="un-position" optional error={error} hint="Sur place, utilisez votre position. Sinon, collez la latitude et la longitude.">
      <span className="un-pos"><input className="input" id="un-position" dir="ltr" inputMode="text" placeholder="-4.4194, 15.3100" value={vu} onChange={(e) => lire(e.target.value)} />
        <Button variant="ghost" icon="scan" disabled={busy} onClick={ici}>{busy ? "Recherche…" : "Ma position"}</Button></span>
      {typeof lat === "number" && <a className="lnk" target="_blank" rel="noreferrer" href={`https://www.openstreetmap.org/?mlat=${lat}&mlon=${lon}#map=17/${lat}/${lon}`}>Vérifier sur la carte</a>}
    </Field>
  );
}

const SAISIE = ["nom", "sigle", "code", "slogan", "accueil", "couleur_principale", "couleur_secondaire", "couleur_accent", "adresse", "ville", "province", "telephone", "email", "site_web", "latitude", "longitude"];
const garder = (f) => Object.fromEntries(SAISIE.map((k) => [k, f[k] ?? ""]));

/** limite : le coordonnateur tient l'apparence et les coordonnées ; nom, sigle, code, noms reliés et statut restent à STEP-Up. */
export function Fiche({ depart, retour, limite, base = `/universites/${depart.id}/`, lire = (d) => d }) {
  const [f, setF] = useState(depart), [v, setV] = useState(() => garder(depart)), [e, setE] = useState({}), [ajout, setAjout] = useState(""), [enCours, setEnCours] = useState("");
  const change = SAISIE.filter((k) => v[k] !== (f[k] ?? ""));
  useEffect(() => { // fermer la page avec des modifications : le navigateur prévient
    if (!change.length) return undefined;
    const h = (x) => { x.preventDefault(); x.returnValue = ""; };
    addEventListener("beforeunload", h); return () => removeEventListener("beforeunload", h);
  }, [change.length]);
  const mettre = (k, x) => { setV((o) => ({ ...o, [k]: x })); setE((o) => ({ ...o, [k]: undefined })); };
  const recu = (r, ok) => { if (!r.ok) { toast(r.err, "err"); return false; } setF(lire(r.data)); relireApparence(); if (ok) toast(ok); return true; };
  const enregistrer = async () => {
    const r = await api().send("PATCH", base, Object.fromEntries(change.map((k) => [k, v[k]])));
    if (!r.ok) { const c = (r.data && r.data.champs) || {}; setE(c); toast(r.err, "err"); const k = Object.keys(c)[0]; if (k) document.getElementById("un-" + k)?.focus(); return; }
    setF(lire(r.data)); setV(garder(lire(r.data))); setE({}); relireApparence(); toast("Fiche enregistrée");
  };
  const sortir = async () => { if (!change.length || (await confirmBox("Quitter sans enregistrer ?", "Vos dernières modifications seront perdues.", "Quitter", true))) retour(); };
  const statut = async (s) => {
    const [b, t, x] = ACTIONS[s];
    if (!(await confirmBox(t, x, b, s !== "active" && s !== "preparation"))) return;
    recu(await api().send("POST", `/universites/${f.id}/statut/`, { statut: s }), "Statut changé");
  };
  const basculer = async (m) => {
    if (m.ouvert && !(await confirmBox("Fermer ce module ?", "Il quitte le menu des étudiants et des comptes de cette université. Rien n’est effacé, vous pourrez le rouvrir.", "Fermer le module", true))) return;
    setEnCours(m.cle);
    recu(await api().send("POST", `/universites/${f.id}/modules/`, { module: m.cle, ouvert: !m.ouvert }), m.ouvert ? "Module fermé" : "Module ouvert");
    setEnCours("");
  };
  const supprimer = async () => {
    if (!(await confirmBox("Supprimer cette fiche ?", "Le logo et les informations saisies sont effacés. Les comptes ne changent pas.", "Supprimer", true))) return;
    const r = await api().send("DELETE", `/universites/${f.id}/`);
    if (!r.ok) return toast(r.err, "err");
    toast("Fiche supprimée"); retour();
  };
  const proposer = (L) => { const k = Object.keys(DEFAUT); setV((o) => ({ ...o, ...Object.fromEntries(L.map((c, i) => [k[i], c])) })); };
  const champ = (k, label, o = {}) => (
    <Field label={label} id={"un-" + k} error={e[k]} hint={o.hint}>{o.lignes
      ? <textarea className="input" id={"un-" + k} rows={o.lignes} maxLength={o.maxi} value={v[k]} onChange={(x) => mettre(k, x.target.value)} />
      : <input className="input" id={"un-" + k} type={o.type || "text"} maxLength={o.maxi} value={v[k]} onChange={(x) => mettre(k, x.target.value)} />}</Field>);
  const apercu = { ...f, ...v };
  return (
    <div className={limite ? "un-limite" : "view"}>
      {!limite && <><div><Button variant="quiet" size="sm" icon="back" onClick={sortir}>Toutes les universités</Button></div>
      <div className="ph"><div><h1>{f.nom}</h1><p className="un-etat"><span className={`tag ${TON[f.statut]}`}>{f.statut_label}</span> <span><b>{f.etudiants}</b> <span>{f.etudiants > 1 ? "étudiants" : "étudiant"}</span></span> <span><b>{f.comptes}</b> <span>{f.comptes > 1 ? "comptes de l’université" : "compte de l’université"}</span></span></p></div></div></>}
      <div className="un-deux">
        <div className="un-form">
          <section className="card sect"><div className="card-h"><h2>Logo et couleurs</h2></div>
            <Images f={f} base={base} recu={recu} proposer={proposer} />
            <div className="un-coul">{[["couleur_principale", "Principale"], ["couleur_secondaire", "Secondaire"], ["couleur_accent", "Accent"]].map(([k, l]) => (
              <Field key={k} label={l} id={"un-" + k} error={e[k]}><span className="un-pal"><input type="color" aria-label={l} value={/^#[0-9a-f]{6}$/i.test(v[k]) ? v[k].toLowerCase() : DEFAUT[k].toLowerCase()} onChange={(x) => mettre(k, x.target.value.toUpperCase())} />
                <input className="input" dir="ltr" id={"un-" + k} maxLength={7} placeholder={DEFAUT[k]} value={v[k]} onChange={(x) => mettre(k, x.target.value.toUpperCase())} /></span></Field>))}</div>
          </section>
          <section className="card sect"><div className="card-h"><h2>Identité</h2></div>
            {!limite && champ("nom", "Nom officiel", { maxi: 160 })}
            {!limite && <div className="un-g2">{champ("sigle", "Sigle", { maxi: 20 })}{champ("code", "Code", { maxi: 30, hint: "Servira à l’adresse propre de l’université." })}</div>}
            {champ("slogan", "Slogan", { maxi: 160 })}
            {champ("accueil", "Message d’accueil", { maxi: 400, lignes: 3 })}
          </section>
          <section className="card sect"><div className="card-h"><h2>Coordonnées</h2></div>
            {champ("adresse", "Adresse", { maxi: 200 })}
            <div className="un-g2">{champ("ville", "Ville", { maxi: 80 })}{champ("province", "Province", { maxi: 80 })}{champ("telephone", "Téléphone", { maxi: 32, type: "tel" })}{champ("email", "E-mail", { maxi: 254, type: "email" })}</div>
            {champ("site_web", "Site web", { maxi: 200 })}
            <Position lat={v.latitude} lon={v.longitude} error={e.latitude} onChange={([a, b]) => { setV((o) => ({ ...o, latitude: a ?? "", longitude: b ?? "" })); setE((o) => ({ ...o, latitude: undefined })); }} />
          </section>
          <section className="card sect"><div className="card-h"><h2>Modules</h2></div>
            <p className="muted">{limite ? "Les modules ouverts à vos étudiants. Pour en changer, écrivez à STEP-Up." : "Un module fermé quitte le menu des étudiants et des comptes de cette université. Rien n’est effacé."}</p>
            {!limite && f.statut !== "active" && <p className="muted">Ces choix s’appliquent quand la fiche est active.</p>}
            {limite ? <ul className="un-noms">{f.modules.map((m) => <li key={m.cle}><span>{m.nom}</span><span className={`tag ${m.ouvert ? "tn-ok" : "tn-info"}`}>{m.ouvert ? "Ouvert" : "Fermé"}</span></li>)}</ul>
              : <div className="un-mods">{f.modules.map((m) => <label className="switch" key={m.cle}><div><b>{m.nom}</b><small>{MODULES[m.cle]}</small></div><input type="checkbox" className="tg" checked={m.ouvert} disabled={enCours === m.cle} onChange={() => basculer(m)} /></label>)}</div>}
            <p className="muted"><span>Toujours ouverts :</span> <span>e-Valve, Actualités, Offres, Cohorte, Mon CV, Activités et paiements, Messages.</span></p>
          </section>
          {!limite && <><section className="card sect"><div className="card-h"><h2>Noms reliés</h2></div>
            <p className="muted">Un étudiant qui écrit l’un de ces noms dans son profil compte dans cette université. Les accents et les majuscules ne jouent pas.</p>
            <ul className="un-noms">{f.appellations.map((a) => <li key={a.id}><span>{a.nom}</span>{a.officiel ? <small>Nom officiel</small> : <button type="button" className="icon-btn" aria-label={`Détacher ${a.nom}`} onClick={async () => { if (await confirmBox("Détacher ce nom ?", "Les comptes qui l’écrivent ne compteront plus dans cette université.", "Détacher", true)) recu(await api().send("DELETE", `/universites/${f.id}/appellations/${a.id}/`), "Nom détaché"); }}><Icon name="x" /></button>}</li>)}</ul>
            <form className="un-ajout" onSubmit={async (x) => { x.preventDefault(); if (ajout.trim() && recu(await api().send("POST", `/universites/${f.id}/appellations/`, { nom: ajout }), "Nom relié à la fiche")) setAjout(""); }}>
              <input className="input" maxLength={160} placeholder="Autre nom ou sigle" aria-label="Autre nom ou sigle" value={ajout} onChange={(x) => setAjout(x.target.value)} /><Button type="submit" variant="ghost">Ajouter</Button></form>
          </section>
          <section className="card sect"><div className="card-h"><h2>Statut</h2></div>
            {f.suites.includes("active") && f.manque.length > 0 && <p className="muted"><span>Avant d’activer, il manque :</span> {f.manque.map((m, i) => <React.Fragment key={m}>{i > 0 && ", "}<span>{m}</span></React.Fragment>)}.</p>}
            <div className="actions un-act">{["active", "preparation", "suspendue", "archivee"].filter((s) => f.suites.includes(s)).map((s) => <Button key={s} variant={s === "active" ? "primary" : "ghost"} disabled={s === "active" && f.manque.length > 0} onClick={() => statut(s)}>{ACTIONS[s][0]}</Button>)}
              {f.statut === "preparation" && <Button variant="quiet" icon="trash" onClick={supprimer}>Supprimer la fiche</Button>}</div>
          </section></>}
        </div>
        <aside className="un-vue"><h2>Ce que verra l’étudiant</h2><Apercu f={apercu} /></aside>
      </div>
      {change.length > 0 && <div className="un-barre" role="status"><span>Modifications non enregistrées</span><Button variant="quiet" onClick={() => { setV(garder(f)); setE({}); }}>Annuler</Button><Button onClick={enregistrer} busyLabel="Enregistrement…">Enregistrer</Button></div>}
    </div>
  );
}

export function Images({ f, base, recu, proposer, seulLogo }) {
  const refs = { logo: useRef(null), banniere: useRef(null) }, [busy, setBusy] = useState("");
  const envoyer = async (quoi, fichier) => {
    if (!fichier) return; setBusy(quoi);
    try {
      const img = await ouvrir(fichier), [c] = dessiner(img, quoi === "logo" ? 512 : 1600);
      const b = await new Promise((ok) => c.toBlob(ok, quoi === "logo" ? "image/png" : "image/jpeg", 0.86)), form = new FormData();
      form.append("fichier", b, quoi);
      const r = await api().upload(`${base}${quoi}/`, form);
      if (recu(r, quoi === "logo" ? "Logo enregistré" : "Bannière enregistrée") && proposer && quoi === "logo" && !f.couleur_principale) proposer(couleursDe(img));
    } catch { toast("Cette image ne s’ouvre pas : choisissez une image JPEG, PNG ou WebP.", "err"); }
    setBusy(""); refs[quoi].current.value = "";
  };
  const reprendre = async () => {
    const r = await api().blob(f.logo), L = r.ok ? couleursDe(await ouvrir(r.blob)) : [];
    if (!L.length) return toast("Ce logo n’a pas de couleur nette : choisissez-les vous-même.", "err");
    proposer(L);
  };
  const ligne = (quoi, titre, aide) => (
    <div className="un-img"><span className={`un-vig ${quoi}`}>{f[quoi] ? <ApiImg path={f[quoi]} alt={titre} /> : <Icon name="image" />}</span>
      <div><b>{titre}</b><small>{aide}</small><span className="actions"><Button size="sm" variant="ghost" disabled={!!busy} onClick={() => refs[quoi].current.click()}>{busy === quoi ? "Envoi…" : f[quoi] ? "Changer" : "Ajouter"}</Button>
        {f[quoi] && !(quoi === "logo" && f.statut === "active") && <Button size="sm" variant="quiet" onClick={async () => recu(await api().send("POST", `${base}${quoi}/`, { retirer: true }), "Image retirée")}>Retirer</Button>}
        {proposer && quoi === "logo" && f.logo && <Button size="sm" variant="quiet" onClick={reprendre}>Prendre ses couleurs</Button>}</span></div>
      <input ref={refs[quoi]} type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(x) => envoyer(quoi, x.target.files[0])} /></div>);
  return <>{ligne("logo", "Logo", "PNG à fond transparent de préférence.")}{!seulLogo && ligne("banniere", "Bannière", "Une photo large du campus ou du bâtiment.")}</>;
}

/** Écran d'accueil de l'étudiant aux couleurs de l'université (maquette : rien n'est cliquable). */
function Apercu({ f }) {
  return (
    <div className="un-tel" style={teintes(f)}>
      <div className="un-ban">{f.banniere && <ApiImg path={f.banniere} />}</div>
      <div className="un-tete"><Embleme f={f} src={f.logo} className="gd" /><b>{f.sigle || f.nom}</b><span>{f.slogan || f.nom}</span></div>
      {f.accueil && <p className="un-acc">{f.accueil}</p>}
      <ul className="un-menus">{[["board", "e-Valve"], ["users", "Auditoire"], ["key", "Stage", "stage"], ["ticket", "Rendez-vous", "rendezvous"]].filter((m) => !(f.modules || []).some((x) => x.cle === m[2] && !x.ouvert)).map(([i, l]) => <li key={l}><Icon name={i} /><span>{l}</span></li>)}</ul>
      <div className="un-carte"><span><small>Carte de membre</small><b>Nom de l’étudiant</b></span><Embleme f={f} src={f.logo} className="pt" /></div>
      <p className="un-pied">{[f.adresse, f.ville].filter(Boolean).join(", ")}<small>Propulsé par STEP-Up</small></p>
    </div>
  );
}
