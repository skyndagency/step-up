/* Campagnes d'inscription (docs/campagnes.md).
   · Administrateur : création des campagnes, lien court et QR code à imprimer, suivi des inscrits.
   · Étudiant qui scanne : université d'abord, puis identité, études et mot de passe → compte créé,
     rattaché à la campagne → installation de l'application proposée → « Mon CV ».
     Avec un compte existant : connexion, puis simple rattachement. */
import React, { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { Button, Field, Icon, PasswordPair, PhoneInput, pwValid } from "../components/ui.jsx";
import { Drawer, ErrBox } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { AddressCascade, AssistedInput, CountryCitySelect, UniversityAutocomplete } from "../components/combo.jsx";
import { usePwa } from "../components/Pwa.jsx";
import { Frame } from "./Auth.jsx";
import { day, fmt } from "../lib/format.js";
import { HOME } from "../routes.js";

const api = () => window.SUApi;
const QR_LIB = "https://cdnjs.cloudflare.com/ajax/libs/qrcode-generator/1.4.4/qrcode.min.js";
export const campaignLink = (code) => `${location.origin}/c/${code}`;

export function loadQr() {
  if (window.qrcode) return Promise.resolve(window.qrcode);
  return new Promise((res, rej) => { const s = document.createElement("script"); s.src = QR_LIB; s.onload = () => res(window.qrcode); s.onerror = rej; document.head.appendChild(s); });
}
/** Dessine le QR code (marge blanche incluse) dans un canvas. */
export async function drawQr(canvas, text) {
  await loadQr();
  const q = window.qrcode(0, "M"); q.addData(text); q.make();
  const n = q.getModuleCount(), size = canvas.width, cell = Math.floor(size / (n + 8)), off = Math.floor((size - cell * n) / 2);
  const c = canvas.getContext("2d"); c.fillStyle = "#fff"; c.fillRect(0, 0, size, size); c.fillStyle = "#061b31";
  for (let r = 0; r < n; r++) for (let k = 0; k < n; k++) if (q.isDark(r, k)) c.fillRect(off + k * cell, off + r * cell, cell, cell);
}

/* ───────────── Administrateur ───────────── */

const AUDIENCE = { etudiant: "Étudiants", entreprise: "Entreprises (maîtres et contacts de stage)", universite: "Administrations (départements de stage)" };
const SCAN = { etudiant: "Scannez pour créer votre compte étudiant et votre CV", entreprise: "Scannez pour identifier votre entreprise et recevoir les demandes de stage", universite: "Scannez pour identifier votre administration (département des stages)" };
const TONE = { open: "tn-ok", paused: "tn-warn", upcoming: "tn-info", ended: "tn-neutral", full: "tn-warn" };
const local = (iso) => { if (!iso) return ""; const d = new Date(iso); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };
const toIso = (v) => (v ? new Date(v).toISOString() : null);

export function CampaignsAdmin() {
  const [st, setSt] = useState({ loading: true }), [form, setForm] = useState(null), [share, setShare] = useState(null), [detail, setDetail] = useState(null);
  const load = async () => { const r = await api().get("/campagnes/admin/"); setSt(r.ok ? { list: r.data.campaigns } : { err: (r.data && r.data.detail) || "Serveur injoignable." }); };
  useEffect(() => { load(); }, []);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const list = st.list, open = list.filter((c) => c.state === "open").length, total = list.reduce((a, c) => a + c.signups, 0), fresh = list.reduce((a, c) => a + c.new_accounts, 0);

  const toggle = async (c) => { const r = await api().send("PATCH", `/campagnes/admin/${c.id}/`, { active: !c.active }); if (!r.ok) return toast(r.err, "err"); toast(c.active ? "Campagne mise en pause" : "Campagne reprise"); load(); };
  const remove = async (c) => {
    if (!(await confirmBox(`Supprimer « ${c.name} » ?`, `Le lien et le QR code cesseront de fonctionner. Les ${c.signups} compte(s) créé(s) sont conservés ; seul leur rattachement à la campagne est effacé.`, "Supprimer", true))) return;
    const r = await api().send("DELETE", `/campagnes/admin/${c.id}/`); if (!r.ok) return toast(r.err, "err"); toast("Campagne supprimée"); load();
  };

  return (
    <div className="view">
      <div className="ph"><div><span className="eyebrow">Administration</span><h1>Campagnes d’inscription</h1><p>Un lien et un QR code par campagne, pour les étudiants, les entreprises (maîtres et contacts de stage) ou les administrations (départements de stage) : la personne scanne, s’identifie et crée son compte.</p></div>
        <div className="ph-act"><Button icon="plus" onClick={() => setForm({})}>Nouvelle campagne</Button></div></div>
      <div className="cards" style={{ marginBottom: 16 }}>
        <div className="card"><div className="ci"><Icon name="send" /></div><div className="n">{open}</div><div className="l">Campagnes ouvertes</div></div>
        <div className="card"><div className="ci"><Icon name="users" /></div><div className="n">{total}</div><div className="l">Étudiants identifiés</div></div>
        <div className="card"><div className="ci"><Icon name="plus" /></div><div className="n">{fresh}</div><div className="l">Nouveaux comptes</div></div>
      </div>
      <section className="card sect"><div className="card-h"><h2>Campagnes</h2></div>
        {list.length === 0 ? <p className="sec-empty">Aucune campagne. Créez la première pour obtenir son lien et son QR code.</p> :
          <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Campagne</th><th>État</th><th>Période</th><th>Inscrits</th><th /></tr></thead><tbody>
            {list.map((c) => <tr key={c.id}>
              <td><b style={{ fontWeight: 400 }}>{c.name}</b><span className="t2"><span className="mono">{c.code}</span> · {AUDIENCE[c.audience || "etudiant"].split(" (")[0]}{c.description ? " · " + c.description : ""}</span></td>
              <td><span className={`tag ${TONE[c.state] || ""}`}>{c.state_label}</span></td>
              <td className="muted">{c.starts_at ? day(c.starts_at) : "Dès maintenant"} → {c.ends_at ? day(c.ends_at) : "sans fin"}</td>
              <td className="mono">{c.signups}{c.max_signups ? ` / ${c.max_signups}` : ""}<span className="t2">{c.new_accounts} nouveau(x)</span></td>
              <td style={{ whiteSpace: "nowrap" }}>
                <Button size="sm" onClick={() => setShare(c)}>Lien et QR code</Button>{" "}
                <Button variant="quiet" size="sm" onClick={() => setDetail(c)}>Inscrits</Button>{" "}
                <Button variant="quiet" size="sm" onClick={() => setForm(c)}>Modifier</Button>{" "}
                <Button variant="quiet" size="sm" onClick={() => toggle(c)}>{c.active ? "Pause" : "Reprendre"}</Button>{" "}
                <Button variant="quiet" size="sm" onClick={() => remove(c)} aria-label={`Supprimer ${c.name}`}><Icon name="trash" /></Button>
              </td></tr>)}
          </tbody></table></div>}
      </section>
      {form && <CampaignForm c={form} onClose={() => setForm(null)} onSaved={(c, isNew) => { setForm(null); load(); if (isNew) setShare(c); }} />}
      {share && <ShareDrawer c={share} onClose={() => setShare(null)} />}
      {detail && <DetailDrawer c={detail} onClose={() => setDetail(null)} />}
    </div>
  );
}

function CampaignForm({ c, onClose, onSaved }) {
  const isNew = !c.id;
  const [f, setF] = useState({ audience: c.audience || "etudiant", name: c.name || "", description: c.description || "", starts_at: local(c.starts_at), ends_at: local(c.ends_at), max_signups: c.max_signups || "" });
  const [err, setErr] = useState("");
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });
  const save = async () => {
    setErr("");
    if (!f.name.trim()) return setErr("Donnez un nom à la campagne.");
    const body = { ...(isNew ? { audience: f.audience } : {}), name: f.name, description: f.description, starts_at: toIso(f.starts_at), ends_at: toIso(f.ends_at), max_signups: f.max_signups || null };
    const r = isNew ? await api().send("POST", "/campagnes/admin/", body) : await api().send("PATCH", `/campagnes/admin/${c.id}/`, body);
    if (!r.ok) return setErr(r.err);
    toast(isNew ? "Campagne créée" : "Campagne enregistrée"); onSaved(r.data, isNew);
  };
  return (
    <Drawer title={isNew ? "Nouvelle campagne" : "Modifier la campagne"} onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save} busyLabel="Enregistrement…">{isNew ? "Créer la campagne" : "Enregistrer"}</Button></>}>
      <Field label="Public de la campagne" id="cpAud" hint={isNew ? "Le formulaire après le scan s’adapte au public. Non modifiable ensuite." : "Fixé à la création."}>
        <select className="input" id="cpAud" value={f.audience} onChange={set("audience")} disabled={!isNew}>
          {Object.entries(AUDIENCE).map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></Field>
      <Field label="Nom de la campagne" id="cpName" hint="Visible par la personne qui scanne. Ex. « Rentrée 2027 · UNIKIN » ou « Salon des entreprises »"><input className="input" id="cpName" value={f.name} onChange={set("name")} maxLength={120} autoFocus /></Field>
      <Field label="Description" id="cpDesc" optional hint="Lieu, stand, équipe…"><input className="input" id="cpDesc" value={f.description} onChange={set("description")} maxLength={400} /></Field>
      <div className="g2">
        <Field label="Début" id="cpStart" optional hint="Vide : ouverte tout de suite"><input className="input" id="cpStart" type="datetime-local" value={f.starts_at} onChange={set("starts_at")} /></Field>
        <Field label="Fin" id="cpEnd" optional hint="Vide : sans date de fin"><input className="input" id="cpEnd" type="datetime-local" value={f.ends_at} onChange={set("ends_at")} /></Field>
      </div>
      <Field label="Nombre maximal d’inscriptions" id="cpMax" optional hint="Vide : illimité"><input className="input" id="cpMax" type="number" min="1" value={f.max_signups} onChange={set("max_signups")} style={{ maxWidth: 180 }} /></Field>
      <ErrBox msg={err} />
    </Drawer>
  );
}

