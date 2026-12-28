import React, { useEffect, useState } from "react";
import { Button, Empty, Field, Icon, Seg } from "../components/ui.jsx";
import { toast } from "../components/feedback.jsx";
import { fmt, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { trouve } from "../lib/recherche.js";
import { Signaler, bloquer } from "./Moderation.jsx";

export function Compose({ init, onClose }) {
  const SU = window.SU;
  const [to, setTo] = useState((init.to || []).join(", ")), [subject, setSubject] = useState(init.subject || ""), [body, setBody] = useState(init.body || ""), [err, setErr] = useState("");
  async function send() {
    setErr("");
    const r = await SU.Msg.send({ to: to.split(/[,;\s]+/).filter(Boolean), subject, body });
    if (!r.ok) { setErr(r.err); return; }
    toast("Message envoyé"); refresh(); onClose();
  }
  return (
    <div className="overlay show" onClick={(e) => e.target === e.currentTarget && onClose()}>
      <div className="modal show cmp" role="dialog" aria-modal="true" aria-label="Nouveau message">
        <h3>Nouveau message</h3>
        <div className="auth-form">
          <Field label="À" id="cTo"><input className="input" id="cTo" value={to} onChange={(e) => setTo(e.target.value)} placeholder="adresse@exemple.com" autoFocus list="dir" /></Field>
          <datalist id="dir">{SU.db.users.filter((u) => u.statut === "actif").map((u) => <option key={u.id} value={u.email}>{SU.name(u)}</option>)}</datalist>
          <Field label="Objet" id="cSub"><input className="input" id="cSub" value={subject} onChange={(e) => setSubject(e.target.value)} /></Field>
          <Field label="Message" id="cBody"><textarea className="input" id="cBody" rows="8" value={body} onChange={(e) => setBody(e.target.value)} /></Field>
          {err && <div className="alert err" role="alert">{err}</div>}
          <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button><Button icon="send" onClick={send} busyLabel="Envoi…">Envoyer</Button></div>
        </div>
      </div>
    </div>
  );
}

export default function Messages() {
  const SU = useSUData(), me = SU.current();
  const [box, setBox] = useState("inbox"), [sel, setSel] = useState(null), [q, setQ] = useState(""), [filtre, setFiltre] = useState("tous"), [compose, setCompose] = useState(null), [signale, setSignale] = useState(null);
  useEffect(() => { const on = (e) => setCompose(e.detail || {}); window.addEventListener("su:compose", on); return () => window.removeEventListener("su:compose", on); }, []);
  const SYS = "notifications@stepup.example", staff = ["coordination", "superadmin"].includes(me.role);
  // Personnes d'un message : fournies par le serveur, complétées par les comptes connus de cet appareil.
  const gens = (x) => [x.from, ...x.to].map((e) => {
    const p = (x.people || []).find((y) => y.email === e), u = SU.byEmail(e);
    return { email: e, name: [p && p.name, p && p.org, u && SU.name(u), e === SYS && "STEP-Up"].filter(Boolean).join(" "), matricule: (p && p.matricule) || (staff && u && u.matricule) || "" };
  });
  const FILTRES = { tous: () => true, nonlus: (x) => !x.read.includes(me.email) || x.id === sel, personnes: (x) => x.from !== SYS, auto: (x) => x.from === SYS };
  const boite = box === "inbox" ? SU.Msg.inbox(me) : box === "sent" ? SU.Msg.sent(me) : SU.Msg.trash(me);
  const list = boite.filter(box === "sent" ? FILTRES.tous : FILTRES[filtre])
    .filter((x) => { const g = gens(x); return trouve(q, [x.subject, x.body, x.from_name, ...g.flatMap((p) => [p.name, p.email])], g.map((p) => p.matricule)); })
    .sort((a, b) => b.date.localeCompare(a.date));
  const filtree = !!q.trim() || (box !== "sent" && filtre !== "tous");
  const m = sel && SU.Msg.get(sel);
  useEffect(() => { if (m && !m.read.includes(me.email)) { SU.Msg.markRead(m.id); refresh(); } }, [sel]);
  // Expéditeur : fiche locale, sinon le nom fourni par le serveur (messages partagés), « STEP-Up » pour les messages automatiques.
  const who = (e, x) => { const u = SU.byEmail(e); const p = x && (x.people || []).find((y) => y.email === e); return u ? SU.name(u) : (x && x.from === e && x.from_name) || (p && p.name) || (e === SYS ? "STEP-Up" : e); };
  const mat = (e, x) => (gens(x).find((p) => p.email === e) || {}).matricule;
  return (
    <div className="view">
      <div className="ph"><div><h1>Messages</h1></div><Button icon="pen" onClick={() => setCompose({})}>Écrire</Button></div>
      <div className="msg">
        <div className="msg-list card">
          <div className="msg-tools"><Seg label="Dossier" value={box} onChange={(v) => { setBox(v); setSel(null); }} options={[["inbox", "Reçus"], ["sent", "Envoyés"], ["trash", "Corbeille"]]} />
            <input className="input" type="search" placeholder={staff ? "Nom, matricule, e-mail ou mot" : "Nom, e-mail ou mot"} aria-label="Rechercher un message" value={q} onChange={(e) => setQ(e.target.value)} />
            {box !== "sent" && <select className="input" aria-label="Filtrer les messages" value={filtre} onChange={(e) => setFiltre(e.target.value)}>
              <option value="tous">Tous les messages</option><option value="nonlus">Non lus</option><option value="personnes">Écrits par une personne</option><option value="auto">Automatiques de STEP-Up</option></select>}
            {filtree && <div className="filtre-bilan" role="status"><span>{list.length} / {boite.length}</span><button type="button" onClick={() => { setQ(""); setFiltre("tous"); }}>Effacer les filtres</button></div>}</div>
          {list.length ? list.map((x) => (
            <button type="button" key={x.id} className={`msg-row${sel === x.id ? " on" : ""}${x.read.includes(me.email) ? "" : " unr"}`} onClick={() => setSel(x.id)}>
              <b>{box === "sent" ? who(x.to[0], x) : who(x.from, x)}</b><span>{x.subject}</span><time>{fmt(x.date)}</time>
            </button>
          )) : <Empty>{filtree && boite.length ? "Aucun message ne correspond à votre recherche." : "Aucun message."}</Empty>}
        </div>
        <div className="msg-read card">
          {m ? <>
            <div className="msg-h"><h2>{m.subject}</h2><small>{who(m.from, m)}{mat(m.from, m) && <> · <span className="mono">{mat(m.from, m)}</span></>} · {fmt(m.date)}</small></div>
            <div className="msg-body">{m.body}</div>
            <div className="actions">
              {m.from !== SYS && m.from !== me.email && <Button variant="ghost" icon="reply" onClick={() => setCompose({ to: [m.from], subject: "Re : " + m.subject })}>Répondre</Button>}
              {box === "inbox" && m.from !== SYS && m.from !== me.email && String(m.id).startsWith("sm-") && <>
                <Button variant="quiet" icon="shield" onClick={() => setSignale({ type: "message", id: +m.id.slice(3), auteur: who(m.from, m) })}>Signaler</Button>
                <Button variant="quiet" icon="lock" onClick={() => bloquer({ type: "message", id: +m.id.slice(3), auteur: who(m.from, m) })}>Bloquer</Button></>}
              {box !== "trash" ? <Button variant="quiet" icon="trash" onClick={() => { SU.Msg.toTrash(m.id); setSel(null); refresh(); }}>Corbeille</Button>
                : <Button variant="quiet" onClick={() => { SU.Msg.restore(m.id); setSel(null); refresh(); }}>Restaurer</Button>}
            </div>
          </> : <Empty><Icon name="inbox" /> Sélectionnez un message.</Empty>}
        </div>
      </div>
      {signale && <Signaler {...signale} onClose={() => setSignale(null)} />}
      {compose && <Compose init={compose} onClose={() => setCompose(null)} />}
    </div>
  );
}
