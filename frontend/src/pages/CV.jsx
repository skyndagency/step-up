import React, { createContext, useContext, useEffect, useLayoutEffect, useReducer, useRef, useState } from "react";
import { Button, PhoneInput } from "../components/ui.jsx";
import { Modal } from "../components/overlay.jsx";
import { COLORS, CVSheet, PHOTO, SECTIONS, TEMPLATES, clampCrop, cropSize, cropStyle, uid } from "../lib/cvcore.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { printNode } from "../lib/print.jsx";
import { LOC } from "../lib/format.js";

/* Éditeur de CV split-screen (ex-js/cv-editor.js) : formulaire à gauche, aperçu A4 en direct à droite. */
const QR_LIB = "https://cdnjs.cloudflare.com/ajax/libs/qrcode-generator/1.4.4/qrcode.min.js";
const P = {
  grip: <><circle cx="9" cy="6" r="1.2" /><circle cx="15" cy="6" r="1.2" /><circle cx="9" cy="12" r="1.2" /><circle cx="15" cy="12" r="1.2" /><circle cx="9" cy="18" r="1.2" /><circle cx="15" cy="18" r="1.2" /></>,
  eye: <><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z" /><circle cx="12" cy="12" r="3" /></>,
  eyeoff: <path d="M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c6.5 0 10 7 10 7a17 17 0 0 1-3.2 4.1M6.6 6.6C3.8 8.4 2 12 2 12s3.5 7 10 7c1.8 0 3.4-.5 4.8-1.3M9.9 9.9a3 3 0 0 0 4.2 4.2" />,
  up: <path d="M6 15l6-6 6 6" />, down: <path d="M6 9l6 6 6-6" />, chev: <path d="M6 9l6 6 6-6" />,
  trash: <path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13" />, plus: <path d="M12 5v14M5 12h14" />, minus: <path d="M5 12h14" />,
  upload: <path d="M12 16V4M7 9l5-5 5 5M5 20h14" />, crop: <path d="M6 2v16h16M2 6h16v16" />,
  user: <><circle cx="12" cy="8" r="4" /><path d="M4 21c0-4 4-6 8-6s8 2 8 6" /></>,
  share: <><circle cx="18" cy="5" r="2.5" /><circle cx="6" cy="12" r="2.5" /><circle cx="18" cy="19" r="2.5" /><path d="M8.2 10.8l7.6-4.4M8.2 13.2l7.6 4.4" /></>,
  pdf: <><path d="M6 2h9l5 5v15H6z" /><path d="M14 2v6h6M9 14h6M9 18h4" /></>, hist: <><path d="M3 12a9 9 0 1 0 3-6.7L3 8" /><path d="M3 3v5h5M12 7v5l3 2" /></>,
  check: <path d="M5 12.5l4.5 4.5L19 7" />, copy: <><rect x="8" y="8" width="12" height="12" rx="1" /><path d="M16 8V5a1 1 0 0 0-1-1H5a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h3" /></>,
  ext: <path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5" />, dl: <path d="M12 4v11M7 10l5 5 5-5M5 20h14" />,
};
const Ic = ({ n }) => <svg className="ico" viewBox="0 0 24 24" aria-hidden="true">{P[n]}</svg>;
const hhmm = (d) => new Date(d).toLocaleTimeString(LOC(), { hour: "2-digit", minute: "2-digit" });
const move = (arr, i, d) => { const j = i + d; if (j < 0 || j >= arr.length) return false; [arr[i], arr[j]] = [arr[j], arr[i]]; return true; };
const hasContent = (it) => Object.entries(it).some(([k, x]) => !["id", "visible", "current", "level"].includes(k) && String(x || "").trim());
function itemLabel(key, it) {
  const F = SECTIONS[key].fields, a = it[F[0][0]], b = it[F[1][0]];
  return <>{a || "Nouvelle entrée"}{b && typeof b !== "number" ? <small>{b}</small> : typeof b === "number" ? <small>{b}/5</small> : null}</>;
}
const Handle = ({ k, onArm, dragging }) => <span className="handle" title="Glisser pour réorganiser" onPointerDown={() => onArm(k)} onPointerUp={() => !dragging.current && onArm(null)}><Ic n="grip" /></span>;

