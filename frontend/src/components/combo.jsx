import React, { forwardRef, useEffect, useId, useImperativeHandle, useRef, useState } from "react";
import { formatAdresse, hasCascade, localites, province, provinceOf, provinces, subdivisions, quartiers } from "../lib/adresse.js";

/* Composants de saisie du référentiel (ex-js/ref.js), en React, mêmes classes CSS (css/ref.css) :
     Combo · IncrementalSelect · AssistedInput · CountryCitySelect · SubdivisionSelect · AddressCascade · UniversityAutocomplete
   Chacun accepte value/onChange et expose par ref : get(), set(v), validate() → "" ou message, focus(). */

const f1 = (c) => c.normalize("NFD").charAt(0).toLowerCase();
const foldKeep = (s) => [...String(s || "")].map(f1).join("");
const fold = (s) => window.SU.Ref.fold(s);
export function Mark({ text, q }) {
  if (!q) return text;
  const i = foldKeep(text).indexOf(foldKeep(q).trim()); if (i < 0) return text;
  const n = q.trim().length;
  return <>{text.slice(0, i)}<mark>{text.slice(i, i + n)}</mark>{text.slice(i + n)}</>;
}
function score(item, q) {
  if (!q) return 0;
  const t = fold(item.label + " " + (item.keys || "")), k = fold(q);
  if (fold(item.label).startsWith(k)) return 0;
  if ((" " + t).includes(" " + k)) return 1;
  return t.includes(k) ? 2 : -1;
}
export const rank = (items, q, max = 60) => items.map((it) => [it, score(it, q)]).filter((x) => x[1] >= 0).sort((a, b) => a[1] - b[1] || a[0].label.localeCompare(b[0].label, "fr")).slice(0, max).map((x) => x[0]);
const same = (a, b) => (Array.isArray(a) || Array.isArray(b) ? JSON.stringify(a || []) === JSON.stringify(b || []) : (a ?? null) === (b ?? null));

