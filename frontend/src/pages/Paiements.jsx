/* Paiements et activités payantes (backend/paiements, docs/paiements.md).
   · Étudiant : zone « Paiements » (saisir un code, carte membre = code Keyer, participations, reçus) ;
     écran de paiement ouvert par le lien, le QR code ou le code : récapitulatif → moyen → confirmation.
   · Coordination : activités payantes (lien, QR code, affiche), paiements, virements à confirmer, accueil.
   · Accueil : « Scanner les entrées » (caméra ou saisie), un code Keyer n'entre qu'une fois.
   Le paiement n'est jamais confirmé par le navigateur : c'est le serveur qui reçoit la confirmation. */
import React, { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { Button, Field, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { drawQr } from "./Campagnes.jsx";
import { day, fmt } from "../lib/format.js";
import { can } from "../lib/can.js";
import { NEXT_KEY } from "../routes.js";
import { ApiImg, DateBlock, Places, moneyText } from "../components/ActivityFeed.jsx";
import ShareButton from "../components/Share.jsx";

const api = () => window.SUApi;
/** Lecture serveur : une seconde tentative si la session API se rétablit encore (connexion qui vient d'avoir lieu). */
const getRetry = async (path) => { let r = await api().get(path); if (!r.ok && (r.status === 401 || r.network)) { await new Promise((ok) => setTimeout(ok, 900)); r = await api().get(path); } return r; };
const errOf = (r) => r.err || (r.data && r.data.detail) || "Serveur injoignable.";
export const payLink = (code) => `${location.origin}/p/${code}`;
export const money = (v, cur) => {
  const n = Number(v);
  return new Intl.NumberFormat("fr-FR", { style: "currency", currency: cur || "CDF", maximumFractionDigits: Number.isInteger(n) ? 0 : 2 }).format(n);
};
const when = (a) => [a.starts_at && fmt(a.starts_at), a.place].filter(Boolean).join(" · ");
const TONE = { pending: "tn-warn", confirmed: "tn-ok", failed: "tn-err", refunded: "tn-neutral", cancelled: "tn-neutral", open: "tn-ok", closed: "tn-warn" };
const normCode = (v) => { const s = String(v || "").toUpperCase().replace(/[^A-Z0-9]/g, ""); return s.startsWith("PAY") ? "PAY-" + s.slice(3, 8) : s ? "PAY-" + s.slice(0, 5) : ""; };

/** QR code d'un code Keyer (contenu : le code seul, aucune donnée personnelle). */
function Qr({ text, size = 220, label }) {
  const ref = useRef(null), [err, setErr] = useState(false);
  useEffect(() => { if (text) drawQr(ref.current, text).catch(() => setErr(true)); }, [text]);
  return (
    <div className="pay-qr">
      {err ? <p className="muted">QR code indisponible hors ligne : présentez le code ci-dessous.</p>
        : <canvas ref={ref} width={size} height={size} aria-label={label || `QR code ${text}`} />}
      <span className="mono">{text}</span>
    </div>
  );
}

/* ───────────── Étudiant : zone Paiements ───────────── */

export function PaymentsHome() {
  const nav = useNavigate(), [st, setSt] = useState({ loading: true }), [code, setCode] = useState(""), [open, setOpen] = useState(null);
  const load = async () => { const r = await getRetry("/paiements/mine/"); setSt(r.ok ? { d: r.data } : { err: errOf(r) }); };
  useEffect(() => { load(); }, []);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const { card, name, tickets, payments, test_mode } = st.d, valid = tickets.filter((t) => t.valid);
  const go = (e) => { e.preventDefault(); const c = normCode(code); if (c.length !== 9) return toast("Code de paiement : PAY- suivi de 5 caractères.", "err"); nav(`/payer/${c}`); };
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Mon espace</span><h1>Paiements</h1>
        <p>Payez une activité avec son code, retrouvez votre code Keyer d’entrée et vos reçus.</p></div></div>
      {test_mode && <div className="alert warn" style={{ marginBottom: 16 }}><Icon name="shield" /><span><b>Mode test</b> : aucun argent ne circule. La confirmation de l’opérateur est simulée.</span></div>}
      <div className="pay-grid">
        <section className="card sect">
          <div className="card-h"><h2>Payer une activité</h2></div>
          <p className="muted">Saisissez le code reçu de la Coordination, ou scannez le QR code de l’affiche avec l’appareil photo.</p>
          <form className="pay-code" onSubmit={go}>
            <input className="input mono" value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} placeholder="PAY-XXXXX" aria-label="Code de paiement" maxLength={12} autoCapitalize="characters" />
            <Button type="submit" icon="send">Continuer</Button>
          </form>
        </section>
        <section className="card sect pay-card">
          <div className="card-h"><h2>Mon code Keyer</h2></div>
          {card ? <>
            <div className="pay-member"><span className="eyebrow">Carte membre STEP-Up</span><b>{name}</b><span className="mono">{card}</span></div>
            <Qr text={card} size={200} label="QR code de ma carte membre" />
            <p className="muted" style={{ fontSize: 13 }}>Valable à l’entrée de toute activité payée{valid.length ? ` (${valid.length} en cours)` : ""}. Chaque participation a aussi son propre code, ci-dessous.</p>
          </> : <p className="muted">Votre carte de membre n’est pas encore réglée : demandez-la et réglez-la depuis votre <a className="lnk" href="#/tableau">tableau de bord</a>. En attendant, chaque activité payée vous donne un code Keyer d’entrée, ci-dessous.</p>}
        </section>
      </div>
      <section className="card sect"><div className="card-h"><h2>Mes participations</h2></div>
        {tickets.length === 0 ? <p className="sec-empty">Aucune participation payée pour le moment.</p> :
          <ul className="pay-list">{tickets.map((t) => (
            <li key={t.code} className={t.valid ? "" : "off"}>
              <div><b>{t.activity.title}</b><span className="t2">{when(t.activity) || "Date à préciser"}</span></div>
              <div className="pay-st">{!t.valid ? <span className="tag tn-neutral">Annulée</span> : t.scanned_at ? <span className="tag tn-info">Entré le {fmt(t.scanned_at)}</span> : <span className="tag tn-ok">Payée</span>}
                {t.valid && <Button size="sm" variant="quiet" onClick={() => setOpen(open === t.code ? null : t.code)}>{open === t.code ? "Masquer" : "Code d’entrée"}</Button>}</div>
              {open === t.code && <div className="pay-open"><Qr text={t.code} size={200} label={`Code d’entrée ${t.activity.title}`} /></div>}
            </li>))}</ul>}
      </section>
      <section className="card sect"><div className="card-h"><h2>Mes reçus</h2></div>
        {payments.length === 0 ? <p className="sec-empty">Aucun paiement.</p> :
          <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Activité</th><th>Montant</th><th>Moyen</th><th>État</th><th /></tr></thead><tbody>
            {payments.map((p) => <tr key={p.reference}>
              <td>{p.activity.title}<span className="t2 mono">{p.reference} · {fmt(p.created_at)}</span></td>
              <td className="mono">{money(p.amount, p.currency)}</td>
              <td>{p.method_label}<span className="t2">{p.operator_label}</span></td>
              <td><span className={`tag ${TONE[p.status] || ""}`}>{p.status_label}</span></td>
              <td>{p.status === "pending" ? <Link className="btn btn-quiet btn-sm" to={`/payer/${p.activity.code}`}>Suivre</Link>
                : p.status === "confirmed" ? <Button size="sm" variant="quiet" icon="dl" onClick={() => receipt(p, name)}>Reçu</Button> : null}</td>
            </tr>)}
          </tbody></table></div>}
      </section>
    </div>
  );
}

