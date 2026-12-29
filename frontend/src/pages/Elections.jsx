/* Module Élections (backend/elections, docs/elections.md) — de la candidature au vote.
   · Étudiant (/elections) : code d'accès remis par la Coordination → candidats et discours (YouTube),
     enrôlement (code acheté, paiement en ligne ou gratuit) → jeton de vote personnel, candidature,
     vote unique (1 choix) ou multiple (N choix), reçu à vérifier dans l'urne publique, résultats.
   · Coordination (/coord/elections) : création (portée, dates, postes, prix), validation des candidatures,
     codes d'enrôlement à imprimer, observateurs, émargement, clôture.
   Vote secret : le bulletin n'est jamais relié au compte ; l'urne est chaînée (SHA-256) et vérifiable ici même. */
import React, { useEffect, useMemo, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { Button, Field, Icon } from "../components/ui.jsx";
import { Drawer, ErrBox, Modal } from "../components/overlay.jsx";
import { confirmBox, toast } from "../components/feedback.jsx";
import { ApiImg } from "../components/ActivityFeed.jsx";
import { fmt, fmtLong } from "../lib/format.js";
import { can } from "../lib/can.js";

const api = () => window.SUApi;
const errOf = (r) => r.err || (r.data && r.data.detail) || "Serveur injoignable.";
const PHASES = [["candidatures", "Candidatures", "cand_start"], ["campagne", "Campagne", "cand_end"], ["vote", "Vote", "vote_start"], ["resultats", "Résultats", "vote_end"]];
const ORDER = ["preparation", "candidatures", "campagne", "vote", "resultats"];
const NEXT = { preparation: ["cand_start", "Ouverture des candidatures"], candidatures: ["cand_end", "Fin des candidatures"], campagne: ["vote_start", "Ouverture du vote"], vote: ["vote_end", "Clôture du vote"] };
const money = (v, cur) => new Intl.NumberFormat("fr-FR", { style: "currency", currency: cur || "CDF", maximumFractionDigits: 0 }).format(Number(v));
const initials = (n) => String(n || "?").split(/\s+/).map((x) => x[0]).slice(0, 2).join("").toUpperCase();

/* ── Outils communs ── */

function useCountdown(iso) {
  const [now, setNow] = useState(Date.now());
  useEffect(() => { if (!iso) return undefined; const t = setInterval(() => setNow(Date.now()), 1000); return () => clearInterval(t); }, [iso]);
  if (!iso) return null;
  const s = Math.max(0, Math.floor((new Date(iso) - now) / 1000));
  return { d: Math.floor(s / 86400), h: Math.floor((s % 86400) / 3600), m: Math.floor((s % 3600) / 60), s: s % 60, done: s === 0 };
}

function Countdown({ e }) {
  const nx = NEXT[e.phase], c = useCountdown(nx && e[nx[0]]);
  if (!nx || !c) return null;
  return (
    <div className="el-count" aria-live="off"><span className="eyebrow">{nx[1]} dans</span>
      <div>{[[c.d, "j"], [c.h, "h"], [c.m, "min"], [c.s, "s"]].map(([v, l]) => <span key={l}><b>{String(v).padStart(2, "0")}</b><small>{l}</small></span>)}</div></div>
  );
}

function PhaseRail({ e }) {
  const cur = ORDER.indexOf(e.phase);
  return (
    <ol className="el-rail">{PHASES.map(([k, l, d], i) => {
      const idx = ORDER.indexOf(k), st = idx < cur ? "done" : idx === cur ? "on" : "";
      return <li key={k} className={st}><span className="el-rail-dot">{st === "done" ? <Icon name="check" /> : i + 1}</span><b>{l}</b><small>{fmt(e[d])}</small></li>;
    })}</ol>
  );
}

function Avatar({ e, c, size = "" }) {
  return c.photo ? <ApiImg path={`/elections/${e.id}/candidats/${c.id}/photo/`} alt={c.name} className={`el-av ${size}`} fallback={<span className={`el-av ini ${size}`}>{initials(c.name)}</span>} />
    : <span className={`el-av ini ${size}`}>{initials(c.name)}</span>;
}

const ytThumb = (id) => `https://i.ytimg.com/vi/${id}/hqdefault.jpg`;
function YouTube({ id, title }) {
  return <div className="el-yt"><iframe src={`https://www.youtube-nocookie.com/embed/${id}?rel=0&modestbranding=1`} title={title} allow="accelerometer; encrypted-media; gyroscope; picture-in-picture; fullscreen" allowFullScreen loading="lazy" referrerPolicy="strict-origin-when-cross-origin" /></div>;
}

/* ── Urne : vérification des empreintes dans le navigateur (SHA-256) ── */

const canon = (o) => "{" + Object.keys(o).sort().map((k) => JSON.stringify(k) + ":" + JSON.stringify(o[k])).join(",") + "}";
async function sha256(text) {
  const b = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
}
async function verifyLocally(u) {
  let prev = u.genesis;
  for (const b of u.ballots) {
    if (b.prev_hash !== prev) return { ok: false, at: b.seq };
    if (b.choices) { const h = await sha256(`${u.election}|${b.seq}|${b.prev_hash}|${b.receipt}|${canon(b.choices)}`); if (h !== b.hash) return { ok: false, at: b.seq }; }
    prev = b.hash;
  }
  return { ok: true, full: u.closed };
}

function Results({ e, results, stats }) {
  const part = stats && stats.eligible ? Math.round(100 * stats.ballots / stats.eligible) : null;
  return (
    <div className="el-results">
      <div className="el-kpis">
        <div><b>{stats.ballots}</b><span>bulletins</span></div>
        <div><b>{stats.voters}</b><span>électeurs enrôlés</span></div>
        {stats.eligible != null && <div><b>{stats.eligible}</b><span>étudiants concernés</span></div>}
        {part != null && <div><b>{part}%</b><span>participation</span></div>}
      </div>
      {results.map((p) => (
        <section key={p.post} className="el-res card sect">
          <div className="card-h"><h2>{p.title}</h2><span className="muted">{p.seats > 1 ? `${p.seats} sièges` : "1 siège"} · {p.blank} blanc{p.blank > 1 ? "s" : ""}</span></div>
          {p.tie && <div className="alert warn"><Icon name="shield" /><span>Égalité au dernier siège : la Coordination départage selon le règlement de l’élection.</span></div>}
          <ul>{p.candidates.map((c, i) => (
            <li key={c.id} className={c.elected ? "won" : ""} style={{ animationDelay: `${i * 90}ms` }}>
              <Avatar e={e} c={{ ...c, photo: true }} />
              <div className="el-bar"><div className="el-bar-h"><b>{c.name}</b>{c.elected && <span className="el-won"><Icon name="check" />Élu{p.seats > 1 ? "(e)" : ""}</span>}<span className="sp" /><span className="mono">{c.votes} voix · {c.share}%</span></div>
                <span className="el-gauge"><i style={{ width: `${c.share}%` }} /></span></div>
            </li>))}</ul>
        </section>
      ))}
    </div>
  );
}

function Urne({ e, mine }) {
  const [u, setU] = useState(null), [err, setErr] = useState(""), [q, setQ] = useState(mine || ""), [hit, setHit] = useState(null), [chk, setChk] = useState(null), [all, setAll] = useState(false);
  const load = async (recu = "") => { const r = await api().get(`/elections/${e.id}/urne/${recu ? `?recu=${encodeURIComponent(recu)}` : ""}`); if (!r.ok) return setErr(errOf(r)); setU(r.data); if (recu) setHit(r.data.search); };
  useEffect(() => { load(mine || ""); }, [e.id]); // eslint-disable-line
  if (err) return <ErrBox msg={err} />;
  if (!u) return <div className="nw-empty">Chargement de l’urne…</div>;
  const shown = all ? u.ballots : u.ballots.slice(-12);
  return (
    <section className="card sect el-urne">
      <div className="card-h"><h2>Urne publique</h2><span className={`tag ${u.valid ? "tn-ok" : "tn-err"}`}>{u.valid ? "Urne intacte" : `Anomalie au bulletin n° ${u.broken_at}`}</span></div>
      <p className="muted" style={{ marginTop: 0 }}>Chaque bulletin porte un reçu et une empreinte qui dépend du bulletin précédent : retirer ou modifier un seul bulletin casserait toute la chaîne.
        {u.closed ? " Le vote est clos : le contenu des bulletins est publié, vérifiable par chacun." : " Le contenu des bulletins reste caché jusqu’à la clôture."}</p>
      <div className="el-urne-tools">
        <form className="pay-code" onSubmit={(ev) => { ev.preventDefault(); load(q.trim()); }}>
          <input className="input mono" value={q} onChange={(ev) => setQ(ev.target.value.toUpperCase())} placeholder="Mon reçu R-XXXX-XXXX-XX" aria-label="Rechercher mon reçu" />
          <Button type="submit" variant="ghost" icon="search">Retrouver mon bulletin</Button></form>
        <Button variant="quiet" icon="shield" onClick={async () => { setChk({ busy: true }); setChk(await verifyLocally(u)); }}>Vérifier l’urne dans mon navigateur</Button>
      </div>
      {hit && <div className={`alert ${hit.found ? "ok" : "err"}`}><Icon name={hit.found ? "check" : "x"} /><span>{hit.found ? <>Votre bulletin est bien dans l’urne : <b>n° {hit.seq}</b>.</> : "Aucun bulletin avec ce reçu."}</span></div>}
      {chk && !chk.busy && <div className={`alert ${chk.ok ? "ok" : "err"}`}><Icon name={chk.ok ? "check" : "x"} /><span>{chk.ok ? <>Vérification faite sur votre appareil : les {u.total} bulletin(s) sont enchaînés sans rupture{chk.full ? ", et chaque empreinte correspond à son contenu" : ""}.</> : `Rupture de la chaîne au bulletin n° ${chk.at}.`}</span></div>}
      <div className="tbl-wrap"><table className="tbl el-chain"><thead><tr><th>N°</th><th>Reçu</th><th>Empreinte</th>{u.closed && <th>Bulletin</th>}</tr></thead><tbody>
        {shown.map((b) => <tr key={b.seq} className={hit && hit.seq === b.seq ? "hit" : ""}><td className="mono">{b.seq}</td><td className="mono">{b.receipt}</td>
          <td className="mono el-hash" title={b.hash}>{b.hash.slice(0, 10)}…{b.hash.slice(-6)}</td>
          {u.closed && <td className="mono muted">{Object.values(b.choices).every((x) => !x.length) ? "blanc" : Object.values(b.choices).flat().length + " choix"}</td>}</tr>)}
        {u.total === 0 && <tr><td colSpan={4} className="muted">Aucun bulletin pour le moment.</td></tr>}
      </tbody></table></div>
      {u.total > 12 && <Button size="sm" variant="quiet" onClick={() => setAll(!all)}>{all ? "Afficher les 12 derniers" : `Afficher les ${u.total} bulletins`}</Button>}
    </section>
  );
}

/* ── Candidats et discours ── */

function CandidateDrawer({ e, c, post, onClose }) {
  return (
    <Drawer title={c.name} className="wide el-cand-drawer" onClose={onClose} foot={<Button variant="quiet" onClick={onClose}>Fermer</Button>}>
      <div className="el-cand-hero"><Avatar e={e} c={c} size="xl" /><div><span className="eyebrow">Candidat · {post.title}</span><h2>{c.name}</h2>
        {c.slogan && <p className="el-slogan">« {c.slogan} »</p>}<small className="muted">{[c.university, c.promotion].filter(Boolean).join(" · ")}</small></div></div>
      {c.youtube_id && <><span className="eyebrow">Discours de campagne</span><YouTube id={c.youtube_id} title={`Discours de ${c.name}`} /></>}
      <span className="eyebrow">Programme</span>
      <div className="el-prog">{c.programme.split(/\n+/).map((l, i) => <p key={i}>{l}</p>)}</div>
    </Drawer>
  );
}

function CandidatesGrid({ e, onOpen }) {
  const total = e.posts.reduce((s, p) => s + p.candidates.length, 0);
  if (!total) return <div className="nw-empty">{e.phase === "candidatures" || e.phase === "preparation" ? "Les candidatures validées par la Coordination apparaîtront ici." : "Aucun candidat."}</div>;
  return e.posts.map((p) => p.candidates.length > 0 && (
    <section key={p.id} className="el-post">
      <div className="el-post-h"><h2>{p.title}</h2><span className="muted">{p.candidates.length} candidat{p.candidates.length > 1 ? "s" : ""} · {p.seats > 1 ? `vote multiple, ${p.seats} choix` : "vote unique"}</span></div>
      <div className="el-cands">{p.candidates.map((c, i) => (
        <button key={c.id} type="button" className="el-cand" style={{ animationDelay: `${i * 70}ms` }} onClick={() => onOpen(c, p)}>
          <span className="el-cand-ph"><Avatar e={e} c={c} size="lg" />{c.youtube_id && <span className="el-cand-play"><Icon name="play" /></span>}</span>
          <b>{c.name}</b>{c.slogan && <span className="el-slogan">« {c.slogan} »</span>}<small>{c.university}</small>
          <span className="el-cand-more">Programme{c.youtube_id ? " et discours" : ""} →</span>
        </button>))}</div>
    </section>
  ));
}

function VideoWall({ e }) {
  const vids = e.posts.flatMap((p) => p.candidates.filter((c) => c.youtube_id).map((c) => ({ ...c, post: p.title })));
  const [cur, setCur] = useState(vids[0] && vids[0].id);
  const v = vids.find((x) => x.id === cur) || vids[0];
  return (
    <section className="el-wall">
      <div className="el-wall-h"><div><span className="eyebrow">Discours des candidats</span><h2>Regardez la campagne</h2></div>
        {e.youtube_channel && <a className="btn btn-ghost btn-sm" href={e.youtube_channel} target="_blank" rel="noopener noreferrer"><Icon name="play" />Chaîne YouTube de l’élection</a>}</div>
      {!v ? <div className="nw-empty">Les vidéos des discours apparaîtront ici dès que les candidatures seront validées.</div> : (
        <div className="el-wall-grid">
          <div className="el-wall-player"><YouTube key={v.youtube_id} id={v.youtube_id} title={`Discours de ${v.name}`} />
            <div className="el-wall-cap"><Avatar e={e} c={v} /><div><b>{v.name}</b><small>{v.post}{v.slogan ? ` · « ${v.slogan} »` : ""}</small></div></div></div>
          <ol className="el-wall-list">{vids.map((x) => <li key={x.id}><button type="button" className={x.id === v.id ? "on" : ""} onClick={() => setCur(x.id)}>
            <span className="el-thumb"><img src={ytThumb(x.youtube_id)} alt="" loading="lazy" /><Icon name="play" /></span><span><b>{x.name}</b><small>{x.post}</small></span></button></li>)}</ol>
        </div>)}
    </section>
  );
}

/* ── Enrôlement, candidature ── */

function TokenCard({ e, token, onSeen }) {
  const [shown, setShown] = useState(false);
  return (
    <div className="el-token">
      <span className="eyebrow">Votre jeton de vote personnel</span>
      <div className="el-token-v mono">{shown ? token : "VOTE-••••-••••"}</div>
      <p>Il sert <b>une seule fois</b>, pour valider votre vote. Notez-le (ou faites une capture) : il ne sera plus affiché ensuite. En cas de perte, la Coordination peut en émettre un nouveau tant que vous n’avez pas voté.</p>
      <div className="pay-act" style={{ marginTop: 8 }}>{!shown ? <Button icon="eye" onClick={() => setShown(true)}>Afficher mon jeton</Button>
        : <><Button variant="ghost" onClick={() => navigator.clipboard.writeText(token).then(() => toast("Jeton copié"))}>Copier</Button>
          <Button onClick={async () => { await api().send("POST", `/elections/${e.id}/jeton/`, {}); onSeen(); }}>J’ai noté mon jeton</Button></>}</div>
    </div>
  );
}

function EnrolPanel({ e, reload }) {
  const [code, setCode] = useState(""), [err, setErr] = useState("");
  const me = e.me;
  if (!me.eligible) return <div className="vl-deny"><Icon name="shield" /><h2 style={{ fontWeight: 300 }}>Réservé aux étudiants concernés</h2><p className="muted">{e.scope_label}</p></div>;
  if (me.enrolled) return (
    <section className="card sect el-enrolled">
      <div className="pay-ok"><Icon name="check" /><div><b>Vous êtes enrôlé comme électeur</b><span className="t2">{me.voted ? "Vous avez voté. Merci !" : e.phase === "vote" ? "Le vote est ouvert : rendez-vous dans « Voter »." : `Le vote ouvrira le ${fmtLong(e.vote_start)}.`}</span></div></div>
      {me.token && !me.voted && <TokenCard e={e} token={me.token} onSeen={reload} />}
    </section>
  );
  if (!me.inscription_ok) return <div className="alert warn"><Icon name="pause" /><span>Votre inscription STEP-Up doit d’abord être validée par la Coordination pour vous enrôler.</span></div>;
  const send = async (body) => { setErr(""); const r = await api().send("POST", `/elections/${e.id}/enrolement/`, body); if (!r.ok) return setErr(errOf(r)); toast("Enrôlement confirmé : votre jeton de vote est prêt"); reload(); };
  return (
    <section className="card sect el-enrol">
      <div className="card-h"><h2>S’enrôler comme électeur</h2>{!e.free && <span className="tag plain">{money(e.enrol_price, e.currency)}</span>}</div>
      <p className="muted" style={{ marginTop: 0 }}>L’enrôlement vous inscrit sur la liste électorale et vous donne votre jeton de vote personnel, à usage unique.</p>
      {e.free ? <Button icon="check" onClick={() => send({})} busyLabel="Enrôlement…">M’enrôler gratuitement</Button> : (
        <div className="el-enrol-ways">
          <div><span className="eyebrow">J’ai acheté un code</span><p className="muted">Auprès de la Coordination ou d’un point de vente.</p>
            <form className="pay-code" onSubmit={(ev) => { ev.preventDefault(); send({ code }); }}>
              <input className="input mono" value={code} onChange={(ev) => setCode(ev.target.value.toUpperCase())} placeholder="ENR-XXXX-XXXX" aria-label="Code d’enrôlement" />
              <Button type="submit">Valider</Button></form></div>
          {e.pay_code && <div><span className="eyebrow">Ou je paie en ligne</span><p className="muted">Mobile Money ou virement : l’enrôlement est automatique après confirmation.</p>
            <Link className="btn btn-ghost" to={`/payer/${e.pay_code}`}><Icon name="card" />Payer {money(e.enrol_price, e.currency)}</Link></div>}
        </div>)}
      <ErrBox msg={err} />
    </section>
  );
}

const candTag = (s) => ({ approved: "tn-ok", rejected: "tn-err", withdrawn: "tn-neutral" }[s] || "tn-warn");

function Conditions({ p, title }) {
  if (!p || !p.conditions) return null;
  return <div className="el-conds"><span className="eyebrow">{title || "Conditions pour ce poste"}</span><ul>{p.conditions.split(/\n+/).filter((l) => l.trim()).map((l, i) => <li key={i}>{l}</li>)}</ul></div>;
}

function CandidaturePanel({ e, reload }) {
  const mine = e.me.candidatures[0];
  const [f, setF] = useState({ post: mine ? mine.post : (e.posts[0] && e.posts[0].id), slogan: mine ? mine.slogan : "", programme: mine ? mine.programme : "", youtube: mine && mine.youtube_id ? `https://youtu.be/${mine.youtube_id}` : "" });
  const [photo, setPhoto] = useState(null), [prev, setPrev] = useState(null), [err, setErr] = useState("");
  useEffect(() => () => prev && URL.revokeObjectURL(prev), [prev]);
  const yt = (() => { const m = /(?:v=|youtu\.be\/|embed\/|shorts\/|live\/)([A-Za-z0-9_-]{11})/.exec(f.youtube) || /^([A-Za-z0-9_-]{11})$/.exec(f.youtube.trim()); return m && m[1]; })();
  if (e.phase !== "candidatures" && !mine) return <div className="nw-empty">{e.phase === "preparation" ? `Le dépôt des candidatures ouvrira le ${fmtLong(e.cand_start)}.` : "Le dépôt des candidatures est clos."}</div>;
  if (!e.me.enrolled && !mine) return <><div className="alert info"><Icon name="shield" /><span>Pour vous porter candidat, enrôlez-vous d’abord comme électeur (onglet « Enrôlement »).</span></div>
    {e.posts.some((p) => p.conditions) && <section className="card sect"><div className="card-h"><h2>Conditions pour être candidat</h2></div>{e.posts.map((p) => <Conditions key={p.id} p={p} title={p.title} />)}</section>}</>;
  const submit = async () => {
    setErr("");
    const fd = new FormData();
    Object.entries(f).forEach(([k, v]) => fd.append(k, v || ""));
    if (photo) fd.append("photo", photo);
    const r = await api().upload(`/elections/${e.id}/candidature/`, fd);
    if (!r.ok) return setErr(errOf(r));
    toast("Candidature envoyée : la Coordination la valide"); reload();
  };
  const open = e.phase === "candidatures", st = mine && mine.status, canEdit = mine ? mine.can_edit : open;
  const withdraw = async () => {
    if (!(await confirmBox("Retirer ma candidature ?", open ? "Votre page de candidat ne sera plus visible. Vous pourrez encore vous représenter jusqu’à la clôture du dépôt." : "Votre page de candidat ne sera plus visible. Le dépôt est clos : ce retrait est définitif.", "Retirer ma candidature", true))) return;
    const r = await api().send("DELETE", `/elections/${e.id}/candidature/`); if (!r.ok) return toast(errOf(r), "err");
    toast("Candidature retirée"); reload();
  };
  return (
    <section className="card sect el-candform">
      <div className="card-h"><h2>Ma candidature</h2>{mine && <span className={`tag ${candTag(st)}`}>{mine.status_label}</span>}</div>
      {st === "rejected" && <div className="alert err"><Icon name="x" /><div><p>Motif : <span>{mine.note}</span></p><p>{canEdit ? "Corrigez puis renvoyez avant le" : "Délai de correction dépassé le"} <b>{fmtLong(mine.correct_until)}</b></p></div></div>}
      {!canEdit ? st !== "rejected" && <p className="muted">{st === "approved" ? "Votre page de candidat est publiée. Pour la modifier, contactez la Coordination." : st === "pending" ? "Votre candidature est en attente : la Coordination va la valider ou la refuser." : "Le dépôt est clos."}</p> : <>
        <div className="el-cf-grid">
          <label className="el-photo-pick">{prev ? <img src={prev} alt="Aperçu" /> : mine && mine.photo ? <Avatar e={e} c={mine} size="xl" /> : <span><Icon name="image" />Photo de candidat</span>}
            <input type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(ev) => { const x = ev.target.files[0]; if (x) { setPhoto(x); setPrev(URL.createObjectURL(x)); } }} /><small>Portrait net, visage visible</small></label>
          <div>
            <Field label="Poste visé" id="cfPost" hint={open ? "Une seule candidature par élection." : "Le dépôt est clos : le poste ne change plus."}><select className="input" id="cfPost" disabled={!open} value={f.post} onChange={(ev) => setF({ ...f, post: ev.target.value })}>{e.posts.map((p) => <option key={p.id} value={p.id}>{p.title}</option>)}</select></Field>
            <Conditions p={e.posts.find((p) => String(p.id) === String(f.post))} />
            <Field label="Slogan" id="cfSlogan" optional><input className="input" id="cfSlogan" maxLength={140} value={f.slogan} onChange={(ev) => setF({ ...f, slogan: ev.target.value })} placeholder="Ex. Ensemble, plus loin" /></Field>
            <Field label="Lien YouTube de votre discours" id="cfYt" optional hint="Publiez la vidéo sur YouTube (publique ou non répertoriée), puis collez son lien.">
              <input className="input" id="cfYt" value={f.youtube} onChange={(ev) => setF({ ...f, youtube: ev.target.value })} placeholder="https://youtu.be/…" /></Field>
            {yt && <div className="el-yt-prev"><img src={ytThumb(yt)} alt="" /><span><Icon name="check" />Vidéo reconnue</span></div>}
          </div>
        </div>
        <Field label="Programme" id="cfProg" hint="Vos engagements, en quelques paragraphes."><textarea className="input" id="cfProg" rows={7} maxLength={4000} value={f.programme} onChange={(ev) => setF({ ...f, programme: ev.target.value })} /></Field>
        <ErrBox msg={err} />
        <div className="pay-act"><Button onClick={submit} busyLabel="Envoi…">{mine && st !== "withdrawn" ? "Renvoyer ma candidature" : "Déposer ma candidature"}</Button>
          {mine && mine.can_withdraw && <Button variant="quiet" onClick={withdraw}>Retirer ma candidature</Button>}</div>
      </>}
      {!canEdit && mine && mine.can_withdraw && <div className="pay-act"><Button variant="ghost" onClick={withdraw}>Retirer ma candidature</Button></div>}
    </section>
  );
}

