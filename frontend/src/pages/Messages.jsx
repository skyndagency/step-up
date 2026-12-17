import React, { useEffect, useState } from "react";
import { Button, Empty, Field, Icon, Seg } from "../components/ui.jsx";
import { toast } from "../components/feedback.jsx";
import { fmt, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";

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
  const [box, setBox] = useState("inbox"), [sel, setSel] = useState(null), [q, setQ] = useState(""), [compose, setCompose] = useState(null);
  useEffect(() => { const on = (e) => setCompose(e.detail || {}); window.addEventListener("su:compose", on); return () => window.removeEventListener("su:compose", on); }, []);
  const list = (box === "inbox" ? SU.Msg.inbox(me) : box === "sent" ? SU.Msg.sent(me) : SU.Msg.trash(me)).filter((m) => !q || `${m.subject} ${m.from} ${m.body}`.toLowerCase().includes(q.toLowerCase())).sort((a, b) => b.date.localeCompare(a.date));
  const m = sel && SU.Msg.get(sel);
  useEffect(() => { if (m && !m.read.includes(me.email)) { SU.Msg.markRead(m.id); refresh(); } }, [sel]);
  const SYS = "notifications@stepup.example";
  // Expéditeur : fiche locale, sinon le nom fourni par le serveur (messages partagés), « STEP-Up » pour les messages automatiques.
  const who = (e, x) => { const u = SU.byEmail(e); return u ? SU.name(u) : (x && x.from === e && x.from_name) || (e === SYS ? "STEP-Up" : e); };
  return (
    <div className="view">
      <div className="ph"><div><h1>Messages</h1></div><Button icon="pen" onClick={() => setCompose({})}>Écrire</Button></div>
      <div className="msg">
        <div className="msg-list card">
          <div className="msg-tools"><Seg label="Dossier" value={box} onChange={(v) => { setBox(v); setSel(null); }} options={[["inbox", "Reçus"], ["sent", "Envoyés"], ["trash", "Corbeille"]]} />
            <input className="input" type="search" placeholder="Rechercher" aria-label="Rechercher un message" value={q} onChange={(e) => setQ(e.target.value)} /></div>
          {list.length ? list.map((x) => (
            <button type="button" key={x.id} className={`msg-row${sel === x.id ? " on" : ""}${x.read.includes(me.email) ? "" : " unr"}`} onClick={() => setSel(x.id)}>
              <b>{box === "sent" ? who(x.to[0]) : who(x.from, x)}</b><span>{x.subject}</span><time>{fmt(x.date)}</time>
            </button>
          )) : <Empty>Aucun message.</Empty>}
        </div>
        <div className="msg-read card">
          {m ? <>
            <div className="msg-h"><h2>{m.subject}</h2><small>{who(m.from, m)} · {fmt(m.date)}</small></div>
            <div className="msg-body">{m.body}</div>
            <div className="actions">
              {m.from !== SYS && m.from !== me.email && <Button variant="ghost" icon="reply" onClick={() => setCompose({ to: [m.from], subject: "Re : " + m.subject })}>Répondre</Button>}
              {box !== "trash" ? <Button variant="quiet" icon="trash" onClick={() => { SU.Msg.toTrash(m.id); setSel(null); refresh(); }}>Corbeille</Button>
                : <Button variant="quiet" onClick={() => { SU.Msg.restore(m.id); setSel(null); refresh(); }}>Restaurer</Button>}
            </div>
          </> : <Empty><Icon name="inbox" /> Sélectionnez un message.</Empty>}
        </div>
      </div>
      {compose && <Compose init={compose} onClose={() => setCompose(null)} />}
    </div>
  );
}