function receipt(p, name) {
  const w = window.open("", "_blank"); if (!w) return toast("Autorisez les fenêtres pour imprimer le reçu.", "err");
  const e = (s) => String(s ?? "").replace(/[&<>"]/g, (x) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[x]));
  const rows = [["Reçu n°", p.reference], ["Payé par", name], ["Activité", p.activity.title], ["Montant", money(p.amount, p.currency)],
    ["Moyen", [p.method_label, p.operator_label].filter(Boolean).join(" · ")], ["Confirmé le", fmt(p.confirmed_at)], p.provider === "test" ? ["Mode", "TEST : aucun argent réel"] : null].filter(Boolean);
  w.document.write(`<!doctype html><meta charset="utf-8"><title>Reçu ${e(p.reference)} · STEP-Up</title><style>body{font-family:system-ui,sans-serif;color:#061b31;margin:48px;font-weight:300}h1{font-weight:300}td{padding:8px 16px 8px 0;border-bottom:1px solid #e5edf5}td:first-child{color:#64748d}</style>
    <p style="color:#533afd;letter-spacing:.12em">STEP-UP · COORDINATION DES ÉTUDIANTS</p><h1>Reçu de paiement</h1><table>${rows.map(([k, v]) => `<tr><td>${e(k)}</td><td>${e(v)}</td></tr>`).join("")}</table><script>onload=()=>print()<\/script>`);
  w.document.close();
}

/** Galerie des photos de l'activité (agrandissement au clic, flèches du clavier). */
function Gallery({ a }) {
  const [open, setOpen] = useState(-1), n = a.photos.length;
  useEffect(() => {
    if (open < 0) return undefined;
    const k = (e) => { if (e.key === "Escape") setOpen(-1); if (e.key === "ArrowRight") setOpen((i) => (i + 1) % n); if (e.key === "ArrowLeft") setOpen((i) => (i - 1 + n) % n); };
    document.addEventListener("keydown", k); return () => document.removeEventListener("keydown", k);
  }, [open, n]);
  return (
    <section className="ev-gallery card sect">
      <div className="card-h"><h2>En images</h2><span className="muted">{n} photo{n > 1 ? "s" : ""}</span></div>
      <div className="ev-mosaic">{a.photos.map((p, i) => <button key={p.id} type="button" className={`ev-tile t${i % 7}`} onClick={() => setOpen(i)} aria-label={p.caption || `Photo ${i + 1}`}>
        <ApiImg path={`/paiements/media/${a.code}/photo/${p.id}/`} alt={p.caption || ""} />{p.caption && <span>{p.caption}</span>}</button>)}</div>
      {open >= 0 && <div className="ev-lightbox" role="dialog" aria-label="Photo" onClick={() => setOpen(-1)}>
        <ApiImg key={a.photos[open].id} path={`/paiements/media/${a.code}/photo/${a.photos[open].id}/`} alt={a.photos[open].caption || ""} onClick={(e) => e.stopPropagation()} />
        {a.photos[open].caption && <p>{a.photos[open].caption}</p>}
        {n > 1 && <><button type="button" className="ev-lb-nav p" aria-label="Précédente" onClick={(e) => { e.stopPropagation(); setOpen((open - 1 + n) % n); }}><Icon name="back" /></button>
          <button type="button" className="ev-lb-nav n" aria-label="Suivante" onClick={(e) => { e.stopPropagation(); setOpen((open + 1) % n); }}><Icon name="back" /></button></>}
        <span className="ev-lb-count">{open + 1} / {n}</span>
      </div>}
    </section>
  );
}

/* ───────────── Étudiant : écran de paiement (/payer/:code) ───────────── */

export function PayFlow() {
  const { code } = useParams(), nav = useNavigate();
  const [a, setA] = useState(null), [err, setErr] = useState(""), [step, setStep] = useState("recap");
  const [f, setF] = useState({ method: "mobile_money", operator: "", phone: (window.SU.current() || {}).tel || "" }), [pay, setPay] = useState(null), [busy, setBusy] = useState(false);
  useEffect(() => { try { sessionStorage.removeItem(NEXT_KEY); } catch { /* */ } }, []);
  const load = async () => {
    const r = await getRetry(`/paiements/a/${encodeURIComponent(code)}/`);
    if (!r.ok) return setErr(errOf(r));
    setA(r.data);
    const last = r.data.mine && r.data.mine.last_payment;
    if (r.data.mine && r.data.mine.ticket) setStep("done");
    else if (last && last.status === "pending") { const p = await api().get(`/paiements/p/${last.reference}/`); if (p.ok) { setPay(p.data); setStep("wait"); } }
  };
  useEffect(() => { load(); }, [code]); // eslint-disable-line
  // En attente : l'écran interroge le serveur jusqu'à la confirmation (prestataire ou Coordination).
  useEffect(() => {
    if (step !== "wait" || !pay) return undefined;
    const t = setInterval(async () => {
      const r = await api().get(`/paiements/p/${pay.reference}/`);
      if (r.ok && r.data.status !== "pending") { setPay(r.data); if (r.data.status === "confirmed") { await load(); setStep("done"); } else setStep("failed"); }
    }, 3000);
    return () => clearInterval(t);
  }, [step, pay && pay.reference]); // eslint-disable-line

  if (err) return <div className="view"><div className="pay-flow card sect"><h2>Paiement</h2><ErrBox msg={err} /><p><Link to="/paiements">Retour à mes paiements</Link></p></div></div>;
  if (!a) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  const full = a.remaining === 0, closed = a.state !== "open";
  const submit = async () => {
    setErr(""); setBusy(true);
    const r = await api().send("POST", `/paiements/a/${a.code}/pay/`, f);
    setBusy(false);
    if (!r.ok) return setErr(errOf(r));
    setPay(r.data); setStep("wait");
  };
  const simulate = async (outcome) => {
    const r = await api().send("POST", `/paiements/p/${pay.reference}/test/`, { outcome });
    if (!r.ok) return toast(errOf(r), "err");
    setPay(r.data);
    if (r.data.status === "confirmed") { await load(); setStep("done"); } else setStep("failed");
  };
  const ticket = a.mine && a.mine.ticket;
  const reserve = async () => {
    setErr("");
    const r = await api().send("POST", `/paiements/a/${a.code}/reserve/`, {});
    if (!r.ok) return setErr(errOf(r));
    toast("Place réservée : votre QR code est prêt"); await load(); setStep("done");
  };
  return (
    <div className="view">
      <div className="ev-hero">
        <div className="ev-hero-art">{a.poster ? <ApiImg path={`/paiements/media/${a.code}/affiche/`} alt={`Affiche · ${a.title}`} fallback={<span className="ev-gen big"><Icon name="ticket" /></span>} />
          : <span className="ev-gen big"><Icon name={a.kind === "carte" ? "id" : "ticket"} /></span>}{a.kind !== "carte" && <DateBlock iso={a.starts_at} />}</div>
        <div className="ev-hero-bd">
          <span className="eyebrow">{a.kind === "carte" ? "Carte de membre" : a.free ? "Activité gratuite" : "Activité"} · <span className="mono">{a.code}</span></span>
          <h1>{a.title}</h1>
          {when(a) && <p className="ev-when"><Icon name="clock" />{when(a)}</p>}
          {a.description && <p className="muted">{a.description}</p>}
          <div className="ev-hero-row"><span className={`ev-price big${a.free ? " free" : ""}`}>{moneyText(a)}</span>{a.kind !== "carte" && <Places a={a} />}
            {a.state !== "cancelled" && a.kind !== "carte" && <ShareButton kind="activite" target={a.code} title={a.title} text={[when(a), moneyText(a)].filter(Boolean).join(" · ")} count={a.shares || 0} size="md" />}</div>
        </div>
      </div>
      {a.photos && a.photos.length > 0 && <Gallery a={a} />}
      <div className="pay-flow card sect">
        {a.test_mode && !a.free && step !== "done" && <div className="alert warn"><Icon name="shield" /><span><b>Mode test</b> : aucun argent ne circule.</span></div>}

        {step === "recap" && (closed || full ? <ErrBox msg={closed ? `Inscriptions fermées : ${a.state_label.toLowerCase()}.` : "C’est complet : plus de place disponible."} />
          : a.free ? <><p className="muted" style={{ marginTop: 0 }}>Un clic suffit : votre place est réservée et vous recevez un QR code, scanné à l’entrée.</p><ErrBox msg={err} />
            <div className="pay-act"><Button icon="ticket" onClick={reserve} busyLabel="Réservation…">Réserver ma place</Button></div></>
          : <div className="pay-act"><Button icon="send" onClick={() => setStep("method")}>Payer {money(a.price, a.currency)}</Button></div>)}

        {step === "method" && <>
          <h3 className="pay-h">Moyen de paiement</h3>
          <div className="pay-methods" role="radiogroup" aria-label="Moyen de paiement">
            {Object.entries(a.methods).map(([k, l]) => <button key={k} type="button" role="radio" aria-checked={f.method === k} className={`pay-opt${f.method === k ? " on" : ""}`} onClick={() => setF({ ...f, method: k })}>
              <Icon name={k === "virement" ? "book" : "card"} /><b>{l}</b><span className="t2">{k === "virement" ? "Confirmé par la Coordination à réception" : "Confirmation sur votre téléphone"}</span></button>)}
          </div>
          {f.method === "mobile_money" && <>
            <h3 className="pay-h">Opérateur</h3>
            <div className="pay-ops">{Object.entries(a.operators).map(([k, l]) => <button key={k} type="button" className={`pay-chip${f.operator === k ? " on" : ""}`} aria-pressed={f.operator === k} onClick={() => setF({ ...f, operator: k })}>{l}</button>)}</div>
            <Field label="Numéro Mobile Money" id="payTel" hint="Le numéro qui recevra la demande de paiement"><input className="input mono" id="payTel" type="tel" inputMode="tel" value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} placeholder="+243 8XX XXX XXX" /></Field>
          </>}
          <ErrBox msg={err} />
          <div className="pay-act"><Button variant="quiet" onClick={() => setStep("recap")}>Retour</Button><Button onClick={submit} busyLabel="Envoi…" disabled={busy}>Confirmer le paiement</Button></div>
        </>}

        {step === "wait" && pay && <>
          {pay.method === "virement" ? <>
            <h3 className="pay-h">Effectuez le virement</h3>
            <table className="pay-bank"><tbody>{((pay.instructions && pay.instructions.lines) || []).map(([k, v]) => <tr key={k}><td>{k}</td><td className={k.startsWith("Motif") ? "mono" : ""}>{v}</td></tr>)}</tbody></table>
            <p className="muted">Indiquez bien le motif <span className="mono">{pay.reference}</span>. La Coordination confirme à réception : vous recevrez une notification et votre code Keyer.</p>
          </> : <div className="pay-wait"><span className="pay-spin" aria-hidden="true" /><div><b>En attente de confirmation</b><span className="t2">Validez la demande de {pay.operator_label || "votre opérateur"} sur le {pay.phone} (code secret Mobile Money). Cet écran se met à jour tout seul.</span></div></div>}
          {pay.test_mode !== false && a.test_mode && <div className="pay-sim">
            <span className="eyebrow">Simulation (mode test)</span>
            <p className="muted" style={{ margin: "4px 0 10px" }}>Choisissez la réponse de l’opérateur{pay.method === "virement" ? " (ou laissez la Coordination confirmer le virement)" : ""}.</p>
            <div className="pay-act" style={{ marginTop: 0 }}><Button size="sm" onClick={() => simulate("success")}>Paiement réussi</Button><Button size="sm" variant="quiet" onClick={() => simulate("fail")}>Paiement refusé</Button></div>
          </div>}
          <p className="muted" style={{ fontSize: 13 }}>Référence <span className="mono">{pay.reference}</span> · {money(pay.amount, pay.currency)}</p>
        </>}

        {step === "failed" && pay && <>
          <ErrBox msg={pay.note || "Le paiement n’a pas abouti."} />
          <div className="pay-act"><Button onClick={() => { setPay(null); setStep("method"); }}>Réessayer</Button></div>
        </>}

        {step === "done" && ticket && <div className="pay-done">
          <div className="pay-ok"><Icon name="check" /><div><b>{a.free ? "Place réservée" : "Paiement confirmé"}</b><span className="t2">Présentez ce QR code à l’entrée{ticket.card ? " : votre carte membre est aussi valable" : ""}. Vous recevrez un rappel la veille et 3 heures avant.</span></div></div>
          <Qr text={ticket.code} size={240} label={`Code d’entrée ${a.title}`} />
          {ticket.card && <p className="muted" style={{ textAlign: "center" }}>Carte membre : <span className="mono">{ticket.card}</span></p>}
          <div className="pay-act" style={{ justifyContent: "center" }}><Button variant="quiet" onClick={() => nav("/paiements")}>Mes paiements et reçus</Button></div>
        </div>}
      </div>
    </div>
  );
}

/* ───────────── Coordination : activités payantes ───────────── */

export function ActivitiesAdmin() {
  const [st, setSt] = useState({ loading: true }), [form, setForm] = useState(null), [share, setShare] = useState(null), [detail, setDetail] = useState(null), [media, setMedia] = useState(null);
  const load = async () => { const r = await getRetry("/paiements/admin/"); setSt(r.ok ? { d: r.data } : { err: errOf(r) }); };
  useEffect(() => { load(); }, []);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const { activities: list, test_mode, unlockable, auditoires } = st.d, edit = can("coord.pay.manage");
  const remind = async (a) => {
    if (!(await confirmBox("Envoyer un rappel maintenant ?", `« ${a.title} » : notification aux personnes visées qui ne sont pas encore inscrites${a.capacity ? ", avec les places restantes" : ""}.`, "Envoyer le rappel"))) return;
    const r = await api().send("POST", `/paiements/admin/${a.id}/rappel/`, {}); if (!r.ok) return toast(errOf(r), "err");
    toast(`Rappel envoyé à ${r.data.sent} personne(s)`); load();
  };
  const sum = (cur) => list.filter((a) => a.currency === cur).reduce((s, a) => s + Number(a.collected), 0);
  const toggle = async (a) => {
    const to = a.state === "open" ? "closed" : "open";
    const r = await api().send("PATCH", `/paiements/admin/${a.id}/`, { state: to }); if (!r.ok) return toast(errOf(r), "err");
    toast(to === "open" ? "Paiements rouverts" : "Paiements clôturés"); load();
  };
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination STEP-Up</span><h1>Activités et événements</h1>
        <p>Payantes ou gratuites. Chaque activité a un lien et un QR code ; elle s’affiche là où vous l’avez coché (Actualités, valves) et des rappels partent automatiquement. L’inscription donne un QR code, scanné une fois à l’entrée.</p></div>
        {edit && <div className="ph-act"><Button icon="plus" onClick={() => setForm({})}>Nouvelle activité</Button></div>}</div>
      {test_mode && <div className="alert warn" style={{ marginBottom: 16 }}><Icon name="shield" /><span><b>Mode test</b> : aucun argent ne circule. Pour l’argent réel, un compte marchand chez un agrégateur de paiement est nécessaire (docs/paiements.md).</span></div>}
      <div className="cards" style={{ marginBottom: 16 }}>
        <div className="card"><div className="ci"><Icon name="card" /></div><div className="n">{list.filter((a) => a.state === "open").length}</div><div className="l">Activités ouvertes</div></div>
        <div className="card"><div className="ci"><Icon name="check" /></div><div className="n">{list.reduce((s, a) => s + a.paid, 0)}</div><div className="l">Participations (payées ou réservées)</div></div>
        <div className="card"><div className="ci"><Icon name="dl" /></div><div className="n" style={{ fontSize: 22 }}>{money(sum("CDF"), "CDF")}</div><div className="l">Encaissé en CDF{sum("USD") ? ` · ${money(sum("USD"), "USD")}` : ""}</div></div>
      </div>
      <section className="card sect"><div className="card-h"><h2>Activités</h2></div>
        {list.length === 0 ? <p className="sec-empty">Aucune activité. Créez-en une, payante ou gratuite, pour obtenir son lien et son QR code.</p> :
          <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Activité</th><th>Prix</th><th>Payées</th><th>Entrées</th><th>État</th><th /></tr></thead><tbody>
            {list.map((a) => <tr key={a.id}>
              <td><b style={{ fontWeight: 400 }}>{a.title}</b><span className="t2"><span className="mono">{a.code}</span>{when(a) ? " · " + when(a) : ""}</span>
                <span className="ev-diff">{diffLabels(a, auditoires).map((l) => <em key={l}>{l}</em>)}{a.reminder_hours ? <em className="rm"><Icon name="bell" />toutes les {a.reminder_hours} h</em> : null}{a.photos.length ? <em><Icon name="image" />{a.photos.length}</em> : null}{a.shares ? <em title={a.shares_detail ? Object.entries(a.shares_detail.by_network || {}).filter(([, v]) => v).map(([k, v]) => `${k} ${v}`).join(" · ") : ""}><Icon name="send" />{a.shares} partage{a.shares > 1 ? "s" : ""}</em> : null}</span></td>
              <td className="mono">{a.free ? <span className="tag tn-ok">Gratuit</span> : money(a.price, a.currency)}</td>
              <td className="mono">{a.paid}{a.capacity ? ` / ${a.capacity}` : ""}{a.pending > 0 && <span className="t2">{a.pending} en attente</span>}</td>
              <td className="mono">{a.entered}</td>
              <td><span className={`tag ${TONE[a.state] || ""}`}>{a.state_label}</span></td>
              <td style={{ whiteSpace: "nowrap" }}>
                <Button size="sm" onClick={() => setShare(a)}>Lien et QR code</Button>{" "}
                <Button variant="quiet" size="sm" onClick={() => setDetail(a)}>{a.free ? "Inscrits" : "Paiements"}</Button>{" "}
                {edit && <><Button variant="quiet" size="sm" icon="image" onClick={() => setMedia(a)}>Affiche et photos</Button>{" "}
                  {a.state === "open" && <><Button variant="quiet" size="sm" icon="bell" onClick={() => remind(a)}>Rappel</Button>{" "}</>}
                  <Button variant="quiet" size="sm" onClick={() => setForm(a)}>Modifier</Button>{" "}
                  {a.state !== "cancelled" && <Button variant="quiet" size="sm" onClick={() => toggle(a)}>{a.state === "open" ? "Clôturer" : "Rouvrir"}</Button>}</>}
              </td></tr>)}
          </tbody></table></div>}
      </section>
      {form && <ActivityForm a={form} unlockable={unlockable} auditoires={auditoires} onClose={() => setForm(null)} onSaved={(a, isNew) => { setForm(null); load(); if (isNew) setMedia(a); }} />}
      {media && <MediaDrawer a={media} onClose={() => { setMedia(null); load(); }} />}
      {share && <ShareActivity a={share} onClose={() => setShare(null)} />}
      {detail && <ActivityDetail a={detail} onClose={() => { setDetail(null); load(); }} />}
    </div>
  );
}