/* ═════ Combo : base accessible commune (ARIA combobox) ═════ */
export const Combo = forwardRef(function Combo(o, ref) {
  const id = "cb" + useId().replace(/\W/g, "");
  const multiple = !!o.multiple, empty = multiple ? [] : null;
  const [value, setValue] = useState(o.value ?? empty);
  const [text, setText] = useState(null); // null : pas de frappe en cours
  const [open, setOpen] = useState(false), [active, setActive] = useState(-1), [err, setErr] = useState("");
  const inputRef = useRef(null), listRef = useRef(null), rootRef = useRef(null);
  const L = useRef({}); L.current = { value, text, o };
  useEffect(() => { if (!same(o.value ?? empty, L.current.value)) { setValue(o.value ?? empty); setText(null); } }, [multiple ? JSON.stringify(o.value || []) : o.value]); // eslint-disable-line
  useEffect(() => { if (o.error !== undefined) setErr(o.error || ""); }, [o.error]);
  const label = (v) => (o.labelOf ? o.labelOf(v) : v == null ? "" : String(v));
  const q = text ?? "";
  let opts = [];
  if (open) {
    const items = o.items(q).filter((it) => !(multiple && value.includes(it.value)));
    opts = items.map((it) => ({ type: "item", it }));
    const create = o.create && q.trim() && !items.some((it) => fold(it.label) === fold(q)) ? o.create(q) : null;
    if (create) opts.push({ type: "create", it: create });
    const foot = o.footer ? o.footer(q, items.length) : null;
    if (foot) opts.push({ type: "footer", it: foot });
  }
  const nOpts = opts.length;
  useEffect(() => { setActive(open && nOpts ? 0 : -1); }, [open, q, nOpts]);
  useEffect(() => { if (active >= 0 && listRef.current) { const li = listRef.current.querySelector(`#${id}-o${active}`); if (li) li.scrollIntoView({ block: "nearest" }); } }, [active]); // eslint-disable-line

  function emit(v, op) { setValue(v); L.current.value = v; o.onChange && o.onChange(multiple ? v.slice() : v, op); }
  function close() { setOpen(false); setText(null); }
  function pick(i) {
    const op = opts[i]; if (!op) return;
    if (op.type === "footer") { const t = text; close(); o.onFooter && o.onFooter(t || ""); return; }
    const v = op.it.value;
    setErr("");
    if (multiple) { setText(null); if (!value.includes(v)) emit([...value, v], op); inputRef.current && inputRef.current.focus(); }
    else { emit(v, op); close(); }
  }
  /** Valide la saisie libre en cours ; renvoie la valeur résultante. */
  function commitTyped() {
    const { value: cur, text: t, o: oo } = L.current;
    if (t === null) return cur;
    const s = t.trim(); setText(null);
    if (!s) { if (!multiple && cur != null) { emit(null); return null; } return cur; }
    const exact = oo.items(s).find((it) => fold(it.label) === fold(s) || (it.alt && it.alt.some((a) => fold(a) === fold(s))));
    if (exact) { const nv = multiple ? (cur.includes(exact.value) ? cur : [...cur, exact.value]) : exact.value; emit(nv); return nv; }
    if (oo.create) { const c = oo.create(s); if (c) { const nv = multiple ? [...cur, c.value] : c.value; emit(nv, { type: "create", it: c }); return nv; } }
    if (oo.strict) setErr(oo.strictMsg || "Choisissez une valeur dans la liste.");
    return cur;
  }
  useImperativeHandle(ref, () => ({
    get: () => (multiple ? L.current.value.slice() : L.current.value),
    set: (v) => { setValue(v ?? empty); L.current.value = v ?? empty; setText(null); setErr(""); },
    validate() { const v = commitTyped(); const isEmpty = multiple ? !v.length : v == null || v === ""; const msg = L.current.o.required && isEmpty ? (L.current.o.requiredMsg || "Champ obligatoire.") : ""; setErr(msg); return msg; },
    setError: (m) => setErr(m || ""), focus: () => inputRef.current && inputRef.current.focus(),
  }));
  function onKey(e) {
    if (e.key === "ArrowDown") { e.preventDefault(); if (!open) setOpen(true); else setActive(Math.min(nOpts - 1, active + 1)); }
    else if (e.key === "ArrowUp") { e.preventDefault(); setActive(Math.max(0, active - 1)); }
    else if (e.key === "Enter") { if (open && active >= 0) { e.preventDefault(); pick(active); } else if (text !== null) { e.preventDefault(); commitTyped(); close(); } }
    else if (e.key === "Escape") { if (open) { e.preventDefault(); e.stopPropagation(); close(); } }
    else if (e.key === "Tab") { commitTyped(); close(); }
    else if (e.key === "Backspace" && multiple && !text && value.length) emit(value.slice(0, -1));
  }
  const hasV = multiple ? value.length > 0 : value != null && value !== "";
  const shown = multiple ? text ?? "" : text ?? label(value);
  const hint = err || o.hint || "";
  return (
    <div ref={rootRef} className={`cb${open ? " open" : ""}${hasV ? " has-v" : ""}${err ? " bad" : ""}${o.disabled ? " dis" : ""}${o.className ? " " + o.className : ""}`}>
      {o.label && <label className="cb-l" htmlFor={id}>{o.label}{o.required && <> <span className="cb-req" aria-hidden="true">*</span></>}</label>}
      <div className="cb-box" onMouseDown={(e) => { if (e.target === e.currentTarget || e.target.classList.contains("cb-chev")) { e.preventDefault(); inputRef.current.focus(); } }}>
        <span className="cb-chips">{multiple && value.map((v, i) => <span className="cb-chip" key={String(v)}>{label(v)}<button type="button" aria-label={`Retirer ${label(v)}`} onClick={() => { emit(value.filter((_, k) => k !== i)); inputRef.current.focus(); }}>×</button></span>)}</span>
        <input ref={inputRef} id={id} className="cb-in" type="text" autoComplete="off" spellCheck="false" role="combobox" aria-autocomplete="list" aria-expanded={open} aria-controls={`${id}-l`}
          aria-activedescendant={active >= 0 ? `${id}-o${active}` : undefined} aria-describedby={`${id}-h`} aria-invalid={!!err} aria-required={o.required || undefined}
          placeholder={o.placeholder || ""} disabled={o.disabled} value={shown}
          onFocus={() => { if (!o.disabled) setOpen(true); }}
          onChange={(e) => { setText(e.target.value); setOpen(true); }}
          onKeyDown={onKey}
          onBlur={() => setTimeout(() => { if (rootRef.current && !rootRef.current.contains(document.activeElement)) { commitTyped(); close(); } }, 120)} />
        <button type="button" className="cb-x" aria-label="Effacer" tabIndex={-1} hidden={multiple || !shown || o.disabled}
          onMouseDown={(e) => { e.preventDefault(); emit(empty); setText(""); inputRef.current.focus(); setOpen(true); }}>×</button>
        <svg className="cb-chev" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6" /></svg>
        <ul ref={listRef} className="cb-list" id={`${id}-l`} role="listbox" aria-multiselectable={multiple || undefined} hidden={!open}
          onMouseDown={(e) => { e.preventDefault(); const li = e.target.closest("[data-i]"); if (li) pick(+li.dataset.i); }}
          onMouseMove={(e) => { const li = e.target.closest("[data-i]"); if (li && +li.dataset.i !== active) setActive(+li.dataset.i); }}>
          {open && !nOpts && <li className="cb-empty" role="presentation">{o.empty ? o.empty(q) : "Aucun résultat"}</li>}
          {opts.map((op, i) => (
            <li key={i} id={`${id}-o${i}`} role="option" className={`cb-opt cb-${op.type}${i === active ? " on" : ""}`} data-i={i} aria-selected={i === active}>
              {op.type === "item" ? <>
                {op.it.icon && <span className="cb-ic" aria-hidden="true">{op.it.icon}</span>}
                <span className="cb-t"><Mark text={op.it.label} q={q} />{op.it.badge && <> <em className="cb-badge">{op.it.badge}</em></>}</span>
                {op.it.hint && <small>{op.it.hint}</small>}
              </> : <><span className="cb-t">{op.it.node || op.it.label}</span>{op.it.hint && <small>{op.it.hint}</small>}</>}
            </li>
          ))}
        </ul>
      </div>
      <span className={`cb-hint${err ? " err" : ""}`} id={`${id}-h`}>{hint}</span>
    </div>
  );
});

