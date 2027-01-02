import React, { useEffect, useRef, useState } from "react";
import { useNavigate } from "react-router-dom";
import { Avatar, Icon, Seg } from "../components/ui.jsx";
import Dash3D from "../components/Dash3D.jsx";
import { CpInvite } from "../components/CpInvite.jsx";
import { StudentIdBox } from "../components/MemberCard.jsx";
import { AccueilUniversite } from "../components/UniversiteMarque.jsx";
import { moduleFerme, useApparence } from "../lib/apparence.js";
import { DAY, LOC, compose, fmt, ts } from "../lib/format.js";
import { useLocalPref, useSUData } from "../lib/hooks.js";

const inWin = (dates, days, off = 0) => { const hi = Date.now() - off * days * DAY, lo = hi - days * DAY; return dates.filter((d) => { const x = ts(d); return x > lo && x <= hi; }).length; };
function delta(cur, prev) { if (!prev) return cur ? ["up", "+" + cur] : ["flat", "="]; const p = Math.round(((cur - prev) / prev) * 100); return [p > 0 ? "up" : p < 0 ? "down" : "flat", (p > 0 ? "+" : "") + p + " %"]; }
function series(dates, days) {
  const end = new Date(); end.setHours(23, 59, 59, 999); const start = end - days * DAY + 1, out = new Array(days).fill(0);
  dates.forEach((d) => { const x = ts(d); if (x >= start && x <= +end) out[Math.min(days - 1, Math.floor((x - start) / DAY))]++; });
  return out;
}
function Chart({ a, b = [], labels }) {
  const W = 640, H = 180, n = a.length, max = Math.max(1, ...a, ...b);
  const X = (i) => 28 + (i / Math.max(1, n - 1)) * (W - 38), Y = (v) => H - 22 - (v / max) * (H - 32);
  const path = (s) => s.map((v, i) => `${i ? "L" : "M"}${X(i).toFixed(1)},${Y(v).toFixed(1)}`).join("");
  return (
    <>
      <svg className="ind-chart" viewBox={`0 0 ${W} ${H}`} role="img" aria-label={labels.join(" / ")}>
        <g className="grid axis">{[0, 0.5, 1].map((f) => <g key={f}><line x1="28" x2={W - 10} y1={Y(max * f)} y2={Y(max * f)} /><text x="22" y={Y(max * f) + 4} textAnchor="end">{Math.round(max * f)}</text></g>)}</g>
        <path className="line" d={path(a)} />{b.length > 0 && <path className="line2" d={path(b)} />}
      </svg>
      <div className="ind-legend"><span><i style={{ background: "var(--ind-blue)" }} />{labels[0]}</span>{b.length > 0 && <span><i style={{ background: "var(--ind-amber)" }} />{labels[1]}</span>}</div>
    </>
  );
}
function Funnel({ apps }) {
  const rows = [["Déposées", apps.length], ["Transmises", apps.filter((a) => a.coord && a.coord.status === "validee").length],
    ["Entretiens", apps.filter((a) => a.ent && ["entretien", "retenue"].includes(a.ent.status)).length], ["Retenues", apps.filter((a) => a.ent && a.ent.status === "retenue").length]];
  const top = rows[0][1] || 1;
  return <div className="funnel">{rows.map(([l, v]) => <div className="row" key={l}><span>{l}</span><div className="bar"><i style={{ width: `${(v / top) * 100}%` }} /></div><b>{v}</b></div>)}</div>;
}
function Three({ apps }) {
  const cols = []; for (let i = 5; i >= 0; i--) { const hi = Date.now() - i * 7 * DAY, lo = hi - 7 * DAY, w = apps.filter((a) => { const x = ts(a.submitted_at); return x > lo && x <= hi; });
    cols.push([w.length, w.filter((a) => a.coord.status === "validee").length, w.filter((a) => a.ent && ["entretien", "retenue"].includes(a.ent.status)).length, w.filter((a) => a.ent && a.ent.status === "retenue").length]); }
  return <Dash3D columns={cols} stages={["Déposées", "Transmises", "Entretiens", "Retenues"]} />;
}