const localDT = (iso) => { if (!iso) return ""; const d = new Date(iso); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };

/** Libellés courts des endroits de diffusion cochés. */
function diffLabels(a, auditoires = []) {
  const d = a.diffusion || {}, out = [];
  if (d.actualites) out.push("Actualités");
  if (d.publique) out.push("Valve publique");
  (d.universites || []).forEach((u) => out.push(u.length > 28 ? u.slice(0, 26) + "…" : u));
  (d.auditoires || []).forEach((id) => { const x = auditoires.find((y) => y.id === id); out.push(x ? x.name : "Auditoire"); });
  return out;
}

const RHYTHMS = [[0, "Aucun"], [24, "Toutes les 24 h"], [48, "Toutes les 48 h"], [72, "Toutes les 72 h"]];

const KINDS = { evenement: "Événement", formation: "Formation", atelier: "Atelier", seance: "Séance de travail", autre_aca: "Autre activité académique" };
const ACADEMIC = ["formation", "atelier", "seance", "autre_aca"];
function ActivityForm({ a, unlockable, auditoires = [], onClose, onSaved }) {
  const isNew = !a.id, locked = !isNew && (a.paid > 0 || a.pending > 0);
  const d0 = a.diffusion || {};
  const [f, setF] = useState({ title: a.title || "", description: a.description || "", starts_at: localDT(a.starts_at), place: a.place || "", free: isNew ? false : !!a.free,
    price: a.price && Number(a.price) ? String(Number(a.price)) : "", currency: a.currency || "CDF", capacity: a.capacity || "", unlock_tasks: a.unlock_tasks || [],
    kind: a.kind || "evenement", ends_at: localDT(a.ends_at), hours: a.hours != null ? String(a.hours).replace(".", ",") : "", modules: (a.modules || []).join("\n"),
    reminder_hours: a.reminder_hours ?? 48, diffusion: { actualites: !!d0.actualites, publique: !!d0.publique, universites: d0.universites || [], auditoires: d0.auditoires || [] } });
  const [err, setErr] = useState(""), [uq, setUq] = useState(""), [aq, setAq] = useState("");
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const dif = (k, v) => setF({ ...f, diffusion: { ...f.diffusion, [k]: v } });
  const label = (t) => (window.SU.Team ? window.SU.Team.label(t) : t);
  const unis = uq.trim().length >= 2 ? (window.SU.Ref.universities ? window.SU.Ref.universities() : []).filter((u) => (u.name + " " + (u.sigle || "")).toLowerCase().includes(uq.trim().toLowerCase()) && !f.diffusion.universites.includes(u.name)).slice(0, 6) : [];
  const auds = auditoires.filter((x) => !f.diffusion.auditoires.includes(x.id) && (!aq.trim() || (x.name + " " + x.university).toLowerCase().includes(aq.trim().toLowerCase()))).slice(0, 6);
  const none = !f.diffusion.actualites && !f.diffusion.publique && !f.diffusion.universites.length && !f.diffusion.auditoires.length;
  const save = async () => {
    setErr("");
    const body = { ...f, price: f.free ? "0" : f.price, starts_at: f.starts_at ? new Date(f.starts_at).toISOString() : null, capacity: f.capacity || null,
      ends_at: f.ends_at ? new Date(f.ends_at).toISOString() : null, modules: f.modules.split("\n").map((x) => x.trim()).filter(Boolean) };
    if (f.ends_at && f.starts_at && new Date(f.ends_at) <= new Date(f.starts_at)) return setErr("La fin doit être après le début.");
    delete body.free;
    if (locked) { delete body.price; delete body.currency; }
    if (!f.free && !(Number(String(f.price).replace(",", ".")) > 0) && !locked) return setErr("Indiquez le montant, ou choisissez « Gratuite ».");
    const r = isNew ? await api().send("POST", "/paiements/admin/", body) : await api().send("PATCH", `/paiements/admin/${a.id}/`, body);
    if (!r.ok) return setErr(errOf(r));
    toast(isNew ? (none ? "Activité créée" : "Activité créée et annoncée aux personnes visées") : "Activité enregistrée"); onSaved(r.data, isNew);
  };
  return (
    <Drawer title={isNew ? "Nouvelle activité" : "Modifier l’activité"} className="wide" onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save} busyLabel="Enregistrement…">{isNew ? "Créer et diffuser" : "Enregistrer"}</Button></>}>
      <div className="ev-kind" role="radiogroup" aria-label="Type d’activité">
        {[[false, "Payante", "Mobile Money ou virement, puis QR code d’entrée", "card"], [true, "Gratuite", "Réservation en un clic, même QR code d’entrée", "ticket"]].map(([v, l, h, ic]) =>
          <button key={l} type="button" role="radio" aria-checked={f.free === v} disabled={locked} className={`ev-kind-opt${f.free === v ? " on" : ""}`} onClick={() => setF({ ...f, free: v })}><Icon name={ic} /><b>{l}</b><span>{h}</span></button>)}
      </div>
      <Field label="Nature de l’activité" id="acNat" hint={ACADEMIC.includes(f.kind) ? "Activité académique : à sa clôture, chaque participant badgé se voit proposer de l’ajouter à son CV." : "Événement : non ajouté au CV."}>
        <select className="input" id="acNat" value={f.kind} onChange={set("kind")}>{Object.entries(KINDS).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></Field>
      <Field label="Titre" id="acTitle" hint="Ex. « Journée carrière · mars » ou « Frais d’inscription 2027 »"><input className="input" id="acTitle" value={f.title} onChange={set("title")} maxLength={140} autoFocus /></Field>
      <Field label="Description" id="acDesc" optional><textarea className="input" id="acDesc" rows={3} value={f.description} onChange={set("description")} maxLength={600} /></Field>
      <div className="g2">
        <Field label="Date et heure" id="acWhen" optional hint="Sert aux rappels de la veille et de 3 h avant"><input className="input" id="acWhen" type="datetime-local" value={f.starts_at} onChange={set("starts_at")} /></Field>
        <Field label="Lieu" id="acPlace" optional><input className="input" id="acPlace" value={f.place} onChange={set("place")} maxLength={160} /></Field>
      </div>
      {ACADEMIC.includes(f.kind) && <div className="ev-section" style={{ marginTop: 4 }}>
        <span className="eyebrow">Pour le CV des participants</span>
        <div className="g2">
          <Field label="Fin" id="acEnd" optional hint="Clôture automatique à cette heure (sinon début + durée)"><input className="input" id="acEnd" type="datetime-local" value={f.ends_at} onChange={set("ends_at")} /></Field>
          <Field label="Durée de la formation (heures)" id="acHours" optional><input className="input" id="acHours" inputMode="decimal" placeholder="Ex. 6" value={f.hours} onChange={set("hours")} style={{ maxWidth: 180 }} /></Field>
        </div>
        <Field label="Modules abordés" id="acMods" optional hint="Un module par ligne : ils figurent tels quels dans le CV."><textarea className="input" id="acMods" rows={3} placeholder={"Ex. Tableaux croisés dynamiques\nPower Query"} value={f.modules} onChange={set("modules")} /></Field>
      </div>}
      <div className="g2">
        {!f.free && <Field label="Montant" id="acPrice" hint={locked ? "Des paiements existent : montant figé." : undefined}><input className="input mono" id="acPrice" inputMode="decimal" value={f.price} onChange={set("price")} disabled={locked} /></Field>}
        {!f.free && <Field label="Monnaie" id="acCur"><select className="input" id="acCur" value={f.currency} onChange={set("currency")} disabled={locked}><option value="CDF">Francs congolais (CDF)</option><option value="USD">Dollars (USD)</option></select></Field>}
        <Field label="Nombre de places" id="acCap" optional hint="Vide : illimité. Les rappels annoncent les places restantes."><input className="input" id="acCap" type="number" min="1" value={f.capacity} onChange={set("capacity")} style={{ maxWidth: 180 }} /></Field>
      </div>

      <div className="ev-section">
        <span className="eyebrow">Où l’activité s’affiche</span>
        <p className="muted">Cochez les endroits : la fiche (affiche, date, places, bouton « Participer ») y apparaît, et les personnes visées sont prévenues.</p>
        <div className="ev-where">
          <label className={`ev-check${f.diffusion.actualites ? " on" : ""}`}><input type="checkbox" checked={f.diffusion.actualites} onChange={(e) => dif("actualites", e.target.checked)} /><Icon name="news" /><b>Actualités</b><span>Tous les étudiants</span></label>
          <label className={`ev-check${f.diffusion.publique ? " on" : ""}`}><input type="checkbox" checked={f.diffusion.publique} onChange={(e) => dif("publique", e.target.checked)} /><Icon name="globe" /><b>Valve publique</b><span>Tous les étudiants</span></label>
          <div className={`ev-check pick${f.diffusion.universites.length ? " on" : ""}`}><Icon name="board" /><b>Valve de l’université</b><span>Étudiants des établissements choisis</span>
            <div className="ev-chips">{f.diffusion.universites.map((u) => <button key={u} type="button" onClick={() => dif("universites", f.diffusion.universites.filter((x) => x !== u))} aria-label={`Retirer ${u}`}>{u}<Icon name="x" /></button>)}</div>
            <input className="input" value={uq} onChange={(e) => setUq(e.target.value)} placeholder="Rechercher un établissement…" aria-label="Ajouter un établissement" />
            {unis.length > 0 && <ul className="ev-sugg">{unis.map((u) => <li key={u.id}><button type="button" onClick={() => { dif("universites", [...f.diffusion.universites, u.name]); setUq(""); }}>{u.name}{u.sigle ? <small> · {u.sigle}</small> : null}</button></li>)}</ul>}</div>
          <div className={`ev-check pick${f.diffusion.auditoires.length ? " on" : ""}`}><Icon name="users" /><b>Valve d’auditoire</b><span>Membres des promotions choisies</span>
            <div className="ev-chips">{f.diffusion.auditoires.map((id) => { const x = auditoires.find((y) => y.id === id); return <button key={id} type="button" onClick={() => dif("auditoires", f.diffusion.auditoires.filter((z) => z !== id))}>{x ? x.name : "Auditoire"}<Icon name="x" /></button>; })}</div>
            {auditoires.length ? <><input className="input" value={aq} onChange={(e) => setAq(e.target.value)} placeholder="Rechercher un auditoire…" aria-label="Ajouter un auditoire" />
              {(aq.trim() ? auds : []).length > 0 && <ul className="ev-sugg">{auds.map((x) => <li key={x.id}><button type="button" onClick={() => { dif("auditoires", [...f.diffusion.auditoires, x.id]); setAq(""); }}>{x.name}<small> · {x.university}</small></button></li>)}</ul>}</>
              : <small className="muted">Aucun auditoire cette année.</small>}</div>
        </div>
      </div>

      <div className="ev-section">
        <span className="eyebrow">Rappels automatiques</span>
        <p className="muted">Aux personnes visées pas encore inscrites{f.capacity ? ", avec les places restantes (« Dernières places »)" : ""}. Les inscrits reçoivent aussi un rappel la veille et 3 h avant.</p>
        <div className="ev-seg" role="radiogroup" aria-label="Rythme des rappels">{RHYTHMS.map(([h, l]) => <button key={h} type="button" role="radio" aria-checked={Number(f.reminder_hours) === h} className={Number(f.reminder_hours) === h ? "on" : ""} onClick={() => setF({ ...f, reminder_hours: h })}>{l}</button>)}</div>
        {none && Number(f.reminder_hours) > 0 && <p className="hint">Cochez au moins un endroit de diffusion pour que les rappels partent.</p>}
      </div>

      {!f.free && unlockable.length > 0 && <Field label="Tâches rétablies au paiement" id="acUnlock" optional hint="Si l’administration a suspendu ces tâches à un étudiant (défaut de paiement), le paiement confirmé les rétablit.">
        <div className="pay-unlock">{unlockable.map((t) => <label key={t} className="ck"><input type="checkbox" checked={f.unlock_tasks.includes(t)}
          onChange={(e) => setF({ ...f, unlock_tasks: e.target.checked ? [...f.unlock_tasks, t] : f.unlock_tasks.filter((x) => x !== t) })} /> {label(t)}</label>)}</div>
      </Field>}
      <ErrBox msg={err} />
    </Drawer>
  );
}

