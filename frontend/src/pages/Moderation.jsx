/* Signaler, bloquer, traiter les signalements (backend/moderation, docs/moderation.md). */
import React, { useEffect, useState } from "react";
import { Button, Empty, Field, Seg } from "../components/ui.jsx";
import { ErrBox, Modal } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { day, fmt } from "../lib/format.js";

const api = () => window.SUApi;
const MOTIFS = [["harcelement", "Harcèlement ou menace"], ["haine", "Propos haineux ou insultes"], ["sexuel", "Contenu sexuel"], ["arnaque", "Arnaque ou demande d’argent"],
  ["usurpation", "Usurpation d’identité"], ["danger", "Personne en danger"], ["autre", "Autre raison"]];

/** Bloque l'auteur d'un contenu {type, id, auteur}. Vrai : c'est fait. */
export async function bloquer({ type, id, auteur }) {
  if (!(await confirmBox(`Bloquer ${auteur} ?`, "Cette personne ne pourra plus vous écrire et vous ne verrez plus ses commentaires. Elle n’est pas prévenue.", "Bloquer", true))) return false;
  const r = await api().send("POST", "/moderation/blocages/", { type, id });
  toast(r.ok ? "Personne bloquée. Vous pouvez la débloquer dans votre profil." : r.err, r.ok ? "" : "err");
  return r.ok;
}