/* ═════ champs liés au CV (composants stables, état partagé par contexte) ═════ */
const Ctx = createContext(null);
function getBind(cv, bind) {
  if (bind.startsWith("s:")) { const [, key, id, f] = bind.split(":"); const it = cv.sections.find((s) => s.key === key).items.find((x) => x.id === id); return it ? it[f] : ""; }
  return bind.split(".").reduce((o, k) => (o == null ? o : o[k]), cv);
}
function setBind(cv, bind, value) {
  if (bind.startsWith("s:")) { const [, key, id, f] = bind.split(":"); const it = cv.sections.find((s) => s.key === key).items.find((x) => x.id === id); if (it) it[f] = value; return; }
  const path = bind.split("."); let o = cv; while (path.length > 1) o = o[path.shift()]; o[path[0]] = value;
}
function Field({ label, bind, type = "text", opts, disabled }) {
  const { cv, change } = useContext(Ctx), value = getBind(cv, bind), id = "f" + bind.replace(/[^a-z0-9]/gi, "_");
  const on = (v) => { setBind(cv, bind, v); change(); };
  if (type === "tel") return <PhoneInput id={id} label={label} value={value || ""} onChange={on} />;
  if (type === "textarea") return <div className="field"><label htmlFor={id}>{label}</label><textarea className="input" id={id} rows={4} value={value ?? ""} onChange={(e) => on(e.target.value)} /></div>;
  if (type === "check") return <label className="check"><input type="checkbox" checked={!!value} onChange={(e) => on(e.target.checked)} />{label}</label>;
  if (type === "select") return <div className="field"><label htmlFor={id}>{label}</label><select className="input" id={id} value={value || ""} onChange={(e) => on(e.target.value)}><option value="">—</option>{opts.map((o) => <option key={o}>{o}</option>)}</select></div>;
  if (type === "level") return <div className="field"><span className="flabel">{label}</span><div className="lvl" role="radiogroup" aria-label={label}>{[1, 2, 3, 4, 5].map((n) => <button key={n} type="button" role="radio" aria-checked={+value === n} className={n <= +value ? "on" : ""} onClick={() => on(n)}>{n}</button>)}</div></div>;
  return <div className="field"><label htmlFor={id}>{label}</label><input className="input" id={id} type={type} value={value ?? ""} disabled={disabled} placeholder={type === "url" ? "https://" : undefined} onChange={(e) => on(e.target.value)} /></div>;
}
function ItemFields({ k, it }) {
  const F = SECTIONS[k].fields, out = [];
  for (let i = 0; i < F.length; i++) {
    const [f, label, type, opts] = F[i], b = `s:${k}:${it.id}:${f}`;
    if (f === "start" && F[i + 1] && F[i + 1][0] === "end") {
      out.push(<div key={f} className="g2"><Field label={label} bind={b} type="month" /><Field label={F[i + 1][1]} bind={`s:${k}:${it.id}:end`} type="month" disabled={!!it.current} /></div>); i++; continue;
    }
    out.push(<Field key={f} label={label} bind={b} type={type} opts={opts} />);
  }
  return out;
}

