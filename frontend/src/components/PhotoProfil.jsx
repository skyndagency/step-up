/* Photo de profil de l'étudiant : demandée d'elle-même dès que son inscription est validée, puis chaque jour tant qu'elle
   manque ; on l'ajoute, la change ou la retire dans « Profil ». API : /api/profil/photo/ (backend/accounts/photo.py). */
import React, { useEffect, useRef, useState } from "react";
import { Button } from "./ui.jsx";
import { Modal } from "./overlay.jsx";
import { toast } from "./feedback.jsx";
import { PhotoPick, Portrait, squarePhoto } from "./Portrait.jsx";

const URL_API = "/profil/photo/", EVT = "su:photo", JOUR = 864e5;
const api = () => window.SUApi;
const concerne = (me) => !!(me && me.role === "etudiant" && !me.teamOwner && window.SUApi);
const envoyer = (b) => { const f = new FormData(); f.append("photo", b, "photo.jpg"); return api().upload(URL_API, f); };
let garde = { email: "", d: null }; // dernière réponse, partagée par la fenêtre, le menu et le profil
const poser = (email, d) => { garde = { email, d }; window.dispatchEvent(new Event(EVT)); };

async function lire(me) {
  const r = await api().get(URL_API);
  if (r.ok && window.SU.current() && window.SU.current().email === me.email) poser(me.email, r.data);
  return r.ok ? r.data : null;
}

/** { photo, demander } du compte connecté ; null tant que le serveur n'a pas répondu. */
export function usePhotoProfil() {
  const me = window.SU.current(), [, redessiner] = useState(0);
  useEffect(() => { const f = () => redessiner((n) => n + 1); window.addEventListener(EVT, f); return () => window.removeEventListener(EVT, f); }, []);
  return me && garde.email === me.email ? garde.d : null;
}

/** Inscription validée pendant que la page est ouverte : matricule et menus arrivent sans recharger. */
async function relireInscription(me) {
  const r = await api().get("/auth/me/");
  if (!r.ok || r.data.email !== me.email) return;
  Object.assign(me, { inscription: r.data.inscription, inscriptionNote: r.data.inscription_note || "", matricule: r.data.matricule || me.matricule,
    matriculeLabel: r.data.matricule_label || "", suId: r.data.matricule || me.suId });
  window.SU.save(); window.dispatchEvent(new Event("su:refresh"));
}

/** Fenêtre « Ajoutez votre photo de profil ». « Plus tard » : elle revient le lendemain. */
export default function PhotoDemande() {
  const me = window.SU.current(), on = concerne(me), attente = on && me.inscription === "attente";
  const cle = me ? "stepup.photo." + me.id : "", d = usePhotoProfil(), inp = useRef(null), [busy, setBusy] = useState(false);
  const [tard, setTard] = useState(() => { try { return Date.now() - Number(localStorage.getItem(cle) || 0) < JOUR; } catch { return false; } });
  useEffect(() => {
    if (!on) return;
    const voir = async () => { const x = await lire(me); if (x && x.demander && me.inscription !== "validee") relireInscription(me); };
    voir();
    if (!attente) return;
    const t = setInterval(() => { if (!document.hidden) voir(); }, 30000);
    window.addEventListener("su:notif", voir);
    return () => { clearInterval(t); window.removeEventListener("su:notif", voir); };
  }, [on, attente]); // eslint-disable-line
  if (!on || !d || !d.demander || tard) return null;
  const plusTard = () => { try { localStorage.setItem(cle, String(Date.now())); } catch { /* navigation privée */ } setTard(true); };
  const choisir = async (f) => {
    if (!f) return;
    setBusy(true);
    let r;
    try { r = await envoyer(await squarePhoto(f)); } catch { r = { err: "Cette image ne s’ouvre pas : choisissez une photo JPEG, PNG ou WebP." }; }
    setBusy(false);
    if (inp.current) inp.current.value = "";
    if (!r.ok) return toast(r.err, "err");
    poser(me.email, r.data); toast("Photo enregistrée");
  };
  return (
    <Modal onClose={busy ? () => {} : plusTard} className="pp-modal" label="Ajoutez votre photo de profil">
      <Portrait name={`${me.prenom} ${me.nom}`} size={112} />
      <h3>Ajoutez votre photo de profil</h3>
      <p>Votre inscription est validée. Il ne manque plus que votre visage : la Coordination et votre CP pourront vous reconnaître.</p>
      <p className="muted pp-n">Le visage de face, bien éclairé. Cette photo sert aussi à votre carte de membre si votre CV n’en a pas.</p>
      <Button className="btn-block" icon="image" disabled={busy} onClick={() => inp.current.click()}>{busy ? "Envoi…" : "Ajouter ma photo"}</Button>
      <Button variant="quiet" className="btn-block" disabled={busy} onClick={plusTard}>Plus tard</Button>
      <input ref={inp} type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(e) => choisir(e.target.files[0])} />
    </Modal>
  );
}

/** Page « Profil » : ajouter, changer ou retirer sa photo. */
export function PhotoCarte() {
  const me = window.SU.current(), d = usePhotoProfil();
  if (!concerne(me) || !d || me.inscription !== "validee") return null;
  return (
    <section className="card sect"><div className="card-h"><h2>Photo de profil</h2></div>
      <PhotoPick src={d.photo} name={`${me.prenom} ${me.nom}`} send={envoyer} remove={() => api().send("POST", URL_API, { retirer: true })}
        onDone={(x) => poser(me.email, x)} />
      <p className="muted" style={{ margin: "12px 0 0", fontSize: 13 }}>Vue par la Coordination, par votre CP et aux contrôles d’entrée. Elle sert aussi à votre carte de membre si votre CV n’a pas de photo.</p>
    </section>
  );
}

/** Pastille du menu : la photo, sinon les initiales. */
export function MaPastille({ me, nom }) {
  const d = usePhotoProfil();
  return d && d.photo ? <Portrait src={d.photo} name={nom} size={36} /> : <span className={`av r-${me.role}`}>{(nom || "?").slice(0, 2).toUpperCase()}</span>;
}
