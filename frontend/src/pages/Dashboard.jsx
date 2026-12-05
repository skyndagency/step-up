import React, { useEffect, useState } from "react";
import { Kpi, Seg } from "../components/ui.jsx";
import Dash3D from "../components/Dash3D.jsx";
import { DAY, ts } from "../lib/format.js";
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

/** À faire + derniers messages : deux listes courtes, chaque ligne mène à l'écran concerné. */
function Next({ SU, me }) {
  const cv = me.role === "etudiant" && SU.CV.mine();
  const todo = [
    me.role === "etudiant" && !(cv && cv.updated_at && cv.personal.title) && ["Compléter mon CV", "#/cv"],
    me.role === "etudiant" && !SU.Jobs.mine().some((a) => !a.withdrawn) && ["Postuler à une offre", "#/emplois"],
    me.role === "entreprise" && SU.Jobs.counts() > 0 && [`Traiter ${SU.Jobs.counts()} candidature(s)`, "#/candidatures"],
    me.role === "coordination" && SU.Jobs.counts() > 0 && [`Examiner ${SU.Jobs.counts()} candidature(s)`, "#/coord/candidatures"],
    !me.tel && ["Ajouter mon téléphone", "#/profil"],
  ].filter(Boolean);
  const msgs = SU.Msg.inbox(me).slice().sort((a, b) => b.date.localeCompare(a.date)).slice(0, 4);
  const who = (e) => { const u = SU.byEmail(e); return u ? SU.name(u) : e; };
  return (
    <div className="two">
      <section className="card"><div className="card-h"><h2>À faire</h2></div>
        {todo.length ? <ul className="todo">{todo.map(([l, h]) => <li key={h + l}><a href={h}>{l}<span aria-hidden="true">→</span></a></li>)}</ul> : <p className="sec-empty">Tout est à jour.</p>}
      </section>
      <section className="card"><div className="card-h"><h2>Messages</h2><a className="lnk" href="#/messages">Tout voir</a></div>
        {msgs.length ? <ul className="todo">{msgs.map((m) => <li key={m.id}><a href="#/messages" className={m.read.includes(me.email) ? "" : "unr"}><span><b>{who(m.from)}</b><small>{m.subject}</small></span><span aria-hidden="true">→</span></a></li>)}</ul> : <p className="sec-empty">Aucun message.</p>}
      </section>
    </div>
  );
}

export default function Dashboard({ extra }) {
  const SU = useSUData(), me = SU.current(), db = SU.db;
  const [days, setDays] = useLocalPref("stepup.days", 30);
  const [, tick] = useState(0);
  useEffect(() => { const t = setInterval(() => !document.hidden && tick((x) => x + 1), 30000); return () => clearInterval(t); }, []);
  const apps = (db.applications || []).filter((a) => !a.withdrawn), appDates = apps.map((a) => a.submitted_at);
  let K = [], chart = null, funnel = null, three = false;
  if (me.role === "superadmin" || me.role === "coordination") {
    const userDates = db.users.map((u) => u.createdAt), pend = db.users.filter((u) => u.statut === "en_attente").length;
    const tr = apps.length ? Math.round((apps.filter((a) => a.coord.status === "validee").length / apps.length) * 100) : 0;
    K = me.role === "superadmin"
      ? [<Kpi key="u" label="Comptes" value={db.users.length} delta={delta(inWin(userDates, days), inWin(userDates, days, 1))} href="#/admin/utilisateurs" />,
         <Kpi key="p" label="À valider" value={pend} tone={pend ? "warn" : "good"} href="#/admin/utilisateurs" />]
      : [<Kpi key="e" label="À examiner" value={apps.filter((a) => a.coord.status === "a_examiner").length} tone="warn" href="#/coord/candidatures" />];
    K.push(<Kpi key="c" label="Candidatures" value={inWin(appDates, days)} delta={delta(inWin(appDates, days), inWin(appDates, days, 1))} />, <Kpi key="t" label="Transmises" value={tr + " %"} tone="good" />);
    chart = <Chart a={series(appDates, days)} b={me.role === "superadmin" ? series(userDates, days) : []} labels={["Candidatures", "Inscriptions"]} />;
    funnel = <Funnel apps={apps} />; three = true;
  } else if (me.role === "entreprise") {
    const mine = new Set((db.offres || []).filter((o) => o.entreprise_id === me.id).map((o) => o.id));
    const my = apps.filter((a) => mine.has(a.offer_id) && a.coord.status === "validee");
    K = [<Kpi key="o" label="Offres ouvertes" value={(db.offres || []).filter((o) => o.entreprise_id === me.id && o.statut === "publiee").length} href="#/offres" />,
      <Kpi key="r" label="Candidatures" value={my.length} href="#/candidatures" />, <Kpi key="e" label="Entretiens" value={my.filter((a) => a.ent && a.ent.status === "entretien").length} />,
      <Kpi key="k" label="Retenues" value={my.filter((a) => a.ent && a.ent.status === "retenue").length} tone="good" />];
    chart = <Chart a={series(my.map((a) => a.submitted_at), days)} labels={["Candidatures reçues"]} />; funnel = <Funnel apps={my} />;
  } else if (me.role === "universite") {
    const reqs = (db.stageRequests || []).filter((r) => r.university_id === me.university_id);
    K = [<Kpi key="c" label="Codes actifs" value={(db.stageCodes || []).filter((c) => c.university_id === me.university_id && c.status === "active").length} href="#/universite/codes" />,
      <Kpi key="d" label="Demandes" value={reqs.filter((r) => r.status === "pending_department").length} tone="warn" href="#/universite/codes" />];
  } else {
    const my = apps.filter((a) => a.student_id === me.id), unread = SU.Msg.unread(me);
    K = [<Kpi key="a" label="Candidatures" value={my.length} href="#/emplois" />, <Kpi key="t" label="Transmises" value={my.filter((a) => a.coord.status === "validee").length} />,
      <Kpi key="e" label="Entretiens" value={my.filter((a) => a.ent && a.ent.status === "entretien").length} />, <Kpi key="m" label="Messages" value={unread} tone={unread ? "warn" : ""} href="#/messages" />];
  }
  const first = (SU.name(me) || "").split(" ")[0];
  return (
    <div className="view">
      <div className="ph"><div><h1>{me.role === "superadmin" ? "Vue d’ensemble" : `Bonjour ${first}`}</h1></div>
        {(chart || funnel) && <Seg label="Période" value={days} onChange={setDays} options={[[7, "7 j"], [30, "30 j"], [90, "90 j"]]} />}</div>
      <section className="ind" aria-label="Indicateurs">
        <div className="ind-kpis">{K}</div>
        {(chart || funnel) && (
          <div className="ind-grid">
            <div style={{ display: "grid", gap: 12, minWidth: 0 }}>
              {chart && <div className="ind-card"><h3>Activité <small>{days} jours</small></h3>{chart}</div>}
              {three && <Three apps={apps} />}
            </div>
            {funnel && <div className="ind-card"><h3>Recrutement</h3>{funnel}</div>}
          </div>
        )}
      </section>
      {me.role !== "superadmin" && <Next SU={SU} me={me} />}
      {extra}
    </div>
  );
}
