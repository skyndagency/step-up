import React, { useEffect, useRef, useState } from "react";
import { Button, Icon } from "./ui.jsx";
import { drawQr } from "../pages/Campagnes.jsx";
import { teintesCarte, useApparence } from "../lib/apparence.js";
import { printNode } from "../lib/print.jsx";

/* Étudiant : matricule STEP-Up (identifiant unique et à vie), double vérification et carte de membre.
   · demande de matricule envoyée à la Coordination à l'inscription ; validée → matricule attribué ;
   · seconde validation par le CP (acceptation dans le groupe de l'auditoire) : matricule définitif ;
   · carte de membre générée au dépôt de la candidature à la Cohorte, visible en miniature, débloquée une fois réglée.
   API : GET /api/auth/me/ · GET /api/cohorte/carte/ (backend/cohorte/flow.py, card_view). */
const day = (iso) => (iso ? new Date(iso).toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" }) : "");

function CardQr({ text }) {
  const ref = useRef(null);
  useEffect(() => { if (text && ref.current) drawQr(ref.current, text).catch(() => {}); }, [text]);
  return <canvas ref={ref} width="120" height="120" aria-label={`QR code ${text}`} />;
}

/** Carte de membre (format carte bancaire). full : carte réglée, QR code lisible. */
export function CardFace({ card, full }) {
  const c = card, crop = c.crop, { f: uni, logo } = useApparence();
  const photo = c.photo && <span className="mc-photo" style={crop && crop.w ? { backgroundImage: `url("${c.photo}")`, backgroundSize: `${(crop.zoom || 1) * 100}% auto`, backgroundPosition: `${(crop.cx || 0.5) * 100}% ${(crop.cy || 0.45) * 100}%` } : { backgroundImage: `url("${c.photo}")` }} />;
  return (
    <div className={`mc${full ? " full" : " preview"}`} style={uni ? teintesCarte(uni) : undefined} role="img" aria-label={`Carte de membre STEP-Up de ${c.name}`}>
      <div className="mc-top"><b>{uni && logo && <img src={logo} alt="" />}STEP-UP</b><span>Carte de membre</span></div>
      <div className="mc-body">
        {photo || <span className="mc-photo none"><Icon name="users" /></span>}
        <div className="mc-id">
          <span className="mc-name">{(c.nom || "").toUpperCase()} {c.postnom || ""}</span>
          <span className="mc-first">{c.prenom}</span>
          <span className="mc-uni">{c.university || "—"}</span>
          <span className="mc-mat">{String(c.matricule_label || c.matricule || "").split(" · ").map((x) => <span key={x}>{x}</span>)}</span>
        </div>
        <div className="mc-qr">{full ? <CardQr text={c.matricule} /> : <span className="mc-qr-ph"><Icon name="shield" /></span>}</div>
      </div>
      <div className="mc-foot"><span>Émise le {day(c.issued_at)}</span><span>{c.cohort ? `Cohorte ${c.cohort.slice(1)}` : ""}</span></div>
      {!full && <span className="mc-mark">Aperçu · à régler</span>}
    </div>
  );
}

export function StudentIdBox() {
  const SU = window.SU, me = SU.current(), api = window.SUApi;
  const [st, setSt] = useState(null);
  useEffect(() => {
    if (!api || !me || me.role !== "etudiant" || me.teamOwner) return;
    let alive = true;
    (async () => {
      const [u, c] = await Promise.all([api.get("/auth/me/"), api.get("/cohorte/carte/")]);
      if (alive && u.ok) setSt({ u: u.data, c: c.ok ? c.data : null });
    })();
    return () => { alive = false; };
  }, [me && me.email, me && me.inscription]); // eslint-disable-line
  if (!st) return null;
  const { u, c } = st, card = c && c.card;
  const pending = u.inscription === "attente", refused = u.inscription === "refusee";
  const pdf = () => printNode(<div style={{ padding: 24 }}><CardFace card={card} full /></div>, `Carte de membre STEP-Up - ${card.matricule}`);
  return (
    <section className="card mcx">
      <div className="mcx-l">
        <span className="eyebrow">Mon matricule STEP-Up</span>
        {pending ? <><b className="mcx-mat muted">Demande envoyée</b><p className="muted">Votre demande de matricule est entre les mains de la Coordination. Vous serez prévenu(e) dès sa validation.</p></>
          : refused ? <><b className="mcx-mat muted">Inscription à corriger</b><p className="muted">{u.inscription_note || "La Coordination demande une correction de votre inscription."} <a className="lnk" href="#/profil">Corriger mon profil</a></p></>
          : <>
            <b className="mcx-mat mono">{u.matricule_label || u.matricule}</b>
            <p className="muted" style={{ marginTop: 0 }}>Identifiant unique, valable à vie sur STEP-Up : CV, Cohorte, carte de membre et entrées aux activités.</p>
            {u.cp_validated_at
              ? <div className="alert ok" style={{ margin: "8px 0 0" }}><Icon name="check" /><span>Inscription confirmée par votre CP : votre matricule est définitif.</span></div>
              : <div className="alert warn" style={{ margin: "8px 0 0" }}><Icon name="users" /><span><b style={{ fontWeight: 400 }}>Prière de contacter votre CP pour une seconde validation.</b> Demandez-lui de vous accepter dans le groupe de votre auditoire. <a className="lnk" href="#/e-valve?t=auditoire">Mon auditoire</a></span></div>}
          </>}
      </div>
      <div className="mcx-r">
        {!pending && !refused && c && (c.step === "cohorte"
          ? <div className="mcx-ask"><span className="tag tn-warn">Prioritaire</span><h3>Demandez votre carte de membre</h3>
            <p className="muted">La demande se fait avec votre candidature à la Cohorte : remplissez le formulaire, votre carte est générée dès le dépôt.</p>
            <Button icon="id" onClick={() => { location.hash = "#/cohorte"; }}>Demander ma carte de membre</Button></div>
          : card && <>
            <CardFace card={card} full={card.paid} />
            {card.paid
              ? <div className="mcx-act"><Button size="sm" icon="dl" onClick={pdf}>Télécharger ma carte (PDF)</Button><span className="muted">Son QR code vaut code Keyer à l’entrée des activités.</span></div>
              : <div className="mcx-act"><Button icon="card" onClick={() => { location.hash = `#/payer/${card.pay_code}`; }}>Payer ma carte · {Number(card.price).toLocaleString("fr-FR")} {card.currency}</Button>
                <span className="muted">Après paiement, la carte est débloquée en grand format, téléchargeable, avec son QR code.</span></div>}
          </>)}
      </div>
    </section>
  );
}