/* ═════ IncrementalSelect : liste fermée filtrée à la frappe ═════ */
export const IncrementalSelect = forwardRef(function IncrementalSelect(o, ref) {
  const all = () => (typeof o.items === "function" ? o.items() : o.items);
  return <Combo ref={ref} strict placeholder="Tapez pour filtrer…" {...o} items={(q) => rank(all(), q, o.max || 50)} labelOf={(v) => (all().find((it) => it.value === v) || {}).label || ""} />;
});

/* ═════ AssistedInput : suggestions + nouvelle valeur normalisée ═════ */
export const AssistedInput = forwardRef(function AssistedInput(o, ref) {
  const Ref = window.SU.Ref;
  const src = () => (typeof o.source === "function" ? o.source() : o.source).map((s) => (typeof s === "string" ? { value: s, label: s } : s));
  return <Combo ref={ref} placeholder="Commencez à taper…" {...o} items={(q) => rank(src(), q, o.max || 12)} labelOf={(v) => v || ""}
    create={(q) => { const n = Ref.normalizeLabel(q); return n ? { value: n, label: `Ajouter « ${n} »`, hint: o.createHint || "Nouvelle valeur : elle enrichira le référentiel" } : null; }} />;
});

/* ═════ CountryCitySelect : pays du monde → villes en cascade ═════
   RDC : pays → province → ville ou territoire (cascade adresse, lib/adresse.js). Autres pays : pays → ville. */