/** Fenêtre de signalement. onClose(bloque) */
export function Signaler({ type, id, auteur, blocable = true, onClose }) {
  const [motif, setMotif] = useState(""), [detail, setDetail] = useState(""), [bloque, setBloque] = useState(false), [err, setErr] = useState("");
  const envoyer = async () => {
    if (!motif) return setErr("Choisissez une raison.");
    if (motif === "autre" && detail.trim().length < 5) return setErr("Expliquez en quelques mots ce qui ne va pas.");
    const r = await api().send("POST", "/moderation/signaler/", { type, id, motif, detail: detail.trim(), bloquer: bloque });
    if (!r.ok) return setErr(r.err);
    toast("Signalement envoyé. L’équipe STEP-Up va l’examiner."); onClose(!!r.data.bloque);
  };
  return (
    <Modal label="Signaler" onClose={() => onClose(false)}>
      <h3>Signaler</h3>
      <div className="auth-form">
        <p className="muted">L’équipe STEP-Up lit seulement ce contenu, jamais vos autres messages. La personne ne saura pas que vous l’avez signalée.</p>
        <Field label="Raison" id="sigMotif"><select className="input" id="sigMotif" value={motif} onChange={(e) => { setMotif(e.target.value); setErr(""); }}>
          <option value="">Choisir</option>{MOTIFS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></Field>
        <Field label="Précisions" id="sigDetail"><textarea className="input" id="sigDetail" rows="3" maxLength={500} value={detail} onChange={(e) => setDetail(e.target.value)} /></Field>
        {blocable && <label><input type="checkbox" checked={bloque} onChange={(e) => setBloque(e.target.checked)} /> <span>Bloquer aussi cette personne</span></label>}
        <ErrBox msg={err} />
        <div className="actions"><Button variant="quiet" onClick={() => onClose(false)}>Annuler</Button><Button icon="send" onClick={envoyer} busyLabel="Envoi…">Envoyer le signalement</Button></div>
      </div>
    </Modal>
  );
}

/** Profil : personnes bloquées. Rien ne s'affiche si la liste est vide. */
export function Bloques() {
  const [l, setL] = useState([]);
  const lire = () => api() && api().connected && api().get("/moderation/blocages/").then((r) => r.ok && setL(r.data.blocages));
  useEffect(() => { lire(); }, []);
  if (!l.length) return null;
  const debloquer = async (b) => { const r = await api().send("DELETE", `/moderation/blocages/${b.id}/`); toast(r.ok ? "Personne débloquée." : r.err, r.ok ? "" : "err"); lire(); };
  return (
    <section className="card sect"><div className="card-h"><h2>Personnes bloquées</h2></div>
      <ul className="todo">{l.map((b) => <li key={b.id}><span><b>{b.nom}</b> · {day(b.cree_le)}</span><Button size="sm" variant="ghost" onClick={() => debloquer(b)}>Débloquer</Button></li>)}</ul>
    </section>
  );
}

/** Coordination : signalements reçus. */
export default function Signalements() {
  const [vue, setVue] = useState("ouvert"), [st, setSt] = useState({}), [notes, setNotes] = useState({});
  const lire = async () => { const r = await api().get("/moderation/signalements/" + (vue === "traite" ? "?statut=traite" : "")); setSt(r.ok ? { vue, l: r.data.signalements } : { vue, err: (r.data && r.data.detail) || "Serveur injoignable." }); };
  useEffect(() => { lire(); }, [vue]); // eslint-disable-line
  const decider = async (x, action, titre, texte, ok) => {
    if (!(await confirmBox(titre, texte, ok, action !== "classer"))) return;
    const r = await api().send("POST", `/moderation/signalements/${x.id}/`, { action, note: (notes[x.id] || "").trim() });
    toast(r.ok ? "Signalement traité" : r.err, r.ok ? "" : "err"); lire();
  };
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Coordination STEP-Up</span><h1>Signalements</h1><p>Messages, commentaires et communiqués signalés par les utilisateurs.</p></div></div>
      <Seg label="Signalements" value={vue} onChange={setVue} options={[["ouvert", "À traiter"], ["traite", "Traités"]]} />
      <ErrBox msg={st.err} />
      {st.vue !== vue ? <p className="muted">Chargement…</p> : st.l && !st.l.length ? <Empty>{vue === "traite" ? "Aucun signalement traité" : "Aucun signalement à traiter"}</Empty> : (st.l || []).map((x) => (
        <section className="card sect" key={x.id}>
          <div className="card-h"><h2>{x.cible}</h2><span className={`tag ${x.statut === "ouvert" ? "tn-warn" : "tn-info"}`}>{x.statut === "ouvert" ? x.motif_label : x.statut_label}</span></div>
          <p className="muted"><span>{x.type_label}</span>{x.cible_role && <> · <span>{x.cible_role}</span></>}{x.cible_matricule && <> · <span className="mono">{x.cible_matricule}</span></>} · {fmt(x.cree_le)}</p>
          {x.extrait && <blockquote className="act-msg" style={{ whiteSpace: "pre-wrap" }}>{x.extrait}</blockquote>}
          <p><span>Signalé par</span> <b>{x.auteur}</b>{x.recus > 1 && <> · <span>Signalements reçus par cette personne</span> : <b>{x.recus}</b></>}</p>
          {x.detail && <p>{x.detail}</p>}
          {x.traite_par && <p className="muted"><span>Traité par</span> {x.traite_par}{x.note && ` — ${x.note}`}</p>}
          {x.traitable && <>
            <input className="input" maxLength={500} placeholder="Remarque envoyée à l’auteur" aria-label="Remarque envoyée à l’auteur" value={notes[x.id] || ""} onChange={(e) => setNotes({ ...notes, [x.id]: e.target.value })} />
            <div className="actions">
              <Button size="sm" onClick={() => decider(x, "retirer", "Retirer ce contenu ?", "Il disparaît pour tout le monde. Son auteur reçoit votre remarque.", "Retirer le contenu")}>Retirer le contenu</Button>
              {x.suspendable && <Button size="sm" variant="ghost" onClick={() => decider(x, "suspendre", "Suspendre ce compte ?", "Le contenu est retiré et la personne est déconnectée. Vous pourrez réactiver son compte dans « Utilisateurs ».", "Suspendre le compte")}>Suspendre le compte</Button>}
              <Button size="sm" variant="quiet" onClick={() => decider(x, "classer", "Classer sans suite ?", "Le contenu reste visible. La personne qui a signalé est prévenue.", "Classer")}>Classer sans suite</Button>
            </div></>}
        </section>))}
    </div>
  );
}
