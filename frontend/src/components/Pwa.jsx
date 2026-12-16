import React, { useEffect, useState } from "react";
import { Button, Icon } from "./ui.jsx";
import { Modal } from "./overlay.jsx";

/* Application installable (PWA) : bandeau en bas d'écran, un message à la fois, par ordre d'importance :
   1. nouvelle version disponible → Recharger ;
   2. hors ligne → les données affichées peuvent dater ;
   3. installation proposée (Android, ordinateur) ou mode d'emploi (iPhone : Partager → Sur l'écran d'accueil).
   L'état vient de public/js/pwa.js (window.SUPwa). Rien n'est affiché dans un cadre (tests E2E, aperçus). */
const LATER = "stepup.pwa.later";
const LATER_MS = 30 * 86400e3; // « Plus tard » : on ne repropose pas avant 30 jours

function snooze() { try { localStorage.setItem(LATER, String(Date.now())); } catch (_) {} }
function snoozed() { try { return Date.now() - Number(localStorage.getItem(LATER) || 0) < LATER_MS; } catch (_) { return false; } }

export function usePwa() {
  const pwa = window.SUPwa;
  const [s, setS] = useState(() => (pwa ? { ...pwa.state() } : null));
  useEffect(() => (pwa ? pwa.on((n) => setS({ ...n })) : undefined), []);
  return s;
}

/** Bouton « Installer l'application » (en-tête) : visible seulement quand le navigateur le permet. */
export function InstallButton({ className = "tbtn" }) {
  const s = usePwa();
  if (!s || s.standalone || !(s.canInstall || (s.ios && !s.installed))) return null;
  const go = () => (s.canInstall ? window.SUPwa.install() : window.dispatchEvent(new Event("su:pwa-ios")));
  return <button type="button" className={className} onClick={go} aria-label="Installer l’application" title="Installer l’application"><Icon name="dl" /></button>;
}

export function PwaBar() {
  const s = usePwa();
  const [later, setLater] = useState(snoozed);
  const [iosHelp, setIosHelp] = useState(false);
  useEffect(() => { const f = () => setIosHelp(true); window.addEventListener("su:pwa-ios", f); return () => window.removeEventListener("su:pwa-ios", f); }, []);
  const [, setHash] = useState(location.hash);
  useEffect(() => { const f = () => setHash(location.hash); window.addEventListener("hashchange", f); return () => window.removeEventListener("hashchange", f); }, []);
  if (!s || window.top !== window) return null;
  const me0 = window.SU && window.SU.current();
  let firstPending = false; try { firstPending = !!me0 && !localStorage.getItem("stepup.pwa.first." + me0.id); } catch (_) {}
  // l'installation est déjà proposée dans la page (campagne) ou par la fenêtre de première connexion
  const campaign = location.hash.startsWith("#/campagne/") || firstPending;

  const close = () => { snooze(); setLater(true); setIosHelp(false); };
  let body = null;
  if (s.update) {
    body = <><Icon name="check" /><p><b>Nouvelle version de STEP-Up disponible.</b> Rechargez pour en profiter.</p>
      <Button size="sm" onClick={() => window.SUPwa.reload()}>Recharger</Button></>;
  } else if (s.offline) {
    body = <><Icon name="pause" /><p><b>Hors ligne.</b> Les écrans déjà consultés restent lisibles ; l’envoi et la réception reprendront avec la connexion.</p></>;
  } else if (!s.standalone && s.canInstall && !later && !campaign) {
    body = <><Icon name="dl" /><p><b>Installez STEP-Up sur cet appareil.</b> Ouverture en un geste, notifications et consultation hors ligne.</p>
      <Button size="sm" onClick={() => window.SUPwa.install()}>Installer</Button>
      <Button variant="quiet" size="sm" onClick={close}>Plus tard</Button></>;
  } else if (!s.standalone && s.ios && !campaign && (iosHelp || (!later && !s.installed))) {
    body = <><Icon name="dl" /><p><b>Installer sur iPhone ou iPad</b><br />Dans Safari, touchez Partager ⬆︎ puis « Sur l’écran d’accueil ». Les notifications fonctionnent une fois l’application installée.</p>
      <Button variant="quiet" size="sm" onClick={close}>Compris</Button></>;
  }
  if (!body) return null;
  return <div className={`pwa-bar${s.offline && !s.update ? " is-off" : ""}`} role="status" aria-live="polite">{body}</div>;
}

/** Première connexion sur cet appareil : installation de STEP-Up recommandée (une seule fois par compte et par appareil).
   Affichée dans l'espace connecté, après l'activation des notifications ; l'utilisateur n'a qu'à valider. */
const FIRST = "stepup.pwa.first.";
export function FirstInstall() {
  const s = usePwa(), me = window.SU && window.SU.current();
  const key = me ? FIRST + me.id : "", [seen, setSeen] = useState(() => { try { return !key || !!localStorage.getItem(key); } catch (_) { return true; } });
  if (!s || !me || seen || s.standalone || s.installed || window.top !== window) return null;
  const ios = s.ios && !s.canInstall;
  if (!s.canInstall && !ios) return null;
  const close = () => { try { localStorage.setItem(key, String(Date.now())); } catch (_) {} setSeen(true); };
  const go = async () => { await window.SUPwa.install(); close(); };
  return (
    <Modal onClose={close} label="Installer STEP-Up" className="fi-modal">
      <div className="fi-ico"><Icon name="dl" /></div>
      <h2>Installez STEP-Up sur cet appareil</h2>
      <p>Recommandé : STEP-Up s’ouvre en un geste depuis l’écran d’accueil, vous recevez les notifications (candidatures, demandes de stage, messages) et les écrans déjà vus restent consultables hors ligne.</p>
      {ios ? <><p className="fi-ios">Sur iPhone ou iPad : dans Safari, touchez <b>Partager ⬆︎</b> puis <b>« Sur l’écran d’accueil »</b>.</p>
        <Button className="btn-block" onClick={close}>Compris</Button></>
        : <><Button className="btn-block" icon="dl" onClick={go}>Installer l’application</Button>
          <Button variant="quiet" className="btn-block" onClick={close}>Plus tard</Button></>}
    </Modal>
  );
}