export const CountryCitySelect = forwardRef(function CountryCitySelect(o, ref) {
  const Ref = window.SU.Ref;
  const [v, setV] = useState(() => ({ country: o.country || null, city: o.city || null, province: o.province || (hasCascade(o.country) ? provinceOf(o.city) : null) }));
  const cRef = useRef(null), pRef = useRef(null), vRef = useRef(null), L = useRef(v); L.current = v;
  const cascade = hasCascade(v.country);
  const change = (nv) => { setV(nv); L.current = nv; o.onChange && o.onChange({ ...nv, provinceNom: nv.province ? (province(nv.province) || {}).nom || "" : "" }); };
  useImperativeHandle(ref, () => ({
    get: () => ({ ...L.current, provinceNom: L.current.province ? (province(L.current.province) || {}).nom || "" : "" }),
    set: (x) => { const nv = { country: (x && x.country) || null, city: (x && x.city) || null, province: (x && x.province) || (x && hasCascade(x.country) ? provinceOf(x.city) : null) }; setV(nv); L.current = nv; },
    validate: () => cRef.current.validate() || (hasCascade(L.current.country) && pRef.current ? pRef.current.validate() : "") || vRef.current.validate(),
    persistCity: () => { const x = L.current; if (x.country && x.city && !hasCascade(x.country)) Ref.addCity(x.country, x.city); },
    focus: () => cRef.current.focus(),
  }));
  const countryItems = () => Ref.countries().map((c) => ({ value: c.iso, label: c.name, hint: c.iso, icon: Ref.flag(c.iso), keys: `${c.iso} ${c.alias || ""}` }));
  const lb = o.labels || {};
  const cityLabel = cascade ? (lb.city && lb.city !== "Ville" ? lb.city.replace(/^Ville\b/, "Ville ou territoire") : "Ville ou territoire") : (lb.city || "Ville");
  return (
    <div className={`ccs${cascade ? " ccs3" : ""}`} data-iso-country={v.country || undefined}>
      <div className="ccs-c">
        <Combo ref={cRef} label={lb.country || "Pays"} required={o.required} strict placeholder="Rechercher un pays…" hint={o.countryHint || ""}
          requiredMsg="Choisissez un pays." strictMsg="Choisissez un pays dans la liste." value={v.country}
          items={(q) => rank(countryItems(), q, 40)} labelOf={(iso) => { const c = Ref.country(iso); return c ? `${Ref.flag(iso)} ${c.name}` : ""; }}
          onChange={(iso) => { change({ country: iso, city: null, province: null }); if (iso && o.autoFocusCity !== false) setTimeout(() => (hasCascade(iso) ? pRef : vRef).current && (hasCascade(iso) ? pRef : vRef).current.focus(), 0); }} />
      </div>
      {cascade && <div className="ccs-p">
        <Combo ref={pRef} label={lb.province || "Province"} required={o.required} strict placeholder="Choisir la province…" requiredMsg="Choisissez la province."
          strictMsg="Choisissez une province dans la liste." value={v.province} items={(q) => rank(provinces(), q, 30)} labelOf={(c) => (province(c) || {}).nom || ""}
          onChange={(c) => { change({ ...L.current, province: c, city: null }); if (c) setTimeout(() => vRef.current && vRef.current.focus(), 0); }} />
      </div>}
      <div className="ccs-v">
        <Combo ref={vRef} label={cityLabel} required={o.required} placeholder={cascade ? "Ville ou territoire…" : "Rechercher ou saisir une ville…"} requiredMsg={cascade ? "Choisissez la ville ou le territoire." : "Indiquez une ville."}
          hint={cascade ? (v.province ? "Ville (communes) ou territoire (secteurs, chefferies, cités)." : "") : "Ville absente ? Tapez-la puis validez."} value={v.city} disabled={!v.country || (cascade && !v.province)}
          items={(q) => (cascade ? (q.trim() ? rank(localites(L.current.province), q, 80) : localites(L.current.province)) : v.country ? rank(Ref.cities(v.country).map((c, i) => ({ value: c, label: c, hint: i === 0 ? "Capitale" : "" })), q, 60) : [])}
          empty={() => (!v.country ? "Choisissez d’abord un pays" : cascade && !v.province ? "Choisissez d’abord la province" : "Aucune ville trouvée")} labelOf={(x) => x || ""}
          create={(q) => { const n = Ref.normalizeLabel(q).replace(/(^|[\s-])([a-zà-ÿ])/g, (m, a, b) => a + b.toUpperCase()); return n && L.current.country ? { value: n, label: `Utiliser « ${n} »`, hint: cascade ? "Localité non répertoriée dans la cascade" : "Ville non référencée : elle sera ajoutée" } : null; }}
          onChange={(city) => change({ ...L.current, city })} />
      </div>
    </div>
  );
});