/* ── Le vote ── */

function Ballot({ e, reload }) {
  const [sel, setSel] = useState({}), [confirm, setConfirm] = useState(false), [token, setToken] = useState(""), [err, setErr] = useState(""), [rec, setRec] = useState(null);
  if (rec) return (
    <section className="card sect el-receipt">
      <div className="el-receipt-ok"><Icon name="check" /></div>
      <h2>A voté !</h2>
      <p className="muted">Votre vote est enregistré, de façon secrète : personne ne peut savoir pour qui vous avez voté. Gardez votre reçu pour vérifier qu’il est bien dans l’urne.</p>
      <div className="el-token-v mono">{rec.receipt}</div>
      <small className="mono muted">Bulletin n° {rec.seq} · empreinte {rec.hash.slice(0, 16)}…</small>
      <div className="pay-act" style={{ justifyContent: "center" }}><Button variant="ghost" onClick={() => navigator.clipboard.writeText(rec.receipt).then(() => toast("Reçu copié"))}>Copier mon reçu</Button><Button onClick={reload}>Voir l’urne</Button></div>
    </section>
  );
  if (!e.me.enrolled) return <div className="alert info"><Icon name="shield" /><span>Vous n’êtes pas enrôlé : seuls les électeurs enrôlés votent.</span></div>;
  if (e.me.voted) return <div className="pay-ok"><Icon name="check" /><div><b>Vous avez voté</b><span className="t2">Le vote est unique. Vérifiez votre bulletin dans l’urne avec votre reçu.</span></div></div>;
  if (e.phase !== "vote") return <div className="nw-empty">{ORDER.indexOf(e.phase) < 3 ? `Le vote ouvrira le ${fmtLong(e.vote_start)}.` : "Le vote est clos."}</div>;
  const toggle = (p, c) => {
    const cur = sel[p.id] || [];
    if (cur.includes(c.id)) return setSel({ ...sel, [p.id]: cur.filter((x) => x !== c.id) });
    if (p.seats === 1) return setSel({ ...sel, [p.id]: [c.id] });
    if (cur.length >= p.seats) return toast(`${p.title} : ${p.seats} choix au plus. Retirez un candidat d’abord.`, "err");
    setSel({ ...sel, [p.id]: [...cur, c.id] });
  };
  const missing = e.posts.filter((p) => !p.allow_blank && !(sel[p.id] || []).length);
  const cast = async () => {
    setErr("");
    const r = await api().send("POST", `/elections/${e.id}/vote/`, { token: token.trim(), choices: Object.fromEntries(e.posts.map((p) => [String(p.id), sel[p.id] || []])) });
    if (!r.ok) return setErr(errOf(r));
    setConfirm(false); setRec(r.data);
  };
  const nameOf = (p, id) => (p.candidates.find((c) => c.id === id) || {}).name;
  return (
    <div className="el-ballot">
      <div className="alert info"><Icon name="shield" /><span><b>Vote secret et unique.</b> Choisissez, vérifiez, puis validez avec votre jeton. Un poste sans choix compte comme vote blanc{e.posts.some((p) => !p.allow_blank) ? " (sauf mention contraire)" : ""}.</span></div>
      {e.posts.map((p) => {
        const cur = sel[p.id] || [];
        return (
          <section key={p.id} className="el-bpost card sect">
            <div className="card-h"><h2>{p.title}</h2><span className={`el-counter${cur.length === p.seats ? " full" : ""}`}>{p.seats === 1 ? (cur.length ? "1 choix" : "Choisissez 1 candidat") : `${cur.length} / ${p.seats} choisis`}</span></div>
            <div className="el-bcands" role={p.seats === 1 ? "radiogroup" : "group"} aria-label={p.title}>
              {p.candidates.map((c) => { const on = cur.includes(c.id); return (
                <button key={c.id} type="button" role={p.seats === 1 ? "radio" : "checkbox"} aria-checked={on} className={`el-bcand${on ? " on" : ""}`} onClick={() => toggle(p, c)}>
                  <Avatar e={e} c={c} size="lg" /><b>{c.name}</b>{c.slogan && <small>« {c.slogan} »</small>}<span className="el-tick"><Icon name="check" /></span></button>); })}
              {p.candidates.length === 0 && <p className="muted">Aucun candidat pour ce poste.</p>}
            </div>
            {p.allow_blank && cur.length > 0 && <button type="button" className="el-blank" onClick={() => setSel({ ...sel, [p.id]: [] })}>Effacer mes choix (vote blanc)</button>}
          </section>);
      })}
      <div className="el-cast"><div><b>Prêt à voter ?</b><span className="muted">Vous pourrez relire votre bulletin avant de le valider.</span></div>
        <Button icon="vote" disabled={missing.length > 0} onClick={() => { setErr(""); setConfirm(true); }}>Vérifier mon bulletin</Button></div>
      {missing.length > 0 && <p className="hint">Choisissez au moins un candidat pour : {missing.map((p) => p.title).join(", ")}.</p>}
      {confirm && <Modal className="el-confirm" label="Confirmer mon vote" onClose={() => setConfirm(false)}>
        <div className="el-confirm-bd">
          <span className="eyebrow">Mon bulletin · {e.title}</span>
          <ul>{e.posts.map((p) => <li key={p.id}><b>{p.title}</b><span>{(sel[p.id] || []).length ? (sel[p.id] || []).map((id) => nameOf(p, id)).join(", ") : <em>Vote blanc</em>}</span></li>)}</ul>
          <Field label="Mon jeton de vote" id="voteTok" hint="Reçu à l’enrôlement (VOTE-XXXX-XXXX)."><input className="input mono" id="voteTok" value={token} onChange={(ev) => setToken(ev.target.value.toUpperCase())} placeholder="VOTE-XXXX-XXXX" autoComplete="off" autoFocus /></Field>
          <p className="muted" style={{ fontSize: 13 }}>Une fois validé, le vote ne peut plus être modifié.</p>
          <ErrBox msg={err} />
          <div className="pay-act"><Button variant="quiet" onClick={() => setConfirm(false)}>Modifier</Button><Button icon="vote" onClick={cast} disabled={token.trim().length < 14} busyLabel="Dépôt dans l’urne…">Valider mon vote</Button></div>
        </div>
      </Modal>}
    </div>
  );
}

