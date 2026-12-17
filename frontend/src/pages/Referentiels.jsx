import React, { useRef, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { Button, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { CountryCitySelect, IncrementalSelect, SubdivisionSelect } from "../components/combo.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { fmt, fmtLong, refresh } from "../lib/format.js";
import { useSUData } from "../lib/hooks.js";
import { can } from "../lib/can.js";

/* Super administrateur · Référentiels : universités proposées via « Autre », filières, villes ajoutées (ex-SURef.adminView). */
const ST = { en_attente_validation: ["À valider", "warn"], validee: ["Validée", "ok"], rejetee: ["Rejetée", "err"] };

export default function Referentiels() {
  const SU = useSUData(), Ref = SU.Ref;
  const [sp] = useSearchParams();
  const [tab, setTab] = useState(sp.get("tab") || "univ"), [ust, setUst] = useState("en_attente_validation"), [fq, setFq] = useState("");
  const [uni, setUni] = useState(null), [merge, setMerge] = useState(null), [uq, setUq] = useState("");
  const cn = (iso) => { const c = Ref.country(iso); return c ? `${Ref.flag(iso)} ${c.name}` : iso || ""; };
  const U = SU.db.universities, pend = U.filter((u) => u.status === "en_attente_validation").length, userF = Ref.fields().filter((f) => f.source === "utilisateur").length;
  const cities = Object.entries(SU.db.customCities || {}).reduce((a, [, l]) => a + l.length, 0);
  const fold = (s) => Ref.fold(s);
  // ~1 000 établissements (annuaire ESURSI) : recherche, et affichage limité aux premiers résultats.
  const UMAX = 100, uqf = fold(uq);
  const shownU = U.filter((u) => u.status === ust && (!uqf || fold([u.name, u.sigle, u.city, u.province, u.address && u.address.commune].join(" ")).includes(uqf)))
    .sort((a, b) => a.name.localeCompare(b.name, "fr"));
  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Super administrateur</span><h1>Référentiels</h1><p>{Ref.countries().length} pays référencés.</p></div>
        {can("admin.ref.univ") && <Button icon="plus" onClick={() => setUni({ isNew: true })}>Ajouter une université</Button>}</div>
      <div className="jtabs" role="tablist">
        {[["univ", "Universités", pend, true], ["fil", "Filières", userF], ["ville", "Villes ajoutées", cities]].map(([k, l, n, hot]) => (
          <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}>{l}<em className={hot && n && tab !== k ? "hot" : ""}>{n}</em></button>
        ))}
      </div>
      {tab === "univ" && <>
        <div className="chips-f">{Object.entries(ST).map(([k, [l]]) => <button key={k} type="button" aria-pressed={ust === k} onClick={() => setUst(k)}>{l} ({U.filter((u) => u.status === k).length})</button>)}</div>
        <div className="jtools"><div className="search"><Icon name="search" /><input className="input" placeholder="Nom, sigle, ville ou province" aria-label="Rechercher un établissement" value={uq} onChange={(e) => setUq(e.target.value)} /></div>
          <span className="muted">{shownU.length > UMAX ? `${UMAX} premiers sur ${shownU.length} — affinez la recherche` : `${shownU.length} établissement(s)`}</span></div>
        <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Établissement</th><th>Localisation</th><th>Adresse</th><th>Statut</th><th>Utilisateurs</th><th>Proposé</th><th /></tr></thead><tbody>
          {shownU.slice(0, UMAX).map((u, i) => {
            const by = u.created_by && SU.user(u.created_by), p = u.status === "en_attente_validation";
            return (
              <tr key={u.id} style={{ animationDelay: `${Math.min(i, 20) * 30}ms`, cursor: "pointer" }} onClick={() => setUni({ u })}>
                <td><b style={{ fontWeight: 400 }}>{u.name}</b><span className="t2">{u.sigle || ""}{u.type ? " · " + (u.type === "public" ? "Public" : "Privé") : ""}{u.website ? " · " + u.website : ""}</span></td>
                <td>{u.city}<span className="t2">{[u.province && u.province !== u.city ? u.province : "", cn(u.country)].filter(Boolean).join(" · ")}</span></td>
                <td className="muted">{[u.address.avenue, u.address.numero, u.address.commune].filter(Boolean).join(", ") || "—"}</td>
                <td><span className={`tag tn-${ST[u.status][1]}`}>{ST[u.status][0]}</span></td>
                <td className="mono">{Ref.usage(u.id)}</td>
                <td className="muted">{by ? SU.name(by) : "Référentiel"}{u.created_at && <span className="t2">{fmt(u.created_at)}</span>}</td>
                <td><Button variant={p ? "primary" : "quiet"} size="sm">{p ? "Examiner" : "Modifier"}</Button></td>
              </tr>
            );
          })}
          {!shownU.length && <tr><td colSpan="7"><div className="empty"><Icon name="check" /><div>Aucun établissement ici.</div></div></td></tr>}
        </tbody></table></div>
      </>}
      {tab === "fil" && <>
        <div className="jtools"><div className="search"><Icon name="search" /><input className="input" placeholder="Rechercher une filière" aria-label="Rechercher une filière" value={fq} onChange={(e) => setFq(e.target.value)} /></div><span className="hint">{Ref.fields().length} filières · doublons détectés automatiquement</span></div>
        <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Filière</th><th>Origine</th><th>Utilisations</th><th /></tr></thead><tbody>
          {Ref.fields().filter((f) => !fq || fold(f.name).includes(fold(fq))).sort((a, b) => (a.source === b.source ? a.name.localeCompare(b.name, "fr") : a.source === "utilisateur" ? -1 : 1)).map((f, i) => (
            <tr key={f.id} style={{ animationDelay: `${Math.min(i, 20) * 20}ms` }}>
              <td>{f.name}</td><td><span className={`tag ${f.source === "utilisateur" ? "tn-warn" : "plain"}`}>{f.source === "utilisateur" ? "Ajoutée par un utilisateur" : "Référentiel"}</span></td><td className="mono">{f.uses || 0}</td>
              <td style={{ whiteSpace: "nowrap" }}>{can("admin.ref.fields") && <Button variant="quiet" size="sm" onClick={() => setMerge(f)}>Fusionner…</Button>}
                {f.source === "utilisateur" && can("admin.ref.fields") && <Button variant="quiet" size="sm" style={{ color: "var(--err)" }} onClick={async () => { if (await confirmBox("Supprimer cette filière ?", "Elle ne sera plus proposée. Les profils qui l’utilisent la conservent.", "Supprimer", true)) { Ref.removeField(f.id); toast("Filière supprimée"); refresh(); } }}>Supprimer</Button>}</td>
            </tr>
          ))}
        </tbody></table></div>
      </>}
      {tab === "ville" && (() => {
        const C = Object.entries(SU.db.customCities || {}).filter(([, l]) => l.length);
        return C.length ? <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Pays</th><th>Villes saisies par les utilisateurs</th></tr></thead><tbody>
          {C.map(([iso, l]) => <tr key={iso}><td>{cn(iso)}</td><td>{l.map((c) => <span key={c} className="tag plain" style={{ margin: 2 }}>{c}</span>)}</td></tr>)}
        </tbody></table></div> : <div className="empty"><Icon name="check" /><div>Aucune ville ajoutée.</div></div>;
      })()}
      {merge && <MergeField f={merge} onClose={() => setMerge(null)} />}
      {uni && <UniDrawer u={uni.u} isNew={uni.isNew} onClose={() => setUni(null)} />}
    </div>
  );
}