/* ═════ SubdivisionSelect : commune (ville) ou secteur / chefferie / cité (territoire) ═════
   Liste de la cascade adresse quand la localité y figure ; sinon saisie libre. */
export const SubdivisionSelect = forwardRef(function SubdivisionSelect(o, ref) {
  const code = o.province || (hasCascade(o.country) ? provinceOf(o.city) : null);
  const sub = hasCascade(o.country) && code ? subdivisions(code, o.city) : { kind: null, items: [] };
  const label = o.label || (sub.kind === "territoire" ? "Secteur, chefferie ou cité" : "Commune");
  return <Combo ref={ref} label={label} required={o.required} value={o.value || null} disabled={o.disabled || (hasCascade(o.country) && !o.city)}
    placeholder={sub.items.length ? (sub.kind === "territoire" ? "Choisir le secteur, la chefferie ou la cité…" : "Choisir la commune…") : "Saisir…"}
    requiredMsg={sub.kind === "territoire" ? "Choisissez le secteur, la chefferie ou la cité." : "Indiquez la commune."}
    hint={o.hint || (hasCascade(o.country) && !o.city ? "Choisissez d’abord la ville ou le territoire" : "")}
    items={(q) => (q.trim() ? rank(sub.items, q, 120) : sub.items)} labelOf={(x) => x || ""} empty={() => "Aucune entrée : tapez-la puis validez"}
    create={(q) => { const n = q.trim(); return n ? { value: n, label: `Utiliser « ${n} »`, hint: sub.items.length ? "Absente de la cascade adresse" : "" } : null; }}
    onChange={(x) => o.onChange && o.onChange(x || "", sub.kind)} />;
});

/* ═════ QuartierSelect : quartiers de la commune choisie (Kinshasa), ou saisie libre si le quartier n'y figure pas ═════ */
export const QuartierSelect = forwardRef(function QuartierSelect(o, ref) {
  const items = o.kind === "territoire" ? [] : quartiers(o.city, o.commune);
  const rid = useId().replace(/\W/g, "");
  if (!items.length) return <div className="field"><label htmlFor={rid}>{o.label || (o.kind === "territoire" ? "Localité / village" : "Quartier")}</label>
    <input ref={ref} className="input" id={rid} value={o.value || ""} onChange={(e) => o.onChange && o.onChange(e.target.value)} placeholder={o.kind === "territoire" ? "Ex. village de …" : "Ex. Golf, Righini…"} /></div>;
  return <Combo ref={ref} key={o.commune} label={o.label || "Quartier"} value={o.value || null} placeholder={`Choisir le quartier (${items.length})…`}
    hint={o.hint || "Quartier absent de la liste ? Tapez son nom puis validez."}
    items={(q) => (q.trim() ? rank(items, q, 120) : items)} labelOf={(x) => x || ""} empty={() => "Aucun quartier : tapez son nom puis validez"}
    create={(q) => { const n = q.trim(); return n ? { value: n, label: `Utiliser « ${n} »`, hint: "Quartier absent de la liste" } : null; }}
    onChange={(x) => o.onChange && o.onChange(x || "")} />;
});