/* ── Écrans ── */

function ElectionHero({ e, children }) {
  return (
    <header className={`el-hero ph-${e.phase}`}>
      <div className="el-hero-bg" aria-hidden="true"><i /><i /><i /><i /></div>
      <div className="el-hero-in">
        <div><span className="el-badge"><span className="ev-dot" />{e.phase_label}</span>
          <h1>{e.title}</h1><p>{e.scope_label}{e.description ? ` · ${e.description}` : ""}</p></div>
        <Countdown e={e} />
      </div>
      <PhaseRail e={e} />
      {children}
    </header>
  );
}

function StudentDetail({ id }) {
  const [st, setSt] = useState({ loading: true }), [tab, setTab] = useState(null), [open, setOpen] = useState(null);
  const load = async () => { const r = await api().get(`/elections/${id}/`); setSt(r.ok ? { e: r.data } : { err: errOf(r) }); };
  useEffect(() => { load(); }, [id]); // eslint-disable-line
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /><p><Link to="/elections">← Toutes les élections</Link></p></div>;
  const e = st.e;
  const tabs = [["candidats", "Candidats", "users"], ["discours", "Discours", "play"], ["enrolement", "Enrôlement", "id"],
    ...(e.phase === "candidatures" || e.me.candidatures.length ? [["candidature", "Ma candidature", "pen"]] : []),
    ...(e.phase === "vote" ? [["voter", "Voter", "vote"]] : []), ["urne", e.phase === "resultats" ? "Résultats et urne" : "Urne", "shield"]];
  const t = tab || (e.phase === "vote" && e.me.enrolled && !e.me.voted ? "voter" : e.phase === "resultats" ? "urne" : !e.me.enrolled && e.me.eligible ? "enrolement" : "candidats");
  return (
    <div className="view el-view">
      <Link to="/elections" className="el-back"><Icon name="back" />Toutes les élections</Link>
      <ElectionHero e={e}>
        <div className="el-hero-stats"><span><b>{e.stats.voters}</b> électeurs enrôlés</span>{e.phase !== "preparation" && <span><b>{e.posts.reduce((s, p) => s + p.candidates.length, 0)}</b> candidats</span>}
          {(e.phase === "vote" || e.phase === "resultats") && <span><b>{e.stats.ballots}</b> bulletins</span>}{e.me.enrolled && <span className="me"><Icon name="check" />{e.me.voted ? "A voté" : "Enrôlé"}</span>}</div>
      </ElectionHero>
      <div className="jtabs el-tabs" role="tablist">{tabs.map(([k, l, ic]) => <button key={k} type="button" role="tab" aria-selected={t === k} onClick={() => setTab(k)}><Icon name={ic} />{l}{k === "voter" && !e.me.voted && e.me.enrolled ? <em className="hot">!</em> : null}</button>)}</div>
      {t === "candidats" && <CandidatesGrid e={e} onOpen={(c, p) => setOpen({ c, p })} />}
      {t === "discours" && <VideoWall e={e} />}
      {t === "enrolement" && <EnrolPanel e={e} reload={load} />}
      {t === "candidature" && <CandidaturePanel e={e} reload={load} />}
      {t === "voter" && <Ballot e={e} reload={() => { setTab("urne"); load(); }} />}
      {t === "urne" && <>{e.results && <Results e={e} results={e.results} stats={e.stats} />}<Urne e={e} /></>}
      {open && <CandidateDrawer e={e} c={open.c} post={open.p} onClose={() => setOpen(null)} />}
    </div>
  );
}