/** Affiche et photos de l'activité : envoi (JPEG, PNG, WebP), légende, suppression. */
function MediaDrawer({ a: a0, onClose }) {
  const [a, setA] = useState(a0), [caption, setCaption] = useState(""), [busy, setBusy] = useState(false), [drag, setDrag] = useState(false);
  const upload = async (kind, files) => {
    if (!files || !files.length) return;
    const fd = new FormData();
    [...files].forEach((f) => fd.append(kind === "affiche" ? "file" : "files", f));
    if (kind === "photos" && caption.trim()) fd.append("caption", caption.trim());
    setBusy(true);
    const r = await api().upload(`/paiements/admin/${a.id}/${kind}/`, fd);
    setBusy(false);
    if (!r.ok) return toast(errOf(r), "err");
    setA(r.data); setCaption(""); toast(kind === "affiche" ? "Affiche enregistrée" : `${files.length} photo(s) ajoutée(s)`);
  };
  const remove = async (kind, pid) => {
    const r = await api().send("DELETE", `/paiements/admin/${a.id}/${kind}/${pid ? pid + "/" : ""}`);
    if (!r.ok) return toast(errOf(r), "err");
    setA(r.data);
  };
  return (
    <Drawer title={`Affiche et photos · ${a.title}`} className="wide" onClose={onClose} foot={<Button onClick={onClose}>Terminé</Button>}>
      <div className="ev-section" style={{ marginTop: 0 }}>
        <span className="eyebrow">Affiche</span>
        <div className="ev-poster-edit">
          <div className="ev-poster-prev">{a.poster ? <ApiImg key={a.poster + String(Date.now())} path={`/paiements/media/${a.code}/affiche/`} alt="Affiche" /> : <span className="ev-gen big"><Icon name="image" /></span>}</div>
          <div><p className="muted" style={{ marginTop: 0 }}>Visible en tête de la fiche, dans les Actualités et les valves cochées. Format portrait ou carré, 6 Mo au plus.</p>
            <label className="btn btn-ghost btn-sm"><Icon name="image" />{a.poster ? "Remplacer l’affiche" : "Choisir l’affiche"}<input type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(e) => upload("affiche", e.target.files)} /></label>
            {a.poster && <Button size="sm" variant="quiet" onClick={() => remove("affiche")}>Retirer</Button>}</div>
        </div>
      </div>
      <div className="ev-section">
        <span className="eyebrow">Photos de l’activité · {a.photos.length} / 40</span>
        <p className="muted">Avant (préparatifs, intervenants) ou après (souvenirs) : elles illustrent l’activité sur sa fiche.</p>
        <Field label="Légende des photos envoyées" id="phCap" optional><input className="input" id="phCap" value={caption} onChange={(e) => setCaption(e.target.value)} maxLength={160} placeholder="Ex. Ouverture de la journée carrière" /></Field>
        <label className={`ev-drop${drag ? " on" : ""}${busy ? " busy" : ""}`} onDragOver={(e) => { e.preventDefault(); setDrag(true); }} onDragLeave={() => setDrag(false)}
          onDrop={(e) => { e.preventDefault(); setDrag(false); upload("photos", e.dataTransfer.files); }}>
          <Icon name="image" /><b>{busy ? "Envoi…" : "Déposez vos photos ici"}</b><span>ou cliquez pour les choisir · JPEG, PNG, WebP</span>
          <input type="file" accept="image/jpeg,image/png,image/webp" multiple hidden onChange={(e) => upload("photos", e.target.files)} /></label>
        {a.photos.length > 0 && <div className="ev-thumbs">{a.photos.map((p) => <figure key={p.id}><ApiImg path={`/paiements/media/${a.code}/photo/${p.id}/`} alt={p.caption || ""} />
          {p.caption && <figcaption>{p.caption}</figcaption>}<button type="button" className="icon-btn" aria-label="Retirer la photo" onClick={() => remove("photos", p.id)}><Icon name="trash" /></button></figure>)}</div>}
      </div>
    </Drawer>
  );
}