export default function CVEditor() {
  const SU = window.SU;
  const cvRef = useRef(null); if (!cvRef.current) cvRef.current = SU.CV.mine();
  const cv = cvRef.current;
  const [, bump] = useReducer((x) => x + 1, 0);
  const [open, setOpen] = useState(() => new Set(["photo", "perso"]));
  const [st, setSt] = useState(() => (cv.updated_at ? ["saved", null] : ["dirty", "Pas encore enregistré"]));
  const [phErr, setPhErr] = useState(""), [crop, setCrop] = useState(null), [modal, setModal] = useState(null), [arm, setArm] = useState(null), [dropPh, setDropPh] = useState(false);
  const timer = useRef(0), pending = useRef(false), fileIn = useRef(null), edRef = useRef(null), focusSel = useRef(null), drag = useRef(null), scaleRef = useRef(null);
  const statusText = st[1] || (st[0] === "dirty" ? "Modifications non enregistrées" : st[0] === "saving" ? "Enregistrement…" : cv.updated_at ? "Enregistré à " + hhmm(cv.updated_at) : "Pas encore enregistré");

  /* ═════ sauvegarde ═════ */
  function persist(manual) {
    clearTimeout(timer.current); pending.current = false;
    const r = SU.CV.save(cvRef.current, { manual });
    if (!r.ok) { setSt(["error", r.err]); toast(r.err, "err"); return null; }
    cvRef.current.updated_at = r.cv.updated_at; cvRef.current.version = r.cv.version;
    return r.cv;
  }
  function autosave() { setSt(["saving", null]); if (persist(false)) setTimeout(() => setSt(["saved", null]), 250); }
  function dirty() { pending.current = true; setSt(["dirty", null]); bump(); clearTimeout(timer.current); timer.current = setTimeout(autosave, 900); }
  const flush = () => { if (pending.current) persist(false); };
  // Formation ajoutée au CV depuis la proposition de la Coordination : l'éditeur reprend la nouvelle version.
  useEffect(() => { const f = () => { cvRef.current = SU.CV.mine(); setSt(["saved", null]); bump(); }; addEventListener("su:cv-updated", f); return () => removeEventListener("su:cv-updated", f); }, []); // eslint-disable-line
  useEffect(() => { addEventListener("beforeunload", flush); return () => { removeEventListener("beforeunload", flush); flush(); }; }, []); // eslint-disable-line
  useEffect(() => { if (focusSel.current && edRef.current) { const f = edRef.current.querySelector(focusSel.current); focusSel.current = null; if (f) { f.focus(); f.scrollIntoView({ block: "nearest", behavior: "smooth" }); } } });

  const toggle = (k) => { const n = new Set(open), was = n.has(k); was ? n.delete(k) : n.add(k); setOpen(n); if (!was && k !== "photo" && k !== "perso" && !k.includes(":")) focusSel.current = `[data-key="${k}"] .itm-b .input`; };
  const sec = (key) => cv.sections.find((s) => s.key === key);

  /* ═════ photo passeport : import, contrôle, recadrage ═════ */
  const showErr = (msg) => { setPhErr(msg); setOpen((o) => new Set(o).add("photo")); if (msg) toast(msg, "err"); };
  const pickFile = () => { fileIn.current.value = ""; fileIn.current.click(); };
  const photoAction = () => { if (SU.CV.photoSrc(cv.passport_photo_url) && cv.passport_crop_data) recrop(); else pickFile(); };
  const loadImg = (src) => new Promise((res, rej) => { const i = new Image(); i.onload = () => res(i); i.onerror = rej; i.src = src; });
  async function handleFile(file) {
    if (!file) return;
    if (!PHOTO.types.includes(file.type)) return showErr(`Format non accepté (${file.type || "inconnu"}) : utilisez une image JPG, PNG ou WebP.`);
    if (file.size > PHOTO.maxBytes) return showErr(`Image trop lourde (${(file.size / 1048576).toFixed(1)} Mo) : 5 Mo maximum.`);
    const url = URL.createObjectURL(file); let img;
    try { img = await loadImg(url); } catch (_) { URL.revokeObjectURL(url); return showErr("Image illisible ou endommagée."); }
    const w0 = img.naturalWidth, h0 = img.naturalHeight;
    if (w0 < PHOTO.minW || h0 < PHOTO.minH) { URL.revokeObjectURL(url); return showErr(`Image trop petite (${w0} × ${h0} px) : 300 × 400 px minimum pour une impression nette.`); }
    // Réduction à 1400 px max et réencodage JPEG : poids maîtrisé et métadonnées (EXIF, GPS) supprimées.
    const k = Math.min(1, 1400 / Math.max(w0, h0)), w = Math.round(w0 * k), h = Math.round(h0 * k);
    const cnv = document.createElement("canvas"); cnv.width = w; cnv.height = h;
    const g = cnv.getContext("2d"); g.fillStyle = "#fff"; g.fillRect(0, 0, w, h); g.imageSmoothingQuality = "high"; g.drawImage(img, 0, 0, w, h);
    URL.revokeObjectURL(url);
    const data = cnv.toDataURL("image/jpeg", 0.88);
    setCrop({ src: data, w, h, crop: { zoom: 1, cx: 0.5, cy: h / w > 1.4 ? 0.4 : 0.5 }, isNew: true, done: async (c) => {
      const r = await SU.CV.putPhoto(data); if (!r.ok) return showErr(r.err);
      cv.passport_photo_url = r.url; cv.passport_crop_data = c; cv.show_passport_photo = true; setPhErr("");
      setOpen((o) => new Set(o).add("photo")); dirty(); flashPhoto(); toast("Photo passeport ajoutée");
    } });
  }
  function recrop() {
    const src = SU.CV.photoSrc(cv.passport_photo_url), c = cv.passport_crop_data; if (!src || !c) return;
    setCrop({ src, w: c.w, h: c.h, crop: c, isNew: false, done: (nc) => { cv.passport_crop_data = nc; dirty(); flashPhoto(); toast("Cadrage mis à jour"); } });
  }
  function flashPhoto() { setTimeout(() => { const s = scaleRef.current; if (!s) return; s.classList.remove("pv-sheet-hl"); void s.offsetWidth; s.classList.add("pv-sheet-hl"); }, 60); }

  /* ═════ export PDF, versions ═════ */
  function exportPDF() { flush(); printNode(<CVSheet cv={cv} photoSrc={SU.CV.photoSrc(cv.passport_photo_url)} placeholder={false} />, "CV - " + (cv.personal.full_name || "STEP-Up")); }
  function restore(n) {
    const r = SU.CV.restore(n); if (!r.ok) return toast(r.err, "err");
    cvRef.current = r.cv; setSt(["saved", null]); bump(); toast(`Version ${n} restaurée (nouvelle version ${r.cv.version})`);
  }

  /* ═════ glisser-déposer (sections et entrées) ═════ */
  function onDragOver(e, list, key) {
    const d = drag.current; if (!d || d.list !== list) return;
    e.preventDefault(); if (d.key === key) return;
    const arr = list === "secs" ? cv.sections : sec(list).items, id = (x) => (list === "secs" ? x.key : x.id);
    const r = e.currentTarget.getBoundingClientRect(), after = e.clientY > r.top + r.height / 2;
    const [m] = arr.splice(arr.findIndex((x) => id(x) === d.key), 1); let to = arr.findIndex((x) => id(x) === key); if (after) to++;
    arr.splice(to, 0, m); bump();
  }
  const dndProps = (list, key) => ({
    "data-dnd": "", "data-key": key, draggable: arm === key,
    onDragStart: (e) => { if (arm !== key) return; e.stopPropagation(); drag.current = { list, key }; e.dataTransfer.effectAllowed = "move"; try { e.dataTransfer.setData("text/plain", key); } catch (_) {} const t = e.currentTarget; setTimeout(() => t.classList.add("dragging")); },
    onDragOver: (e) => { e.stopPropagation(); onDragOver(e, list, key); },
    onDrop: (e) => { if (drag.current) e.preventDefault(); },
    onDragEnd: (e) => { e.stopPropagation(); e.currentTarget.classList.remove("dragging"); if (drag.current) { drag.current = null; setArm(null); dirty(); } },
  });

  const src = SU.CV.photoSrc(cv.passport_photo_url), has = !!(src && cv.passport_crop_data), b = (k) => "personal." + k;
  return (
    <Ctx.Provider value={{ cv, change: dirty }}>
      <div className="view flush">
        <div className="cvx">
          <h1 className="sr-only">Mon CV en ligne</h1>
          <div className="cvx-bar">
            <div className="grp"><span className="lbl">Modèle</span><div className="seg" role="group" aria-label="Modèle de CV">{Object.entries(TEMPLATES).map(([k, l]) => <button key={k} type="button" aria-pressed={cv.template === k} onClick={() => { cv.template = k; dirty(); }}>{l}</button>)}</div></div>
            <div className="grp"><span className="lbl">Couleur</span><div className="sw">{COLORS.map((c) => <button key={c} type="button" style={{ background: c }} aria-label={`Couleur ${c}`} aria-pressed={c.toLowerCase() === (cv.color || "").toLowerCase()} onClick={() => { cv.color = c; dirty(); }} />)}
              <label title="Couleur personnalisée"><input type="color" aria-label="Couleur personnalisée" value={cv.color || "#533afd"} onChange={(e) => { cv.color = e.target.value; dirty(); }} /></label></div></div>
            <span className="sp" />
            <span className={`status ${st[0]}`} role="status"><i /><span>{statusText}</span></span>
            <Button variant="quiet" size="sm" onClick={() => { flush(); setModal("hist"); }}><Ic n="hist" />Versions</Button>
            <Button variant="quiet" size="sm" onClick={() => { flush(); setModal("share"); }}><Ic n="share" />Partager</Button>
            <Button variant="ghost" size="sm" onClick={exportPDF}><Ic n="pdf" />Exporter en PDF</Button>
            <Button size="sm" onClick={() => { setSt(["saving", null]); const r = persist(true); if (r) { setTimeout(() => setSt(["saved", null]), 250); toast(`CV mis à jour · version ${r.version}`); } }}><Ic n="check" />Mettre à jour mon CV</Button>
          </div>
          <div className="cvx-ed" ref={edRef}>
            <section className="pnl" data-k="photo"><div className="pnl-h"><h3>Photo passeport</h3><button type="button" className="mini chev" aria-expanded={open.has("photo")} aria-label="Déplier" onClick={() => toggle("photo")}><Ic n="chev" /></button></div>
              {open.has("photo") && <div className="pnl-b">
                <div className="ph-zone">
                  <div className={`ph-frame${has ? "" : " empty"}${cv.show_passport_photo ? "" : " hidden-ph"}${dropPh ? " drop" : ""}`} role="button" tabIndex={0} aria-label={has ? "Recadrer la photo passeport" : "Importer une photo passeport"} style={{ borderRadius: cv.photo_frame === "rounded" ? "10px" : "0" }}
                    onClick={photoAction} onKeyDown={(e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); photoAction(); } }}
                    onDragOver={(e) => { if (!drag.current && e.dataTransfer.types.includes("Files")) { e.preventDefault(); setDropPh(true); } }} onDragLeave={() => setDropPh(false)}
                    onDrop={(e) => { if (!drag.current && e.dataTransfer.files.length) { e.preventDefault(); setDropPh(false); handleFile(e.dataTransfer.files[0]); } }}>
                    {has ? <img src={src} alt="" style={cropStyle(cv.passport_crop_data)} /> : <><Ic n="user" /><b>Photo passeport</b><small>35 × 45 mm</small></>}
                  </div>
                  <div style={{ display: "grid", gap: 10 }}>
                    <div className="ph-acts">{has ? <>
                      <Button variant="ghost" size="sm" onClick={recrop}><Ic n="crop" />Recadrer</Button><Button variant="quiet" size="sm" onClick={pickFile}><Ic n="upload" />Remplacer</Button>
                      <Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={async () => { if (!(await confirmBox("Supprimer la photo passeport ?", "Elle sera retirée du CV. Pour la cacher sans la supprimer, décochez plutôt « Afficher la photo ».", "Supprimer", true))) return; cv.passport_photo_url = null; cv.passport_crop_data = null; setPhErr(""); dirty(); toast("Photo supprimée"); }}><Ic n="trash" />Supprimer</Button></>
                      : <Button size="sm" onClick={pickFile}><Ic n="upload" />Importer une photo</Button>}</div>
                    <p className="ph-note">Portrait 3:4 (35 × 45 mm), fond clair, visage de face. JPG, PNG ou WebP · 5 Mo max · 300 × 400 px min. Déposez aussi l’image sur le cadre.</p>
                    {phErr && <div className="alert err" role="alert">{phErr}</div>}
                  </div>
                </div>
                <div className="ph-opts"><Field label="Afficher la photo sur le CV" bind="show_passport_photo" type="check" />
                  <span className="seg" role="group" aria-label="Forme du cadre">{[["rect", "Rectangulaire"], ["rounded", "Coins arrondis"]].map(([k, l]) => <button key={k} type="button" aria-pressed={k === "rounded" ? cv.photo_frame === "rounded" : cv.photo_frame !== "rounded"} onClick={() => { cv.photo_frame = k; dirty(); }}>{l}</button>)}</span></div>
              </div>}
            </section>
            <section className="pnl" data-k="perso"><div className="pnl-h"><h3>Informations générales</h3><button type="button" className="mini chev" aria-expanded={open.has("perso")} aria-label="Déplier" onClick={() => toggle("perso")}><Ic n="chev" /></button></div>
              {open.has("perso") && <div className="pnl-b">
                <Field label="Nom complet" bind={b("full_name")} /><Field label="Titre professionnel" bind={b("title")} /><Field label="Profil / résumé" bind={b("summary")} type="textarea" />
                <div className="g2"><Field label="Téléphone" bind={b("phone")} type="tel" /><Field label="E-mail" bind={b("email")} type="email" /></div>
                <div className="g2"><Field label="Ville" bind={b("city")} /><Field label="Pays" bind={b("country")} /></div>
                <Field label="LinkedIn" bind={b("linkedin")} type="url" />
                <div className="g2"><Field label="GitHub" bind={b("github")} type="url" /><Field label="Portfolio" bind={b("portfolio")} type="url" /></div>
              </div>}
            </section>
            <div className="cvx-secs" style={{ display: "grid", gap: 12 }}>
              {cv.sections.map((s, i) => {
                const m = SECTIONS[s.key], isOpen = open.has("s:" + s.key), last = cv.sections.length - 1;
                return (
                  <section key={s.key} className={`pnl${s.visible ? "" : " off"}`} {...dndProps("secs", s.key)}>
                    <div className="pnl-h"><Handle k={s.key} onArm={setArm} dragging={drag} />
                      <h3>{m.title}<span className="cnt">{s.items.length}</span></h3>
                      <button type="button" className="mini" title={s.visible ? "Masquer la section" : "Afficher la section"} aria-pressed={!s.visible} onClick={() => { s.visible = !s.visible; toast(s.visible ? "Section affichée" : "Section masquée (rien n’est supprimé)"); dirty(); }}><Ic n={s.visible ? "eye" : "eyeoff"} /></button>
                      <button type="button" className="mini" disabled={i === 0} aria-label="Monter la section" onClick={() => { move(cv.sections, i, -1); dirty(); }}><Ic n="up" /></button>
                      <button type="button" className="mini" disabled={i === last} aria-label="Descendre la section" onClick={() => { move(cv.sections, i, 1); dirty(); }}><Ic n="down" /></button>
                      <button type="button" className="mini chev" aria-expanded={isOpen} aria-label="Déplier" onClick={() => toggle("s:" + s.key)}><Ic n="chev" /></button>
                    </div>
                    {isOpen && <div className="pnl-b"><div className="itms">{s.items.map((it, k) => {
                      const on = it.visible !== false, itOpen = open.has(it.id), lastI = s.items.length - 1;
                      return (
                        <div key={it.id} className={`itm${on ? "" : " off"}`} {...dndProps(s.key, it.id)}>
                          <div className="itm-h"><Handle k={it.id} onArm={setArm} dragging={drag} />
                            <span className="t" onClick={() => toggle(it.id)}>{itemLabel(s.key, it)}</span>
                            <button type="button" className="mini" title={on ? "Masquer cette entrée" : "Afficher cette entrée"} aria-pressed={!on} onClick={() => { it.visible = it.visible === false; dirty(); }}><Ic n={on ? "eye" : "eyeoff"} /></button>
                            <button type="button" className="mini" disabled={k === 0} aria-label="Monter" onClick={() => { move(s.items, k, -1); dirty(); }}><Ic n="up" /></button>
                            <button type="button" className="mini" disabled={k === lastI} aria-label="Descendre" onClick={() => { move(s.items, k, 1); dirty(); }}><Ic n="down" /></button>
                            <button type="button" className="mini danger" aria-label="Supprimer" onClick={async () => {
                              if (hasContent(it) && !(await confirmBox("Supprimer cette entrée ?", `« ${it[m.fields[0][0]] || "Entrée"} » sera supprimée du CV. Pour la garder sans l’afficher, utilisez plutôt l’œil.`, "Supprimer", true))) return;
                              s.items.splice(s.items.indexOf(it), 1); setOpen((o) => { const n = new Set(o); n.delete(it.id); return n; }); dirty();
                            }}><Ic n="trash" /></button>
                            <button type="button" className="mini chev" aria-expanded={itOpen} aria-label="Modifier" onClick={() => toggle(it.id)}><Ic n="chev" /></button>
                          </div>
                          {itOpen && <div className="itm-b"><ItemFields k={s.key} it={it} /></div>}
                        </div>);
                    })}</div>
                      <button type="button" className="add" onClick={() => { const it = { id: uid(), visible: true }; m.fields.forEach(([f, , t]) => (it[f] = t === "check" ? false : t === "level" ? 3 : "")); s.items.push(it); setOpen((o) => new Set(o).add(it.id)); focusSel.current = `[data-key="${it.id}"] .itm-b .input`; dirty(); }}><Ic n="plus" />{m.add}</button>
                    </div>}
                  </section>);
              })}
            </div>
          </div>
          <Preview cv={cv} scaleRef={scaleRef} onPhoto={photoAction} />
        </div>
        <input ref={fileIn} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(e) => handleFile(e.target.files[0])} />
        {crop && <Cropper {...crop} onClose={() => setCrop(null)} />}
        {modal === "share" && <ShareModal onClose={() => setModal(null)} />}
        {modal === "hist" && <HistoryModal onClose={() => setModal(null)} onRestore={async (n) => { setModal(null); if (await confirmBox(`Restaurer la version ${n} ?`, "Le contenu actuel sera remplacé. Il reste récupérable : une nouvelle version est créée.", "Restaurer")) restore(n); }} />}
      </div>
    </Ctx.Provider>
  );
}

