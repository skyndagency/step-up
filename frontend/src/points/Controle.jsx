// Contrôle d'entrée : code de la carte scanné ou matricule tapé ; la photo et le nom s'affichent, puis l'entrée est enregistrée.
import React, { useEffect, useRef, useState } from 'react';
import { api, montant as fc } from './client.js';
import { lecteurQR } from '../lib/qr.js';
import { Photo } from './outils.jsx';

const scanPossible = () => typeof window !== 'undefined' && !!navigator.mediaDevices?.getUserMedia;

export default function Controle() {
  const [evs, setEvs] = useState(null);
  const [ev, setEv] = useState('');
  const [code, setCode] = useState('');
  const [p, setP] = useState(null);
  const [msg, setMsg] = useState(null); // { ok, texte }
  const [busy, setBusy] = useState(false);
  const [scan, setScan] = useState(false);
  useEffect(() => { api('/controle/evenements').then((l) => { setEvs(l); if (l.length === 1) setEv(String(l[0].id)); }).catch((x) => setMsg({ ok: false, texte: x.message })); }, []);
  const evenement = evs?.find((x) => String(x.id) === ev);

  const chercher = async (valeur) => {
    const c = String(valeur ?? code).trim();
    if (!c) return;
    setBusy(true); setMsg(null); setP(null);
    try { setP(await api('/controle/chercher', { method: 'POST', body: { code: c, evenement: +ev, moyen: valeur ? 'CARTE' : 'MATRICULE' } })); }
    catch (x) { setMsg({ ok: false, texte: x.message }); } finally { setBusy(false); }
  };
  const pointer = async (tarif = 'POINTS') => {
    setBusy(true); setMsg(null);
    try {
      const r = await api('/controle/pointer', { method: 'POST', body: { evenement: +ev, membre: p.id, moyen: p.moyen, tarif } });
      setMsg({ ok: true, texte: r.payant ? `✓ Entrée acceptée.${r.montant ? ' À recevoir : ' + fc(r.montant) + '.' : ''}${r.points ? ` ${-r.points} point(s) retiré(s). Nouveau solde : ${r.solde}.` : ''}` : r.en_attente ? `✓ Présence enregistrée. ${r.points} point(s) en attente : ils arriveront quand le budget sera approvisionné.` : `✓ Présence enregistrée : +${r.points} point(s). Nouveau solde : ${r.solde}.` });
      setP(null); setCode('');
      setEvs((l) => l.map((x) => (String(x.id) === ev ? { ...x, presents: x.presents + 1 } : x)));
    } catch (x) { setMsg({ ok: false, texte: '✗ ' + x.message }); } finally { setBusy(false); }
  };

  return (
      <section className="mp-sec controle">
        <h2 className="m0">Contrôle d’entrée</h2>
        <p className="mp-note">Événements (points ajoutés) et événements payants (tarif avec ou sans points). Scannez la carte du membre, ou tapez son matricule s’il n’a pas sa carte. Vérifiez que la photo correspond à la personne.</p>
        {!evs ? <p className="mp-note">Chargement…</p> : evs.length === 0 ? <p className="encart m0">Aucun événement ouvert. Créez-le dans « Événements » ou « Événements payants », puis validez-le en conseil.</p> : (<>
          <label className="f">Événement
            <select value={ev} onChange={(e) => { setEv(e.target.value); setP(null); setMsg(null); }}>
              <option value="">Choisir…</option>
              {evs.map((x) => <option key={x.id} value={x.id}>{x.type === 'PAYANT' ? `Payant · ${x.titre} · ${x.points} pts${x.reste_argent ? ' + ' + fc(x.reste_argent) : ''}` : `${({ REUNION: 'Réunion', DEBAT: 'Débat', SORTIE: 'Sortie', CAMPAGNE: 'Campagne', CEREMONIE: 'Cérémonie' })[x.categorie] || 'Événement'} · ${x.titre} · +${x.points} pts`} · {x.presents} entrée(s){x.places ? ' / ' + x.places : ''}</option>)}
            </select></label>
          {ev && (<>
            {scanPossible() && (scan ? <Scanner onCode={(c) => { setScan(false); setCode(c); chercher(c); }} onFermer={() => setScan(false)} />
              : <button className="btn btn-primary btn-block" onClick={() => { setMsg(null); setP(null); setScan(true); }}>Scanner la carte</button>)}
            <form className="mp-row mt10" onSubmit={(e) => { e.preventDefault(); chercher(); }}>
              <input className="grow" placeholder="Matricule" value={code} autoCapitalize="characters" onChange={(e) => setCode(e.target.value)} />
              <button className="btn btn-primary" disabled={busy || !code.trim()}>Chercher</button>
            </form>
          </>)}
        </>)}
        {msg && <p className={'encart controle-msg ' + (msg.ok ? 'ok' : 'ko')}>{msg.texte}</p>}
        {p && (
          <div className="controle-fiche">
            <Photo src={p.photo_url} nom={p.nom} />
            <div>
              <b className="controle-nom">{p.nom}</b>
              <span className="mp-note">{p.matricule} · {p.moyen === 'CARTE' ? 'carte scannée' : 'matricule tapé'}</span>
              <span className="mp-note">Solde : <b>{p.solde}</b> point(s) · niveau {p.niveau}</span>
              {p.statut !== 'VALIDE' && <span className="emsg">Compte non validé ou suspendu : présence non comptée.</span>}
              {p.deja ? <span className="encart ko m0">Déjà entré(e) pour cet événement.</span> : p.statut === 'VALIDE' && (p.payant
                ? p.payant.tarifs.map((t) => (t.possible
                  ? <button key={t.code} className={'btn mt10 ' + (t.code === 'POINTS' ? 'btn-primary' : 'btn-ghost')} disabled={busy} onClick={() => pointer(t.code)}>{t.code === 'POINTS' ? `Entrer avec ${t.points} points${t.argent ? ' + ' + fc(t.argent) : ''}` : `Entrer sans points : ${fc(t.argent)}`}</button>
                  : <span key={t.code} className="encart ko m0">Tarif avec points impossible : il manque {t.manque} point(s).</span>))
                : <button className="btn btn-primary mt10" disabled={busy} onClick={() => pointer()}>Enregistrer la présence (+{evenement?.points} pts)</button>)}
              <button className="btn btn-ghost btn-sm mt10" onClick={() => { setP(null); setCode(''); }}>Personne suivante</button>
            </div>
          </div>)}
      </section>
  );
}