/* ═════ AddressCascade : adresse complète (RDC : province → ville / territoire → commune / secteur → quartier → avenue, n°) ═════
   withCity : province, ville et pays sont demandés ici ; sinon ils viennent du formulaire (props country, province, city).
   onChange(texte, détail) : texte prêt à enregistrer (champ « adresse »). */
export const AddressCascade = forwardRef(function AddressCascade(o, ref) {
  const rid = useId().replace(/\W/g, "");
  const [loc, setLoc] = useState({ country: o.country || "CD", city: o.city || null, province: o.province || null });
  const [a, setA] = useState({ subdivision: "", quartier: "", avenue: "", numero: "" }), [err, setErr] = useState("");
  const ccs = useRef(null), sref = useRef(null);
  const L = o.withCity ? loc : { country: o.country || "CD", city: o.city || null, province: o.province || (hasCascade(o.country || "CD") ? provinceOf(o.city) : null) };
  const kind = L.province ? subdivisions(L.province, L.city).kind : null;
  const pnom = L.province ? (province(L.province) || {}).nom : "";
  const text = (st = a, l = L) => formatAdresse({ ...st, kind: l.province ? subdivisions(l.province, l.city).kind : null, localite: l.city, provinceNom: l.province ? (province(l.province) || {}).nom : "" });
  const up = (patch, l = L) => { const n = { ...a, ...patch }; setA(n); setErr(""); o.onChange && o.onChange(text(n, l), { ...n, ...l, kind }); };
  useImperativeHandle(ref, () => ({
    get: () => text(),
    validate() {
      const m = (o.withCity && ccs.current ? ccs.current.validate() : "") || (o.required && sref.current ? sref.current.validate() : "") || (o.required && !a.avenue.trim() ? "Indiquez l’avenue ou la rue." : "");
      setErr(m); return m;
    },
  }));
  return (
    <div className="adr" role="group" aria-label={o.label || "Adresse"}>
      {o.label && <span className="flabel">{o.label}{o.required && <> <span className="cb-req" aria-hidden="true">*</span></>}</span>}
      {o.withCity && <CountryCitySelect ref={ccs} country={loc.country} city={loc.city} province={loc.province} required={o.required} autoFocusCity={false}
        onChange={(x) => { const l = { country: x.country, city: x.city, province: x.province }; setLoc(l); up({ subdivision: "" }, l); o.onLocation && o.onLocation(x); }} />}
      <div className="adr-g">
        <SubdivisionSelect ref={sref} country={L.country} province={L.province} city={L.city} value={a.subdivision} required={o.required} onChange={(x) => up({ subdivision: x, quartier: "" })} />
        <QuartierSelect kind={kind} city={L.city} commune={a.subdivision} value={a.quartier} onChange={(x) => up({ quartier: x })} />
        <div className="field"><label htmlFor={rid + "a"}>Avenue / rue{o.required && <> <span className="cb-req" aria-hidden="true">*</span></>}</label>
          <input className="input" id={rid + "a"} value={a.avenue} onChange={(e) => up({ avenue: e.target.value })} placeholder="Ex. avenue du Commerce" autoComplete="address-line1" /></div>
        <div className="field"><label htmlFor={rid + "n"}>Numéro</label>
          <input className="input" id={rid + "n"} value={a.numero} onChange={(e) => up({ numero: e.target.value })} placeholder="Ex. 12" inputMode="numeric" /></div>
      </div>
      {(a.subdivision || a.avenue) ? <p className="adr-prev"><b>Adresse :</b> {text()}</p> : o.current ? <p className="adr-prev muted">Adresse actuelle : {o.current}</p> : null}
      {pnom && kind === null && L.city && <p className="hint">« {L.city} » n’est pas dans la cascade adresse : saisissez la commune ou le secteur.</p>}
      {err && <div className="ua-err" role="alert">{err}</div>}
    </div>
  );
});