/* ═════ aperçu A4 en direct, avec sauts de page ═════ */
function Preview({ cv, scaleRef, onPhoto }) {
  const pvRef = useRef(null), [meta, setMeta] = useState({ s: 1, h: 0, pages: 1 });
  // Hauteur / nombre de pages : mesurés après chaque rendu (le contenu du CV change).
  // Échelle : seulement sur redimensionnement du panneau, décalée d'une image — elle modifie la largeur observée
  // et provoquerait sinon une boucle de rendus (« Maximum update depth » / « ResizeObserver loop »).
  const measure = (withScale) => {
    const pv = pvRef.current, sc = scaleRef.current; if (!pv || !sc || !sc.firstElementChild) return;
    const h = sc.firstElementChild.offsetHeight, pages = Math.max(1, Math.ceil((h - 4) / 1123));
    const s = withScale ? Math.round(Math.min(1, Math.max(0.1, (pv.clientWidth - 48) / 794)) * 1000) / 1000 : null;
    setMeta((m) => { const ns = s ?? m.s; return m.s === ns && m.h === h && m.pages === pages ? m : { s: ns, h, pages }; });
  };
  useLayoutEffect(() => measure(false));
  useEffect(() => { let raf = requestAnimationFrame(() => measure(true)); const ro = new ResizeObserver(() => { cancelAnimationFrame(raf); raf = requestAnimationFrame(() => measure(true)); }); ro.observe(pvRef.current); return () => { ro.disconnect(); cancelAnimationFrame(raf); }; }, []); // eslint-disable-line
  return (
    <div className="cvx-pv" ref={pvRef}>
      <div className="pv-meta"><span>Aperçu en direct · {TEMPLATES[cv.template] || TEMPLATES.moderne} · A4</span><span>{meta.pages} page{meta.pages > 1 ? "s" : ""}</span></div>
      <div className="pv-fit" style={{ width: 794 * meta.s, height: meta.h * meta.s }}>
        <div className="pv-scale" ref={scaleRef} style={{ transform: `scale(${meta.s})` }}><CVSheet cv={cv} photoSrc={window.SU.CV.photoSrc(cv.passport_photo_url)} placeholder onPhoto={onPhoto} /></div>
        {[...Array(meta.pages - 1)].map((_, i) => <div key={i} className="pg-break" style={{ top: 1123 * (i + 1) * meta.s }}><span>Page {i + 2}</span></div>)}
      </div>
    </div>
  );
}