function ShareDrawer({ c, onClose }) {
  const cnv = useRef(null), [qrErr, setQrErr] = useState(""), link = campaignLink(c.code);
  useEffect(() => { drawQr(cnv.current, link).catch(() => setQrErr("QR code indisponible hors ligne : le lien reste utilisable.")); }, [link]);
  const copy = () => navigator.clipboard.writeText(link).then(() => toast("Lien copié"), () => toast("Copie impossible : sélectionnez le lien.", "err"));
  const png = () => { const a = document.createElement("a"); a.href = cnv.current.toDataURL("image/png"); a.download = `campagne-${c.code}.png`; a.click(); };
  const poster = () => {
    const w = window.open("", "_blank"); if (!w) return toast("Autorisez les fenêtres pour imprimer l’affiche.", "err");
    const img = cnv.current.toDataURL("image/png"), esc = (s) => String(s).replace(/[&<>"]/g, (x) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[x]));
    w.document.write(`<!doctype html><meta charset="utf-8"><title>${esc(c.name)} · STEP-Up</title><style>body{font-family:system-ui,sans-serif;color:#061b31;text-align:center;margin:48px}h1{font-weight:300;font-size:34px;margin:0 0 8px}p{font-weight:300;font-size:18px;margin:6px 0}img{width:340px;height:340px;margin:28px auto;display:block}.c{font-family:monospace;font-size:22px;letter-spacing:.2em}</style>
      <p style="color:#533afd;letter-spacing:.12em">STEP-UP PROGRAM</p><h1>${esc(c.name)}</h1>${c.description ? `<p>${esc(c.description)}</p>` : ""}
      <img src="${img}" alt=""><p>${SCAN[c.audience || "etudiant"]}</p><p>${esc(link)}</p><p class="c">${esc(c.code)}</p><script>onload=()=>print()<\/script>`);
    w.document.close();
  };
  return (
    <Drawer title="Lien et QR code" onClose={onClose} foot={<Button variant="quiet" onClick={onClose}>Fermer</Button>}>
      <p style={{ marginTop: 0 }}><b style={{ fontWeight: 400 }}>{c.name}</b>{c.state !== "open" && <> · <span className="tag tn-warn">{c.state_label}</span></>}</p>
      <div style={{ display: "flex", justifyContent: "center", margin: "8px 0 4px" }}><canvas ref={cnv} width="336" height="336" aria-label={`QR code de la campagne ${c.name}`} style={{ maxWidth: "100%", border: "1px solid var(--frost)", borderRadius: 4 }} /></div>
      <ErrBox msg={qrErr} />
      <Field label="Lien de la campagne" id="cpLink"><input className="input mono" id="cpLink" value={link} readOnly onFocus={(e) => e.target.select()} /></Field>
      <div className="aud-row" style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
        <Button size="sm" icon="send" onClick={copy}>Copier le lien</Button>
        <Button size="sm" variant="quiet" icon="dl" onClick={png} disabled={!!qrErr}>Télécharger le QR (PNG)</Button>
        <Button size="sm" variant="quiet" icon="book" onClick={poster} disabled={!!qrErr}>Imprimer l’affiche</Button>
      </div>
      <p className="muted" style={{ fontSize: 13 }}>Code de la campagne : <span className="mono">{c.code}</span>. Le QR code ne contient que ce lien, aucune donnée personnelle.</p>
    </Drawer>
  );
}

function DetailDrawer({ c, onClose }) {
  const [d, setD] = useState(null), [err, setErr] = useState("");
  useEffect(() => { api().get(`/campagnes/admin/${c.id}/`).then((r) => (r.ok ? setD(r.data) : setErr((r.data && r.data.detail) || "Serveur injoignable."))); }, [c.id]);
  return (
    <Drawer title={`Inscrits · ${c.name}`} onClose={onClose} foot={<Button variant="quiet" onClick={onClose}>Fermer</Button>}>
      <ErrBox msg={err} />
      {!d ? !err && <p className="muted">Chargement…</p> : <>
        <p className="muted" style={{ marginTop: 0 }}>{d.signups} étudiant(s) identifié(s), dont {d.new_accounts} nouveau(x) compte(s).</p>
        {d.by_university.length > 0 && <><h3 style={{ fontWeight: 300 }}>Par université</h3>
          <ul className="todo">{d.by_university.map((u) => <li key={u.university}><span>{u.university} · <b className="mono">{u.n}</b></span></li>)}</ul></>}
        <h3 style={{ fontWeight: 300 }}>Étudiants</h3>
        {d.people.length === 0 ? <p className="sec-empty">Personne pour le moment.</p> :
          <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Étudiant</th><th>Université</th><th>Le</th></tr></thead><tbody>
            {d.people.map((p) => <tr key={p.email}><td>{p.name}<span className="t2">{p.email}{p.birth_date ? ` · né(e) le ${day(p.birth_date)}` : ""}{p.new_account ? " · nouveau compte" : ""}</span></td>
              <td>{p.university || "—"}<span className="t2">{[p.niveau, p.filiere].filter(Boolean).join(" · ")}</span></td><td className="muted">{fmt(p.at)}</td></tr>)}
          </tbody></table></div>}
      </>}
    </Drawer>
  );
}

/* ───────────── Étudiant : parcours ouvert par le QR code ─────────────
   Une question par écran, dans l'ordre : nom → date de naissance → université → niveau → filière → ville
   → contact → mot de passe. Entrée valide la question ; un niveau choisi passe tout seul à la suite. */

const Q_ETU = ["name", "birth", "uni", "level", "vacation", "field", "city", "contact", "password"];
const VACATIONS = [["jour", "Vacation jour", "Cours dans la journée"], ["soir", "Vacation soir", "Cours en soirée"]];
/** Campagne d'un CP : promotion de l'auditoire → niveau du profil local. */
const LEVEL_OF = { g0: "bac", l1: "bac2", l2: "bac2", l3: "bac3", m1: "bac4", m2: "bac5", doc: "doc" };
/** Entreprise (maître ou contact de stage) / administration (département des stages) : l'organisation d'abord. */
const qOrg = (aud, existing) => aud === "entreprise" ? ["org", "name", "fonction", ...(existing ? [] : ["address"]), "contact", "password"] : ["org", "name", "fonction", "contact", "password"];
const FONCTIONS = {
  entreprise: ["Maître de stage", "Responsable RH", "Contact des stages", "Direction générale"],
  universite: ["Chef du Département des stages", "Secrétariat académique", "Doyen / Vice-doyen", "Appariteur"],
};
/** « 17052004 » ou « 17/05/2004 » → affichage « 17/05/2004 » (barres ajoutées pendant la frappe). */
const maskDate = (v) => { const d = String(v).replace(/\D/g, "").slice(0, 8); return [d.slice(0, 2), d.slice(2, 4), d.slice(4)].filter(Boolean).join("/"); };
/** « 17/05/2004 » → « 2004-05-17 », ou "" si la date n'existe pas (31/02…). */
function toIsoDate(v) {
  const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(v || ""); if (!m) return "";
  const d = new Date(Date.UTC(+m[3], +m[2] - 1, +m[1]));
  return d.getUTCDate() === +m[1] && d.getUTCMonth() === +m[2] - 1 ? `${m[3]}-${m[2]}-${m[1]}` : "";
}
function age(iso) { const b = new Date(iso + "T12:00"), n = new Date(); let a = n.getFullYear() - b.getFullYear(); if (n < new Date(n.getFullYear(), b.getMonth(), b.getDate())) a--; return a; }

export function CampaignJoin() {
  const { code = "" } = useParams(), nav = useNavigate(), SU = window.SU;
  const [info, setInfo] = useState(null), [loadErr, setLoadErr] = useState("");
  const [step, setStep] = useState(0), [dir, setDir] = useState(1), [err, setErr] = useState(""), [done, setDone] = useState(null), [mode, setMode] = useState("new");
  const [f, setF] = useState({ prenom: "", nom: "", postnom: "", naissance: "", niveau: "", vacation: "", email: "", tel: "", org: "", orgExisting: false, fonction: "", adresse: "" });
  const [orgHits, setOrgHits] = useState([]);
  const [pw, setPw] = useState(""), [pw2, setPw2] = useState(""), [cgu, setCgu] = useState(false);
  const [login, setLogin] = useState({ email: "", pw: "" }), [country, setCountry] = useState("CD"), [place, setPlace] = useState({ country: "CD", city: "Kinshasa", province: "KIN" });
  const [member, setMember] = useState(null), [notMe, setNotMe] = useState(false), [memberPw, setMemberPw] = useState(""), [askPw, setAskPw] = useState(false);
  const ctl = { uni: useRef(null), ccs: useRef(null), fil: useRef(null) }, box = useRef(null);
  const set = (k) => (e) => setF((o) => ({ ...o, [k]: e && e.target ? e.target.value : e }));
  const levels = SU.Ref.levels(), name = f.prenom.trim();
  const aud = (info && info.audience) || "etudiant", isOrg = aud !== "etudiant";
  const fold = (v) => String(v || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
  // Campagne d'un chef de promotion : université, niveau, filière et vacation viennent de son auditoire.
  const A = info && info.auditoire;
  const audUni = A ? SU.Ref.universities({ includePending: true }).find((x) => fold(x.name) === fold(A.university)) : null;
  const Q = isOrg ? qOrg(aud, f.orgExisting) : A ? ["name", "birth", ...(audUni ? [] : ["uni"]), "city", "contact", "password"] : Q_ETU;
  const orgName = () => aud === "universite" ? (() => { const u = ctl.uni.current && ctl.uni.current.get(); return u ? ((u.other && u.other.name) || (SU.Ref.university(u.university_id) || {}).name || "") : ""; })() : f.org.trim();
  // Entreprises déjà inscrites (noms seulement) : « Identifiez votre entreprise ».
  useEffect(() => {
    if (aud !== "entreprise" || f.org.trim().length < 2) { setOrgHits([]); return; }
    const t = setTimeout(() => fetch(`/api/campagnes/c/${encodeURIComponent(code)}/orgs/?q=${encodeURIComponent(f.org.trim())}`).then((r) => r.json()).then((d) => setOrgHits(d.results || [])).catch(() => {}), 250);
    return () => clearTimeout(t);
  }, [f.org, aud]); // eslint-disable-line

  useEffect(() => {
    (async () => {
      const r = await api().campaign(code);
      if (!r.ok) return setLoadErr(r.status === 404 ? "Ce lien de campagne n’existe pas ou a été supprimé." : r.err);
      setInfo(r.data);
      const me = SU.current();
      if (me && r.data.open) join(me, false);
    })();
  }, [code]); // eslint-disable-line
  // À chaque question : le premier champ prend le curseur (le clavier du téléphone s'ouvre directement).
  useEffect(() => {
    const t = setTimeout(() => { const q = Q[step], el = box.current && (q === "city" ? box.current.querySelector(".cj-nav button[type=submit]") // pays et ville déjà proposés : on ne rouvre pas la liste
      : box.current.querySelector(`[data-q="${q}"] input:not([type=checkbox]):not([disabled]), [data-q="${q}"] button.cj-opt`)); if (el) el.focus({ preventScroll: true }); }, 260);
    return () => clearTimeout(t);
  }, [step, info, mode]);

  async function join(me, isNew) {
    if (me.role !== aud) { setDone({ kind: "notstudent" }); return; }
    const r = await api().send("POST", `/campagnes/c/${code}/join/`, { university: me.univ || "", niveau: me.niveau || "", filiere: me.filiere || "",
      birth_date: me.naissance_date || "", new_account: isNew });
    if (!r.ok) { setErr(r.err); return; }
    setDone({ kind: isNew ? "new" : r.data.already ? "already" : "joined", aud: r.data.auditoire });
  }
  const pickFonction = (v) => { setF((o) => ({ ...o, fonction: v })); setErr(""); setTimeout(() => { setDir(1); setStep((s) => (Q[s] === "fonction" ? s + 1 : s)); }, 220); };

  const check = (q) => {
    if (q === "org") return aud === "universite" ? (ctl.uni.current.validate() ? "Indiquez votre université ou votre institut." : "") : f.org.trim().length < 2 ? "Indiquez le nom de votre entreprise." : "";
    if (q === "fonction") return f.fonction.trim() ? "" : "Indiquez votre fonction.";
    if (q === "address") return f.adresse.trim().length < 8 ? "Indiquez l’adresse du siège (avenue, numéro, commune)." : ctl.ccs.current.validate() ? "Indiquez le pays et la ville." : "";
    if (q === "name") return !name || !f.nom.trim() ? "Indiquez votre prénom et votre nom." : "";
    if (q === "birth") { if (!f.naissance) return "Indiquez votre date de naissance."; const iso = toIsoDate(f.naissance); if (!iso) return "Date invalide : jour/mois/année, par exemple 17/05/2004."; const a = age(iso); return a < 15 || a > 70 ? "Vérifiez la date : vous devez avoir entre 15 et 70 ans." : ""; }
    if (q === "uni") return ctl.uni.current.validate() ? "Indiquez votre université ou votre institut." : "";
    if (q === "level") return f.niveau ? "" : "Choisissez votre niveau.";
    if (q === "vacation") return f.vacation ? "" : "Choisissez votre vacation : jour ou soir.";
    if (q === "field") return ctl.fil.current.validate() ? "Indiquez votre filière." : "";
    if (q === "city") return ctl.ccs.current.validate() ? "Indiquez votre pays et votre ville." : "";
    if (q === "contact") return SU.validEmail(f.email.trim()) ? "" : "Adresse e-mail invalide.";
    if (!pwValid(pw)) return "Mot de passe : 8 caractères minimum, avec une lettre et un chiffre.";
    if (pw !== pw2) return "Les mots de passe ne correspondent pas.";
    return cgu ? "" : "Acceptez les conditions d’utilisation.";
  };
  const go = (to) => { setErr(""); setDir(to > step ? 1 : -1); setStep(to); };
  async function next(e, skipMatch) {
    e && e.preventDefault && e.preventDefault();
    setErr(""); const m = check(Q[step]); if (m) { setErr(m); return; }
    if (step < Q.length - 1) { go(step + 1); return; }
    if (isOrg) return orgFinish(skipMatch);
    const loc = ctl.ccs.current.get(), u = audUni ? { university_id: audUni.id } : ctl.uni.current.get();
    // Déjà membre ? La base croise les réponses ; si quelqu'un correspond, on demande « Est-ce vous ? ».
    if (!notMe && !skipMatch) {
      const m = await api().campaignPost(code, "match", { prenom: f.prenom, nom: f.nom, postnom: f.postnom, email: f.email, tel: f.tel,
        birth_date: toIsoDate(f.naissance), university: (u.other && u.other.name) || (SU.Ref.university(u.university_id) || {}).name || "" });
      if (m.ok && m.data.match) { setMember(m.data); setAskPw(false); setMemberPw(""); return; }
    }
    const r = await SU.register({ role: "etudiant", prenom: f.prenom, nom: [f.nom, f.postnom].map((x) => x.trim()).filter(Boolean).join(" "), email: f.email, tel: f.tel, org: "", adresse: "",
      pays: loc.country, ville: loc.city, university_id: u.university_id, university_other: u.other,
      niveau: A ? LEVEL_OF[A.promotion] || "bac2" : f.niveau, filiere: A ? A.filiere : ctl.fil.current.get(), vacation: A ? A.vacation : f.vacation }, pw);
    if (!r.ok) { setErr(r.err); if (r.field === "email") go(Q.indexOf("contact")); return; }
    const me = SU.current() || r.user;
    if (me && me.id) { Object.assign(me, { naissance_date: toIsoDate(f.naissance), postnom: f.postnom.trim() }); SU.save && SU.save(); }
    await join(me, true);
  }
  /** Entreprise / administration : « Est-ce vous ? » puis compte principal (nouvelle organisation) ou membre de son équipe (à valider). */
  async function orgFinish(skipMatch) {
    const organisation = orgName(), loc = ctl.ccs.current ? ctl.ccs.current.get() : { country: "CD", city: "" };
    if (!notMe && !skipMatch) {
      const m = await api().campaignPost(code, "match", { prenom: f.prenom, nom: f.nom, email: f.email, tel: f.tel, organisation });
      if (m.ok && m.data.match) { setMember(m.data); setAskPw(false); setMemberPw(""); return; }
    }
    const r = await api().campaignPost(code, "org-signup", { organisation, prenom: f.prenom, nom: f.nom, fonction: f.fonction, email: f.email, tel: f.tel,
      password: pw, adresse: f.adresse, ville: loc.city || "", pays: loc.country || "CD" });
    if (!r.ok) { setErr(r.err); if (/e-mail/i.test(r.err || "")) go(Q.indexOf("contact")); return; }
    if (r.data.pending) { setDone({ kind: "pending", org: r.data.organisation, nouveau: r.data.nouveau }); return; }
    const l = await SU.login(f.email, pw, true);
    if (!l.ok) { setErr(l.err); return; }
    await join(SU.current() || l.user, true);
  }
  /** « Oui, c'est moi » : le compte s'ouvre avec son mot de passe (d'abord celui saisi dans le formulaire). */
  async function itsMe(password) {
    setErr("");
    const c = await api().campaignPost(code, "claim", { ref: member.ref, password });
    if (!c.ok) {
      if (c.status === 401 && !askPw) { setAskPw(true); return; } // autre mot de passe que celui du formulaire : on demande celui du compte
      setErr(c.err); return;
    }
    const r = await SU.login(c.data.email, password, true);
    if (!r.ok) { setErr(r.err); return; }
    const me = SU.current() || r.user;
    if (me && me.id && !me.naissance_date) { Object.assign(me, { naissance_date: toIsoDate(f.naissance) }); SU.save && SU.save(); }
    const j = await api().send("POST", `/campagnes/c/${code}/join/`, { university: me.univ || "", niveau: me.niveau || f.niveau, filiere: me.filiere || "", birth_date: toIsoDate(f.naissance), new_account: false });
    if (!j.ok) { setErr(j.err); return; }
    setDone({ kind: "back", first: member.first_name, aud: j.data.auditoire }); setMember(null);
  }
  function notMine() {
    setErr(""); setNotMe(true); const by = member.by; setMember(null);
    if (by === "email") { go(Q.indexOf("contact")); setErr("Cette adresse e-mail appartient déjà à un compte STEP-Up : indiquez votre propre adresse."); return; }
    setTimeout(() => next(null, true), 0); // pas la même personne : on crée le nouveau compte
  }
  const pickVacation = (id) => { setF((o) => ({ ...o, vacation: id })); setErr(""); setTimeout(() => { setDir(1); setStep((s) => (Q[s] === "vacation" ? s + 1 : s)); }, 220); };
  const pickLevel = (id) => { setF((o) => ({ ...o, niveau: id })); setErr(""); setTimeout(() => { setDir(1); setStep((s) => (Q[s] === "level" ? s + 1 : s)); }, 220); };
  async function signIn() {
    setErr("");
    const r = await SU.login(login.email, login.pw, true);
    if (!r.ok) { setErr(r.err); return; }
    if (r.user.profileIncomplete) { nav("/completer-inscription", { replace: true }); return; }
    await join(r.user, false);
  }

  if (loadErr) return <Frame title="Campagne introuvable" sub={loadErr}><Link to="/connexion" className="btn btn-primary btn-block">Aller à la connexion</Link></Frame>;
  if (!info) return <Frame title="Campagne STEP-Up"><p className="muted">Chargement…</p></Frame>;
  if (member) return (
    <Frame title="Est-ce vous ?" sub="Un membre de STEP-Up correspond à vos réponses." className="cj-card">
      <div className="cj-member in-next"><span className="cj-av" aria-hidden="true">{(member.first_name || "?").slice(0, 1).toUpperCase()}</span>
        <div><b>{member.first_name}</b><span className="mono">{member.email_hint}</span><small>Déjà membre de STEP-Up</small></div></div>
      {!askPw ? <div className="cj-nav cj-yn">
          <Button className="btn-block" onClick={() => itsMe(pw)} busyLabel="Ouverture de votre compte…">Oui, c’est moi</Button>
          <Button variant="quiet" className="btn-block" onClick={notMine}>Non, ce n’est pas moi</Button></div>
        : <form className="auth-form" onSubmit={(e) => e.preventDefault()} noValidate>
          <p className="cj-help in-next">Pour ouvrir votre compte, saisissez le mot de passe de votre compte STEP-Up.</p>
          <Field label="Mot de passe de votre compte" id="cjMemberPw"><input className="input" id="cjMemberPw" type="password" autoComplete="current-password" value={memberPw} onChange={(e) => setMemberPw(e.target.value)} autoFocus /></Field>
          <ErrBox msg={err} />
          <Button type="submit" className="btn-block" onClick={() => itsMe(memberPw)} busyLabel="Ouverture…">Ouvrir mon compte</Button>
          <p className="auth-alt"><Link to="/mot-de-passe" className="lnk">Mot de passe oublié ?</Link> · <button type="button" className="lnk" onClick={notMine}>Ce n’est pas moi</button></p>
        </form>}
      {!askPw && <ErrBox msg={err} />}
    </Frame>
  );
  if (done) return <Done kind={done.kind} org={done.org} nouveau={done.nouveau} aud={done.aud} info={info} name={done.first || name} onCv={() => nav("/cv", { replace: true })} onHome={() => nav(HOME(SU.current()), { replace: true })} />;
  if (!info.open) return <Frame title={info.name} sub={info.message}>{SU.current() ? <Button className="btn-block" onClick={() => nav(HOME(SU.current()))}>Mon espace</Button> : <Link to="/connexion" className="btn btn-primary btn-block">Se connecter</Link>}</Frame>;
  if (SU.current()) return <Frame title={info.name}><p className="muted">Inscription à la campagne…</p><ErrBox msg={err} /></Frame>;

  if (mode === "login") return (
    <Frame title={info.name} sub="Connectez-vous : votre compte sera rattaché à cette campagne.">
      <form className="auth-form" onSubmit={(e) => e.preventDefault()} noValidate>
        <Field label="E-mail" id="cjEmail"><input className="input" id="cjEmail" type="email" autoComplete="email" value={login.email} onChange={(e) => setLogin({ ...login, email: e.target.value })} autoFocus /></Field>
        <Field label="Mot de passe" id="cjPw"><input className="input" id="cjPw" type="password" autoComplete="current-password" value={login.pw} onChange={(e) => setLogin({ ...login, pw: e.target.value })} /></Field>
        <ErrBox msg={err} />
        <Button type="submit" className="btn-block" onClick={signIn} busyLabel="Connexion…">Se connecter et rejoindre</Button>
      </form>
      <p className="auth-alt">Pas encore de compte ? <button type="button" className="lnk" onClick={() => { setErr(""); setMode("new"); }}>Créer mon compte</button></p>
    </Frame>
  );

  const QUESTION = {
    org: aud === "entreprise" ? "Identifiez votre entreprise" : "Identifiez votre administration",
    fonction: name ? `${name}, quelle est votre fonction ?` : "Quelle est votre fonction ?",
    address: "Où se trouve le siège de l’entreprise ?",
    name: isOrg ? "Qui êtes-vous ?" : "Comment vous appelez-vous ?",
    birth: name ? `Enchanté, ${name} ! Quelle est votre date de naissance ?` : "Quelle est votre date de naissance ?",
    uni: "Dans quelle université ou quel institut étudiez-vous ?",
    level: "En quel niveau êtes-vous ?",
    vacation: "Vous étudiez le jour ou le soir ?",
    field: "Quelle est votre filière ?",
    city: "Où habitez-vous ?",
    contact: name ? `${name}, comment vous joindre ?` : "Comment vous joindre ?",
    password: "Dernière étape : choisissez votre mot de passe",
  };
  const HELP = isOrg ? {
    org: aud === "entreprise" ? "Tapez son nom : si elle est déjà sur STEP-Up, choisissez-la dans la liste pour rejoindre son équipe." : "Choisissez votre université ou votre institut : vous représentez son Département des stages.",
    fonction: "Touchez votre fonction, ou précisez-la.",
    contact: "Votre e-mail sert à vous connecter ; vous y recevrez aussi les demandes de stage.",
    password: "Vous resterez connecté sur cet appareil pour recevoir les demandes de stage académique et professionnel.",
  } : { name: "Comme sur votre carte d’étudiant.", vacation: "Une seule vacation : les auditoires du jour et du soir sont séparés, même pour une filière de même nom.", contact: "Votre e-mail sert à vous connecter et à recevoir les réponses des entreprises.", password: "Vous l’utiliserez pour vous connecter à STEP-Up." };
  const last = step === Q.length - 1, pct = Math.round((step / Q.length) * 100);
  const show = (q) => ({ "data-q": q, hidden: Q[step] !== q, className: `cj-q-body${Q[step] === q ? (dir > 0 ? " in-next" : " in-prev") : ""}` });

  return (
    <Frame title={info.name} className="cj-card">
      {A && <p className="cj-aud"><Icon name="users" /><span>Auditoire <b>{A.promotion_label} {A.filiere}</b>{A.vacation_label ? ` · ${A.vacation_label}` : ""} — {A.university}{A.chef ? <><br />Campagne de votre CP : {A.chef}</> : null}</span></p>}
      <div className="cj-top">
        <span className="cj-count">Question {step + 1} sur {Q.length}</span>
        <div className="cj-bar" role="progressbar" aria-valuemin={0} aria-valuemax={100} aria-valuenow={pct} aria-label="Progression"><i style={{ width: `${Math.max(pct, 4)}%` }} /></div>
      </div>
      <form ref={box} className="auth-form cj-form" onSubmit={(e) => e.preventDefault()} noValidate>
        <h2 key={"t" + step} className={`cj-q ${dir > 0 ? "in-next" : "in-prev"}`} aria-live="polite">{QUESTION[Q[step]]}</h2>
        {HELP[Q[step]] && <p key={"h" + step} className={`cj-help ${dir > 0 ? "in-next" : "in-prev"}`}>{HELP[Q[step]]}</p>}

        {isOrg && <>
          <div {...show("org")}>{aud === "universite" ? <UniversityAutocomplete ref={ctl.uni} required /> : <>
            <Field label="Nom de l’entreprise" id="cjOrg"><input className="input" id="cjOrg" value={f.org} autoComplete="organization"
              onChange={(e) => { const v = e.target.value; setF((o) => ({ ...o, org: v, orgExisting: orgHits.some((h) => fold(h) === fold(v)) })); }} /></Field>
            {orgHits.length > 0 && <div className="cj-opts" role="listbox" aria-label="Entreprises déjà inscrites">
              {orgHits.map((h) => <button key={h} type="button" className={`cj-opt${f.orgExisting && fold(h) === fold(f.org) ? " on" : ""}`} onClick={() => setF((o) => ({ ...o, org: h, orgExisting: true }))}>
                <b>{h}</b><small>Déjà sur STEP-Up · rejoindre son équipe</small></button>)}</div>}
            {f.orgExisting && <p className="cj-echo">Vous rejoindrez l’équipe de « {f.org} » après validation.</p>}</>}
          </div>
          <div {...show("fonction")}>
            <div className="cj-opts" role="radiogroup" aria-label="Fonction">
              {FONCTIONS[aud].map((v) => <button key={v} type="button" role="radio" aria-checked={f.fonction === v} className={`cj-opt${f.fonction === v ? " on" : ""}`} onClick={() => pickFonction(v)}><b>{v}</b></button>)}
            </div>
            <Field label="Autre fonction" id="cjFct" optional><input className="input" id="cjFct" value={FONCTIONS[aud].includes(f.fonction) ? "" : f.fonction} onChange={set("fonction")} placeholder="Précisez votre fonction" /></Field>
          </div>
          {aud === "entreprise" && !f.orgExisting && <div {...show("address")}>
            <CountryCitySelect ref={ctl.ccs} country="CD" city="Kinshasa" required labels={{ country: "Pays", city: "Ville" }} autoFocusCity={false} onChange={(v) => { setCountry(v.country || "CD"); setPlace(v); }} />
            <AddressCascade label="Adresse du siège" required country={place.country} province={place.province} city={place.city} onChange={(t) => setF((x) => ({ ...x, adresse: t }))} />
          </div>}
        </>}
        <div {...show("name")}>
          <div className="g2"><Field label="Prénom" id="cjPrenom"><input className="input" id="cjPrenom" value={f.prenom} onChange={set("prenom")} autoComplete="given-name" /></Field>
            <Field label="Nom" id="cjNom"><input className="input" id="cjNom" value={f.nom} onChange={set("nom")} autoComplete="family-name" /></Field></div>
          {!isOrg && <Field label="Postnom" id="cjPostnom" optional><input className="input" id="cjPostnom" value={f.postnom} onChange={set("postnom")} autoComplete="additional-name" /></Field>}
        </div>
        {!isOrg && <><div {...show("birth")}>
          <Field label="Date de naissance" id="cjBirth" hint="Jour / mois / année"><input className="input cj-date" id="cjBirth" inputMode="numeric" placeholder="JJ/MM/AAAA" maxLength={10} value={f.naissance}
            onChange={(e) => setF((o) => ({ ...o, naissance: maskDate(e.target.value) }))} autoComplete="bday" /></Field>
          {toIsoDate(f.naissance) && !check("birth") && <p className="cj-echo">{age(toIsoDate(f.naissance))} ans · {new Date(toIsoDate(f.naissance) + "T12:00").toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" })}</p>}
        </div>
        <div {...show("uni")}><UniversityAutocomplete ref={ctl.uni} required /></div>
        <div {...show("level")}>
          <div className="cj-opts" role="radiogroup" aria-label="Niveau">
            {levels.map((l) => <button key={l.id} type="button" role="radio" aria-checked={f.niveau === l.id} className={`cj-opt${f.niveau === l.id ? " on" : ""}`} onClick={() => pickLevel(l.id)}>
              <b>{l.label}</b><small>{l.hint}</small></button>)}
          </div>
        </div>
        <div {...show("vacation")}>
          <div className="cj-opts" role="radiogroup" aria-label="Vacation">
            {VACATIONS.map(([id, l, h]) => <button key={id} type="button" role="radio" aria-checked={f.vacation === id} className={`cj-opt${f.vacation === id ? " on" : ""}`} onClick={() => pickVacation(id)}>
              <b>{l}</b><small>{h}</small></button>)}
          </div>
        </div>
        <div {...show("field")}><AssistedInput ref={ctl.fil} label="Filière" required requiredMsg="Indiquez votre filière." source={() => SU.Ref.fields().map((x) => x.name)} createHint="Nouvelle filière" /></div>
        <div {...show("city")}><CountryCitySelect ref={ctl.ccs} country="CD" city="Kinshasa" required labels={{ country: "Pays", city: "Ville" }} autoFocusCity={false} onChange={(v) => setCountry(v.country || "CD")} /></div></>}
        <div {...show("contact")}>
          <Field label="E-mail" id="cjMail"><input className="input" id="cjMail" type="email" inputMode="email" value={f.email} onChange={set("email")} autoComplete="email" /></Field>
          <PhoneInput id="cjTel" value={f.tel} onChange={(v) => setF((o) => ({ ...o, tel: v }))} country={country} optional />
        </div>
        <div {...show("password")}>
          <PasswordPair value={pw} confirm={pw2} onChange={setPw} onConfirm={setPw2} idp="cjPw" />
          <label className="check"><input type="checkbox" checked={cgu} onChange={(e) => setCgu(e.target.checked)} />J’accepte les conditions d’utilisation.</label>
          <LegalLinks />
        </div>

        <ErrBox msg={err} />
        <div className="cj-nav">
          {step > 0 && <Button variant="quiet" onClick={() => go(step - 1)} aria-label="Question précédente"><Icon name="back" />Retour</Button>}
          {!["level", "vacation"].includes(Q[step]) && (Q[step] !== "fonction" || (f.fonction && !FONCTIONS[aud].includes(f.fonction))) && <Button type="submit" className="btn-block" onClick={next} busyLabel="Création du compte…">{last ? "Créer mon compte" : "Continuer"}</Button>}
        </div>
        {!["level", "vacation", "fonction"].includes(Q[step]) && !last && <p className="cj-kbd">ou appuyez sur Entrée ↵</p>}
      </form>
      <p className="auth-alt">Déjà un compte STEP-Up ? <button type="button" className="lnk" onClick={() => { setErr(""); setMode("login"); }}>Se connecter</button></p>
    </Frame>
  );
}

/** Fin du parcours : installation de l'application proposée (l'étudiant n'a qu'à valider), puis le CV. */
function Done({ kind, info, name, org, nouveau, aud, onCv, onHome }) {
  const s = usePwa(), [asked, setAsked] = useState(false), isOrg = info.audience && info.audience !== "etudiant";
  if (kind === "pending") return (
    <Frame title={name ? `Merci, ${name} !` : "Demande envoyée"} sub={nouveau ? `STEP-Up vérifie votre demande pour « ${org} » avant d’ouvrir son espace.` : `« ${org} » est déjà sur STEP-Up : votre demande pour rejoindre son équipe a été envoyée à son responsable et à l’administration STEP-Up.`}>
      <div className="g-done"><Icon name="pulse" /><span>En attente de validation · vous recevrez un e-mail</span></div>
      <p className="muted">Dès que votre compte est validé, connectez-vous avec votre e-mail et votre mot de passe : vous resterez connecté pour recevoir les demandes de stage.</p>
      <Link to="/connexion" className="btn btn-primary btn-block">Aller à la connexion</Link>
    </Frame>
  );
  if (kind === "notstudent") return <Frame title={info.name} sub={info.audience === "etudiant" ? "Cette campagne concerne les comptes étudiants." : info.audience === "entreprise" ? "Cette campagne concerne les comptes entreprise." : "Cette campagne concerne les départements des stages."}><Button className="btn-block" onClick={onHome}>Mon espace</Button></Frame>;
  const title = kind === "back" ? `Bienvenue, ${name} !` : kind === "new" ? (name ? `Bienvenue, ${name} !` : "Votre compte est créé") : kind === "already" ? "Vous êtes déjà inscrit" : "Vous êtes inscrit";
  const sub = isOrg ? (kind === "back" ? `Heureux de vous revoir : vous êtes connecté à votre compte et inscrit à « ${info.name} ».` : `Votre compte est créé. À l’étape suivante, autorisez les notifications : vous serez prévenu de chaque demande de stage académique ou professionnel.`) : kind === "back" ? `Heureux de vous revoir : vous êtes connecté à votre compte STEP-Up et inscrit à « ${info.name} ».` : kind === "new" ? `Votre compte STEP-Up est créé et vous êtes inscrit à « ${info.name} ». Prochaine étape : votre CV.` : `Votre compte est rattaché à « ${info.name} ».`;
  const canInstall = s && !s.standalone && s.canInstall, ios = s && !s.standalone && s.ios && !s.installed;
  const install = async () => { setAsked(true); const out = await window.SUPwa.install(); if (out === "accepted") toast("Application installée"); };
  return (
    <Frame title={title} sub={sub}>
      <div className="g-done"><Icon name="check" /><span>{kind === "back" ? "Connecté à votre compte · inscription enregistrée" : "Inscription enregistrée"}</span></div>
      {aud && <div className={`alert ${aud.status === "error" ? "warn" : "info"}`} role="status"><Icon name="users" /><span>
        {aud.status === "pending" ? <>Votre demande pour rejoindre l’auditoire <b>{aud.name}</b> est envoyée à <b>{aud.chef}</b>, votre CP. Dès que votre CP la valide, vous voyez votre groupe dans « e-Valve ».{aud.corrections && aud.corrections.length > 0 && <><br />Votre profil suit maintenant celui de votre CP : {aud.corrections.map((c) => `${c.field} : ${c.his}`).join(" · ")}.</>}</>
          : aud.status === "member" ? <>Vous êtes déjà membre de l’auditoire <b>{aud.name}</b>.</>
          : aud.status === "other" ? <>Vous êtes déjà membre d’un autre auditoire : <b>{aud.name}</b>.</>
          : <>Auditoire <b>{aud.name}</b> : {aud.message}</>}</span></div>}
      {canInstall && !asked && <div className="cj-install"><Icon name="dl" /><div><b>Installez l’application STEP-Up</b><p>Ouverture en un geste depuis l’écran d’accueil, notifications et consultation hors ligne.</p></div>
        <Button className="btn-block" onClick={install}>Installer l’application</Button></div>}
      {ios && <div className="cj-install"><Icon name="dl" /><div><b>Ajoutez STEP-Up à l’écran d’accueil</b><p>Dans Safari, touchez Partager ⬆︎ puis « Sur l’écran d’accueil ».</p></div></div>}
      {isOrg ? <Button className="btn-block" variant={canInstall && !asked ? "quiet" : "primary"} onClick={onHome}>Ouvrir mon espace</Button>
        : <Button className="btn-block" variant={canInstall && !asked ? "quiet" : "primary"} onClick={onCv}>{kind === "new" ? "Constituer mon CV" : "Mon CV"}</Button>}
      {!isOrg && <p className="auth-alt"><button type="button" className="lnk" onClick={onHome}>Aller à mon espace</button></p>}
    </Frame>
  );
}
