/* Notifications : cloche + centre (docs/notifications.md), bandeau en direct, activation obligatoire du push. */
import React, { useCallback, useEffect, useRef, useState } from "react";
import { useNavigate } from "react-router-dom";
import { Button, Icon } from "./ui.jsx";
import { toast } from "./feedback.jsx";
import { fmt } from "../lib/format.js";
import * as Push from "../lib/push.js";

const KIND_ICON = { message: "mail", candidature: "inbox", offre: "bag", agenda: "pulse", cohorte: "id", stage: "key", cotation: "check",
  actualite: "news", valve: "board", compte: "user", securite: "shield", referentiel: "globe", systeme: "bell" };

/** Liste des notifications du compte connecté, rafraîchie à chaque événement et toutes les 30 s. */
export function useNotifications() {
  const [st, setSt] = useState({ unread: 0, items: [], source: "local", push: false });
  const load = useCallback(async () => { try { setSt(await window.SU.Notifs.list()); } catch (_) {} }, []);
  useEffect(() => {
    load();
    const t = setInterval(() => { if (!document.hidden) load(); }, 30000);
    const on = () => load();
    window.addEventListener("su:notif", on); window.addEventListener("su:refresh", on);
    return () => { clearInterval(t); window.removeEventListener("su:notif", on); window.removeEventListener("su:refresh", on); };
  }, [load]);
  return [st, load];
}

