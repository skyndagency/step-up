import React, { useEffect, useRef, useState } from "react";
import { Button, Icon } from "./ui.jsx";
import { Modal } from "./overlay.jsx";
import { toast } from "./feedback.jsx";

/* Formation, atelier ou séance suivie (badgée à l'entrée) : à sa clôture, la Coordination propose de l'ajouter au CV.
   La question s'affiche d'elle-même à l'étudiant ; « Oui » ajoute l'expérience, déjà remplie, en tête de la rubrique Expériences.
   API : GET /api/cv/propositions/ · POST /api/cv/propositions/<id>/ {accept} (backend/cv). */
const MOIS = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."];
const ym = (s) => { const m = /^(\d{4})-(\d{2})$/.exec(s || ""); return m ? `${MOIS[+m[2] - 1]} ${m[1]}` : ""; };

export default function CvProposals() {
  const SU = window.SU, me = SU.current();
  const [list, setList] = useState([]), [busy, setBusy] = useState(false), later = useRef(new Set()), last = useRef(0);
  const on = !!(me && me.role === "etudiant" && !me.teamOwner && window.SUApi && SU.Remote && SU.Remote.on());
  async function load(force) {
    if (!on || (!force && Date.now() - last.current < 60000)) return;
    last.current = Date.now();
    const r = await window.SUApi.get("/cv/propositions/");
    if (r.ok) setList((r.data.proposals || []).filter((p) => !later.current.has(p.id)));
  }
  useEffect(() => {
    load(true);
    const f = () => load(false);
    window.addEventListener("su:refresh", f);
    return () => window.removeEventListener("su:refresh", f);
  }, [on]); // eslint-disable-line
  const p = list[0];
  if (!p) return null;
  const it = p.item, kind = (it.role || "").split(" · ")[0] || "Formation";
  async function answer(accept) {
    setBusy(true);
    const r = await window.SUApi.send("POST", `/cv/propositions/${p.id}/`, { accept });
    setBusy(false);
    if (!r.ok) return toast((r.data && r.data.detail) || "Serveur STEP-Up injoignable : réessayez.", "err");
    if (accept && r.data.cv && SU.CV.adopt) SU.CV.adopt(r.data.cv); // copie de l'éditeur mise à jour
    window.dispatchEvent(new Event("su:cv-updated"));
    toast(accept ? `« ${p.activity.title} » ajouté à votre CV` : "Bien noté : rien n’est ajouté à votre CV");
    setList((l) => l.slice(1));
  }
  const skip = () => { later.current.add(p.id); setList((l) => l.slice(1)); };
  return (
    <Modal className="cvp-modal" onClose={skip} label="Ajouter à votre CV ?">
      <div className="cvp-ic"><Icon name="id" /></div>
      <h3>Ajouter cette {kind.toLowerCase()} à votre CV ?</h3>
      <p>Vous avez participé à <b style={{ fontWeight: 400 }}>{p.activity.title}</b>. Elle peut figurer dans la rubrique Expériences de votre CV, déjà remplie :</p>
      <div className="cvp-item">
        <b>{it.role}</b>
        <span>{[it.company, it.city].filter(Boolean).join(" · ")}</span>
        <small>{ym(it.start)}{it.end && it.end !== it.start ? ` – ${ym(it.end)}` : ""}</small>
        {it.description && <p>{it.description}</p>}
      </div>
      <div className="actions">
        <Button variant="quiet" onClick={skip}>Plus tard</Button>
        <Button variant="ghost" disabled={busy} onClick={() => answer(false)}>Non merci</Button>
        <Button icon="check" disabled={busy} onClick={() => answer(true)}>Oui, l’ajouter</Button>
      </div>
      {list.length > 1 && <p className="muted" style={{ fontSize: 12, margin: "10px 0 0" }}>{list.length - 1} autre(s) activité(s) à confirmer ensuite.</p>}
    </Modal>
  );
}