/* ── Tableau de bord « registre » (DESIGN.md) : en-tête, 4 cartes chiffrées, derniers messages, prochaines étapes.
   Les cartes réagissent au curseur (halo indigo qui le suit, voir lib/cursor.js) et les chiffres défilent à l'affichage. */

/** Nombre qui défile de 0 à sa valeur à l'affichage (sans animation si l'utilisateur la refuse). */
function CountUp({ value }) {
  const [n, setN] = useState(0), ref = useRef(0);
  useEffect(() => {
    const to = Number(value) || 0;
    if (document.hidden || window.matchMedia("(prefers-reduced-motion: reduce)").matches || document.documentElement.dataset.mode === "reading") { ref.current = to; setN(to); return; }
    let raf, t0;
    const from = ref.current;
    const step = (t) => { t0 = t0 || t; const k = Math.min(1, (t - t0) / 700); setN(Math.round(from + (to - from) * (1 - Math.pow(1 - k, 3)))); if (k < 1) raf = requestAnimationFrame(step); };
    raf = requestAnimationFrame(step);
    // Onglet en arrière-plan : les animations y sont suspendues ; la valeur finale s'affiche quoi qu'il arrive.
    const done = setTimeout(() => { cancelAnimationFrame(raf); setN(to); }, 900);
    ref.current = to;
    return () => { cancelAnimationFrame(raf); clearTimeout(done); };
  }, [value]);
  return <>{n}</>;
}

/** Carte chiffrée : pictogramme, valeur (nombre qui défile ou texte), libellé. Cliquable si href. */
function Stat({ icon, n, v, label, href, suffix = "" }) {
  const body = <><div className="ci"><Icon name={icon} /></div>
    {n !== undefined ? <div className="n"><CountUp value={n} />{suffix}</div> : <div className="v">{v}</div>}
    <div className="l">{label}</div></>;
  return href ? <a className="card" href={href}>{body}</a> : <div className="card">{body}</div>;
}

const ROLE_LABEL = { etudiant: "Étudiant", entreprise: "Entreprise", universite: "Université / Institut", coordination: "Coordination", superadmin: "Super administrateur" };

function cardsFor(SU, me, db, apps, mail) {
  const unread = SU.Msg.unread(me), plural = (x, s) => (x > 1 ? s + "s" : s);
  const unreadCard = <Stat key="m" icon="mail" n={unread} label={`${plural(unread, "message")} non ${plural(unread, "lu")}`} href="#/messages" />;
  const statusCard = <Stat key="s" icon="shield" v={<span className={`tag ${me.statut === "actif" ? "tn-ok" : "tn-warn"}`}>{me.statut === "actif" ? "Actif" : me.statut === "en_attente" ? "En attente" : "Suspendu"}</span>}
    label={`Compte ${ROLE_LABEL[me.role].toLowerCase()}`} />;
  if (me.role === "etudiant") {
    return [unreadCard, statusCard,
      <Stat key="i" icon="id" v={me.matriculeLabel || me.matricule || "En attente"} label={me.matricule ? "Matricule STEP-Up" : "Matricule attribué à la validation"} />,
      <Stat key="g" icon="send" v={mail && mail.adresse ? "Reliée" : "À relier"} label="Adresse e-mail" href="#/profil" />];
  }
  if (me.role === "entreprise") {
    const mine = new Set((db.offres || []).filter((o) => o.entreprise_id === me.id).map((o) => o.id));
    const my = apps.filter((a) => mine.has(a.offer_id) && a.coord.status === "validee");
    return [<Stat key="o" icon="bag" n={(db.offres || []).filter((o) => o.entreprise_id === me.id && o.statut === "publiee").length} label="Offres ouvertes" href="#/offres" />,
      <Stat key="r" icon="inbox" n={my.length} label="Candidatures reçues" href="#/candidatures" />,
      <Stat key="e" icon="pulse" n={my.filter((a) => a.ent && a.ent.status === "entretien").length} label="Entretiens" href="#/agenda" />, unreadCard];
  }
  if (me.role === "universite") {
    const reqs = (db.stageRequests || []).filter((r) => r.university_id === me.university_id);
    return [<Stat key="c" icon="key" n={(db.stageCodes || []).filter((c) => c.university_id === me.university_id && c.status === "active").length} label="Codes de stage actifs" href="#/universite/codes" />,
      <Stat key="d" icon="inbox" n={reqs.filter((r) => r.status === "pending_department").length} label="Demandes d’autorisation" href="#/universite/codes" />, unreadCard, statusCard];
  }
  const tr = apps.length ? Math.round((apps.filter((a) => a.coord.status === "validee").length / apps.length) * 100) : 0;
  if (me.role === "superadmin") {
    const pend = db.users.filter((u) => u.statut === "en_attente").length;
    return [<Stat key="u" icon="users" n={db.users.length} label="Comptes" href="#/admin/utilisateurs" />,
      <Stat key="p" icon="pause" n={pend} label="En attente de validation" href="#/admin/utilisateurs" />,
      <Stat key="c" icon="inbox" n={apps.length} label="Candidatures" href="#/coord/candidatures" />,
      <Stat key="t" icon="check" n={tr} suffix=" %" label="Taux de transmission" />];
  }
  return [<Stat key="e" icon="inbox" n={apps.filter((a) => a.coord.status === "a_examiner").length} label="Candidatures à examiner" href="#/coord/candidatures" />,
    <Stat key="c" icon="id" n={(db.cohorte ? db.cohorte.dossiers : []).length} label="Dossiers Cohorte 1" href="#/coord/cohorte" />,
    <Stat key="t" icon="check" n={tr} suffix=" %" label="Taux de transmission" />, unreadCard];
}