/** Lecture du QR code de la carte par la caméra (BarcodeDetector, sinon jsQR comme « Scanner les entrées »). */
function Scanner({ onCode, onFermer }) {
  const video = useRef(null);
  const [err, setErr] = useState('');
  useEffect(() => {
    let flux, minuteur, fini = false;
    const arreter = () => { fini = true; clearTimeout(minuteur); flux?.getTracks().forEach((t) => t.stop()); };
    (async () => {
      try {
        flux = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' } });
        if (fini) return arreter();
        const v = video.current; v.srcObject = flux; await v.play();
        const detecter = await lecteurQR(v);
        const lire = async () => {
          if (fini) return;
          try { const c = await detecter(); if (c && !fini) { arreter(); onCode(c); return; } } catch { /* image suivante */ }
          minuteur = setTimeout(lire, 250);
        };
        lire();
      } catch { if (!fini) setErr('Caméra indisponible : tapez le matricule.'); }
    })();
    return arreter;
  }, []);
  return (
    <div className="scanner">
      <video ref={video} playsInline muted />
      {err ? <p className="emsg m0">{err}</p> : <p className="mp-note m0">Placez le QR code de la carte dans le cadre.</p>}
      <button className="btn btn-ghost btn-sm" onClick={onFermer}>Fermer la caméra</button>
    </div>
  );
}
