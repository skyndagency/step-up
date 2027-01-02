import React, { useEffect, useState } from "react";
import { NavLink, Outlet, useLocation, useNavigate } from "react-router-dom";
import { Icon, LangSelect, useLang } from "./ui.jsx";
import { LiveNotifications, NotifBell, NotifGate } from "./Notifications.jsx";
import { FirstInstall, InstallButton } from "./Pwa.jsx";
import { useLocalPref, useSUData } from "../lib/hooks.js";
import { ferme, navFor, titleFor } from "../routes.js";
import { DAY } from "../lib/format.js";
import { InscriptionBanner } from "../pages/Inscriptions.jsx";
import CvProposals from "./CvProposals.jsx";
import InviteLink from "./InviteLink.jsx";
import { LogoUniversite } from "./UniversiteMarque.jsx";
import { useCouleursUniversite } from "../lib/apparence.js";
import PhotoDemande, { MaPastille } from "./PhotoProfil.jsx";

function counts(SU, me, path) {
  if (path === "/messages") return SU.Msg.unread(me);
  if (path === "/candidatures" || path === "/coord/candidatures") return SU.Jobs.counts();
  if (path === "/admin/utilisateurs") return SU.db.users.filter((u) => u.statut === "en_attente").length;
  if (path === "/universite/codes") return SU.Requests.pendingCount();
  return 0;
}

function RightPanel({ SU, me, onClose }) {
  const db = SU.db, alerts = [];
  const pend = db.users.filter((u) => u.statut === "en_attente").length;
  if (me.role === "superadmin" && pend) alerts.push(["hi", `Comptes en attente : ${pend}`, "#/admin/utilisateurs"]);
  if (me.role === "superadmin") { const f = (db.authEvents || []).filter((e) => Date.now() - new Date(e.at) < DAY).length; if (f) alerts.push(["hi", `Tentatives refusées (24 h) : ${f}`, "#/admin/securite"]); }
  if (["coordination", "superadmin"].includes(me.role)) { const c = (db.applications || []).filter((a) => !a.withdrawn && a.coord.status === "a_examiner").length; if (c) alerts.push(["", `Candidatures à examiner : ${c}`, "#/coord/candidatures"]); }
  const unread = SU.Msg.unread(me); if (unread) alerts.push(["lo", `Messages non lus : ${unread}`, "#/messages"]);
  const api = !!(window.SUApi && window.SUApi.connected);
  return (
    <aside className="rp" id="rp" aria-label="Panneau de contrôle">
      <div className="rp-h"><b>Contrôle</b><button type="button" className="icon-btn" onClick={onClose} aria-label="Masquer le panneau"><Icon name="x" /></button></div>
      <section><h3>Système</h3>
        <div className="stat"><span>Source</span><b>{api ? "API" : "Local"}</b></div>
        <div className="stat"><span>Comptes</span><b>{db.users.length}</b></div>
      </section>
      <section><h3>Alertes</h3>
        {alerts.length ? alerts.map(([s, t, h]) => <div className="alert-i" key={t}><i className={`sev ${s}`} aria-hidden="true" /><a href={h}>{t}</a></div>) : <div className="empty-a">Rien à signaler</div>}
      </section>
    </aside>
  );
}