function stepsFor(SU, me, mail) {
  const cv = me.role === "etudiant" && SU.CV.mine();
  const relier = mail && mail.disponible ? [[!!mail.adresse, "Relier mon adresse e-mail", "#/profil"]] : []; // e-mails pas encore activés : étape absente
  const S = {
    etudiant: [[!!(cv && cv.updated_at && cv.personal.title), "Compléter mon CV en ligne", "#/cv"], ...relier,
      [!!me.tel, "Ajouter mon numéro de téléphone", "#/profil"], [!!(SU.db.cohorte && SU.db.cohorte.dossiers.some((d) => d.user_id === me.id && d.submitted_at)), "Candidater à la Cohorte 1", "#/cohorte"],
      [SU.Jobs.mine().some((a) => !a.withdrawn), "Postuler à une offre d’emploi", "#/emplois"]],
    entreprise: [[!SU.Jobs.counts(), SU.Jobs.counts() ? `Traiter ${SU.Jobs.counts()} candidature(s)` : "Traiter les candidatures reçues", "#/candidatures"],
      ...relier, [!!me.tel, "Ajouter mon numéro de téléphone", "#/profil"], [false, "Publier une offre d’emploi", "#/offres"]],
    coordination: [[!SU.Jobs.counts(), SU.Jobs.counts() ? `Examiner ${SU.Jobs.counts()} candidature(s)` : "Examiner les candidatures", "#/coord/candidatures"],
      ...relier, [false, "Préparer les short-lists entreprises", "#/coord/candidatures"], [false, "Publier une actualité", "#/actualites"]],
    universite: [[false, "Traiter les demandes d’autorisation", "#/universite/codes"], [false, "Valider les cotations reçues", "#/universite/cotations"], [!!me.tel, "Ajouter mon numéro de téléphone", "#/profil"]],
    superadmin: [[!SU.db.users.some((u) => u.statut === "en_attente"), "Valider les comptes en attente", "#/admin/utilisateurs"], [false, "Vérifier les référentiels", "#/admin/referentiels"], [false, "Consulter la sécurité des accès", "#/admin/securite"]],
  };
  return (S[me.role] || []).filter((x) => !moduleFerme(x[2]));
}