export function ElectionsStudent() {
  const [sp] = useSearchParams(), id = sp.get("id");
  const [st, setSt] = useState({ loading: true }), [code, setCode] = useState(""), [err, setErr] = useState("");
  const load = async () => { const r = await api().get("/elections/"); setSt(r.ok ? { list: r.data.elections } : { err: errOf(r) }); };
  useEffect(() => { if (!id) load(); }, [id]);
  if (id) return <StudentDetail key={id} id={id} />;
  const unlock = async (ev) => {
    ev.preventDefault(); setErr("");
    const r = await api().send("POST", "/elections/acces/", { code });
    if (!r.ok) return setErr(errOf(r));
    toast(`Module ouvert : ${r.data.title}`); setCode(""); window.location.hash = `#/elections?id=${r.data.id}`;
  };
  return (
    <div className="view el-view">
      <header className="el-hero home">
        <div className="el-hero-bg" aria-hidden="true"><i /><i /><i /><i /></div>
        <div className="el-hero-in"><div><span className="el-badge"><Icon name="vote" />Module Élections</span><h1>Votre voix compte.</h1>
          <p>Candidatures, campagne, discours en vidéo et vote secret : tout se passe ici, pendant la période fixée par la Coordination.</p></div>
          <form className="el-unlock" onSubmit={unlock}><span className="eyebrow">Code d’accès de l’élection</span>
            <div><input className="input mono" value={code} onChange={(ev) => setCode(ev.target.value.toUpperCase())} placeholder="ELX-XXXXX" aria-label="Code d’accès" maxLength={12} /><Button type="submit" icon="key">Ouvrir</Button></div>
            <ErrBox msg={err} style={{ marginTop: 8 }} /></form></div>
        <ul className="el-promises"><li><Icon name="shield" /><b>Secret</b><span>Le bulletin n’est jamais relié à votre compte.</span></li>
          <li><Icon name="check" /><b>Unique</b><span>Un jeton personnel, une seule fois.</span></li><li><Icon name="search" /><b>Vérifiable</b><span>Votre reçu se retrouve dans l’urne publique.</span></li></ul>
      </header>
      {st.loading ? <div className="nw-empty">Chargement…</div> : st.err ? <ErrBox msg={st.err} /> : st.list.length === 0 ? <div className="nw-empty">Aucune élection ne vous concerne pour le moment.</div> : (
        <div className="el-list">{st.list.map((e, i) => (
          <article key={e.id} className={`el-card ph-${e.phase}${e.open ? "" : " locked"}`} style={{ animationDelay: `${i * 60}ms` }}>
            <div className="el-card-top"><span className="el-badge sm"><span className="ev-dot" />{e.phase_label}</span>{e.voted ? <span className="tag tn-ok">A voté</span> : e.enrolled ? <span className="tag tn-info">Enrôlé</span> : null}</div>
            <h3>{e.title}</h3><p className="muted">{e.scope_label}</p>
            <div className="el-mini-rail">{PHASES.map(([k]) => <i key={k} className={ORDER.indexOf(k) < ORDER.indexOf(e.phase) ? "done" : k === e.phase ? "on" : ""} />)}</div>
            <small className="muted">Vote du {fmtLong(e.vote_start)} au {fmtLong(e.vote_end)}</small>
            {e.open || e.phase === "resultats" ? <Link className="btn btn-primary btn-sm" to={`/elections?id=${e.id}`}>{e.phase === "resultats" ? "Voir les résultats" : "Entrer"}</Link>
              : <span className="el-lock"><Icon name="key" />Saisissez le code d’accès ci-dessus</span>}
          </article>))}</div>)}
    </div>
  );
}

