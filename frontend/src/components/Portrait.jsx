/* Portraits en cercle (CP, adjoint, direction) : photo privée lue par l'API, initiales à défaut, point vert si la personne est en ligne. */
import React, { useEffect, useRef, useState } from "react";
import { Button } from "./ui.jsx";
import { toast } from "./feedback.jsx";

const api = () => window.SUApi;
export const initials = (n) => String(n || "").split(/\s+/).filter(Boolean).map((x) => x[0]).join("").slice(0, 2).toUpperCase();

export function Portrait({ src, name, size = 96, online, empty }) {
  const [url, setUrl] = useState(null);
  useEffect(() => {
    setUrl(null); if (!src) return;
    let alive = true, u;
    api().blob(src).then((r) => { if (alive && r.ok) { u = URL.createObjectURL(r.blob); setUrl(u); } });
    return () => { alive = false; if (u) URL.revokeObjectURL(u); };
  }, [src]);
  return (
    <span className={`pt${empty ? " vide" : ""}`} style={{ "--s": `${size}px` }}>
      {url ? <img src={url} alt={name || ""} /> : <span aria-hidden="true" data-i18n-skip="">{empty ? "?" : initials(name)}</span>}
      {online && <i title="En ligne"><span className="sr">En ligne</span></i>}
    </span>
  );
}

/** Photo recadrée en carré et allégée avant l'envoi ; la recopie retire aussi le lieu et l'appareil écrits dans le fichier. */
export async function squarePhoto(file, side = 640) {
  const u = URL.createObjectURL(file);
  try {
    const img = await new Promise((ok, ko) => { const i = new Image(); i.onload = () => ok(i); i.onerror = ko; i.src = u; });
    const s = Math.min(img.naturalWidth, img.naturalHeight), c = document.createElement("canvas"); c.width = c.height = Math.min(side, s);
    // Un visage est plus souvent dans le haut d'une photo en hauteur.
    c.getContext("2d").drawImage(img, (img.naturalWidth - s) / 2, (img.naturalHeight - s) * (img.naturalHeight > img.naturalWidth ? 0.25 : 0.5), s, s, 0, 0, c.width, c.height);
    return await new Promise((ok) => c.toBlob(ok, "image/jpeg", 0.88));
  } finally { URL.revokeObjectURL(u); }
}

/** Choisir, changer ou retirer une photo. send(blob) et remove() rendent la réponse de l'API. */
export function PhotoPick({ src, name, size = 112, send, remove, onDone }) {
  const inp = useRef(null), [busy, setBusy] = useState(false);
  const pick = async (f) => {
    if (!f) return; setBusy(true);
    let r;
    try { r = await send(await squarePhoto(f)); } catch { r = { err: "Cette image ne s’ouvre pas : choisissez une photo JPEG, PNG ou WebP." }; }
    setBusy(false); inp.current.value = "";
    if (!r.ok) return toast(r.err, "err");
    toast("Photo enregistrée"); onDone(r.data);
  };
  const del = async () => { const r = await remove(); if (!r.ok && r.status !== 204) return toast(r.err, "err"); toast("Photo retirée"); onDone(r.data); };
  return (
    <div className="pt-pick"><Portrait src={src} name={name} size={size} />
      <div><Button variant="ghost" size="sm" icon="image" disabled={busy} onClick={() => inp.current.click()}>{busy ? "Envoi…" : src ? "Changer la photo" : "Ajouter une photo"}</Button>
        {src && <Button variant="quiet" size="sm" onClick={del}>Retirer la photo</Button>}
        <small className="muted">Le visage de face, bien éclairé. La photo est recadrée en carré.</small></div>
      <input ref={inp} type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(e) => pick(e.target.files[0])} /></div>
  );
}