export function NotifBell() {
  const [st, load] = useNotifications();
  const [open, setOpen] = useState(false);
  const nav = useNavigate(), ref = useRef(null);
  useEffect(() => {
    if (!open) return;
    const off = (e) => { if (ref.current && !ref.current.contains(e.target)) setOpen(false); };
    const esc = (e) => { if (e.key === "Escape") setOpen(false); };
    document.addEventListener("mousedown", off); document.addEventListener("keydown", esc);
    return () => { document.removeEventListener("mousedown", off); document.removeEventListener("keydown", esc); };
  }, [open]);
  const go = async (n) => {
    setOpen(false);
    if (!n.read) { await window.SU.Notifs.markRead([n.id]); load(); }
    if (n.link) nav(n.link.replace(/^#/, "") || "/");
  };
  const readAll = async () => { await window.SU.Notifs.markRead(null); load(); };
  return (
    <div className="nb" ref={ref}>
      <button type="button" className="icon-btn nb-btn" aria-label={st.unread ? `Notifications (${st.unread} non lues)` : "Notifications"} aria-expanded={open}
        onClick={() => { setOpen((o) => !o); if (!open) load(); }}>
        <Icon name="bell" />{st.unread > 0 && <span className="nb-count">{st.unread > 99 ? "99+" : st.unread}</span>}
      </button>
      {open && (
        <div className="nb-panel" role="dialog" aria-label="Notifications">
          <div className="nb-h"><b>Notifications</b>{st.unread > 0 && <button type="button" className="lnk" onClick={readAll}>Tout marquer comme lu</button>}</div>
          <ul className="nb-list">
            {st.items.length === 0 && <li className="nb-empty">Aucune notification pour le moment.</li>}
            {st.items.slice(0, 30).map((n) => (
              <li key={n.id}><button type="button" className={`nb-item${n.read ? "" : " unread"}`} onClick={() => go(n)}>
                <span className={`nb-ico k-${n.kind}`}><Icon name={KIND_ICON[n.kind] || "bell"} /></span>
                <span className="nb-t"><b>{n.title}</b>{n.body && <span className="nb-b">{n.body}</span>}<small>{fmt(n.at)}</small></span>
              </button></li>
            ))}
          </ul>
          <div className="nb-f"><PushStatus compact /></div>
        </div>
      )}
    </div>
  );
}

/** Notification reçue application ouverte (push FCM relayé par le service worker) : bandeau + cloche à jour. */
export function LiveNotifications() {
  useEffect(() => {
    Push.listen();
    const on = (e) => { if (e.detail && e.detail.title) toast(e.detail.title); };
    window.addEventListener("su:notif", on);
    return () => window.removeEventListener("su:notif", on);
  }, []);
  return null;
}

/** État du push sur cet appareil, avec un bouton « Tester ». */
export function PushStatus({ compact }) {
  const p = Push.permission();
  const label = { granted: "Notifications activées sur cet appareil", denied: "Notifications bloquées par le navigateur", default: "Notifications à activer",
    unsupported: "Ce navigateur ne reçoit pas les notifications push", "ios-install": "iPhone : ajoutez STEP-Up à l’écran d’accueil pour les notifications" }[p];
  const test = async () => {
    const r = await window.SU.Notifs.test();
    if (!r.ok) return toast(r.err || "Test impossible.", "err");
    toast(r.data.pushed ? "Notification de test envoyée à cet appareil" : r.data.push ? "Aucun appareil abonné pour ce compte" : "Notification ajoutée (push Firebase non configuré)");
    window.dispatchEvent(new Event("su:notif"));
  };
  return <div className={`nb-status s-${p}`}><Icon name={p === "granted" ? "bell" : "bellOff"} /><span>{label}</span>{!compact && p === "granted" && <Button variant="ghost" size="sm" onClick={test}>Tester</Button>}</div>;
}

/* Activation obligatoire : après la connexion, l'espace reste bloqué tant que les notifications ne sont pas autorisées.
   Exceptions : navigateur sans push (et iPhone hors écran d'accueil) — on explique, et l'utilisateur continue avec la cloche. */
const SKIP_KEY = "stepup.notif.later";
export function NotifGate({ children }) {
  const me = window.SU.current();
  const [state, setState] = useState(Push.permission());
  const [busy, setBusy] = useState(false), [msg, setMsg] = useState("");
  const [later, setLater] = useState(() => sessionStorage.getItem(SKIP_KEY) === me.id);
  useEffect(() => {
    if (state === "granted") Push.subscribe().catch(() => {}); // appareil rattaché au compte connecté
    const t = setInterval(() => setState(Push.permission()), 1500); // l'utilisateur peut débloquer dans les réglages du navigateur
    return () => clearInterval(t);
  }, [state]);
  if (state === "granted" || window.SUPushBypass) return children;
  if (location.hash.startsWith("#/profil")) return children; // refuser les notifications n'empêche pas de corriger ou de supprimer son compte
  if ((state === "unsupported" || state === "ios-install") && later) return children;
  const enable = async () => {
    setBusy(true); setMsg("");
    const r = await Push.enable();
    setBusy(false); setState(Push.permission());
    if (r.state === "granted") toast(r.ok ? "Notifications activées" : "Notifications activées sur cet appareil");
    else if (r.state === "denied") setMsg("Le navigateur a bloqué les notifications.");
  };
  return (
    <>
      {children}
      <div className="ng-scrim" role="dialog" aria-modal="true" aria-labelledby="ng-t">
        <div className="ng-card">
          <span className="ng-ico"><Icon name="bell" /></span>
          <h2 id="ng-t">Activez les notifications</h2>
          <p>STEP-Up vous prévient de chaque action qui vous concerne : messages, candidatures, rendez-vous, stages, cotations, actualités. L’activation est obligatoire pour utiliser votre espace.</p>
          {state === "default" && <Button className="btn-block" onClick={enable} busyLabel="Activation…" disabled={busy}>Activer les notifications</Button>}
          {state === "denied" && <>
            <div className="alert err" role="alert">{msg || "Les notifications sont bloquées pour STEP-Up dans ce navigateur."}</div>
            <ol className="ng-steps"><li>Cliquez sur l’icône à gauche de l’adresse (cadenas ou réglages).</li><li>Autorisations du site : <b>Notifications</b> → <b>Autoriser</b>.</li><li>Revenez ici : l’espace se débloque automatiquement.</li></ol>
            <Button variant="ghost" className="btn-block" onClick={() => setState(Push.permission())}>Vérifier à nouveau</Button>
          </>}
          {(state === "unsupported" || state === "ios-install") && <>
            <div className="alert" role="status">{state === "ios-install"
              ? "Sur iPhone, les notifications fonctionnent une fois STEP-Up ajouté à l’écran d’accueil : bouton Partager, puis « Sur l’écran d’accueil », et ouvrez STEP-Up depuis l’icône."
              : "Ce navigateur ne prend pas en charge les notifications push. Utilisez Chrome, Edge, Firefox ou Safari récent pour les recevoir sur cet appareil."}</div>
            <Button variant="ghost" className="btn-block" onClick={() => { sessionStorage.setItem(SKIP_KEY, me.id); setLater(true); }}>Continuer avec la cloche uniquement</Button>
          </>}
          <p className="ng-note">Vous pourrez couper les notifications d’un appareil en vous déconnectant.</p>
        </div>
      </div>
    </>
  );
}