/* ───────────── Coordination ───────────── */

const localDT = (iso) => { if (!iso) return ""; const d = new Date(iso); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };

function ElectionForm({ e, scopes, auditoires, onClose, onSaved }) {
  const isNew = !e.id, inVote = !isNew && (e.phase === "vote" || e.phase === "resultats");
  const day = 86400000, n = Date.now();
  const [f, setF] = useState({ title: e.title || "", description: e.description || "", scope: e.scope || "tous", scope_value: e.scope_value || "",
    cand_start: localDT(e.cand_start || new Date(n + 3600000).toISOString()), cand_end: localDT(e.cand_end || new Date(n + 7 * day).toISOString()),
    vote_start: localDT(e.vote_start || new Date(n + 10 * day).toISOString()), vote_end: localDT(e.vote_end || new Date(n + 11 * day).toISOString()),
    enrol_price: e.enrol_price ? String(Number(e.enrol_price)) : "0", currency: e.currency || "CDF", youtube_channel: e.youtube_channel || "",
    posts: isNew ? [{ title: "Président(e)", seats: 1, allow_blank: true }, { title: "Délégués", seats: 3, allow_blank: true }] : [] });
  const [err, setErr] = useState(""), [uq, setUq] = useState("");
  const set = (k) => (ev) => setF({ ...f, [k]: ev.target.value });
  const unis = f.scope === "universite" && uq.trim().length >= 2 ? window.SU.Ref.universities().filter((u) => (u.name + " " + (u.sigle || "")).toLowerCase().includes(uq.trim().toLowerCase())).slice(0, 6) : [];
  const save = async () => {
    setErr("");
    const body = { ...f }; ["cand_start", "cand_end", "vote_start", "vote_end"].forEach((k) => { body[k] = f[k] ? new Date(f[k]).toISOString() : ""; });
    if (!isNew) { delete body.posts; if (inVote) { ["vote_start", "scope", "scope_value", "enrol_price"].forEach((k) => delete body[k]); } }
    const r = isNew ? await api().send("POST", "/elections/admin/", body) : await api().send("PATCH", `/elections/admin/${e.id}/`, body);
    if (!r.ok) return setErr(errOf(r));
    toast(isNew ? "Élection créée : distribuez le code d’accès" : "Élection enregistrée"); onSaved(r.data);
  };
  return (
    <Drawer title={isNew ? "Nouvelle élection" : "Modifier l’élection"} className="wide" onClose={onClose}
      foot={<><Button variant="quiet" onClick={onClose}>Annuler</Button><Button onClick={save} busyLabel="Enregistrement…">{isNew ? "Créer l’élection" : "Enregistrer"}</Button></>}>
      <Field label="Titre" id="elTitle" hint="Ex. « Bureau des étudiants 2027 » ou « Délégués de promotion »"><input className="input" id="elTitle" value={f.title} onChange={set("title")} maxLength={160} autoFocus /></Field>
      <Field label="Présentation" id="elDesc" optional><textarea className="input" id="elDesc" rows={2} value={f.description} onChange={set("description")} maxLength={1200} /></Field>
      <div className="ev-section"><span className="eyebrow">Qui vote ?</span>
        <div className="ev-seg" role="radiogroup">{Object.entries(scopes).map(([k, l]) => <button key={k} type="button" role="radio" aria-checked={f.scope === k} className={f.scope === k ? "on" : ""} disabled={inVote} onClick={() => setF({ ...f, scope: k, scope_value: "" })}>{l}</button>)}</div>
        {f.scope === "universite" && <div style={{ marginTop: 10 }}>{f.scope_value ? <div className="ev-chips"><button type="button" disabled={inVote} onClick={() => setF({ ...f, scope_value: "" })}>{f.scope_value}<Icon name="x" /></button></div>
          : <><input className="input" value={uq} onChange={(ev) => setUq(ev.target.value)} placeholder="Rechercher l’établissement…" aria-label="Établissement" />
            {unis.length > 0 && <ul className="ev-sugg">{unis.map((u) => <li key={u.id}><button type="button" onClick={() => { setF({ ...f, scope_value: u.name }); setUq(""); }}>{u.name}{u.sigle ? <small> · {u.sigle}</small> : null}</button></li>)}</ul>}</>}</div>}
        {f.scope === "auditoire" && <select className="input" style={{ marginTop: 10 }} value={f.scope_value} disabled={inVote} onChange={set("scope_value")} aria-label="Auditoire">
          <option value="">Choisir l’auditoire…</option>{auditoires.map((a) => <option key={a.id} value={a.id}>{a.name} · {a.university}</option>)}</select>}
      </div>
      <div className="ev-section"><span className="eyebrow">Calendrier</span>
        <div className="el-dates">
          <Field label="Candidatures : ouverture" id="d1"><input className="input" type="datetime-local" id="d1" value={f.cand_start} onChange={set("cand_start")} /></Field>
          <Field label="Candidatures : clôture" id="d2"><input className="input" type="datetime-local" id="d2" value={f.cand_end} onChange={set("cand_end")} /></Field>
          <Field label="Vote : ouverture" id="d3"><input className="input" type="datetime-local" id="d3" value={f.vote_start} onChange={set("vote_start")} disabled={inVote} /></Field>
          <Field label="Vote : clôture" id="d4"><input className="input" type="datetime-local" id="d4" value={f.vote_end} onChange={set("vote_end")} /></Field>
        </div><p className="hint">Entre la clôture des candidatures et l’ouverture du vote : la campagne (discours, programmes).</p></div>
      <div className="ev-section"><span className="eyebrow">Enrôlement des électeurs</span>
        <div className="g2"><Field label="Prix du code d’enrôlement" id="elPrice" hint="0 : enrôlement gratuit"><input className="input mono" id="elPrice" inputMode="decimal" value={f.enrol_price} onChange={set("enrol_price")} disabled={inVote} /></Field>
          <Field label="Monnaie" id="elCur"><select className="input" id="elCur" value={f.currency} onChange={set("currency")} disabled={inVote}><option value="CDF">CDF</option><option value="USD">USD</option></select></Field></div>
        <Field label="Chaîne YouTube de l’élection" id="elYt" optional hint="Ex. https://www.youtube.com/@coordination-stepup"><input className="input" id="elYt" value={f.youtube_channel} onChange={set("youtube_channel")} /></Field>
      </div>
      {isNew && <div className="ev-section"><span className="eyebrow">Postes à pourvoir</span>
        {f.posts.map((p, i) => <div key={i} className="el-post-row">
          <input className="input" value={p.title} onChange={(ev) => setF({ ...f, posts: f.posts.map((x, j) => (j === i ? { ...x, title: ev.target.value } : x)) })} placeholder="Nom du poste" aria-label="Nom du poste" />
          <label className="el-seats">Choix<input className="input mono" type="number" min="1" max="30" value={p.seats} onChange={(ev) => setF({ ...f, posts: f.posts.map((x, j) => (j === i ? { ...x, seats: ev.target.value } : x)) })} /></label>
          <span className="muted el-kind">{Number(p.seats) > 1 ? "vote multiple" : "vote unique"}</span>
          <button type="button" className="icon-btn" aria-label="Retirer le poste" onClick={() => setF({ ...f, posts: f.posts.filter((_, j) => j !== i) })}><Icon name="trash" /></button>
          <textarea className="input el-post-conds" rows={2} maxLength={1000} value={p.conditions || ""} onChange={(ev) => setF({ ...f, posts: f.posts.map((x, j) => (j === i ? { ...x, conditions: ev.target.value } : x)) })} placeholder="Conditions pour être candidat (facultatif, une par ligne)" aria-label="Conditions pour être candidat" /></div>)}
        <Button size="sm" variant="ghost" icon="plus" onClick={() => setF({ ...f, posts: [...f.posts, { title: "", seats: 1, allow_blank: true }] })}>Ajouter un poste</Button></div>}
      <ErrBox msg={err} />
    </Drawer>
  );
}

