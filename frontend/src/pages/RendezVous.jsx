/* Rendez-vous des étudiants avec la coordination de leur établissement ou de STEP-Up (API backend/rendezvous, docs/rendez-vous.md).
   Étudiant : choisir la personne, le jour et l'heure, puis recevoir un jeton (numéro et QR code) après l'accord.
   Établissement et Coordination : demandes, accueil à la porte, direction et horaires. CP : copie des demandes de sa promotion. */
import React, { useEffect, useRef, useState } from "react";
import { Link } from "react-router-dom";
import { Button, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { UniversityAutocomplete } from "../components/combo.jsx";
import { LOC, fmt, isoDate } from "../lib/format.js";
import { lecteurQR } from "../lib/qr.js";
import { drawQr } from "./Campagnes.jsx";
import { PhotoPick, Portrait } from "../components/Portrait.jsx";

const api = () => window.SUApi;
const D = (j, o = { weekday: "long", day: "numeric", month: "long", year: "numeric" }) => new Date(j + "T12:00").toLocaleDateString(LOC(), o);
const H = (h) => `${Number(h.slice(0, 2))} h ${h.slice(3)}`;
const p3 = (n) => String(n).padStart(3, "0");
const ETAT = { attente: ["tn-warn", "En attente de l’accord"], valide: ["tn-ok", "Accordé"], refuse: ["tn-err", "Pas accordé"], annule: ["tn-neutral", "Annulé"], expire: ["tn-neutral", "Sans réponse à temps"], venu: ["tn-ok", "Reçu"], manque: ["tn-err", "Manqué"] };
const Etat = ({ e }) => <span className={`tag ${ETAT[e][0]}`}>{ETAT[e][1]}</span>;
const errOf = (r) => r.err || (r.data && r.data.detail) || "Serveur injoignable.";
function useGet(path, deps = []) {
  const [st, setSt] = useState({});
  const load = async () => { const r = await api().get(path); setSt(r.ok ? { d: r.data } : { err: errOf(r) }); };
  useEffect(() => { load(); }, [path, ...deps]); // eslint-disable-line react-hooks/exhaustive-deps
  return [st, load];
}

/* ── Choisir un jour, puis une heure ── */
function Creneau({ id, sauf, value, onChange }) {
  const [st] = useGet(`/rendez-vous/responsables/${id}/places/${sauf ? `?sauf=${sauf}` : ""}`), d = st.d;
  useEffect(() => { if (d && d.premier && !value) onChange(d.premier); }, [d]); // eslint-disable-line react-hooks/exhaustive-deps
  if (st.err) return <ErrBox msg={st.err} />;
  if (!d) return <p className="sec-empty">Recherche des places libres…</p>;
  if (!d.jours.length) return <p className="sec-empty">Aucune place libre pour le moment. Revenez plus tard : les horaires changent.</p>;
  const jour = value && d.jours.find((x) => x.jour === value.jour), am = [], pm = [];
  (jour ? jour.heures : []).forEach((h) => (h.heure < "12:30" ? am : pm).push(h));
  return (
    <div className="rv-cr">
      {d.complets.length > 0 && <div className="vl-scope"><Icon name="clock" /><span>{d.complets.map((m) => D(m + "-15", { month: "long", year: "numeric" })).join(", ")} : <span>c’est complet. Voici les premières places libres.</span></span></div>}
      {d.mois.map((m) => <div key={m}><b className="rv-mois">{D(m + "-15", { month: "long", year: "numeric" })}</b>
        <div className="rv-jours">{d.jours.filter((x) => x.jour.startsWith(m)).map((x) => (
          <button type="button" key={x.jour} disabled={!x.libres} aria-pressed={!!jour && jour.jour === x.jour} aria-label={D(x.jour)} onClick={() => onChange({ jour: x.jour, heure: (x.heures.find((h) => value && h.heure === value.heure) || x.heures[0]).heure })}>
            <small>{D(x.jour, { weekday: "short" })}</small><b>{Number(x.jour.slice(8))}</b><i style={{ "--l": Math.min(1, x.libres / 12) }} /><em>{x.libres ? `${x.libres} pl.` : "complet"}</em></button>))}</div></div>)}
      {jour && <div className="rv-heures"><b>{D(jour.jour)}</b>
        {[["Matin", am], ["Après-midi", pm]].map(([t, l]) => l.length > 0 && <div key={t}><small>{t}</small><div className="chips-f">{l.map((h) => <button type="button" key={h.heure} aria-pressed={value.heure === h.heure} onClick={() => onChange({ jour: jour.jour, heure: h.heure })}>{H(h.heure)}</button>)}</div></div>)}</div>}
    </div>
  );
}

/* ── Étudiant ── */
function Etudiant() {
  const [st, load] = useGet("/rendez-vous/"), d = st.d;
  const [qui, setQui] = useState(null), [quand, setQuand] = useState(null), [motif, setMotif] = useState(""), [err, setErr] = useState("");
  if (st.err) return <ErrBox msg={st.err} />;
  if (!d) return <div className="nw-empty">Chargement…</div>;
  const cours = d.mes.find((v) => v.etat === "attente" || v.etat === "valide"), passes = d.mes.filter((v) => v !== cours);
  const send = async () => {
    setErr(""); const r = await api().send("POST", "/rendez-vous/", { responsable: qui.id, motif, ...quand });
    if (!r.ok) return setErr(r.err);
    toast("Demande envoyée"); setQui(null); setQuand(null); setMotif(""); load();
  };
  return (
    <>
      {cours && <EnCours v={cours} onChange={load} />}
      {!cours && (d.responsables.length ? <section className="card rv-form">
        <div className="rv-e"><span>1</span><h2>Qui voulez-vous rencontrer ?</h2></div>
        <div className="rv-qui">{d.responsables.map((r) => <button type="button" key={r.id} aria-pressed={!!qui && qui.id === r.id} onClick={() => { setQui(r); setQuand(null); }}>
          <Portrait src={r.photo} name={r.nom} size={64} /><span><b data-i18n-skip="">{r.nom}</b><small>{r.fonction}</small><small className="muted" data-i18n-skip="">{r.bureau}</small></span></button>)}</div>
        {qui && <><div className="rv-e"><span>2</span><h2>Quel jour et à quelle heure ?</h2></div><Creneau key={qui.id} id={qui.id} value={quand} onChange={setQuand} />
          <div className="rv-e"><span>3</span><h2>Pour quelle raison ?</h2></div>
          <div className="field"><label htmlFor="rvM">Motif du rendez-vous</label><textarea id="rvM" className="input" rows={3} maxLength={500} value={motif} onChange={(e) => setMotif(e.target.value)} placeholder="Ex. Retrait de mon relevé de notes de L1." /><small className="muted">{motif.length}/500</small></div>
          {d.copie && <div className="vl-scope"><Icon name="users" /><span><span>Votre CP reçoit une copie de cette demande, avec le motif :</span> <b data-i18n-skip="">{d.copie}</b></span></div>}
          <ErrBox msg={err} />
          <div className="rv-fin"><div>{quand && <><small>Votre demande</small><b>{D(quand.jour)} · {H(quand.heure)}</b></>}</div><Button icon="send" disabled={!quand || motif.trim().length < 5} onClick={send} busyLabel="Envoi…">Demander ce rendez-vous</Button></div></>}
      </section> : <div className="nw-empty">Votre coordination n’a pas encore ouvert ses rendez-vous. Dès qu’elle publie ses horaires, vous pourrez choisir un jour ici.</div>)}
      {passes.length > 0 && <section className="rv-passes"><h2>Mes demandes précédentes</h2><ul className="aud-members">{passes.map((v) => (
        <li key={v.id}><div><b data-i18n-skip="">{v.nom}</b><small>{D(v.jour)} · {H(v.heure)}</small>{v.raison && <small><span>Raison :</span> <span data-i18n-skip="">{v.raison}</span></small>}</div><span className="sp" /><Etat e={v.etat} /></li>))}</ul></section>}
    </>
  );
}
function EnCours({ v, onChange }) {
  const annuler = async () => { if (!(await confirmBox("Annuler ce rendez-vous ?", "La place sera donnée à un autre étudiant.", "Annuler le rendez-vous", true))) return; const r = await api().send("POST", `/rendez-vous/${v.id}/annuler/`, {}); if (!r.ok) return toast(r.err, "err"); toast("Rendez-vous annulé"); onChange(); };
  const ok = v.etat === "valide";
  return (
    <section className={`rv-now${ok ? " ok" : ""}`}>
      <div className="rv-now-t"><Etat e={v.etat} /><h2>{D(v.jour)}</h2><p className="rv-h">{H(v.heure)}</p>
        <p><b data-i18n-skip="">{v.nom}</b> · {v.fonction}<br /><span data-i18n-skip="">{v.lieu || v.bureau}</span></p><p className="muted" data-i18n-skip="">« {v.motif} »</p>
        <ol className="rv-suivi"><li className="on">Demande envoyée</li><li className={ok ? "on" : ""}>Accord de la coordination</li><li className={ok ? "on" : ""}>Jeton reçu</li></ol>
        {!ok && <p className="muted">Votre place est gardée. Vous recevez votre jeton ici dès que la coordination accepte.</p>}
        <Button variant="quiet" size="sm" onClick={annuler}>Annuler le rendez-vous</Button></div>
      {ok && <Jeton id={v.id} />}
    </section>
  );
}

/* ── Jeton : la même image s'affiche, se télécharge et s'imprime ── */
async function dessiner(c, j) {
  const L = 1080, HT = 1560, g = c.getContext("2d"), pol = getComputedStyle(document.body).fontFamily; c.width = L; c.height = HT;
  if (document.fonts) await document.fonts.ready;
  const qr = document.createElement("canvas"); qr.width = qr.height = 520; await drawQr(qr, j.code);
  const mot = (t, y, s, col = "#061b31", w = 300) => { let k = s; do { g.font = `${w} ${k}px ${pol}`; k -= 2; } while (g.measureText(t).width > L - 120 && k > 18); g.fillStyle = col; g.textAlign = "center"; g.fillText(t, L / 2, y); };
  g.fillStyle = "#fff"; g.fillRect(0, 0, L, HT); g.fillStyle = "#533afd"; g.fillRect(0, 0, L, 250);
  mot("STEP-UP · JETON DE RENDEZ-VOUS", 100, 32, "#d6d9fc", 400); mot(j.bureau, 180, 50, "#fff");
  mot("VOTRE NUMÉRO", 330, 28, "#64748d", 400); mot(p3(j.numero), 540, 220, "#533afd");
  g.drawImage(qr, (L - 520) / 2, 580);
  g.strokeStyle = "#d6d9fc"; g.lineWidth = 3; g.setLineDash([14, 12]); g.beginPath(); g.moveTo(60, 1130); g.lineTo(L - 60, 1130); g.stroke(); g.setLineDash([]);
  mot(j.etudiant.nom, 1200, 46); mot(j.etudiant.matricule || "", 1245, 28, "#64748d", 400);
  mot(new Date(j.jour + "T12:00").toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long", year: "numeric" }), 1325, 48); mot(H(j.heure), 1395, 60, "#533afd", 400);
  mot(`${j.nom} · ${j.fonction}`, 1450, 32, "#50617a"); if (j.lieu) mot(j.lieu, 1500, 30, "#50617a");
}
function Jeton({ id }) {
  const [st] = useGet(`/rendez-vous/${id}/jeton/`), cv = useRef(null), [err, setErr] = useState(""), j = st.d;
  useEffect(() => { if (j) dessiner(cv.current, j).catch(() => setErr("Le QR code ne se dessine pas hors ligne. Votre numéro et votre matricule suffisent à l’accueil.")); }, [j]);
  const dl = (nom, blob) => { const a = document.createElement("a"), u = URL.createObjectURL(blob); a.href = u; a.download = nom; a.click(); setTimeout(() => URL.revokeObjectURL(u), 5000); };
  const ics = () => {
    const t = new Date(`${j.jour}T${j.heure}`), z = (d) => d.toISOString().replace(/[-:]|\.\d+/g, ""), s = (x) => String(x || "").replace(/([\\,;])/g, "\\$1").replace(/\n/g, " ");
    dl("rendez-vous.ics", new Blob([["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//STEP-Up//FR", "BEGIN:VEVENT", `UID:rdv-${id}@step-up`, `DTSTAMP:${z(new Date())}`, `DTSTART:${z(t)}`, `DTEND:${z(new Date(+t + j.duree * 6e4))}`, `SUMMARY:${s(`Rendez-vous · ${j.fonction}`)}`, `LOCATION:${s(j.lieu || j.bureau)}`, `DESCRIPTION:Numéro ${p3(j.numero)}`, "BEGIN:VALARM", "TRIGGER:-PT2H", "ACTION:DISPLAY", "DESCRIPTION:Rendez-vous", "END:VALARM", "END:VEVENT", "END:VCALENDAR"].join("\r\n")], { type: "text/calendar" }));
  };
  if (st.err) return <ErrBox msg={st.err} />;
  return <div className="rv-jeton"><canvas ref={cv} role="img" aria-label={j ? `Jeton numéro ${p3(j.numero)}` : "Jeton"} /><ErrBox msg={err} />
    <div className="aud-row"><Button size="sm" icon="dl" disabled={!j} onClick={() => cv.current.toBlob((b) => dl(`jeton-${p3(j.numero)}.png`, b))}>Télécharger le jeton</Button><Button size="sm" variant="ghost" icon="clock" disabled={!j} onClick={ics}>Ajouter à mon agenda</Button></div>
    {j && <small className="muted">Présentez ce jeton à l’accueil. Retard accepté : {j.tolerance} min.</small>}</div>;
}

/* ── Bureau : demandes ── */
function Demandes({ d, load }) {
  const [f, setF] = useState("attente"), [q, setQ] = useState(""), [act, setAct] = useState(null), today = isoDate(new Date());
  const F = { attente: ["À traiter", (v) => v.etat === "attente"], jour: ["Aujourd’hui", (v) => v.jour === today && ["valide", "venu", "manque"].includes(v.etat)], venir: ["À venir", (v) => v.etat === "valide" && v.jour > today], tout: ["Tout", () => true] };
  const s = q.trim().toLowerCase(), l = d.demandes.filter((v) => F[f][1](v) && (!s || `${v.etudiant.nom} ${v.etudiant.matricule} ${v.nom} ${v.motif}`.toLowerCase().includes(s)));
  if (f !== "tout") l.sort((a, b) => (a.jour + a.heure).localeCompare(b.jour + b.heure));
  const jours = [...new Set(l.map((v) => v.jour))], dec = async (v, body) => api().send("POST", `/rendez-vous/${v.id}/decision/`, body);
  const accorder = async (v) => { const r = await dec(v, { accepter: true }); toast(r.ok ? `Accordé · numéro ${p3(r.data.numero)}` : r.err, r.ok ? "" : "err"); load(); };
  const tout = async () => {
    if (!(await confirmBox(`Accorder ces ${l.length} rendez-vous ?`, "Chaque étudiant reçoit son jeton, à l’heure qu’il a demandée.", "Tout accorder"))) return;
    let n = 0, e = ""; for (const v of l) { const r = await dec(v, { accepter: true }); if (r.ok) n++; else e = `${v.etudiant.nom} : ${r.err}`; }
    toast(e || `${n} rendez-vous accordés`, e ? "err" : ""); load();
  };
  return (
    <>
      <div className="cq-barre"><div className="ev-seg" role="group" aria-label="Filtrer">{Object.entries(F).map(([k, [t, g]]) => <button type="button" key={k} className={f === k ? "on" : ""} aria-pressed={f === k} onClick={() => setF(k)}>{t}<em>{d.demandes.filter(g).length}</em></button>)}</div><span className="sp" />
        {f === "attente" && l.length > 1 && <Button size="sm" variant="ghost" icon="check" onClick={tout} busyLabel="Envoi…">Tout accorder</Button>}
        <label className="nw-search"><Icon name="search" /><input className="input" type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Nom, matricule ou motif" aria-label="Nom, matricule ou motif" /></label></div>
      {!l.length ? <div className="nw-empty">{f === "attente" ? "Aucune demande à traiter." : "Aucun rendez-vous ici."}</div> : jours.map((j) => (
        <div key={j} className="cq-g"><h3><span>{D(j)}</span><em>{l.filter((v) => v.jour === j).length}</em></h3>
          {l.filter((v) => v.jour === j).map((v) => (
            <article key={v.id} className="rv-d"><div className="rv-d-h"><b>{H(v.heure)}</b><small>{v.numero && v.etat !== "refuse" ? `n° ${p3(v.numero)}` : `${v.duree} min`}</small></div>
              <div className="rv-d-b"><b data-i18n-skip="">{v.etudiant.nom}</b> <span className="mono muted">{v.etudiant.matricule}</span><p data-i18n-skip="">{v.motif}</p>
                <small className="muted"><span data-i18n-skip="">{v.etudiant.promotion}</span>{v.etudiant.telephone && <> · <a className="lnk" dir="ltr" href={`tel:${v.etudiant.telephone.replace(/\s/g, "")}`}>{v.etudiant.telephone}</a></>}</small>
                {d.responsables.length > 1 && <small className="muted"><Icon name="user" /> <span data-i18n-skip="">{v.nom} · {v.fonction}</span></small>}{v.raison && <small className="muted"><span>Raison :</span> <span data-i18n-skip="">{v.raison}</span></small>}</div>
              <div className="rv-d-a">{v.etat === "attente" ? <><Button size="sm" icon="check" onClick={() => accorder(v)} busyLabel="Envoi…">Accorder</Button><Button size="sm" variant="ghost" onClick={() => setAct({ v, t: "heure" })}>Autre heure</Button><Button size="sm" variant="quiet" onClick={() => setAct({ v, t: "non" })}>Refuser</Button></>
                : <><Etat e={v.etat} />{v.etat === "valide" && <><Button size="sm" variant="quiet" onClick={() => setAct({ v, t: "heure" })}>Déplacer</Button><Button size="sm" variant="quiet" onClick={() => setAct({ v, t: "non" })}>Annuler</Button></>}</>}</div></article>))}</div>))}
      {act && <Decision {...act} dec={dec} onClose={(b) => { setAct(null); if (b) load(); }} />}
    </>
  );
}
function Decision({ v, t, dec, onClose }) {
  const [raison, setRaison] = useState(""), [quand, setQuand] = useState(null), [err, setErr] = useState("");
  const go = async () => { setErr(""); const r = await dec(v, t === "non" ? { accepter: false, raison } : { accepter: true, ...quand }); if (!r.ok) return setErr(r.err); toast(t === "non" ? "L’étudiant est prévenu" : `Accordé · numéro ${p3(r.data.numero)}`); onClose(true); };
  const titre = t === "non" ? (v.etat === "valide" ? "Annuler ce rendez-vous" : "Ne pas accorder ce rendez-vous") : "Choisir une autre heure";
  return (
    <Drawer title={titre} onClose={() => onClose()} foot={<><Button variant="quiet" onClick={() => onClose()}>Retour</Button><Button variant={t === "non" ? "danger" : "primary"} disabled={t === "non" ? raison.trim().length < 3 : !quand} onClick={go} busyLabel="Envoi…">{t === "non" ? "Prévenir l’étudiant" : "Accorder à cette heure"}</Button></>}>
      <p><b data-i18n-skip="">{v.etudiant.nom}</b><br /><span className="muted">{D(v.jour)} · {H(v.heure)}</span></p>
      {t === "non" ? <div className="field"><label htmlFor="rvR">Raison envoyée à l’étudiant</label><textarea id="rvR" className="input" rows={4} maxLength={300} value={raison} onChange={(e) => setRaison(e.target.value)} placeholder="Ex. Le président est en mission ce jour-là." /></div>
        : <Creneau id={v.responsable} sauf={v.id} value={quand} onChange={setQuand} />}
      <ErrBox msg={err} />
    </Drawer>
  );
}

/* ── Bureau : accueil à la porte ── */
function Accueil({ onEntree }) {
  const [res, setRes] = useState(null), [code, setCode] = useState(""), [cam, setCam] = useState(false), [err, setErr] = useState("");
  const video = useRef(null), stream = useRef(null), last = useRef({ c: "", t: 0 });
  const stop = () => { if (stream.current) stream.current.getTracks().forEach((t) => t.stop()); stream.current = null; setCam(false); };
  useEffect(() => stop, []);
  const voir = async (c) => {
    if (!c || (c === last.current.c && Date.now() - last.current.t < 4000)) return;
    last.current = { c, t: Date.now() };
    const r = await api().send("POST", "/rendez-vous/controle/", { code: c }); setRes(r.ok ? r.data : { refus: r.err });
  };
  const start = async () => {
    setErr("");
    try { stream.current = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" }, audio: false }); } catch { return setErr("Caméra indisponible ou refusée : autorisez-la dans le navigateur, ou saisissez le numéro."); }
    setCam(true); const v = video.current; v.srcObject = stream.current; await v.play().catch(() => {});
    let lire; try { lire = await lecteurQR(v); } catch { stop(); return setErr("Lecture de QR code indisponible sur cet appareil : saisissez le numéro."); }
    const loop = async () => { if (!stream.current) return; try { const t = await lire(); if (t) await voir(t); } catch { /* image suivante */ } setTimeout(loop, 250); }; loop();
  };
  const entrer = async () => { const r = await api().send("POST", "/rendez-vous/controle/", { entrer: res.id }); setRes(r.ok ? { ...res, fait: true } : { ...res, refus: r.err }); if (r.ok) onEntree(); };
  return (
    <section className="card rv-acc">
      <div><p className="muted">Scannez le jeton de l’étudiant, ou tapez son numéro du jour ou son matricule.</p>
        <div className={`scan-view${cam ? " on" : ""}`}><video ref={video} playsInline muted aria-label="Caméra" /><span className="scan-frame" aria-hidden="true" /></div>
        <div className="aud-row">{cam ? <Button variant="quiet" onClick={stop}>Arrêter la caméra</Button> : <Button icon="scan" onClick={start}>Scanner un jeton</Button>}</div><ErrBox msg={err} />
        <form className="pay-code" onSubmit={(e) => { e.preventDefault(); last.current = { c: "", t: 0 }; voir(code.trim()); setCode(""); }}><input className="input mono" value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} placeholder="001 ou ETU-…" aria-label="Numéro ou matricule" /><Button type="submit" variant="ghost">Vérifier</Button></form></div>
      <div aria-live="assertive">{!res ? <div className="nw-empty">Le résultat s’affiche ici.</div> : <div className={`scan-res ${res.fait || !res.refus ? (res.remarque && !res.fait ? "tn-warn" : "tn-ok") : "tn-err"}`}>
        <b>{res.fait ? "Entrée enregistrée" : res.refus ? "Ne pas laisser entrer" : "Rendez-vous valable"}</b>
        {res.etudiant && <><span className="rv-n">{p3(res.numero || 0)}</span><span className="scan-who" data-i18n-skip="">{res.etudiant.nom} · {res.etudiant.matricule}</span><span>{H(res.heure)} · <span data-i18n-skip="">{res.nom}</span></span><span data-i18n-skip="">{res.motif}</span></>}
        {!res.fait && <span>{res.refus || res.remarque}</span>}{res.id && !res.refus && !res.fait && <Button icon="check" onClick={entrer}>Laisser entrer</Button>}</div>}</div>
    </section>
  );
}

/* ── Bureau : direction et horaires ── */
const JOURS = [["L", "lundi"], ["M", "mardi"], ["M", "mercredi"], ["J", "jeudi"], ["V", "vendredi"], ["S", "samedi"], ["D", "dimanche"]];
const MODELES = [["Président", 1], ["Vice-président", 2], ["Coordonnateur", 1], ["Coordonnateur adjoint", 2], ["Secrétariat", 3]];
function Responsables({ d, load }) {
  const [ed, setEd] = useState(null), L = d.responsables;
  const neuf = ([fonction, rang] = ["", 1]) => setEd({ nom: "", fonction, rang, affiche: rang < 3, recoit: false, jours: [1, 2, 3, 4, 5], debut: "09:00", fin: "15:00", pause_debut: "12:00", pause_fin: "13:00", duree: 30, par_creneau: 1, tolerance: 15, lieu: "", fermetures: [] });
  return (
    <>
      <div className="vl-scope"><Icon name="image" /><span>Les personnes marquées « visible » apparaissent avec leur photo en tête de l’e-Valve. Celles qui reçoivent ouvrent leurs places aux étudiants.</span></div>
      <div className="rv-resp">{L.map((r) => (
        <article key={r.id} className="card"><Portrait src={r.photo} name={r.nom} size={92} /><b data-i18n-skip="">{r.nom}</b><small>{r.fonction}</small>{d.coordination && <small className="muted" data-i18n-skip="">{r.bureau}</small>}
          <div>{r.affiche && <span className="tag tn-info">Affiché</span>} <span className={`tag ${r.recoit ? "tn-ok" : "tn-neutral"}`}>{r.recoit ? "Reçoit" : "Ne reçoit pas"}</span></div>
          {r.recoit && <p className="muted">{r.debut} – {r.fin} · {r.duree} min · {r.premier ? <><span>Première place :</span> {D(r.premier.jour, { day: "numeric", month: "short" })}</> : <span>Complet</span>}</p>}
          <Button size="sm" variant="ghost" icon="pen" onClick={() => setEd(r)}>Modifier</Button></article>))}
        <button type="button" className="card rv-plus" onClick={() => neuf()}><Icon name="plus" /><b>Ajouter une personne</b></button></div>
      {!L.length && <div className="chips-f" role="group" aria-label="Fonction">{MODELES.map((m) => <button type="button" key={m[0]} onClick={() => neuf(m)}><Icon name="plus" />{m[0]}</button>)}</div>}
      {ed && <Reglages r0={ed} coordination={d.coordination} onClose={() => setEd(null)} load={load} />}
    </>
  );
}
function Reglages({ r0, coordination, onClose, load }) {
  const [r, setR] = useState(r0), [err, setErr] = useState(""), [ferm, setFerm] = useState(""), uni = useRef(null);
  const set = (k) => (e) => setR({ ...r, [k]: e.target.type === "checkbox" ? e.target.checked : e.target.value });
  const save = async () => {
    setErr(""); const b = { ...r };
    if (coordination && !r.id) { const x = uni.current && uni.current.get(); b.university = x ? (x.other ? x.other.name : (window.SU.Ref.university(x.university_id) || {}).name || "") : ""; }
    const x = await api().send("POST", r.id ? `/rendez-vous/responsables/${r.id}/` : "/rendez-vous/responsables/", b);
    if (!x.ok) return setErr(x.err);
    load();
    if (!r.id) { setR(x.data); return toast("Enregistré. Ajoutez maintenant sa photo."); }
    toast(x.data.hors ? `Enregistré. ${x.data.hors} rendez-vous déjà pris tombent hors des nouveaux horaires : déplacez-les.` : "Enregistré", x.data.hors ? "err" : ""); onClose();
  };
  const del = async () => { if (!(await confirmBox("Retirer cette personne ?", "Sa fiche et sa photo sont supprimées.", "Retirer", true))) return; const x = await api().send("DELETE", `/rendez-vous/responsables/${r.id}/`); if (!x.ok && x.status !== 204) return setErr(x.err); load(); onClose(); };
  const u = `/rendez-vous/responsables/${r.id}/photo/`, T = (k, l, p = {}) => <div className="field"><label htmlFor={`rs-${k}`}>{l}</label><input id={`rs-${k}`} className="input" value={r[k]} onChange={set(k)} {...p} /></div>;
  return (
    <Drawer title={r.id ? "Modifier la fiche" : "Ajouter une personne"} className="wide" onClose={onClose} foot={<>{r.id && <Button variant="quiet" onClick={del}>Retirer</Button>}<span className="sp" /><Button variant="quiet" onClick={onClose}>Fermer</Button><Button icon="check" onClick={save} busyLabel="Envoi…">Enregistrer</Button></>}>
      {r.id && <PhotoPick src={r.photo} name={r.nom} send={(b) => { const f = new FormData(); f.append("photo", b, "photo.jpg"); return api().upload(u, f); }} remove={() => api().send("DELETE", u)} onDone={(x) => { setR((y) => ({ ...y, photo: (x && x.photo) || "" })); load(); }} />}
      {T("nom", "Nom complet", { maxLength: 80, placeholder: "Ex. Prof. Jeanne Mbuyi" })}
      {T("fonction", "Fonction", { maxLength: 80, list: "rs-f" })}<datalist id="rs-f">{MODELES.map((m) => <option key={m[0]} value={m[0]} />)}</datalist>
      <div className="field"><label htmlFor="rs-rang">Place dans l’équipe</label><select id="rs-rang" className="input" value={r.rang} onChange={(e) => setR({ ...r, rang: Number(e.target.value) })}><option value={1}>Président ou coordonnateur</option><option value={2}>Vice-président ou adjoint</option><option value={3}>Équipe</option></select></div>
      {coordination && !r.id && <div><UniversityAutocomplete ref={uni} value={null} /><small className="muted">Laissez vide pour la Coordination STEP-Up.</small></div>}
      <label className="switch"><div><b>Visible dans l’e-Valve</b><small>Photo, nom et fonction en tête de page.</small></div><input type="checkbox" className="tg" checked={r.affiche} onChange={set("affiche")} aria-label="Visible dans l’e-Valve" /></label>
      <label className="switch"><div><b>Reçoit les étudiants sur rendez-vous</b><small>Les étudiants choisissent parmi ses heures libres.</small></div><input type="checkbox" className="tg" checked={r.recoit} onChange={set("recoit")} aria-label="Reçoit les étudiants sur rendez-vous" /></label>
      {r.recoit && <>
        <fieldset className="cq-duree"><legend>Jours de réception</legend><div className="rv-sem">{JOURS.map(([l, t], i) => <button type="button" key={t} title={t} aria-label={t} aria-pressed={r.jours.includes(i + 1)} onClick={() => setR({ ...r, jours: r.jours.includes(i + 1) ? r.jours.filter((x) => x !== i + 1) : [...r.jours, i + 1] })}>{l}</button>)}</div></fieldset>
        <div className="g2">{T("debut", "De", { type: "time" })}{T("fin", "À", { type: "time" })}{T("pause_debut", "Pause : de", { type: "time" })}{T("pause_fin", "Pause : à", { type: "time" })}</div>
        <div className="g2">{T("duree", "Durée d’un rendez-vous (minutes)", { type: "number", min: 5, max: 480 })}{T("par_creneau", "Étudiants reçus en même temps", { type: "number", min: 1, max: 100 })}{T("tolerance", "Retard accepté (minutes)", { type: "number", min: 0, max: 240 })}{T("lieu", "Lieu", { maxLength: 200, placeholder: "Ex. Bâtiment A, bureau 12" })}</div>
        <fieldset className="cq-duree"><legend>Jours fermés</legend><div className="aud-row"><input className="input" type="date" value={ferm} min={isoDate(new Date())} onChange={(e) => setFerm(e.target.value)} aria-label="Jour fermé" /><Button variant="ghost" size="sm" disabled={!ferm} onClick={() => { setR({ ...r, fermetures: [...new Set([...r.fermetures, ferm])].sort() }); setFerm(""); }}>Ajouter</Button></div>
          <div className="chips-f">{r.fermetures.filter((x) => x >= isoDate(new Date())).map((x) => <button type="button" key={x} title="Rouvrir ce jour" onClick={() => setR({ ...r, fermetures: r.fermetures.filter((y) => y !== x) })}>{D(x, { day: "numeric", month: "short" })}<Icon name="x" /></button>)}</div></fieldset></>}
      <ErrBox msg={err} />
    </Drawer>
  );
}

function Bureau() {
  const [st, load] = useGet("/rendez-vous/gestion/"), [t, setT] = useState(""), d = st.d;
  useEffect(() => { const i = setInterval(() => !document.hidden && load(), 60000); return () => clearInterval(i); }, []); // eslint-disable-line react-hooks/exhaustive-deps
  if (st.err) return <ErrBox msg={st.err} />;
  if (!d) return <div className="nw-empty">Chargement…</div>;
  const n = d.demandes.filter((v) => v.etat === "attente").length, tab = t || (d.responsables.length ? "demandes" : "direction");
  return (
    <><div className="jtabs" role="tablist">{[["demandes", "Demandes", "inbox", n], ["accueil", "Accueil", "scan"], ["direction", "Direction et horaires", "users", d.responsables.length]].map(([k, l, i, c]) => <button type="button" key={k} role="tab" aria-selected={tab === k} onClick={() => setT(k)}><Icon name={i} />{l}{c > 0 && <em className={k === "demandes" ? "hot" : ""}>{c}</em>}</button>)}</div>
      {tab === "demandes" ? <Demandes d={d} load={load} /> : tab === "accueil" ? <Accueil onEntree={load} /> : <Responsables d={d} load={load} />}</>
  );
}

export function RendezVousPage() {
  const me = window.SU.current(); if (!me) return null;
  const etu = me.role === "etudiant";
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">{etu ? "Espace étudiant" : me.role === "universite" ? "Établissement" : "Coordination"}</span><h1>{etu ? "Prendre rendez-vous" : "Rendez-vous des étudiants"}</h1>
        <p>{etu ? "Rencontrez la coordination de votre établissement. Après son accord, vous recevez un jeton avec votre numéro." : "Accordez les demandes, accueillez les étudiants et réglez les heures de réception."}</p></div>
        {me.role !== "universite" && <div className="ph-a"><Link className="btn btn-ghost" to="/agenda"><Icon name="bag" />Rendez-vous avec les entreprises</Link></div>}</div>
      {etu ? <Etudiant /> : <Bureau />}
    </div>
  );
}

/** Chef de promotion et adjoint : copie des demandes de leur auditoire. */
export function CopiesCp({ onClose }) {
  const [st] = useGet("/rendez-vous/copie/"), l = st.d && st.d.results;
  return (
    <Drawer title="Rendez-vous des étudiants" className="wide" onClose={onClose}>
      <p className="muted">Copie des demandes de votre promotion à la coordination. Seule la coordination accorde ou refuse.</p>
      {st.err ? <ErrBox msg={st.err} /> : !l ? <p className="sec-empty">Chargement…</p> : !l.length ? <p className="sec-empty">Aucun étudiant n’a encore demandé de rendez-vous.</p>
        : l.map((v) => <article key={v.id} className="rv-d"><div className="rv-d-h"><b>{H(v.heure)}</b><small>{D(v.jour, { day: "numeric", month: "short" })}</small></div><div className="rv-d-b"><b data-i18n-skip="">{v.etudiant.nom}</b> <span className="mono muted">{v.etudiant.matricule}</span><p data-i18n-skip="">{v.motif}</p><small className="muted"><span data-i18n-skip="">{v.nom} · {v.fonction}</span> · <span>demande envoyée :</span> {fmt(v.created_at)}</small></div><div className="rv-d-a"><Etat e={v.etat} /></div></article>)}
    </Drawer>
  );
}

/** En tête de l'e-Valve : la direction de l'établissement, ou celle de STEP-Up. */
export function Direction({ lieu }) {
  const [st] = useGet("/rendez-vous/direction/"), d = st.d, me = window.SU.current() || {};
  if (!d) return null;
  const L = d[lieu], gere = d.gere && (lieu === "etablissement") === (me.role === "universite");
  if (!L.length && !gere) return null;
  return (
    <section className="dir" aria-label="Direction"><div className="dir-h"><h2>{lieu === "etablissement" ? "La direction de l’établissement" : "La Coordination STEP-Up"}</h2>{gere && <Link className="lnk" to="/rendez-vous">{L.length ? "Modifier" : "Ajouter les photos de la direction"}</Link>}</div>
      <div className="vis-l">{L.map((r) => <figure key={r.id} className={`pvis${r.rang === 1 ? " un" : ""}`}><Portrait src={r.photo} name={r.nom} size={r.rang === 1 ? 132 : 104} /><figcaption><small>{r.fonction}</small><b data-i18n-skip="">{r.nom}</b>{r.recoit && me.role === "etudiant" && <span className="vis-a"><Link className="btn btn-ghost btn-sm" to="/rendez-vous">Prendre rendez-vous</Link></span>}</figcaption></figure>)}</div></section>
  );
}