/* ═════ recadrage de la photo (3:4) ═════ */
function Cropper({ src, w, h, crop, isNew, done, onClose }) {
  const [c, setC] = useState(() => clampCrop({ zoom: 1, cx: 0.5, cy: 0.5, ...crop, w, h })), init = useRef(c), stage = useRef(null), start = useRef(null);
  const upd = (patch) => setC((x) => clampCrop({ ...x, ...(typeof patch === "function" ? patch(x) : patch) }));
  useEffect(() => {
    const el = stage.current, t = setTimeout(() => el && el.focus(), 100);
    const wheel = (e) => { e.preventDefault(); upd((x) => ({ zoom: x.zoom * Math.exp(-e.deltaY * 0.0015) })); };
    el.addEventListener("wheel", wheel, { passive: false });
    return () => { clearTimeout(t); el.removeEventListener("wheel", wheel); };
  }, []); // eslint-disable-line
  const style = cropStyle(c), endDrag = (e) => { start.current = null; e.currentTarget.classList.remove("grabbing"); };
  return (
    <Modal className="crop-modal" onClose={onClose} label="Cadrer la photo passeport">
      <h3>{isNew ? "Cadrer la photo passeport" : "Réajuster le cadrage"}</h3>
      <p style={{ margin: "8px 0 0" }}>Visage dans l’ovale, haut des épaules visible en bas du cadre.</p>
      <div className="crop-wrap">
        <div ref={stage} className="crop-stage" tabIndex={0} role="application" aria-label="Zone de recadrage. Flèches pour déplacer, plus et moins pour zoomer."
          onPointerDown={(e) => { start.current = { x: e.clientX, y: e.clientY, cx: c.cx, cy: c.cy }; e.currentTarget.setPointerCapture(e.pointerId); e.currentTarget.classList.add("grabbing"); }}
          onPointerMove={(e) => { const s0 = start.current; if (!s0) return; const r = stage.current.getBoundingClientRect(), { wp, hp } = cropSize(c); upd({ cx: s0.cx - (e.clientX - s0.x) / ((r.width * wp) / 100), cy: s0.cy - (e.clientY - s0.y) / ((r.height * hp) / 100) }); }}
          onPointerUp={endDrag} onPointerCancel={endDrag}
          onKeyDown={(e) => { const step = 0.01 / c.zoom, k = e.key; let p = null;
            if (k === "ArrowLeft") p = { cx: c.cx - step }; else if (k === "ArrowRight") p = { cx: c.cx + step }; else if (k === "ArrowUp") p = { cy: c.cy - step }; else if (k === "ArrowDown") p = { cy: c.cy + step };
            else if (k === "+" || k === "=") p = { zoom: c.zoom * 1.05 }; else if (k === "-") p = { zoom: c.zoom / 1.05 }; else return;
            e.preventDefault(); upd(p); }}>
          <img src={src} alt="" draggable="false" style={style} /><div className="crop-grid" />
          <div className="crop-guide"><span className="lbl">Repère visage</span><i className="oval" /><i className="chin" /></div>
        </div>
        <div className="crop-side"><b style={{ fontWeight: 400, color: "var(--ink)" }}>Aperçu sur le CV</b><div className="crop-thumb"><img src={src} alt="" style={style} /></div><span>35 × 45 mm · 3:4</span></div>
      </div>
      <div className="crop-ctl"><button type="button" className="mini" aria-label="Dézoomer" onClick={() => upd((x) => ({ zoom: x.zoom / 1.1 }))}><Ic n="minus" /></button>
        <input type="range" min="1" max="4" step="0.01" aria-label="Zoom" value={c.zoom} onChange={(e) => upd({ zoom: +e.target.value })} />
        <button type="button" className="mini" aria-label="Zoomer" onClick={() => upd((x) => ({ zoom: x.zoom * 1.1 }))}><Ic n="plus" /></button><span className="z">{Math.round(c.zoom * 100)} %</span>
        <Button variant="quiet" size="sm" onClick={() => upd({ cx: 0.5, cy: 0.5 })}>Centrer</Button><Button variant="quiet" size="sm" onClick={() => setC(init.current)}>Réinitialiser</Button></div>
      <p className="crop-tips">Glisser pour déplacer · molette ou curseur pour zoomer · clavier : flèches et + / −.</p>
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button>
        <Button onClick={() => { onClose(); done({ zoom: +c.zoom.toFixed(4), cx: +c.cx.toFixed(4), cy: +c.cy.toFixed(4), w, h }); }}><Ic n="check" />Valider le cadrage</Button></div>
    </Modal>
  );
}