export default function Dashboard({ extra }) {
  const SU = useSUData(), me = SU.current(), db = SU.db, nav = useNavigate();
  const [days, setDays] = useLocalPref("stepup.days", 30);
  const [, tick] = useState(0);
  useApparence();
  const [mail, setMail] = useState(null); // adresse e-mail reliée (Profil)
  useEffect(() => { const a = window.SUApi; if (a && a.connected) a.get("/notifications/email/").then((r) => r.ok && setMail(r.data)); }, []);
  useEffect(() => { const t = setInterval(() => !document.hidden && tick((x) => x + 1), 30000); return () => clearInterval(t); }, []);
  if (!me) return null; // session terminée pendant l'affichage : le garde redirige vers la connexion
  const apps = (db.applications || []).filter((a) => !a.withdrawn), appDates = apps.map((a) => a.submitted_at);
  let chart = null, funnel = null, three = false;
  if (me.role === "superadmin" || me.role === "coordination") {
    const userDates = db.users.map((u) => u.createdAt);
    chart = <Chart a={series(appDates, days)} b={me.role === "superadmin" ? series(userDates, days) : []} labels={["Candidatures", "Inscriptions"]} />;
    funnel = <Funnel apps={apps} />; three = true;
  } else if (me.role === "entreprise") {
    const mine = new Set((db.offres || []).filter((o) => o.entreprise_id === me.id).map((o) => o.id));
    const my = apps.filter((a) => mine.has(a.offer_id) && a.coord.status === "validee");
    chart = <Chart a={series(my.map((a) => a.submitted_at), days)} labels={["Candidatures reçues"]} />; funnel = <Funnel apps={my} />;
  }
  const first = me.role === "entreprise" && me.org ? me.org : me.prenom || (SU.name(me) || "").split(" ")[0];
  const today = new Date().toLocaleDateString(LOC(), { weekday: "long", day: "numeric", month: "long", year: "numeric" });
  const msgs = SU.Msg.inbox(me).slice().sort((a, b) => b.date.localeCompare(a.date)).slice(0, 5);
  // Messages système (notifications@…) : affichés au nom de STEP-Up.
  const sys = (e) => /^notifications@/i.test(e || "");
  const who = (e) => { if (sys(e)) return "STEP-Up"; const u = SU.byEmail(e); return u ? SU.name(u) : e; };
  const steps = stepsFor(SU, me, mail);
  const newMessage = () => { nav("/messages"); setTimeout(() => compose(), 120); };
  return (
    <div className="view dash">
      <AccueilUniversite />
      <div className="ph"><div><span className="eyebrow">{ROLE_LABEL[me.role]}</span><h1>Bonjour {first}.</h1><p className="dash-date">{today}</p></div>
        <button type="button" className="btn btn-primary" onClick={newMessage}><Icon name="pen" />Nouveau message</button></div>
      {me.role === "etudiant" && <><StudentIdBox /><CpInvite /></>}
      <div className="cards">{cardsFor(SU, me, db, apps, mail).filter((c) => !c.props.href || !moduleFerme(c.props.href))}</div>
      <div className="two">
        <section className="card"><div className="card-h"><h2>Derniers messages</h2><a className="lnk" href="#/messages">Ouvrir la messagerie <span aria-hidden="true">›</span></a></div>
          {msgs.length ? <div className="mlist">{msgs.map((m) => (
            <a key={m.id} href="#/messages" className={m.read.includes(me.email) ? "" : "unr"}>{sys(m.from) ? <span className="av av-sys">SU</span> : <Avatar u={SU.byEmail(m.from)} />}
              <div style={{ minWidth: 0 }}><b>{who(m.from)}</b><small>{m.subject}</small></div><time>{fmt(m.date)}</time></a>))}</div>
            : <p className="sec-empty">Aucun message.</p>}
        </section>
        <section className="card"><div className="card-h"><h2>Prochaines étapes</h2></div>
          <ul className="todo">{steps.map(([done, label, href]) => (
            <li key={label} className={done ? "done" : ""}><a href={href}><span className="box">{done && <Icon name="check" />}</span><span>{label}</span></a></li>))}</ul>
        </section>
      </div>
      {(chart || funnel) && (
        <section className="ind dash-ind" aria-label="Indicateurs">
          <div className="card-h"><h2>Indicateurs</h2><Seg label="Période" value={days} onChange={setDays} options={[[7, "7 j"], [30, "30 j"], [90, "90 j"]]} /></div>
          <div className="ind-grid">
            <div style={{ display: "grid", gap: 12, minWidth: 0 }}>
              {chart && <div className="ind-card"><h3>Activité <small>{days} jours</small></h3>{chart}</div>}
              {three && <Three apps={apps} />}
            </div>
            {funnel && <div className="ind-card"><h3>Recrutement</h3>{funnel}</div>}
          </div>
        </section>
      )}
      {!moduleFerme("/universite/codes") && extra}
    </div>
  );
}
