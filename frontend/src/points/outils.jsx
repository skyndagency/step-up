import React, { useEffect, useRef } from 'react';
import { confirmBox, toast } from '../components/feedback.jsx';

const jour = (v) => { const [a, m, j] = String(v).slice(0, 10).split('-'); return `${j}/${m}/${a}`; };
export const frDate = (v) => (!v ? '' : String(v).length === 10 ? jour(v) : new Date(v).toLocaleDateString('fr-FR'));
export const frDateHeure = (v) => (v ? new Date(v).toLocaleString('fr-FR', { dateStyle: 'short', timeStyle: 'short' }) : '');

export function useEchap(fermer) {
  useEffect(() => { const t = (e) => { if (e.key === 'Escape') fermer(); }; window.addEventListener('keydown', t); return () => window.removeEventListener('keydown', t); });
}
export const Photo = ({ src, nom }) => (src ? <img src={src} alt={'Photo de ' + nom} className="controle-photo" /> : <div className="controle-photo sans" aria-hidden="true">{nom.slice(0, 1)}</div>);

/** Fenêtre de question avec un texte à écrire. */
function fenetre({ texte, saisie, ok = 'OK' }) {
  return new Promise((fin) => {
    const d = document.createElement('dialog'); d.className = 'mp-dialogue'; d.setAttribute('aria-label', texte);
    const f = document.createElement('form'); f.method = 'dialog';
    const p = document.createElement('p'); p.textContent = texte; f.append(p);
    let champ; if (saisie) { champ = document.createElement('textarea'); champ.rows = 3; champ.maxLength = 300; champ.setAttribute('aria-label', texte); f.append(champ); }
    const b = document.createElement('div'); b.className = 'mp-row';
    const bouton = (t, v, c) => { const x = document.createElement('button'); x.textContent = t; x.value = v; x.className = c; b.append(x); };
    bouton('Annuler', '', 'btn btn-ghost');
    bouton(ok, 'oui', 'btn btn-primary'); f.append(b); d.append(f);
    d.addEventListener('close', () => { const oui = d.returnValue === 'oui'; d.remove(); fin(saisie ? (oui ? champ.value.trim() : '') : oui); });
    (document.querySelector('.mp') || document.body).append(d); d.showModal(); (champ || b.lastChild).focus();
  });
}
export const confirmer = (texte, o = {}) => confirmBox(o.titre || 'Confirmer', texte, o.ok || 'Continuer');
export const demander = (texte) => fenetre({ texte, saisie: true });
export const informer = (texte, type = '') => toast(texte, type);
/** Pour un appel sans formulaire : une erreur du serveur s'affiche toujours. */
export const signaler = (e) => toast(e.message, 'err');

/** Barre d'onglets : l'onglet choisi reste visible quand la barre défile (téléphone). */
export function Onglets({ liste, actif, choisir, nom }) {
  const barre = useRef(null);
  useEffect(() => { const b = barre.current, e = b?.querySelector('[aria-selected=true]'); if (e) b.scrollLeft = e.offsetLeft - b.offsetLeft - (b.clientWidth - e.offsetWidth) / 2; }, [actif]);
  return <div className="mp-seg" role="tablist" aria-label={nom} ref={barre}>{liste.map(([k, l]) => <button type="button" key={k} role="tab" aria-selected={actif === k} onClick={() => choisir(k)}>{l}</button>)}</div>;
}