/* ═════ UniversityAutocomplete : référentiel validé + « Autre » ═════ */
const blankOther = (name = "") => ({ name, sigle: "", type: "", country: "CD", city: "", address: { avenue: "", numero: "", commune: "" }, website: "" });
export const UniversityAutocomplete = forwardRef(function UniversityAutocomplete(o, ref) {
  const Ref = window.SU.Ref, rid = useId().replace(/\W/g, "");
  const [id, setId] = useState(o.value || null);
  const [other, setOther] = useState(o.other || null), [err, setErr] = useState("");
  const cRef = useRef(null), ccsRef = useRef(null), nameRef = useRef(null);
  const L = useRef({}); L.current = { id, other };
  const notify = (st) => o.onChange && o.onChange(st.other ? { university_id: null, other: st.other } : { university_id: st.id, other: null });
  const setO = (patch) => { const n = { ...L.current.other, ...patch }; setOther(n); L.current.other = n; notify({ other: n }); };
  const setAddr = (k, val) => setO({ address: { ...L.current.other.address, [k]: val } });
  useEffect(() => { if (other && nameRef.current) setTimeout(() => nameRef.current && nameRef.current.focus(), 30); }, [!!other]); // eslint-disable-line
  const trimmed = (d) => ({ name: d.name.trim(), sigle: d.sigle.trim(), type: d.type, country: d.country, city: d.city, address: { avenue: d.address.avenue.trim(), numero: d.address.numero.trim(), commune: d.address.commune.trim() }, website: d.website.trim() });
  useImperativeHandle(ref, () => ({
    get: () => (L.current.other ? { university_id: null, other: trimmed(L.current.other) } : { university_id: L.current.id, other: null }),
    set: (v) => { if (v && v.other) { setOther(v.other); setId(null); } else { setOther(null); setId((v && v.university_id) || null); } },
    validate() {
      if (!L.current.other) return cRef.current.validate();
      const d = trimmed(L.current.other);
      const msg = d.name.length < 4 ? "Indiquez le nom complet de l’établissement." : (ccsRef.current && ccsRef.current.validate()) || (!d.address.avenue || !d.address.commune ? "Adresse : avenue et commune/quartier sont obligatoires." : "");
      setErr(msg); return msg;
    },
    commit(by) {
      if (!L.current.other) return { ok: true, id: L.current.id };
      const r = Ref.proposeUniversity(trimmed(L.current.other), by);
      if (r.ok) { setOther(null); setId(r.id); L.current = { id: r.id, other: null }; }
      return r;
    },
    focus: () => cRef.current && cRef.current.focus(),
  }));
  // Saisie manuelle : établissement introuvable ou nouveau, tapé par l'étudiant (validation par l'administrateur).
  const startOther = (q) => { const n = L.current.other || blankOther(q || ""); setId(null); setOther(n); setErr(""); L.current = { id: null, other: n }; notify({ other: n }); };
  const items = () => Ref.universities().map((u) => {
    const c = Ref.country(u.country);
    const where = [u.city, u.province && u.province !== u.city ? u.province : "", c && c.name].filter(Boolean).join(", ");
    return { value: u.id, label: u.name, hint: [u.sigle, where].filter(Boolean).join(" · "), badge: u.status !== "validee" ? "En attente de validation" : "",
      keys: [u.sigle, u.city, u.province, u.address && u.address.commune, u.category, u.keys].filter(Boolean).join(" ") };
  });
  return (
    <div className={`ua${other ? " is-other" : ""}`}>
      <div className="ua-c">
        <Combo ref={cRef} label={o.label || "Université / Institut supérieur"} required={o.required} strict placeholder="Nom ou sigle (ex. UNIKIN, ISC…)"
          requiredMsg="Choisissez votre établissement ou « Autre »." strictMsg="Choisissez un établissement dans la liste, ou « Autre »."
          value={other ? null : id} items={(q) => rank(items(), q, 30)}
          labelOf={(x) => { const u = Ref.university(x); return u ? `${u.name}${u.sigle ? " (" + u.sigle + ")" : ""}` : ""; }}
          footer={(q, n) => ({ node: <><b>Autre</b> — {n ? "mon établissement n’est pas dans la liste" : `« ${q || "…"} » n’est pas encore référencé`}</>, hint: "Ajouter un établissement (validation par l’administrateur)" })}
          onFooter={startOther}
          onChange={(x) => { setId(x); if (x) { setOther(null); setErr(""); } L.current = { id: x, other: x ? null : L.current.other }; notify(L.current); }} />
      </div>
      {!other && <button type="button" className="lnk ua-add" onClick={() => startOther("")}><b>Mon établissement n’est pas dans la liste</b> — le saisir moi-même</button>}
      {other && (
        <div className="ua-other">
          <div className="ua-h"><b>Ajouter mon établissement</b><button type="button" className="ua-cancel" onClick={() => { setOther(null); setErr(""); L.current = { id: null, other: null }; notify(L.current); cRef.current.focus(); }}>Annuler</button></div>
          <p className="ua-p">Enregistré « en attente de validation » ; utilisable dès maintenant.</p>
          <div className="ua-g">
            <div className="field" style={{ gridColumn: "1/-1" }}><label htmlFor={rid + "n"}>Nom complet <span className="cb-req">*</span></label><input ref={nameRef} id={rid + "n"} className="input" value={other.name} onChange={(e) => setO({ name: e.target.value })} placeholder="Ex. Institut Supérieur Pédagogique de la Gombe" /></div>
            <div className="field"><label htmlFor={rid + "s"}>Sigle</label><input id={rid + "s"} className="input" value={other.sigle} onChange={(e) => setO({ sigle: e.target.value })} placeholder="Ex. ISP Gombe" /></div>
            <div className="field"><span className="flabel">Statut</span><div className="ua-seg" role="radiogroup">
              {[["public", "Public"], ["prive", "Privé"]].map(([k, l]) => <label key={k}><input type="radio" name={"ua-t-" + rid} value={k} checked={other.type === k} onChange={() => setO({ type: k })} />{l}</label>)}
            </div></div>
            <div className="ua-ccs" style={{ gridColumn: "1/-1" }}>
              <CountryCitySelect ref={ccsRef} country={other.country} city={other.city} required labels={{ country: "Pays de l’établissement", city: "Ville" }} onChange={(x) => setO({ country: x.country, city: x.city })} />
            </div>
            <div style={{ gridColumn: "1/-1" }}><SubdivisionSelect country={other.country} city={other.city} value={other.address.commune} required onChange={(x) => setAddr("commune", x)} /></div>
            <div className="field"><label htmlFor={rid + "a"}>Avenue / rue <span className="cb-req">*</span></label><input id={rid + "a"} className="input" value={other.address.avenue} onChange={(e) => setAddr("avenue", e.target.value)} /></div>
            <div className="field"><label htmlFor={rid + "u"}>Numéro</label><input id={rid + "u"} className="input" value={other.address.numero} onChange={(e) => setAddr("numero", e.target.value)} /></div>
            <div className="field"><label htmlFor={rid + "w"}>Site web</label><input id={rid + "w"} className="input" type="url" value={other.website} onChange={(e) => setO({ website: e.target.value })} placeholder="https://" /></div>
          </div>
          <div className="ua-err" role="alert">{err}</div>
        </div>
      )}
    </div>
  );
});