function codesSheet(e, codes) {
  const w = window.open("", "_blank"); if (!w) return toast("Autorisez les fenêtres pour imprimer.", "err");
  const esc = (s) => String(s ?? "").replace(/[&<>"]/g, (x) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[x]));
  w.document.write(`<!doctype html><meta charset="utf-8"><title>Codes d'enrôlement · ${esc(e.title)}</title><style>body{font-family:system-ui,sans-serif;margin:24px;color:#061b31;font-weight:300}
    .g{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}.c{border:1px dashed #b9b9f9;border-radius:6px;padding:14px;text-align:center;break-inside:avoid}
    .c b{display:block;font-family:monospace;font-size:18px;letter-spacing:.08em;margin:6px 0;color:#533afd}.c small{color:#64748d}</style>
    <h2 style="font-weight:300">${esc(e.title)} · codes d'enrôlement</h2><p>Module : code d'accès <b>${esc(e.access_code)}</b> · un code par électeur, à usage unique.</p>
    <div class="g">${codes.map((c) => `<div class="c"><small>STEP-Up · Élections</small><b>${esc(c)}</b><small>Onglet « Enrôlement »</small></div>`).join("")}</div><script>onload=()=>print()<\/script>`);
  w.document.close();
}

function AdminDetail({ id, scopes, auditoires, onBack }) {
  const [st, setSt] = useState({ loading: true }), [tab, setTab] = useState("apercu"), [edit, setEdit] = useState(false), [codes, setCodes] = useState(null), [n, setN] = useState(50), [email, setEmail] = useState(""), [preview, setPreview] = useState(null), [conds, setConds] = useState(null), [post, setPost] = useState({ title: "", seats: 1 });
  const load = async () => { const r = await api().get(`/elections/admin/${id}/`); setSt(r.ok ? { e: r.data } : { err: errOf(r) }); };
  const loadCodes = async () => { const r = await api().get(`/elections/admin/${id}/codes/`); if (r.ok) setCodes(r.data.codes); };
  useEffect(() => { load(); }, [id]); // eslint-disable-line
  useEffect(() => { if (tab === "codes" && !codes) loadCodes(); }, [tab]); // eslint-disable-line
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  const e = st.e, m = can("coord.elec.manage"), S = e.stats, part = S.eligible ? Math.round(100 * S.ballots / S.eligible) : 0;
  const decide = async (c, action) => {
    let note = "";
    if (action === "reject") { note = window.prompt(`Motif du refus pour ${c.name} (il le recevra) :`, "") || ""; if (note.trim().length < 5) return toast("Motif trop court.", "err"); }
    const r = await api().send("POST", `/elections/admin/${e.id}/candidats/${c.id}/`, { action, note }); if (!r.ok) return toast(errOf(r), "err");
    toast(action === "approve" ? `Candidature de ${c.name} validée et publiée` : "Candidature refusée"); setSt({ e: r.data });
  };
  const close = async () => { if (!(await confirmBox("Clôturer le vote maintenant ?", "Plus aucun bulletin ne sera accepté. Les résultats et le contenu de l’urne seront publiés.", "Clôturer le vote", true))) return; const r = await api().send("PATCH", `/elections/admin/${e.id}/`, { action: "cloturer" }); if (!r.ok) return toast(errOf(r), "err"); toast("Vote clôturé : résultats publiés"); setSt({ e: r.data }); };
  const gen = async () => { const r = await api().send("POST", `/elections/admin/${e.id}/codes/`, { count: Number(n) }); if (!r.ok) return toast(errOf(r), "err"); setCodes(r.data.codes); toast(`${r.data.made.length} codes générés`); codesSheet(e, r.data.made); load(); };
  const obs = async (ev, remove) => { if (ev) ev.preventDefault(); const r = await api().send("POST", `/elections/admin/${e.id}/observateurs/`, { email: remove || email, remove: !!remove }); if (!r.ok) return toast(errOf(r), "err"); setEmail(""); setSt({ e: { ...e, ...r.data } }); toast(remove ? "Observateur retiré" : "Observateur ajouté"); };
  const reissue = async (v) => { if (!(await confirmBox("Émettre un nouveau jeton ?", `${v.name} : l’ancien jeton ne fonctionnera plus. Le nouveau l’attend dans son module Élections.`, "Nouveau jeton"))) return; const r = await api().send("POST", `/elections/admin/${e.id}/votants/${v.id}/jeton/`, {}); toast(r.ok ? "Nouveau jeton émis" : errOf(r), r.ok ? "" : "err"); };
  const addPost = async (ev) => { ev.preventDefault(); const r = await api().send("POST", `/elections/admin/${e.id}/postes/`, post); if (!r.ok) return toast(errOf(r), "err"); setPost({ title: "", seats: 1 }); setSt({ e: { ...e, ...r.data } }); };
  const saveConds = async () => { const r = await api().send("PATCH", `/elections/admin/${e.id}/postes/${conds.id}/`, { conditions: conds.text }); if (!r.ok) return toast(errOf(r), "err"); setConds(null); setSt({ e: r.data }); toast("Conditions enregistrées"); };
  const delPost = async (p) => { if (!(await confirmBox(`Retirer le poste « ${p.title} » ?`, "Ses candidatures seront retirées aussi.", "Retirer", true))) return; const r = await api().send("DELETE", `/elections/admin/${e.id}/postes/${p.id}/`); if (r.ok) setSt({ e: { ...e, ...r.data } }); };
  const tabs = [["apercu", "Vue d’ensemble", "grid"], ["candidats", `Candidatures${S.pending ? ` (${S.pending})` : ""}`, "users"], ["codes", "Codes d’enrôlement", "key"], ["emargement", "Émargement", "check"], ["observateurs", "Observateurs", "eye"], ["urne", e.phase === "resultats" ? "Résultats et urne" : "Urne", "shield"]];
  return (
    <div className="view el-view">
      <button type="button" className="el-back" onClick={onBack}><Icon name="back" />Toutes les élections</button>
      <ElectionHero e={e}>
        <div className="el-access"><div><span className="eyebrow">Code d’accès à distribuer</span><b className="mono">{e.access_code}</b></div>
          <Button size="sm" variant="ghost" onClick={() => navigator.clipboard.writeText(`${e.title} : code d’accès ${e.access_code} (module Élections de STEP-Up)`).then(() => toast("Code copié"))}>Copier</Button>
          {m && <Button size="sm" variant="ghost" onClick={() => setEdit(true)}>Modifier</Button>}
          {m && e.phase === "vote" && <Button size="sm" onClick={close}>Clôturer le vote</Button>}</div>
      </ElectionHero>
      <div className="jtabs el-tabs" role="tablist">{tabs.map(([k, l, ic]) => <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => setTab(k)}><Icon name={ic} />{l}</button>)}</div>

      {tab === "apercu" && <>
        <div className="el-dash">
          <div className="el-ring" style={{ "--p": part }}><svg viewBox="0 0 120 120" aria-hidden="true"><circle cx="60" cy="60" r="50" /><circle cx="60" cy="60" r="50" className="v" style={{ strokeDasharray: `${part * 3.14} 400` }} /></svg><div><b>{part}%</b><span>participation</span></div></div>
          <div className="el-kpis big">
            <div><b>{S.eligible}</b><span>étudiants concernés</span></div><div><b>{S.accesses}</b><span>ont ouvert le module</span></div>
            <div><b>{S.voters}</b><span>électeurs enrôlés</span></div><div><b>{S.ballots}</b><span>bulletins dans l’urne</span></div>
            <div><b>{e.codes.used} / {e.codes.total}</b><span>codes d’enrôlement utilisés</span></div>
            <div className={e.chain.valid ? "ok" : "bad"}><b><Icon name={e.chain.valid ? "shield" : "x"} /></b><span>{e.chain.valid ? "Urne intacte" : `Anomalie au n° ${e.chain.broken_at}`}</span></div>
          </div>
        </div>
        <section className="card sect"><div className="card-h"><h2>Postes</h2></div>
          <ul className="todo el-posts">{e.posts.map((p) => <li key={p.id}><span><b style={{ fontWeight: 400 }}>{p.title}</b> · {p.seats > 1 ? `vote multiple, ${p.seats} choix` : "vote unique"} · {p.candidates.filter((c) => c.status === "approved").length} candidat(s) validé(s)
              {p.conditions ? <Conditions p={p} title="Conditions" /> : <small className="muted el-noconds">Aucune condition affichée</small>}</span>
            {m && ORDER.indexOf(e.phase) < 3 && <div className="el-posts-act"><Button size="sm" variant="ghost" onClick={() => setConds({ id: p.id, title: p.title, text: p.conditions })}>Conditions</Button><Button size="sm" variant="quiet" onClick={() => delPost(p)}>Retirer</Button></div>}</li>)}</ul>
          {m && ORDER.indexOf(e.phase) < 3 && <form className="pay-code" onSubmit={addPost}><input className="input" value={post.title} onChange={(ev) => setPost({ ...post, title: ev.target.value })} placeholder="Nouveau poste" aria-label="Nouveau poste" />
            <input className="input mono" type="number" min="1" max="30" value={post.seats} onChange={(ev) => setPost({ ...post, seats: ev.target.value })} style={{ maxWidth: 90 }} aria-label="Nombre de choix" /><Button type="submit" size="sm" icon="plus">Ajouter</Button></form>}
        </section>
      </>}

      {tab === "candidats" && e.posts.map((p) => <section key={p.id} className="card sect">
        <div className="card-h"><h2>{p.title}</h2><span className="muted">{p.candidates.length} candidature(s)</span></div>
        <Conditions p={p} title="Conditions à vérifier" />
        {p.candidates.length === 0 ? <p className="sec-empty">Aucune candidature.</p> : <div className="el-review">{p.candidates.map((c) => (
          <article key={c.id} className={`el-rv ${c.status}`}>
            <Avatar e={e} c={c} size="lg" />
            <div className="el-rv-bd"><b>{c.name}</b><small className="muted">{c.email} · {[c.university, c.promotion].filter(Boolean).join(" · ")}</small>
              {c.slogan && <p className="el-slogan">« {c.slogan} »</p>}<p className="el-rv-prog">{c.programme}</p>
              {c.note && <p className="muted el-rv-note">Motif : <span>{c.note}</span></p>}
              {c.status === "rejected" && c.correct_until && <p className="muted el-rv-note">{c.can_edit ? "Peut corriger jusqu’au" : "Délai de correction dépassé le"} <b>{fmtLong(c.correct_until)}</b></p>}</div>
            <div className="el-rv-act"><span className={`tag ${candTag(c.status)}`}>{c.status_label}</span>
              {c.youtube_id && <Button size="sm" variant="ghost" icon="play" onClick={() => setPreview(c)}>Discours</Button>}
              {m && ORDER.indexOf(e.phase) < 3 && !["approved", "withdrawn"].includes(c.status) && <Button size="sm" onClick={() => decide(c, "approve")}>Valider</Button>}
              {m && ORDER.indexOf(e.phase) < 3 && !["rejected", "withdrawn"].includes(c.status) && <Button size="sm" variant="quiet" onClick={() => decide(c, "reject")}>Refuser</Button>}</div>
          </article>))}</div>}
      </section>)}

      {tab === "codes" && <section className="card sect">
        <div className="card-h"><h2>Codes d’enrôlement</h2><span className="muted">{e.free ? "Enrôlement gratuit : codes facultatifs" : `${money(e.enrol_price, e.currency)} le code`}</span></div>
        <p className="muted" style={{ marginTop: 0 }}>Générez des codes à usage unique, imprimez-les et vendez-les. {e.pay_code ? <>Les électeurs peuvent aussi payer en ligne (<span className="mono">{e.pay_code}</span>).</> : null}</p>
        {m && <div className="pay-code"><input className="input mono" type="number" min="1" max="500" value={n} onChange={(ev) => setN(ev.target.value)} style={{ maxWidth: 110 }} aria-label="Nombre de codes" /><Button icon="key" onClick={gen}>Générer et imprimer</Button>
          {codes && codes.length > 0 && <Button variant="quiet" onClick={() => codesSheet(e, codes.filter((c) => !c.used).map((c) => c.code))}>Réimprimer les codes libres</Button>}</div>}
        {!codes ? <p className="muted">Chargement…</p> : codes.length === 0 ? <p className="sec-empty">Aucun code pour le moment.</p> :
          <div className="el-codes">{codes.map((c) => <span key={c.code} className={`mono${c.used ? " used" : ""}`} title={c.used ? `Utilisé le ${fmtLong(c.used_at)}` : "Libre"}>{c.code}</span>)}</div>}
      </section>}

      {tab === "emargement" && <section className="card sect">
        <div className="card-h"><h2>Liste d’émargement</h2><span className="muted">{S.voted || e.voters.filter((v) => v.voted).length} / {e.voters.length} ont voté</span></div>
        <p className="muted" style={{ marginTop: 0 }}>Elle indique seulement qui a voté, jamais pour qui.</p>
        {e.voters.length === 0 ? <p className="sec-empty">Aucun électeur enrôlé.</p> : <div className="tbl-wrap"><table className="tbl"><thead><tr><th>Électeur</th><th>Enrôlement</th><th>A voté</th><th /></tr></thead><tbody>
          {e.voters.map((v) => <tr key={v.id}><td>{v.name}<span className="t2">{v.email}</span></td><td>{v.via}<span className="t2">{fmt(v.enrolled_at)}</span></td>
            <td>{v.voted ? <span className="tag tn-ok">Oui</span> : <span className="tag tn-neutral">Pas encore</span>}</td>
            <td>{m && !v.voted && e.phase !== "resultats" && <Button size="sm" variant="quiet" onClick={() => reissue(v)}>Nouveau jeton</Button>}</td></tr>)}</tbody></table></div>}
      </section>}

      {tab === "observateurs" && <section className="card sect">
        <div className="card-h"><h2>Observateurs</h2></div>
        <p className="muted" style={{ marginTop: 0 }}>Représentants des candidats, de l’établissement ou des étudiants : ils suivent la participation et l’intégrité de l’urne, sans rien pouvoir modifier.</p>
        <ul className="todo">{e.observers.length === 0 ? <li><span className="muted">Aucun observateur.</span></li> : e.observers.map((o) => <li key={o.id}><span>{o.name} · <span className="muted">{o.email}</span></span>{m && <Button size="sm" variant="quiet" onClick={() => obs(null, o.email)}>Retirer</Button>}</li>)}</ul>
        {m && <form className="pay-code" onSubmit={(ev) => obs(ev)}><input className="input" type="email" value={email} onChange={(ev) => setEmail(ev.target.value)} placeholder="E-mail du compte STEP-Up" aria-label="E-mail de l’observateur" /><Button type="submit" size="sm" icon="plus">Ajouter</Button></form>}
      </section>}

      {tab === "urne" && <>{e.results && <Results e={e} results={e.results} stats={{ ...S }} />}<Urne e={e} /></>}
      {edit && <ElectionForm e={e} scopes={scopes} auditoires={auditoires} onClose={() => setEdit(false)} onSaved={() => { setEdit(false); load(); }} />}
      {conds && <Modal label="Conditions pour être candidat" onClose={() => setConds(null)}><div style={{ padding: 20 }}>
        <span className="eyebrow">{conds.title}</span><h2 style={{ fontWeight: 300, margin: "4px 0 12px" }}>Conditions pour être candidat</h2>
        <Field label="Conditions" id="elConds" hint="Une condition par ligne. Les étudiants les lisent avant de postuler ; vous les vérifiez avant de valider."><textarea className="input" id="elConds" rows={5} maxLength={1000} value={conds.text} onChange={(ev) => setConds({ ...conds, text: ev.target.value })} /></Field>
        <div className="pay-act"><Button onClick={saveConds} busyLabel="Enregistrement…">Enregistrer</Button><Button variant="quiet" onClick={() => setConds(null)}>Annuler</Button></div></div></Modal>}
      {preview && <Modal className="el-prev-modal" label={`Discours de ${preview.name}`} onClose={() => setPreview(null)}><div style={{ padding: 16 }}><b>{preview.name}</b><YouTube id={preview.youtube_id} title={`Discours de ${preview.name}`} /></div></Modal>}
    </div>
  );
}

export function ElectionsAdmin() {
  const [sp, setSp] = useSearchParams(), id = sp.get("id");
  const [st, setSt] = useState({ loading: true }), [form, setForm] = useState(false);
  const load = async () => { const r = await api().get("/elections/admin/"); setSt(r.ok ? { d: r.data } : { err: errOf(r) }); };
  useEffect(() => { load(); }, [id]);
  const d = st.d;
  const totals = useMemo(() => d ? d.elections.reduce((a, e) => ({ voters: a.voters + e.stats.voters, ballots: a.ballots + e.stats.ballots, pending: a.pending + e.stats.pending }), { voters: 0, ballots: 0, pending: 0 }) : null, [d]);
  if (st.loading) return <div className="view"><div className="nw-empty">Chargement…</div></div>;
  if (st.err) return <div className="view"><ErrBox msg={st.err} /></div>;
  if (id) return <AdminDetail key={id} id={id} scopes={d.scopes} auditoires={d.auditoires} onBack={() => setSp({})} />;
  return (
    <div className="view el-view">
      <header className="el-hero home admin">
        <div className="el-hero-bg" aria-hidden="true"><i /><i /><i /><i /></div>
        <div className="el-hero-in"><div><span className="el-badge"><Icon name="vote" />Coordination · Élections</span><h1>Organiser une élection</h1>
          <p>Portée, calendrier, postes, codes d’enrôlement, validation des candidatures, observateurs et clôture : tout est ici. Le vote est secret, unique et vérifiable.</p></div>
          {can("coord.elec.manage") && <Button icon="plus" onClick={() => setForm(true)}>Nouvelle élection</Button>}</div>
        <div className="el-hero-stats"><span><b>{d.elections.length}</b> élection(s)</span><span><b>{totals.voters}</b> électeurs enrôlés</span><span><b>{totals.ballots}</b> bulletins</span>{totals.pending > 0 && <span className="me"><b>{totals.pending}</b> candidature(s) à valider</span>}</div>
      </header>
      {d.elections.length === 0 ? <div className="nw-empty">Aucune élection. Créez la première : vous obtiendrez son code d’accès à distribuer.</div> : (
        <div className="el-list">{d.elections.map((e, i) => (
          <article key={e.id} className={`el-card ph-${e.phase}`} style={{ animationDelay: `${i * 60}ms` }}>
            <div className="el-card-top"><span className="el-badge sm"><span className="ev-dot" />{e.phase_label}</span><span className="mono muted">{e.access_code}</span></div>
            <h3>{e.title}</h3><p className="muted">{e.scope_label} · {e.posts.length} poste(s)</p>
            <div className="el-mini-rail">{PHASES.map(([k]) => <i key={k} className={ORDER.indexOf(k) < ORDER.indexOf(e.phase) ? "done" : k === e.phase ? "on" : ""} />)}</div>
            <div className="el-card-stats"><span><b>{e.stats.voters}</b> enrôlés</span><span><b>{e.stats.ballots}</b> votes</span>{e.stats.pending > 0 && <span className="hot"><b>{e.stats.pending}</b> à valider</span>}</div>
            <Button size="sm" onClick={() => setSp({ id: e.id })}>Ouvrir</Button>
          </article>))}</div>)}
      {form && <ElectionForm e={{}} scopes={d.scopes} auditoires={d.auditoires} onClose={() => setForm(false)} onSaved={(x) => { setForm(false); setSp({ id: x.id }); }} />}
    </div>
  );
}
