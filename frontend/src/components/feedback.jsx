import React, { useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore } from "react";
import { createPortal } from "react-dom";
import { Button, Icon } from "./ui.jsx";
import { Modal } from "./overlay.jsx";

/* Retours d'interface en React : notifications (toast), confirmation (confirmBox → Promise<boolean>)
   et menu contextuel (menu). Même signature que les anciens utilitaires de l’app vanilla ;
   l'affichage est assuré par <FeedbackHost />, monté une fois à la racine (main.jsx). */
let state = { toasts: [], dialogs: [], menu: null }, seq = 0;
const subs = new Set();
const set = (patch) => { state = { ...state, ...patch }; subs.forEach((f) => f()); };
const subscribe = (f) => { subs.add(f); return () => subs.delete(f); };

/** Notification courte (3,2 s). type : "" | "ok" | "err". Le message est du texte (jamais interprété comme HTML). */
export function toast(msg, type = "") {
  const id = ++seq; dispatchEvent(new CustomEvent("su:toast", { detail: type }));
  set({ toasts: [...state.toasts, { id, msg: String(msg ?? ""), type, out: false }] });
  setTimeout(() => {
    set({ toasts: state.toasts.map((t) => (t.id === id ? { ...t, out: true } : t)) });
    setTimeout(() => set({ toasts: state.toasts.filter((t) => t.id !== id) }), 300);
  }, 3200);
}
/** Boîte de confirmation : résout true (bouton principal) ou false (Annuler, Échap, clic extérieur). */
export function confirmBox(title, text, ok = "Confirmer", danger = false) {
  return new Promise((res) => set({ dialogs: [...state.dialogs, { id: ++seq, title, text, ok, danger, res }] }));
}
/** Menu contextuel ancré à un bouton : items = [{ label, icon, run, danger } | "-"]. */
export function menu(anchor, items) { set({ menu: { id: ++seq, anchor, items } }); }
const closeMenu = () => state.menu && set({ menu: null });

function Toasts({ list }) {
  return createPortal(
    <div className="toasts" aria-live="polite">{list.map((t) => (
      <div key={t.id} className={`toast ${t.type}${t.out ? " out" : ""}`} role={t.type === "err" ? "alert" : "status"}><i /><span>{t.msg}</span></div>
    ))}</div>, document.body);
}

function Confirm({ d }) {
  const close = (v) => { set({ dialogs: state.dialogs.filter((x) => x.id !== d.id) }); d.res(v); };
  return (
    <Modal onClose={() => close(false)} label={d.title}>
      <h3>{d.title}</h3><p>{d.text}</p>
      <div className="actions"><Button variant="quiet" onClick={() => close(false)}>Annuler</Button><Button variant={d.danger ? "danger" : "primary"} onClick={() => close(true)} data-autofocus>{d.ok}</Button></div>
    </Modal>
  );
}

function Menu({ m }) {
  const ref = useRef(null), [pos, setPos] = useState({ left: -9999, top: -9999 });
  useLayoutEffect(() => {
    const r = m.anchor.getBoundingClientRect(), el = ref.current, mw = el.offsetWidth, mh = el.offsetHeight;
    setPos({ left: Math.max(8, Math.min(innerWidth - mw - 8, r.right - mw)), top: r.bottom + mh + 8 > innerHeight ? r.top - mh - 6 : r.bottom + 6 });
    const first = el.querySelector("button"); if (first) first.focus({ preventScroll: true });
  }, [m.id]);
  useEffect(() => {
    const out = (e) => { if (ref.current && !ref.current.contains(e.target) && !e.target.closest("[data-menu]")) closeMenu(); };
    // capture : Échap ferme le menu sans fermer la modale ou le tiroir situé dessous
    const key = (e) => { if (e.key === "Escape") { e.stopPropagation(); closeMenu(); if (m.anchor.focus) m.anchor.focus(); } };
    document.addEventListener("click", out); document.addEventListener("keydown", key, true); addEventListener("scroll", closeMenu, true);
    return () => { document.removeEventListener("click", out); document.removeEventListener("keydown", key, true); removeEventListener("scroll", closeMenu, true); };
  }, [m.id]);
  return createPortal(
    <div ref={ref} className="menu" role="menu" style={pos}>
      {m.items.map((it, i) => (it === "-" ? <hr key={i} /> : (
        <button key={i} type="button" role="menuitem" className={it.danger ? "danger" : ""} onClick={() => { closeMenu(); it.run(); }}><Icon name={it.icon} />{it.label}</button>
      )))}
    </div>, document.body);
}

export function FeedbackHost() {
  const s = useSyncExternalStore(subscribe, () => state);
  return <>
    <Toasts list={s.toasts} />
    {s.dialogs.map((d) => <Confirm key={d.id} d={d} />)}
    {s.menu && <Menu key={s.menu.id} m={s.menu} />}
  </>;
}
