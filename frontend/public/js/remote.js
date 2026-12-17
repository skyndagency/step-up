/* STEP-Up · données partagées par le serveur (phase 3a : offres, candidatures, messagerie).

   En ligne (SU.LIVE), ou en local avec localStorage « stepup.remote » = "1", le serveur fait foi :
   · lecture : /api/jobs/sync/ et /api/messages/sync/ remplissent db.offres, db.applications, db.messages
     (au chargement, toutes les 30 s quand la page est visible, au retour sur l'onglet, après chaque action) ;
   · écriture : SU.Jobs.* et SU.Msg.* envoient l'action au serveur (qui contrôle les droits, prévient les
     personnes concernées par message et notification), puis relisent les données.
   Les écrans restent ceux du prototype (store.js) : ils lisent db.* comme avant.
   Restent sur l'appareil pour l'instant : rendez-vous (agenda), codes et suivi des stages académiques, CV. */
(function () {
  const ON = () => !!(window.SU && (window.SU.LIVE || localStorage.getItem("stepup.remote") === "1"));
  if (!window.SU || !window.SU.ready) return;
  window.SU.ready().then((SU) => {
    const A = window.SUApi;
    SU.Remote = { on: () => false, pull: async () => {} };
    if (!A || !ON()) return;
    const db = () => SU.db;
    const viaApi = () => { try { const s = JSON.parse(sessionStorage.getItem("stepup.session") || localStorage.getItem("stepup.session") || "null"); return !!(s && s.via === "api"); } catch { return false; } };
    const active = () => !!SU.current() && viaApi();
    const KO = (r, fallback) => ({ ok: false, err: (r && (r.err || (r.data && r.data.detail))) || fallback || "Serveur STEP-Up injoignable : réessayez." });
    const srv = (id) => String(id || "").replace(/^s[oam]-/, "");

    /* Identifiants : le compte connecté (ou son organisation) garde son id local ; les autres comptes sont « srv-u<id> ». */
    function localId(p) {
      if (!p) return null;
      const me = SU.current(), owner = me && me.teamOwner;
      if (me && p.email === me.email) return me.id;
      if (owner && p.email === owner.email) return owner.id;
      return "srv-u" + p.srv;
    }
    function mapOffer(o) { return Object.assign({}, o, { entreprise_id: localId(o._entreprise) }); }
    function mapApp(a, prev) {
      const out = Object.assign({}, a, { student_id: localId(a._student) });
      // Rendez-vous résumé par le serveur → format de l'agenda local (date, mode, lieu) pour les cartes et listes.
      const iv = out.ent && out.ent.interview;
      if (iv && iv.date && !iv.at) out.ent = Object.assign({}, out.ent, { interview: Object.assign({}, iv, { at: `${iv.date}T${iv.start || "00:00"}`, mode: iv.mode === "visio" ? "Visioconférence" : "Sur site", lieu: iv.place || "" }) });
      // Rendez-vous réservé sur cet appareil (agenda local) : lien conservé d'une synchronisation à l'autre.
      if (prev && prev.ent && prev.ent.appointment_id) out.ent = Object.assign({}, out.ent, { appointment_id: prev.ent.appointment_id });
      return out;
    }

    let busy = false, last = 0;
    async function pull(force) {
      if (!active() || (busy && !force)) return;
      if (!force && Date.now() - last < 4000) return;
      busy = true;
      try {
        const [j, m] = await Promise.all([A.get("/jobs/sync/"), A.get("/messages/sync/")]);
        const d = db();
        if (j.ok) {
          const prev = new Map((d.applications || []).map((a) => [a.id, a]));
          d.offres = (j.data.offers || []).map(mapOffer);
          d.applications = (j.data.applications || []).map((a) => mapApp(a, prev.get(a.id)));
        }
        if (m.ok) d.messages = m.data.messages || [];
        if (j.ok || m.ok) { SU.save(); last = Date.now(); window.dispatchEvent(new Event("su:refresh")); }
      } finally { busy = false; }
    }
    SU.Remote = { on: () => active(), pull: () => pull(true) };

    /* ── Offres et candidatures ── */
    const J = SU.Jobs, M = SU.Msg;
    const after = async (r, fallback) => { if (!r.ok) return KO(r, fallback); await pull(true); return { ok: true, ...r.data }; };
    const appById = (id) => (db().applications || []).find((a) => a.id === id);
    const offById = (id) => (db().offres || []).find((o) => o.id === id);
    const orig = { apply: J.apply, resubmit: J.resubmit, withdraw: J.withdraw, review: J.review, saveCoordNote: J.saveCoordNote, entUpdate: J.entUpdate,
      saveOffer: J.saveOffer, setOfferStatus: J.setOfferStatus, deleteOffer: J.deleteOffer, offerStats: J.offerStats, counts: J.counts,
      send: M.send, markRead: M.markRead, toTrash: M.toTrash, restore: M.restore, destroy: M.destroy };

    J.apply = async (offerId, letter, code) => !active() ? orig.apply(offerId, letter, code)
      : after(await A.send("POST", "/jobs/candidatures/", { offer: offerId, letter, code: code || "" }));
    J.resubmit = async (id, letter) => !active() ? orig.resubmit(id, letter)
      : after(await A.send("POST", `/jobs/candidatures/${srv(id)}/`, { action: "resubmit", letter }));
    J.withdraw = async (id) => !active() ? orig.withdraw(id)
      : after(await A.send("POST", `/jobs/candidatures/${srv(id)}/`, { action: "withdraw" }));
    J.review = async (id, decision, o = {}) => !active() ? orig.review(id, decision, o)
      : after(await A.send("POST", `/jobs/candidatures/${srv(id)}/`, { action: "review", decision, checklist: o.checklist || {}, note: o.note || "", motif: o.motif || "", message: o.message || "" }));
    J.saveCoordNote = (id, note, checklist) => {
      if (!active()) return orig.saveCoordNote(id, note, checklist);
      const a = appById(id); if (a) { a.coord.note = note; if (checklist) a.coord.checklist = checklist; SU.save(); }
      A.send("POST", `/jobs/candidatures/${srv(id)}/`, { action: "note", note, checklist: checklist || null });
    };
    J.entUpdate = async (id, status, o = {}) => {
      if (!active()) return orig.entUpdate(id, status, o);
      const a = appById(id), off = a && offById(a.offer_id);
      if (!a || !off) return { ok: false, err: "Candidature introuvable." };
      const body = { action: "ent", status: status || null, message: o.message || "" };
      if (o.note !== undefined) { body.note = o.note; a.ent.note = o.note; SU.save(); }
      let rdv = null;
      if ((status === "entretien" || status === "retenue") && (status !== a.ent.status || o.appointment)) {
        const kind = status === "retenue" ? "convocation" : "entretien";
        const chk = SU.Agenda.check(o.appointment, off.entreprise_id, a.student_id, a.id, kind);
        if (!chk.ok) return chk;
        rdv = SU.Agenda.book(a, off, kind, o.appointment); // agenda de cet appareil (partage serveur : phase 3d)
        body.interview = { kind, summary: SU.Agenda.summary(rdv), recap: SU.Agenda.recap(rdv), date: rdv.date, start: rdv.start, end: rdv.end, mode: rdv.mode,
          place: rdv.mode === "visio" ? rdv.lieu.lien : [rdv.lieu.adresse, rdv.lieu.salle].filter(Boolean).join(" · ") };
        SU.save();
      }
      const r = await A.send("POST", `/jobs/candidatures/${srv(id)}/`, body);
      if (!r.ok) return KO(r);
      await pull(true);
      return { ok: true, app: r.data.app };
    };
    J.saveOffer = async (data, publish = false) => {
      if (!active()) return orig.saveOffer(data, publish);
      (data.filieres || []).forEach((f) => SU.Ref.addField(f));
      if (data.pays && data.ville) SU.Ref.addCity(data.pays, data.ville);
      const r = await A.send("POST", "/jobs/offres/", { ...data, id: data.id || null, publish: !!publish });
      if (!r.ok) return KO(r);
      await pull(true);
      return { ok: true, offer: mapOffer(r.data.offer) };
    };
    J.setOfferStatus = async (id, statut) => !active() ? orig.setOfferStatus(id, statut)
      : after(await A.send("POST", `/jobs/offres/${srv(id)}/`, { statut }));
    J.deleteOffer = async (id) => {
      if (!active()) return orig.deleteOffer(id);
      const r = await A.send("DELETE", `/jobs/offres/${srv(id)}/`);
      if (!r.ok && r.status !== 204) return KO(r);
      await pull(true); return { ok: true };
    };
    J.offerStats = (id) => { const o = active() && offById(id); return o && o._stats ? o._stats : orig.offerStats(id); };

    /* ── Messagerie ── */
    M.send = async (m) => {
      if (!active()) return orig.send(m);
      const to = (m.to || []).map((e) => String(e).trim().toLowerCase()).filter(Boolean);
      if (!to.length) return { ok: false, err: "Ajoutez au moins un destinataire." };
      if (!String(m.subject || "").trim()) return { ok: false, err: "Ajoutez un objet." };
      const r = await A.send("POST", "/messages/", { to, subject: m.subject.trim(), body: m.body || "" });
      if (!r.ok) return KO(r);
      await pull(true);
      return { ok: true, msg: r.data };
    };
    const state = (id, body, local) => {
      const m = (db().messages || []).find((x) => x.id === id), me = SU.current();
      if (m && me) { local(m, me.email); SU.save(); }
      if (String(id).startsWith("sm-")) A.send("POST", `/messages/${srv(id)}/etat/`, body);
    };
    M.markRead = (id, v = true) => !active() ? orig.markRead(id, v) : state(id, { read: !!v }, (m, e) => { m.read = m.read.filter((x) => x !== e); if (v) m.read.push(e); });
    M.toTrash = (id) => !active() ? orig.toTrash(id) : state(id, { trash: true }, (m, e) => { if (!m.trash.includes(e)) m.trash.push(e); });
    M.restore = (id) => !active() ? orig.restore(id) : state(id, { trash: false }, (m, e) => { m.trash = m.trash.filter((x) => x !== e); });
    M.destroy = (id) => !active() ? orig.destroy(id) : state(id, { delete: true }, (m, e) => { m.gone.push(e); });

    /* ── Rythme de synchronisation ── */
    pull(true);
    setInterval(() => { if (document.visibilityState === "visible") pull(); }, 30000);
    document.addEventListener("visibilitychange", () => { if (document.visibilityState === "visible") pull(); });
    window.addEventListener("hashchange", () => pull());
    // Changement de compte sur le même appareil (déconnexion, autre connexion) : les données partagées
    // du compte précédent sont retirées de l'appareil, puis celles du nouveau compte sont relues.
    let who = SU.current() && SU.current().email;
    window.addEventListener("hashchange", () => {
      const now = SU.current() ? SU.current().email : null;
      if (now === who) return;
      who = now;
      const d = db(); d.offres = []; d.applications = []; d.messages = []; SU.save();
      if (now) pull(true);
    });
  });
})();