/* ═════ partage public + QR code ═════ */
function loadQR() {
  if (window.qrcode) return Promise.resolve(window.qrcode);
  return new Promise((res, rej) => { const s = document.createElement("script"); s.src = QR_LIB; s.onload = () => res(window.qrcode); s.onerror = rej; document.head.appendChild(s); });
}
function drawQR(canvas, text) {
  const q = window.qrcode(0, "M"); q.addData(text); q.make();
  const n = q.getModuleCount(), size = canvas.width, cell = Math.floor(size / (n + 8)), off = Math.floor((size - cell * n) / 2), g = canvas.getContext("2d");
  g.fillStyle = "#fff"; g.fillRect(0, 0, size, size); g.fillStyle = "#061b31";
  for (let r = 0; r < n; r++) for (let k = 0; k < n; k++) if (q.isDark(r, k)) g.fillRect(off + k * cell, off + r * cell, cell, cell);
}
function ShareModal({ onClose }) {
  const SU = window.SU, [s, setS] = useState(() => SU.CV.mine()), [slug, setSlug] = useState(s.slug), [slugErr, setSlugErr] = useState(""), [note, setNote] = useState(""), [copied, setCopied] = useState(false);
  const cnv = useRef(null), link = `${location.origin}/cv/${s.slug}`;
  useEffect(() => {
    let alive = true;
    loadQR().then(() => { if (!alive || !cnv.current) return; drawQR(cnv.current, link); setNote(s.is_public ? "" : "Rendez le CV public pour activer le QR code."); })
      .catch(() => alive && setNote("QR code indisponible hors connexion (bibliothèque non chargée). Le lien fonctionne."));
    return () => { alive = false; };
  }, [link, s.is_public]);
  return (
    <Modal onClose={onClose} label="Partager mon CV">
      <h3>Partager mon CV</h3>
      <label className="vis" style={{ marginTop: 12 }}><div><b>{s.is_public ? "CV public" : "CV privé"}</b><small>{s.is_public ? "Toute personne qui a le lien ou le QR code peut le consulter (lecture seule)." : "Seul vous pouvez voir votre CV. Le lien et le QR code ne l’affichent pas."}</small></div>
        <input type="checkbox" className="tg" aria-label="Rendre le CV public" checked={!!s.is_public} onChange={async (e) => { const r = await SU.CV.setVisibility(e.target.checked); if (!r.ok) return toast(r.err, "err"); const n = r.cv; setS(n); toast(n.is_public ? "CV public : le lien est actif" : "CV privé"); }} /></label>
      <div className="field" style={{ marginTop: 16 }}><label htmlFor="slugIn">Adresse personnalisée</label>
        <div className="share-row"><span style={{ alignSelf: "center", fontSize: 13, color: "var(--slate)", whiteSpace: "nowrap" }}>{location.host}/cv/</span><input className="input" id="slugIn" spellCheck="false" value={slug} onChange={(e) => setSlug(e.target.value)} />
          <Button variant="quiet" size="sm" onClick={async () => { const r = await SU.CV.setSlug(slug); setSlugErr(r.ok ? "" : r.err); if (r.ok) { setS(r.cv); setSlug(r.cv.slug); toast("Adresse mise à jour"); } }}>Enregistrer</Button></div>
        <span className="err-msg">{slugErr}</span></div>
      <div className="share-row" style={{ marginTop: 12 }}><input className="input" readOnly aria-label="Lien public" value={link} onFocus={(e) => e.target.select()} />
        <Button variant="ghost" size="sm" onClick={async () => { try { await navigator.clipboard.writeText(link); setCopied(true); } catch (_) { toast(link); } }}><Ic n="copy" />{copied ? "Copié" : "Copier"}</Button>
        <a className="btn btn-quiet btn-sm" href={"/cv/" + s.slug} target="_blank" rel="noopener"><Ic n="ext" />Ouvrir</a></div>
      <div className={`qr-box${s.is_public ? "" : " off"}`}><canvas ref={cnv} width="336" height="336" aria-label="QR code vers le CV public" />
        <div><b style={{ fontWeight: 400 }}>QR code</b><p style={{ fontSize: 13, margin: "6px 0 12px" }}>Il ouvre toujours la dernière version enregistrée de votre CV.</p>
          <Button size="sm" disabled={!s.is_public} onClick={() => { const a = document.createElement("a"); a.href = cnv.current.toDataURL("image/png"); a.download = `qr-cv-${s.slug}.png`; a.click(); }}><Ic n="dl" />Télécharger (PNG)</Button>
          <p style={{ fontSize: 12, margin: "10px 0 0" }}>{note}</p></div></div>
      <div className="actions"><Button onClick={onClose}>Terminé</Button></div>
    </Modal>
  );
}

/* ═════ versions ═════ */
function HistoryModal({ onClose, onRestore }) {
  const V = window.SU.CV.mine().versions || [], f = (d) => new Date(d).toLocaleString(LOC(), { dateStyle: "medium", timeStyle: "short" });
  return (
    <Modal onClose={onClose} label="Versions du CV">
      <h3>Versions du CV</h3><p>Une version par clic sur « Mettre à jour mon CV » (10 dernières conservées). L’enregistrement automatique met à jour le brouillon.</p>
      <ul className="hist">{V.length ? V.map((x) => <li key={x.version}><span><b style={{ fontWeight: 400 }}>Version {x.version}</b> · {f(x.saved_at)} · {TEMPLATES[x.template] || ""}</span><Button variant="quiet" size="sm" onClick={() => onRestore(x.version)}>Restaurer</Button></li>) : <li>Aucune version pour l’instant.</li>}</ul>
      <div className="actions"><Button onClick={onClose}>Fermer</Button></div>
    </Modal>
  );
}
