/* Partage d'une actualité ou d'une activité : WhatsApp, Facebook, X, Instagram, lien.
   Le lien partagé ouvre une page d'aperçu publique (titre, image, bouton) : /s/n/<id> ou /s/a/<CODE>.
   Chaque clic sur un réseau est compté par le serveur (POST /api/partages/). Instagram n'a pas de lien de
   partage web : sur téléphone, le menu de partage du téléphone ; sinon le lien est copié, à coller dans Instagram. */
import React, { useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { Icon } from "./ui.jsx";
import { toast } from "./feedback.jsx";

const api = () => window.SUApi;
const NETS = [
  ["whatsapp", "WhatsApp", "wa"], ["facebook", "Facebook", "fb"], ["x", "X", "x"], ["instagram", "Instagram", "ig"], ["lien", "Copier le lien", "ln"],
];
const GLYPH = {
  wa: <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3a9 9 0 0 0-7.8 13.5L3 21l4.6-1.2A9 9 0 1 0 12 3z" /><path d="M8.5 8.8c.2-.6.6-.7 1-.7h.5l.9 2.1-.6.8c.5 1 1.3 1.8 2.3 2.4l.8-.6 2.1.9v.6c0 .4-.2.8-.7 1-.6.3-1.6.2-2.9-.4a8 8 0 0 1-3.2-3.2c-.5-1.2-.6-2.3-.2-2.9z" /></svg>,
  fb: <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14 8h2.5V4.5H14c-2.2 0-3.8 1.7-3.8 3.9V10H8v3.5h2.2V21h3.5v-7.5H16l.5-3.5h-2.8V8.6c0-.4.2-.6.3-.6z" /></svg>,
  x: <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 4l16 16M20 4L4 20" /></svg>,
  ig: <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="3.5" width="17" height="17" rx="5" /><circle cx="12" cy="12" r="4" /><circle cx="17.2" cy="6.8" r="0.6" /></svg>,
  ln: <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1" /><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1" /></svg>,
};
export const shareLink = (kind, target) => `${location.origin}/s/${kind === "actualite" ? "n" : "a"}/${String(target).replace(/^sn-/, "")}`;
const fmtN = (n) => (n >= 1000 ? (n / 1000).toFixed(1).replace(".0", "").replace(".", ",") + " k" : String(n || 0));

/** Bouton « Partager · N » et son panneau (au clic, juste à côté). */
export default function ShareButton({ kind, target, title, text = "", count = 0, detail = null, size = "sm", onCount }) {
  const [open, setOpen] = useState(false), [n, setN] = useState(count), [by, setBy] = useState(detail), [pos, setPos] = useState(null), ref = useRef(null), panel = useRef(null);
  useEffect(() => setN(count), [count]);
  useEffect(() => {
    if (!open) return undefined;
    const close = (e) => { if (ref.current && !ref.current.contains(e.target) && !(panel.current && panel.current.contains(e.target))) setOpen(false); };
    const esc = (e) => { if (e.key === "Escape") setOpen(false); };
    const away = () => setOpen(false);
    document.addEventListener("pointerdown", close); document.addEventListener("keydown", esc); window.addEventListener("resize", away);
    return () => { document.removeEventListener("pointerdown", close); document.removeEventListener("keydown", esc); window.removeEventListener("resize", away); };
  }, [open]);
  // Panneau posé au-dessus de la page (les cartes coupent ce qui dépasse) : au-dessus du bouton, ou dessous s'il manque de place.
  useLayoutEffect(() => {
    if (!open || !ref.current) return;
    const place = () => {
      const b = ref.current.getBoundingClientRect(), h = panel.current ? panel.current.offsetHeight : 230, w = Math.min(300, window.innerWidth - 16);
      const left = Math.max(8, Math.min(b.right - w, window.innerWidth - w - 8));
      const top = b.top - h - 8 >= 8 ? b.top - h - 8 : b.bottom + 8;
      setPos({ left, top, width: w });
    };
    place();
    const t = requestAnimationFrame(place);
    window.addEventListener("scroll", place, true);
    return () => { cancelAnimationFrame(t); window.removeEventListener("scroll", place, true); };
  }, [open]);
  const url = shareLink(kind, target), msg = `${title}${text ? " · " + text : ""}`;
  async function count1(network) {
    if (!api()) return;
    const r = await api().send("POST", "/partages/", { kind, target, network });
    if (r.ok) { setN(r.data.total); if (r.data.by_network) setBy(r.data.by_network); if (onCount) onCount(r.data.total); }
  }
  async function go(net) {
    const enc = encodeURIComponent;
    if (net === "whatsapp") window.open(`https://wa.me/?text=${enc(msg + "\n" + url)}`, "_blank", "noopener");
    else if (net === "facebook") window.open(`https://www.facebook.com/sharer/sharer.php?u=${enc(url)}`, "_blank", "noopener,width=640,height=560");
    else if (net === "x") window.open(`https://twitter.com/intent/tweet?text=${enc(msg)}&url=${enc(url)}`, "_blank", "noopener,width=640,height=520");
    else if (net === "instagram" || net === "autre") {
      if (navigator.share) { try { await navigator.share({ title, text: msg, url }); } catch { return; } }
      else { await copy(); toast(net === "instagram" ? "Lien copié : collez-le dans votre story ou votre message Instagram" : "Lien copié"); }
    } else { await copy(); toast("Lien copié"); }
    count1(net);
    setOpen(false);
  }
  async function copy() { try { await navigator.clipboard.writeText(url); } catch { window.prompt("Lien à copier", url); } }
  return (
    <span className="sh-wrap" ref={ref} onClick={(e) => e.stopPropagation()}>
      <button type="button" className={`sh-btn ${size}${open ? " on" : ""}`} aria-expanded={open} aria-haspopup="true" onClick={() => setOpen(!open)}>
        <Icon name="send" />Partager{n > 0 && <em>{fmtN(n)}</em>}</button>
      {open && createPortal(<div ref={panel} className="sh-panel" role="menu" aria-label="Partager" style={pos ? { position: "fixed", left: pos.left, top: pos.top, width: pos.width, bottom: "auto", right: "auto" } : { position: "fixed", visibility: "hidden" }} onClick={(e) => e.stopPropagation()}>
        <span className="eyebrow">Partager sur</span>
        <div className="sh-nets">{NETS.map(([k, l, c]) => <button key={k} type="button" role="menuitem" className={`sh-net ${c}`} onClick={() => go(k)}><span className="sh-ic">{GLYPH[c]}</span>{l}</button>)}
          {navigator.share && <button type="button" role="menuitem" className="sh-net more" onClick={() => go("autre")}><span className="sh-ic"><Icon name="dots" /></span>Autre application</button>}</div>
        <div className="sh-foot">{n > 0 ? <>Partagé {n} fois</> : "Soyez le premier à partager"}
          {by && n > 0 && <span className="sh-by">{NETS.filter(([k]) => by[k]).map(([k, l]) => `${l.replace("Copier le lien", "Lien")} ${by[k]}`).join(" · ")}</span>}</div>
      </div>, document.body)}
    </span>
  );
}