function MergeField({ f, onClose }) {
  const Ref = window.SU.Ref, sel = useRef(null);
  return (
    <Modal onClose={onClose} label={`Fusionner « ${f.name} »`}>
      <h3>Fusionner « {f.name} »</h3><p>Les profils et offres passeront sur la filière choisie.</p>
      <div style={{ marginTop: 14 }}><IncrementalSelect ref={sel} label="Fusionner dans" required items={Ref.fields().filter((x) => x.id !== f.id).map((x) => ({ value: x.id, label: x.name }))} /></div>
      <div className="actions"><Button variant="quiet" onClick={onClose}>Annuler</Button>
        <Button onClick={() => { if (sel.current.validate()) return; Ref.mergeField(f.id, sel.current.get()); onClose(); toast("Filières fusionnées"); refresh(); }}>Fusionner</Button></div>
    </Modal>
  );
}

function UniDrawer({ u: u0, isNew, onClose }) {
  const SU = window.SU, Ref = SU.Ref;
  const u = u0 || { name: "", sigle: "", type: "", country: "CD", city: "", address: { avenue: "", numero: "", commune: "" }, website: "", status: "validee" };
  const pending = u.status === "en_attente_validation", by = u.created_by && SU.user(u.created_by);
  const [f, setF] = useState({ name: u.name, sigle: u.sigle || "", type: u.type || "", avenue: u.address.avenue || "", numero: u.address.numero || "", commune: u.address.commune || "", website: u.website || "" });
  const [err, setErr] = useState(""), loc = useRef(null), mer = useRef(null), [place, setPlace] = useState({ country: u.country, city: u.city, province: null });
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const edits = () => { const l = loc.current.get(); const t = (s) => s.trim(); return { name: t(f.name), sigle: t(f.sigle), type: f.type, country: l.country, city: l.city, address: { avenue: t(f.avenue), numero: t(f.numero), commune: t(f.commune) }, website: t(f.website) }; };
  const done = (msg) => { onClose(); toast(msg); refresh(); };
  function save() {
    const e = edits(); if (e.name.length < 4) return setErr("Nom complet obligatoire."); if (loc.current.validate()) return;
    if (isNew) {
      const r = Ref.proposeUniversity({ ...e, address: { avenue: e.address.avenue || "—", numero: e.address.numero, commune: e.address.commune || "—" } });
      if (!r.ok) return setErr(r.err);
      if (r.existing) return done("Établissement déjà référencé");
      Ref.reviewUniversity(r.id, "validee", { edits: e });
    } else Ref.reviewUniversity(u.id, "validee", { edits: e });
    Ref.addCity(e.country, e.city);
    done(isNew ? "Université ajoutée" : pending ? "Université validée" : "Université mise à jour");
  }
  async function reject() { if (await confirmBox("Rejeter cet établissement ?", "Il ne sera plus proposé. Les profils qui l’utilisent devront le corriger.", "Rejeter", true)) { Ref.reviewUniversity(u.id, "rejetee"); done("Établissement rejeté"); } }
  function doMerge() {
    if (!mer.current.get()) { mer.current.setError("Choisissez l’établissement de destination."); mer.current.focus(); return; }
    const r = Ref.reviewUniversity(u.id, "merge", { mergeInto: mer.current.get() }); if (!r.ok) return setErr(r.err);
    done("Fusionné : profils et dossiers mis à jour");
  }
  return (
    <Drawer className="wide" onClose={onClose} title={isNew ? "Ajouter une université" : pending ? "Université à valider" : "Modifier l’université"}
      foot={!can("admin.ref.univ") ? <Button variant="quiet" onClick={onClose}>Fermer</Button> : pending ? <><Button variant="danger" onClick={reject}>Rejeter</Button><Button variant="ghost" onClick={doMerge}>Fusionner</Button><Button icon="check" onClick={save}>Valider</Button></>
        : <><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save}>Enregistrer</Button></>}>
      {pending && <div className="alert warn"><Icon name="pen" /><span>Proposée par {by ? SU.name(by) : "un utilisateur"} le {fmtLong(u.created_at)} · {Ref.usage(u.id)} utilisation(s). Vérifiez puis validez, rejetez ou fusionnez.</span></div>}
      <div className="field"><label htmlFor="uN">Nom complet <span className="cb-req">*</span></label><input className="input" id="uN" value={f.name} onChange={set("name")} /></div>
      <div className="grid2"><div className="field"><label htmlFor="uS">Sigle</label><input className="input" id="uS" value={f.sigle} onChange={set("sigle")} /></div>
        <div className="field"><label htmlFor="uT">Statut</label><select className="input" id="uT" value={f.type} onChange={set("type")}><option value="">—</option><option value="public">Public</option><option value="prive">Privé</option></select></div></div>
      <CountryCitySelect ref={loc} country={u.country} city={u.city} required labels={{ country: "Pays", city: "Ville" }} autoFocusCity={false} onChange={setPlace} />
      <div className="grid2"><div className="field"><label htmlFor="uA">Avenue / rue</label><input className="input" id="uA" value={f.avenue} onChange={set("avenue")} /></div>
        <div className="field"><label htmlFor="uNu">Numéro</label><input className="input" id="uNu" value={f.numero} onChange={set("numero")} /></div></div>
      <div className="grid2"><SubdivisionSelect country={place.country} province={place.province} city={place.city} value={f.commune} onChange={(x) => setF((p) => ({ ...p, commune: x }))} />
        <div className="field"><label htmlFor="uW">Site web</label><input className="input" id="uW" value={f.website} onChange={set("website")} /></div></div>
      {pending && <div className="blk"><h5>Doublon ?</h5>
        <IncrementalSelect ref={mer} label="Fusionner avec un établissement validé" placeholder="Rechercher…" items={Ref.universities().filter((x) => x.status === "validee").map((x) => ({ value: x.id, label: x.name, hint: [x.sigle, x.city].filter(Boolean).join(" · "), keys: x.sigle }))} /></div>}
      <ErrBox msg={err} />
    </Drawer>
  );
}