function ShareActivity({ a, onClose }) {
  const cnv = useRef(null), [qrErr, setQrErr] = useState(""), link = payLink(a.code);
  useEffect(() => { drawQr(cnv.current, link).catch(() => setQrErr("QR code indisponible hors ligne : le lien et le code restent utilisables.")); }, [link]);
  const copy = () => navigator.clipboard.writeText(`${a.title} : ${link} (code ${a.code})`).then(() => toast("Lien copié"), () => toast("Copie impossible : sélectionnez le lien.", "err"));
  const poster = () => {
    const w = window.open("", "_blank"); if (!w) return toast("Autorisez les fenêtres pour imprimer l’affiche.", "err");
    const img = cnv.current.toDataURL("image/png"), e = (s) => String(s ?? "").replace(/[&<>"]/g, (x) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[x]));
    w.document.write(`<!doctype html><meta charset="utf-8"><title>${e(a.title)} · STEP-Up</title><style>body{font-family:system-ui,sans-serif;color:#061b31;text-align:center;margin:48px;font-weight:300}h1{font-weight:300;font-size:34px;margin:0 0 8px}p{font-size:18px;margin:6px 0}img{width:320px;height:320px;margin:24px auto;display:block}.c{font-family:monospace;font-size:24px;letter-spacing:.15em}.m{font-size:30px;color:#533afd}</style>
      <p style="color:#533afd;letter-spacing:.12em">STEP-UP · COORDINATION DES ÉTUDIANTS</p><h1>${e(a.title)}</h1><p>${e(when(a))}</p><p class="m">${e(money(a.price, a.currency))}</p>
      <img src="${img}" alt=""><p>Scannez pour payer (Mobile Money ou virement) et recevoir votre code Keyer d’entrée</p><p>${e(link)}</p><p>ou saisissez le code dans « Paiements » :</p><p class="c">${e(a.code)}</p><script>onload=()=>print()<\/script>`);
    w.document.close();
  };
  return (
    <Drawer title="Lien et QR code de paiement" onClose={onClose} foot={<Button variant="quiet" onClick={onClose}>Fermer</Button>}>
      <p style={{ marginTop: 0 }}><b style={{ fontWeight: 400 }}>{a.title}</b> · {money(a.price, a.currency)}</p>
      <div style={{ display: "flex", justifyContent: "center", margin: "8px 0 4px" }}><canvas ref={cnv} width="320" height="320" aria-label={`QR code de paiement ${a.title}`} style={{ maxWidth: "100%", border: "1px solid var(--frost)", borderRadius: 4 }} /></div>
      <ErrBox msg={qrErr} />
      <Field label="Lien de paiement" id="acLink"><input className="input mono" id="acLink" value={link} readOnly onFocus={(e) => e.target.select()} /></Field>
      <p>Code à saisir : <span className="mono" style={{ fontSize: 18 }}>{a.code}</span></p>
      <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
        <Button size="sm" icon="send" onClick={copy}>Copier le lien</Button>
        <Button size="sm" variant="quiet" icon="book" onClick={poster} disabled={!!qrErr}>Imprimer l’affiche</Button>
      </div>
    </Drawer>
  );
}

function ActivityDetail({ a, onClose }) {
  const [d, setD] = useState(null), [err, setErr] = useState(""), [email, setEmail] = useState(""), [filter, setFilter] = useState("all");
  const edit = can("coord.pay.manage");
  const load = async () => { const r = await api().get(`/paiements/admin/${a.id}/`); r.ok ? setD(r.data) : setErr(errOf(r)); };
  useEffect(() => { load(); }, [a.id]); // eslint-disable-line
  const act = async (p, action) => {
    let note = "";
    if (action === "confirm" && !(await confirmBox("Confirmer la réception du virement ?", `${p.user.name} · ${money(p.amount, p.currency)} · motif ${p.reference}. L’étudiant recevra son code Keyer.`, "Confirmer"))) return;
    if (action === "refund") {
      if (!(await confirmBox("Annuler cette participation ?", `${p.user.name} · son code Keyer ne sera plus valable. Le remboursement ou le report se règle avec l’étudiant.`, "Annuler la participation", true))) return;
      note = window.prompt("Message à l’étudiant (remboursement, report…)", "") || "";
    }
    const r = await api().send("POST", `/paiements/admin/payments/${p.id}/${action}/`, { note });
    if (!r.ok) return toast(errOf(r), "err");
    toast(action === "confirm" ? "Virement confirmé : code Keyer envoyé" : "Participation annulée"); setD(r.data);
  };
  const scanner = async (e, remove) => {
    if (e) e.preventDefault();
    const r = await api().send("POST", `/paiements/admin/${a.id}/scanners/`, { email: remove || email, remove: !!remove });
    if (!r.ok) return toast(errOf(r), "err");
    toast(remove ? "Accès retiré" : "Accès à l’accueil donné"); setEmail(""); load();
  };
  const closeTraining = async () => {
    if (!d.cv_closed_at && !(await confirmBox(`Clôturer « ${a.title} » ?`, `Chacun des ${d.entered} participant(s) badgé(s) recevra la question : « Ajouter cette ${(d.kind_label || "formation").toLowerCase()} à votre CV ? » Il lui suffira de répondre Oui ou Non.`, "Clôturer et proposer"))) return;
    const r = await api().send("POST", `/paiements/admin/${a.id}/cloturer-formation/`, {});
    if (!r.ok) return toast(errOf(r), "err");
    toast(r.data.proposed ? `Ajout au CV proposé à ${r.data.proposed} participant(s)` : "Aucun nouveau participant badgé"); load();
  };
  const rows = d ? d.payments.filter((p) => filter === "all" || p.status === filter) : [];
  return (
    <Drawer title={`Paiements · ${a.title}`} className="wide" onClose={onClose} foot={<Button variant="quiet" onClick={onClose}>Fermer</Button>}>
      <ErrBox msg={err} />
      {!d ? !err && <p className="muted">Chargement…</p> : <>
        <p className="muted" style={{ marginTop: 0 }}>{d.paid} payée(s){d.capacity ? ` sur ${d.capacity} places` : ""} · {d.pending} en attente · {d.entered} entrée(s) · encaissé {money(d.collected, d.currency)}</p>
        {d.academic && <div className={`alert ${d.cv_closed_at ? "ok" : "info"}`} style={{ marginBottom: 14, display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}><Icon name="id" />
          <span style={{ flex: "1 1 260px" }}>{d.cv_closed_at
            ? <><b style={{ fontWeight: 400 }}>{d.kind_label} clôturée ({fmt(d.cv_closed_at)}).</b> Ajout au CV proposé à {d.cv_proposed} participant(s) badgé(s) · {d.cv_accepted} l’ont ajouté.</>
            : <><b style={{ fontWeight: 400 }}>{d.kind_label} · CV des participants.</b> À la clôture, chacun des {d.entered} participant(s) badgé(s) se voit proposer de l’ajouter à son CV (intitulé, dates{d.hours ? ", durée" : ""}{d.modules.length ? ", modules" : ""}). Clôture automatique à la fin prévue.</>}</span>
          {edit && <Button size="sm" variant={d.cv_closed_at ? "quiet" : "primary"} onClick={closeTraining}>{d.cv_closed_at ? "Proposer aux nouveaux badgés" : "Clôturer et proposer l’ajout au CV"}</Button>}</div>}
        <div className="pay-ops" style={{ marginBottom: 10 }}>{[["all", "Tous"], ["pending", "En attente"], ["confirmed", "Confirmés"], ["failed", "Échoués"], ["refunded", "Annulés"]].map(([k, l]) =>
          <button key={k} type="button" className={`pay-chip${filter === k ? " on" : ""}`} aria-pressed={filter === k} onClick={() => setFilter(k)}>{l}</button>)}</div>
        {rows.length === 0 ? <p className="sec-empty">Aucun paiement.</p> :
          <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Étudiant</th><th>Moyen</th><th>État</th><th>Entrée</th><th /></tr></thead><tbody>
            {rows.map((p) => <tr key={p.id}>
              <td>{p.user.name}<span className="t2">{p.user.email}{p.user.university ? ` · ${p.user.university}` : ""}</span></td>
              <td>{p.method_label}<span className="t2 mono">{p.reference}{p.operator_label ? ` · ${p.operator_label}` : ""}</span></td>
              <td><span className={`tag ${TONE[p.status] || ""}`}>{p.status_label}</span><span className="t2">{fmt(p.confirmed_at || p.created_at)}</span></td>
              <td className="muted">{p.ticket ? (p.ticket.scanned_at ? fmt(p.ticket.scanned_at) : p.ticket.valid ? "Pas encore" : "—") : "—"}</td>
              <td style={{ whiteSpace: "nowrap" }}>{edit && (p.status === "pending" || p.status === "failed") && p.method === "virement" && <Button size="sm" onClick={() => act(p, "confirm")}>Virement reçu</Button>}
                {edit && p.status === "confirmed" && <Button size="sm" variant="quiet" onClick={() => act(p, "refund")}>Annuler</Button>}</td>
            </tr>)}
          </tbody></table></div>}
        <h3 style={{ fontWeight: 300, marginTop: 24 }}>Accueil : qui scanne les entrées ?</h3>
        <p className="muted" style={{ marginTop: 0 }}>La Coordination peut toujours scanner. Ajoutez d’autres comptes STEP-Up (CP, bénévoles…) : ils verront cette activité dans « Scanner les entrées ».</p>
        <ul className="todo">{d.scanners.length === 0 ? <li><span className="muted">Personne d’autre pour le moment.</span></li>
          : d.scanners.map((s) => <li key={s.id}><span>{s.name} · <span className="muted">{s.email}</span></span>{edit && <Button size="sm" variant="quiet" onClick={() => scanner(null, s.email)}>Retirer</Button>}</li>)}</ul>
        {edit && <form className="pay-code" onSubmit={(e) => scanner(e)}><input className="input" type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="E-mail du compte STEP-Up" aria-label="E-mail du compte à ajouter à l’accueil" /><Button type="submit" size="sm" icon="plus">Ajouter</Button></form>}
      </>}
    </Drawer>
  );
}

/* ───────────── Accueil : scanner les entrées ───────────── */

const JSQR = "https://cdnjs.cloudflare.com/ajax/libs/jsqr/1.4.0/jsQR.min.js";
const loadJsQR = () => window.jsQR ? Promise.resolve(window.jsQR) : new Promise((res, rej) => { const s = document.createElement("script"); s.src = JSQR; s.onload = () => res(window.jsQR); s.onerror = rej; document.head.appendChild(s); });
const RES = { ok: ["tn-ok", "Entrée acceptée"], already: ["tn-warn", "Déjà entré"], refused: ["tn-err", "Refusé"] };

export function Scanner() {
  const [list, setList] = useState(null), [err, setErr] = useState(""), [act, setAct] = useState(""), [res, setRes] = useState(null), [code, setCode] = useState("");
  const [cam, setCam] = useState(false), [camErr, setCamErr] = useState(""), video = useRef(null), stream = useRef(null), last = useRef({ code: "", at: 0 }), busy = useRef(false);
  useEffect(() => { getRetry("/paiements/scan/").then((r) => { if (!r.ok) return setErr(errOf(r)); setList(r.data.activities); if (r.data.activities.length === 1) setAct(String(r.data.activities[0].id)); }); }, []);
  const stop = () => { if (stream.current) stream.current.getTracks().forEach((t) => t.stop()); stream.current = null; setCam(false); };
  useEffect(() => stop, []);
  const check = async (raw) => {
    const c = String(raw || "").trim(); if (!c || !act || busy.current) return;
    if (c === last.current.code && Date.now() - last.current.at < 4000) return; // même code encore devant la caméra
    last.current = { code: c, at: Date.now() }; busy.current = true;
    const r = await api().send("POST", "/paiements/scan/", { activity: Number(act), code: c });
    busy.current = false;
    if (!r.ok) return setRes({ result: "refused", reason: errOf(r) });
    setRes(r.data);
    if (navigator.vibrate) navigator.vibrate(r.data.result === "ok" ? 80 : [60, 60, 60]);
    setList((L) => L.map((a) => (String(a.id) === act ? { ...a, entered: r.data.entered, paid: r.data.paid } : a)));
  };
  const start = async () => {
    setCamErr("");
    try {
      stream.current = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" }, audio: false });
    } catch { return setCamErr("Caméra indisponible ou refusée : autorisez-la dans le navigateur, ou saisissez le code."); }
    setCam(true);
    const v = video.current; v.srcObject = stream.current; await v.play().catch(() => {});
    let detect;
    if ("BarcodeDetector" in window) { const d = new window.BarcodeDetector({ formats: ["qr_code"] }); detect = async () => { const r = await d.detect(v); return r[0] && r[0].rawValue; }; }
    else {
      const jsQR = await loadJsQR().catch(() => null);
      if (!jsQR) { stop(); return setCamErr("Lecture de QR code indisponible sur cet appareil : saisissez le code."); }
      const c = document.createElement("canvas"), g = c.getContext("2d", { willReadFrequently: true });
      detect = async () => { if (!v.videoWidth) return null; c.width = 480; c.height = Math.round(480 * v.videoHeight / v.videoWidth); g.drawImage(v, 0, 0, c.width, c.height); const q = jsQR(g.getImageData(0, 0, c.width, c.height).data, c.width, c.height); return q && q.data; };
    }
    const loop = async () => { if (!stream.current) return; try { const t = await detect(); if (t) await check(t); } catch { /* image suivante */ } setTimeout(loop, 250); };
    loop();
  };
  if (err) return <div className="view"><ErrBox msg={err} /></div>;
  if (!list) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  const cur = list.find((a) => String(a.id) === act), R = res && RES[res.result];
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Accueil</span><h1>Scanner les entrées</h1><p>Scannez le code Keyer (QR code du téléphone ou carte membre). Un code n’entre qu’une seule fois.</p></div></div>
      {list.length === 0 ? <section className="card sect"><p className="sec-empty">Aucune activité à scanner : la Coordination doit vous ajouter à l’accueil d’une activité.</p></section> : <>
        <section className="card sect">
          <Field label="Activité" id="scAct"><select className="input" id="scAct" value={act} onChange={(e) => { setAct(e.target.value); setRes(null); }}>
            <option value="">Choisir l’activité…</option>{list.map((a) => <option key={a.id} value={a.id}>{a.title}{a.starts_at ? ` · ${day(a.starts_at)}` : ""}</option>)}</select></Field>
          {cur && <p className="muted" style={{ margin: "0 0 12px" }}><b className="mono">{cur.entered}</b> entrée(s) sur <b className="mono">{cur.paid}</b> participation(s) payée(s)</p>}
          {act && <>
            <div className={`scan-view${cam ? " on" : ""}`}><video ref={video} playsInline muted aria-label="Caméra" /><span className="scan-frame" aria-hidden="true" /></div>
            <div className="pay-act">{cam ? <Button variant="quiet" onClick={stop}>Arrêter la caméra</Button> : <Button icon="scan" onClick={start}>Scanner avec la caméra</Button>}</div>
            <ErrBox msg={camErr} />
            <form className="pay-code" onSubmit={(e) => { e.preventDefault(); last.current = { code: "", at: 0 }; check(code); setCode(""); }}>
              <input className="input mono" value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} placeholder="K-XXXX-XXXX ou ETU-…" aria-label="Code Keyer saisi à la main" />
              <Button type="submit" variant="ghost">Vérifier</Button>
            </form>
          </>}
        </section>
        {res && <section className={`scan-res ${R[0]}`} role="status" aria-live="assertive">
          <b>{R[1]}</b>
          {res.name && <span className="scan-who">{res.name}{res.university ? ` · ${res.university}` : ""}{res.promotion ? ` · ${res.promotion}` : ""}</span>}
          <span>{res.reason}{res.result === "already" && res.at ? ` (${fmt(res.at)})` : ""}</span>
        </section>}
      </>}
    </div>
  );
}