export default function Shell() {
  const SU = useSUData();
  const me = SU.current();
  const nav = useNavigate(), loc = useLocation();
  const [mode, setMode] = useLocalPref("stepup.mode2", "normal");
  const [panel, setPanel] = useLocalPref("stepup.rp2", true);
  const lang = useLang(); // changer de langue redessine la page (dates, formats)
  const [open, setOpen] = useState(false), [drawer, setDrawer] = useState(false); // drawer : panneau en tiroir (écrans ≤ 1280 px)

  const [readTheme, setReadTheme] = useLocalPref("stepup.theme", "night"); // « night » par défaut, ou « white » (jour) ; appliqué dès le chargement par app.html
  useEffect(() => { if (mode === "reading") document.documentElement.setAttribute("data-mode", "reading"); else document.documentElement.removeAttribute("data-mode"); }, [mode]);
  useEffect(() => { document.documentElement.setAttribute("data-read", readTheme === "night" ? "night" : "white"); }, [readTheme]);
  useEffect(() => { setOpen(false); setDrawer(false); document.title = titleFor(loc.pathname, me) + " · STEP-Up"; }, [loc.pathname]);
  // Signal d'activité (en ligne / durée) ; session révoquée ou compte suspendu → connexion
  useEffect(() => {
    const beat = () => { if (!SU.current()) { nav("/connexion", { replace: true }); return; } SU.Security.touch(); };
    beat(); const t = setInterval(() => { if (!document.hidden) beat(); }, 30000);
    return () => clearInterval(t);
  }, []);
  const { f: uni } = useCouleursUniversite(me && me.email, me && [me.inscription, me.univ, me.org].join());
  if (!me) return null;

  const items = navFor(me);
  const logout = () => { SU.logout(); nav("/connexion", { replace: true }); };
  return (
    <NotifGate>
    <LiveNotifications />
    <div className={`shell ${panel ? "with-rp" : ""} ${drawer ? "rp-open" : ""} ${open ? "nav-open" : ""}`}>
      <aside className="sb" id="sb">
        <a href="index.html" className="brand" aria-label="STEP-Up, retour au site">
          <svg viewBox="0 0 120 120" width="26" height="26" aria-hidden="true"><rect x="8" y="82" width="22" height="30" rx="3" fill="#E8EEF6"/><rect x="36" y="62" width="22" height="50" rx="3" fill="#E8EEF6"/><rect x="64" y="42" width="22" height="70" rx="3" fill="#1F7AE0"/><rect x="92" y="34" width="22" height="78" rx="3" fill="#F7C918"/></svg>
          {uni ? <span className="br-uni"><LogoUniversite /><span><b translate="no">{uni.sigle}</b><small>sur STEP-Up</small></span></span> : "STEP-UP"}
        </a>
        <nav aria-label="Navigation">
          {items.map((it, i) => it[0] === "#" ? <div className="sec" key={i}>{it[1]}</div> : (
            <NavLink key={it[0]} to={it[0]} end={items.some((o) => o[0].startsWith(it[0] + "/"))} className={({ isActive }) => `${isActive ? "on" : ""}${ferme(it[0], me) ? " ferme" : ""}`} title={ferme(it[0], me) ? "Ouvert après la validation de votre inscription" : undefined}>
              <Icon name={it[2]} /><span>{it[1]}</span>{ferme(it[0], me) ? <Icon name="lock" /> : counts(SU, me, it[0]) > 0 && <span className="count">{counts(SU, me, it[0])}</span>}
            </NavLink>
          ))}
        </nav>
        <div className="me"><MaPastille me={me} nom={SU.name(me)} /><div><b>{me.member ? `${me.prenom} ${me.nom}` : SU.name(me)}</b><small>{me.member ? `${me.member.fonction} · ${SU.name(me.teamOwner)}` : me.email}</small></div></div>
      </aside>
      <div className="main">
        <header className="top">
          <button type="button" className="icon-btn burger" onClick={() => setOpen((o) => !o)} aria-label="Menu" aria-expanded={open}><Icon name="menu" /></button>
          {uni && <LogoUniversite className="top-uni" />}
          <div className="crumb"><b>{titleFor(loc.pathname, me)}</b></div>
          <div className="sp" />
          <div className="ind-tools">
            <LangSelect className="tbtn lang-sel" />
            <InstallButton />
            <button type="button" className="tbtn lec" aria-pressed={mode === "reading"} onClick={() => setMode(mode === "reading" ? "normal" : "reading")} aria-label="Mode lecture" title="Mode lecture"><Icon name="book" /></button>
            <button type="button" className="tbtn read-theme" onClick={() => setReadTheme(readTheme === "night" ? "white" : "night")}
              aria-label={readTheme === "night" ? "Lecture : Nuit — passer en Blanc" : "Lecture : Blanc — passer en Nuit"} title={readTheme === "night" ? "Nuit" : "Blanc"}>
              <Icon name={readTheme === "night" ? "moon" : "sun"} /><span className="lbl">{readTheme === "night" ? "Nuit" : "Blanc"}</span>
            </button>
            <button type="button" className="tbtn pan" aria-pressed={panel || drawer} onClick={() => (matchMedia("(max-width: 1280px)").matches ? setDrawer((d) => !d) : setPanel(!panel))} aria-label="Panneau de contrôle" title="Panneau de contrôle"><Icon name="panel" /></button>
          </div>
          <NotifBell />
          <a className="icon-btn" href="#/messages" aria-label="Messagerie"><Icon name="mail" /></a>
          <button type="button" className="icon-btn" onClick={logout} aria-label="Se déconnecter" title="Se déconnecter"><Icon name="logout" /></button>
        </header>
        <main className="view-host"><InscriptionBanner /><Outlet key={lang} /></main>
        <FirstInstall />
        <CvProposals key={me.email} />
        <PhotoDemande key={"photo-" + me.email} />
        <InviteLink key={"invite-" + me.email} />
      </div>
      {(panel || drawer) && mode !== "reading" && <RightPanel SU={SU} me={me} onClose={() => (drawer ? setDrawer(false) : setPanel(false))} />}
      {(open || drawer) && <div className="scrim show" onClick={() => { setOpen(false); setDrawer(false); }} />}
    </div>
    </NotifGate>
  );
}
