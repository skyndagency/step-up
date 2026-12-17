/* STEP-Up · données partagées par le serveur (phase 3a : offres, candidatures, messagerie).

   En ligne (SU.LIVE), ou en local avec localStorage « stepup.remote » = "1", le serveur fait foi :
   · lecture : /api/jobs/sync/ et /api/messages/sync/ remplissent db.offres, db.applications, db.messages
     (au chargement, toutes les 30 s quand la page est visible, au retour sur l'onglet, après chaque action) ;
   · écriture : SU.Jobs.* et SU.Msg.* envoient l'action au serveur (qui contrôle les droits, prévient les
     personnes concernées par message et notification), puis relisent les données.
   Les écrans restent ceux du prototype (store.js) : ils lisent db.* comme avant.
   Actualités aussi (/api/news/sync/) : j'aime, commentaires, sondages et partages (SU.Social).
   Stages académiques aussi (phase 3b, /api/stages/sync/) : disponibilités des entreprises, demandes d'autorisation,
   codes et lettres, stages, cotations par lot, rectifications, fils établissement ↔ entreprise (SU.Stage,
   SU.Interns, SU.Threads, SU.Companies, SU.Requests).
   Phase 3c : CV en ligne (/api/cv/me/ : l'éditeur enregistre sur l'appareil puis envoie au serveur, qui fait foi ;
   un CV resté sur l'appareil est envoyé au serveur à la première connexion), CV joint aux candidatures,
   e-Valve (/api/valve/ : Public Valve et Student Valve).
   Phase 3d : agenda partagé (rendez-vous fixés par l'entreprise, vérifiés par le serveur, créneaux occupés du
   candidat) et Cohorte 1 (/api/cohorte/ : brouillon, pièces jointes, dépôt, grille du jury, étapes, décisions). */
(function () {
  const ON = () => !!(window.SU && (window.SU.LIVE || localStorage.getItem("stepup.remote") === "1"));
  if (!window.SU || !window.SU.ready) return;
  window.SU.ready().then((SU) => {
    const A = window.SUApi;
    SU.Remote = { on: () => false, pull: async () => {} };
    SU.Social = { on: () => false };
    if (!A || !ON()) return;
    const db = () => SU.db;
    const viaApi = () => { try { const s = JSON.parse(sessionStorage.getItem("stepup.session") || localStorage.getItem("stepup.session") || "null"); return !!(s && s.via === "api"); } catch { return false; } };
    const active = () => !!SU.current() && viaApi();
    const EXPIRED = "Votre session a expiré : reconnectez-vous pour continuer.";
    const KO = (r, fallback) => ({ ok: false, err: (r && r.status === 401 ? EXPIRED : null) || (r && (r.err || (r.data && r.data.detail))) || fallback || "Serveur STEP-Up injoignable : réessayez." });
    const srv = (id) => String(id || "").replace(/^s[oamn]-/, "");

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
      if (prev && prev.ent && prev.ent.appointment_id && !out.ent.appointment_id) out.ent = Object.assign({}, out.ent, { appointment_id: prev.ent.appointment_id });
      return out;
    }

    /* Stages académiques : instantané du serveur, déjà au format des écrans. L'organisation connectée
       (« srv-u<id> » côté serveur) reprend son id local pour les comparaisons des écrans (me.id). */
    let stg = null;
    function mine(data) {
      const me = SU.current(); if (!me || !data.me) return data;
      const local = (me.teamOwner && me.teamOwner.id) || me.id;
      return JSON.parse(JSON.stringify(data).split(`"${data.me}"`).join(JSON.stringify(local)));
    }
    let valve = null, agenda = null, cohorte = null, cohDirty = false, meSrv = null;
    /* CV : copie de travail sur l'appareil (db.cvs[me.id]) pour que l'éditeur reste instantané ; le serveur fait foi. */
    const isStudent = () => { const me = SU.current(); return !!me && me.role === "etudiant" && !me.teamOwner; };
    let cvDirty = false, cvTimer = 0, cvPushing = null;
    const photoMap = {}; // photo locale « photo:<id> » → adresse du serveur (envoi unique)
    async function upPhoto(dataUrl) {
      const blob = await (await fetch(dataUrl)).blob(), f = new FormData(); f.append("photo", blob, "photo.jpg");
      const r = await A.upload("/cv/me/photo/", f); return r.ok ? r.data.url : null;
    }
    async function localPhotos(cv) { // CV resté sur l'appareil : ses photos partent d'abord au serveur
      for (const x of [cv, ...(cv.versions || [])]) {
        const u = x.passport_photo_url; if (!u || !String(u).startsWith("photo:")) continue;
        if (!photoMap[u]) { const data = SU.CV.photoSrc(u); photoMap[u] = data ? await upPhoto(data) : null; }
        x.passport_photo_url = photoMap[u];
      }
    }
    function putCV(cv) { const me = SU.current(); if (!me) return; db().cvs = db().cvs || {}; db().cvs[me.id] = Object.assign({}, cv, { user_id: me.id }); SU.save(); }
    async function pushCV(manual) {
      const me = SU.current(); if (!active() || !isStudent() || !db().cvs || !db().cvs[me.id]) return;
      if (cvPushing) await cvPushing;
      cvPushing = (async () => {
        cvDirty = false;
        const cv = JSON.parse(JSON.stringify(db().cvs[me.id]));
        await localPhotos(cv);
        const r = await A.send("PUT", "/cv/me/", { cv, manual: !!manual });
        if (!r.ok) { cvDirty = true; return; }
        if (!cvDirty) putCV(r.data.cv);
      })();
      try { await cvPushing; } finally { cvPushing = null; }
    }
    async function pullCV() {
      if (!isStudent() || cvDirty || cvPushing) return;
      const r = await A.get("/cv/me/"); if (!r.ok) return;
      const me = SU.current(), srvCv = r.data.cv, loc = (db().cvs || {})[me.id];
      // CV resté sur l'appareil (avant la phase 3c), plus récent que celui du serveur : il part au serveur.
      if (loc && loc.updated_at && !loc.srv && (!srvCv.updated_at || loc.updated_at > srvCv.updated_at)) { await pushCV(true); return; }
      putCV(srvCv);
    }
    let newsCan = false;
    function mapNews(n) { const me = SU.current(); return Object.assign({}, n, { viewers: n.viewed && me ? [me.id] : [] }); }
    let busy = false, last = 0;
    async function pull(force) {
      if (!active() || (busy && !force)) return;
      if (!force && Date.now() - last < 4000) return;
      busy = true;
      try {
        const [j, m, nw, st, vl, co] = await Promise.all([A.get("/jobs/sync/"), A.get("/messages/sync/"), A.get("/news/sync/"), A.get("/stages/sync/"), A.get("/valve/sync/"), A.get("/cohorte/sync/" + (localStorage.getItem("stepup.cohorte.sel") ? "?cohorte=" + encodeURIComponent(localStorage.getItem("stepup.cohorte.sel")) : ""))]);
        const d = db();
        if (st.ok) { stg = mine(st.data); meSrv = st.data.me; }
        if (j.ok) agenda = mine({ me: meSrv, appointments: j.data.appointments || [], busy: j.data.busy || [] });
        if (co.ok && !cohDirty) { cohorte = mine(Object.assign({ me: meSrv }, co.data)); adoptLocalDraft(); cohortLabels(); }
        if (vl.ok) valve = vl.data;
        await pullCV();
        if (nw.ok) { newsCan = !!nw.data.can_publish; d.news = (nw.data.news || []).map(mapNews); }
        if (j.ok) {
          const prev = new Map((d.applications || []).map((a) => [a.id, a]));
          d.offres = (j.data.offers || []).map(mapOffer);
          d.applications = (j.data.applications || []).map((a) => mapApp(a, prev.get(a.id)));
        }
        if (m.ok) d.messages = m.data.messages || [];
        if (j.ok || m.ok || nw.ok || st.ok || vl.ok || co.ok) { SU.save(); last = Date.now(); window.dispatchEvent(new Event("su:refresh")); }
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
        body.appointment = o.appointment; // le serveur revérifie le créneau (agendas de l'entreprise et du candidat) et l'enregistre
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

    /* ── Actualités (publication : Coordination), j'aime, commentaires, sondages ── */
    const N = SU.News;
    const newsOrig = { canPublish: N.canPublish, get: N.get, save: N.save, toggleFeatured: N.toggleFeatured, remove: N.remove, cover: N.cover };
    const newsById = (id) => (db().news || []).find((x) => x.id === id);
    const putNews = (n) => { const d = db(); const m = mapNews(n); d.news = (d.news || []).map((x) => (x.id === m.id ? m : x)); if (!d.news.some((x) => x.id === m.id)) d.news.unshift(m); SU.save(); window.dispatchEvent(new Event("su:refresh")); return m; };
    N.canPublish = () => (active() ? newsCan : newsOrig.canPublish());
    N.get = (id, o = {}) => {
      if (active() && o.count && String(id).startsWith("sn-")) A.send("POST", `/news/${srv(id)}/`, { action: "view" }).then((r) => r.ok && putNews(r.data.news));
      return newsOrig.get(id, active() ? {} : o);
    };
    N.save = async (d, coverFile) => {
      if (!active()) return newsOrig.save(d, coverFile);
      const f = new FormData();
      const map = { id: d.id || "", title: d.title, category: d.category || "", excerpt: d.excerpt || "", body: d.body || "", is_featured: d.is_featured ? "1" : "", status: d.status,
        event_date: d.event_date || "", event_lieu: d.event_lieu || "", remove_cover: d.remove_cover ? "1" : "", poll_multiple: d.poll_multiple ? "1" : "",
        poll_closes_at: d.poll_closes_at || "", options: JSON.stringify(d.options || []) };
      Object.entries(map).forEach(([k, v]) => f.append(k, v == null ? "" : v));
      if (coverFile) f.append("cover", coverFile);
      const r = await A.upload("/news/", f);
      if (!r.ok) return KO(r, (r.data && r.data.detail) || undefined);
      return { ok: true, news: putNews(r.data.news) };
    };
    N.toggleFeatured = async (id) => {
      if (!active()) return newsOrig.toggleFeatured(id);
      const r = await A.send("POST", `/news/${srv(id)}/`, { action: "feature" });
      if (!r.ok) return KO(r);
      return { ok: true, is_featured: putNews(r.data.news).is_featured };
    };
    N.remove = async (id) => {
      if (!active()) return newsOrig.remove(id);
      const r = await A.send("DELETE", `/news/${srv(id)}/`);
      if (!r.ok && r.status !== 204) return KO(r);
      const d = db(); d.news = (d.news || []).filter((x) => x.id !== id); SU.save(); return { ok: true };
    };
    N.cover = (fid) => {
      const m = /^srv:(\d+)/.exec(String(fid || ""));
      return m ? A.blob(`/news/${m[1]}/cover/`).then((r) => (r.ok ? r.blob : null)) : newsOrig.cover(fid);
    };
    SU.Social = {
      on: () => active(),
      async like(id) {
        const n = newsById(id); if (!n || !n.social) return;
        const was = n.social.liked; n.social = { ...n.social, liked: !was, likes: n.social.likes + (was ? -1 : 1) }; SU.save(); window.dispatchEvent(new Event("su:refresh"));
        const r = await A.send("POST", `/news/${srv(id)}/`, { action: was ? "unlike" : "like" });
        if (r.ok) putNews(r.data.news);
      },
      async vote(id, options) {
        const r = await A.send("POST", `/news/${srv(id)}/`, { action: "vote", options });
        if (!r.ok) return KO(r);
        putNews(r.data.news); return { ok: true };
      },
      comments: async (id) => { const r = await A.get(`/news/${srv(id)}/comments/`); return r.ok ? r.data.comments : null; },
      async comment(id, body) {
        const r = await A.send("POST", `/news/${srv(id)}/comments/`, { body });
        if (!r.ok) return KO(r);
        const n = newsById(id); if (n && n.social) { n.social = { ...n.social, comments: n.social.comments + 1 }; SU.save(); }
        return { ok: true, comment: r.data };
      },
      async uncomment(id, cid) {
        const r = await A.send("DELETE", `/news/${srv(id)}/comments/${cid}/`);
        if (!r.ok && r.status !== 204) return KO(r);
        const n = newsById(id); if (n && n.social) { n.social = { ...n.social, comments: Math.max(0, n.social.comments - 1) }; SU.save(); }
        return { ok: true };
      },
    };

    /* ── Stages académiques (serveur) ── */
    const S = SU.Stage, I = SU.Interns, T = SU.Threads, C = SU.Companies, R = SU.Requests;
    const L = (k) => (stg && stg[k]) || [];
    const on = () => active() && !!stg;
    const go = async (action, body) => { const r = await A.send("POST", `/stages/${action}/`, body); if (!r.ok) return KO(r); await pull(true); return { ok: true, ...r.data }; };
    const keep = {}; ["verify", "students", "list", "mine", "forCompany", "letterFor", "generate", "revoke", "companyDecline", "companyValidate"].forEach((k) => (keep["S" + k] = S[k]));
    ["mine", "received", "ongoing", "batches", "rectifications", "counts", "saveCotation", "sendBatch", "requestRectification", "validate", "decideRectification"].forEach((k) => (keep["I" + k] = I[k]));
    ["list", "send", "markRead", "unread"].forEach((k) => (keep["T" + k] = T[k]));
    ["availability", "setAvailability", "available"].forEach((k) => (keep["C" + k] = C[k]));
    ["context", "create", "mine", "forUniversity", "approve", "reject", "pendingCount"].forEach((k) => (keep["R" + k] = R[k]));
    const sigle = () => { const me = SU.current(), u = me && SU.Ref.university(me.university_id); return (u && (u.sigle || u.name)) || ""; };
    const allCodes = () => { const out = new Map(); L("codes").concat(L("requests").map((r) => r.code).filter(Boolean), L("students").flatMap((s) => s.codes || [])).forEach((c) => out.set(c.id, c)); return [...out.values()]; };
    S.verify = (raw, entrepriseId) => {
      if (!on()) return keep.Sverify(raw, entrepriseId);
      const s = String(raw || "").toUpperCase().trim(), base = keep.Sverify(raw, entrepriseId);
      if (["empty", "format", "typo"].includes(base.state)) return base; // forme et caractère de contrôle : vérifiés localement
      const c = L("codes").find((x) => x.code === s);
      if (!c) return { state: "unknown", msg: "Code inconnu : il n’a pas été délivré à votre compte par un établissement partenaire." };
      if (c.status === "validated_and_locked") return { state: "locked", msg: "Code définitivement verrouillé : une entreprise a déjà validé votre admission en stage." };
      if (c.status === "revoked") return { state: "revoked", msg: "Ce code a été révoqué par votre établissement." };
      if (c.status === "expired") return { state: "expired", msg: "Ce code a expiré." };
      if (entrepriseId && c.allowed_company_ids.length && !c.allowed_company_ids.includes(entrepriseId)) return { state: "not_allowed", msg: `Ce code n’est valable qu’auprès de ${c.companies.map((x) => x.name).join(" et ")}.` };
      if (c.current_uses >= c.max_uses) return { state: "quota", msg: `Quota atteint : ce code a déjà été utilisé auprès de ${c.max_uses} entreprises.` };
      const left = c.max_uses - c.current_uses;
      return { state: "ok", id: c.id, remaining: left, msg: `Code valide · ${left} utilisation${left > 1 ? "s" : ""} restante${left > 1 ? "s" : ""} sur ${c.max_uses}` };
    };
    S.students = () => (on() ? L("students") : keep.Sstudents());
    S.list = () => (on() ? L("codes") : keep.Slist());
    S.mine = () => (on() ? L("codes") : keep.Smine());
    S.forCompany = () => (on() ? L("codes") : keep.SforCompany());
    S.letterFor = (id) => (on() ? allCodes().find((c) => c.id === id) || null : keep.SletterFor(id));
    S.generate = async (studentId, d) => (!on() ? keep.Sgenerate(studentId, d) : go("generer", { ...d, student: studentId, sigle: sigle() }));
    S.revoke = async (id, motif) => (!on() ? keep.Srevoke(id, motif) : go("revoquer", { id, motif }));
    S.companyDecline = async (id, motif) => (!on() ? keep.ScompanyDecline(id, motif) : go("decliner", { id, motif }));
    S.companyValidate = async (id, d) => (!on() ? keep.ScompanyValidate(id, d) : go("accueillir", { id, ...d }));
    I.mine = () => (on() ? L("internships") : keep.Imine());
    I.received = () => (on() ? L("received") : keep.Ireceived());
    I.ongoing = () => (on() ? L("ongoing") : keep.Iongoing());
    I.batches = () => (on() ? L("batches") : keep.Ibatches());
    I.rectifications = () => (on() ? L("rectifications") : keep.Irectifications());
    I.counts = () => (on() ? stg.counts || 0 : keep.Icounts());
    I.saveCotation = async (id, d) => (!on() ? keep.IsaveCotation(id, d) : go("cotation", { id, ...d }));
    I.sendBatch = async (ids) => (!on() ? keep.IsendBatch(ids) : go("lot", { ids }));
    I.requestRectification = async (id, d) => (!on() ? keep.IrequestRectification(id, d) : go("rectification", { id, ...d }));
    I.validate = async (ids, note = "") => (!on() ? keep.Ivalidate(ids, note) : go("valider", { ids, note }));
    I.decideRectification = async (id, approve, note, hours = 48) => (!on() ? keep.IdecideRectification(id, approve, note, hours) : go("rectification-decider", { id, approve, note: note || "", hours }));
    T.list = () => (on() ? L("threads") : keep.Tlist());
    T.unread = () => (on() ? L("threads").reduce((a, t) => a + t.unread, 0) : keep.Tunread());
    T.send = async (id, body) => (!on() ? keep.Tsend(id, body) : go("fil-envoyer", { id, body }));
    T.markRead = async (id) => {
      if (!on()) return keep.TmarkRead(id);
      const t = L("threads").find((x) => x.id === id); if (t) t.unread = 0;
      await A.send("POST", "/stages/fil-lu/", { id });
    };
    C.availability = (u) => (on() && !u ? Object.assign({ open: false, capacity: null, fields: [] }, stg.availability || {}) : keep.Cavailability(u));
    C.setAvailability = async (patch) => (!on() ? keep.CsetAvailability(patch) : go("disponibilite", patch));
    C.available = (q = "") => { if (!on()) return keep.Cavailable(q); const k = String(q || "").toLowerCase(); return L("available").filter((c) => !k || `${c.name} ${c.ville}`.toLowerCase().includes(k)); };
    R.context = () => (on() ? stg.context || null : keep.Rcontext());
    R.mine = () => (on() ? L("requests") : keep.Rmine());
    R.forUniversity = () => (on() ? L("requests") : keep.RforUniversity());
    R.pendingCount = () => (on() ? stg.pending_requests || 0 : keep.RpendingCount());
    R.create = async (d) => (!on() ? keep.Rcreate(d) : go("demande", d));
    R.approve = async (id, letter) => (!on() ? keep.Rapprove(id, letter) : go("demande-valider", { id, letter, sigle: sigle() }));
    R.reject = async (id, reason) => (!on() ? keep.Rreject(id, reason) : go("demande-refuser", { id, reason }));

    /* ── CV en ligne ── */
    const CVx = SU.CV, cvKeep = { save: CVx.save, putPhoto: CVx.putPhoto, setVisibility: CVx.setVisibility, setSlug: CVx.setSlug };
    CVx.save = (cv, o = {}) => {
      const r = cvKeep.save(cv, o);
      if (r.ok && active() && isStudent()) { cvDirty = true; clearTimeout(cvTimer); if (o.manual) pushCV(true); else cvTimer = setTimeout(() => pushCV(false), 1200); }
      return r;
    };
    CVx.putPhoto = async (dataUrl) => {
      if (!active() || !isStudent()) return cvKeep.putPhoto(dataUrl);
      const url = await upPhoto(dataUrl);
      return url ? { ok: true, url } : { ok: false, err: "Photo refusée par le serveur : image JPEG, PNG ou WebP de 6 Mo au plus." };
    };
    CVx.setVisibility = async (pub) => {
      if (!active() || !isStudent()) return cvKeep.setVisibility(pub);
      await pushCV(false);
      const r = await A.send("POST", "/cv/me/visibilite/", { is_public: !!pub }); if (!r.ok) return KO(r);
      putCV(r.data.cv); return { ok: true, cv: CVx.mine() };
    };
    CVx.setSlug = async (slug) => {
      if (!active() || !isStudent()) return cvKeep.setSlug(slug);
      const r = await A.send("POST", "/cv/me/adresse/", { slug }); if (!r.ok) return KO(r);
      putCV(r.data.cv); return { ok: true, cv: CVx.mine() };
    };
    CVx.adopt = (cv) => { clearTimeout(cvTimer); cvDirty = false; putCV(cv); }; // version renvoyée par le serveur (formation ajoutée au CV)
    const cvForKeep = J.cvFor;
    J.cvFor = (id) => { if (!active()) return cvForKeep(id); const a = appById(id); return (a && a.cv) || null; };

    /* ── e-Valve ── */
    const VA = SU.Valve, vKeep = { canPublish: VA.canPublish, list: VA.list, publish: VA.publish, remove: VA.remove, togglePin: VA.togglePin, file: VA.file, unseen: VA.unseen };
    const vOn = () => active() && !!valve;
    const vId = (id) => String(id || "").replace(/^sv-/, "");
    const fold = (x) => String(x || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    const notices = () => (valve && valve.notices) || [];
    VA.canPublish = (cat) => (vOn() ? !!(valve.can_publish || {})[cat] : vKeep.canPublish(cat));
    VA.list = (cat, q = "") => {
      if (!vOn()) return vKeep.list(cat, q);
      const k = fold(q);
      return notices().filter((n) => n.category === cat && (!k || fold(`${n.title} ${n.description} ${n.file.name}`).includes(k)))
        .sort((a, b) => (!!b.pinned - !!a.pinned) || String(b.published_at).localeCompare(String(a.published_at)));
    };
    VA.unseen = () => (vOn() ? notices().filter((n) => !n.seen).length : vKeep.unseen());
    VA.publish = async (d, file) => {
      if (!vOn()) return vKeep.publish(d, file);
      const chk = await VA.check(file); if (!chk.ok) return chk;
      const f = new FormData(); f.append("category", d.category); f.append("title", d.title || ""); f.append("description", d.description || ""); f.append("pinned", d.pinned ? "1" : ""); f.append("file", file, file.name);
      const r = await A.upload("/valve/", f); if (!r.ok) return KO(r);
      await pull(true); return { ok: true, notice: r.data.notice };
    };
    VA.remove = async (id) => {
      if (!vOn()) return vKeep.remove(id);
      const r = await A.send("DELETE", `/valve/${vId(id)}/`); if (!r.ok && r.status !== 204) return KO(r);
      valve.notices = notices().filter((n) => n.id !== id); window.dispatchEvent(new Event("su:refresh")); return { ok: true };
    };
    VA.togglePin = (id) => {
      if (!vOn()) return vKeep.togglePin(id);
      const n = notices().find((x) => x.id === id); if (!n || !n.can_manage) return { ok: false };
      n.pinned = !n.pinned; A.send("POST", `/valve/${vId(id)}/`, {}).then(() => pull(true));
      return { ok: true, pinned: n.pinned };
    };
    VA.file = async (id, o = {}) => {
      if (!vOn()) return vKeep.file(id, o);
      const n = notices().find((x) => x.id === id); if (!n) return { ok: false, err: "Avis introuvable." };
      const r = await A.blob(`/valve/${vId(id)}/fichier/${o.download ? "?download=1" : o.thumb ? "?thumb=1" : ""}`);
      if (!r.ok) return { ok: false, err: r.err || "Accès refusé." };
      if (!o.thumb) { n.seen = true; n.is_new = false; if (o.download && n.can_manage) n.downloads = (n.downloads || 0) + 1; }
      return { ok: true, blob: r.blob, name: n.file.name, mime: n.file.mime, kind: n.file.kind };
    };

    /* ── Agenda partagé ── */
    const AG = SU.Agenda, agKeep = { mine: AG.mine, busy: AG.busy, cancel: AG.cancel };
    const agOn = () => active() && !!agenda;
    AG.mine = () => (agOn() ? agenda.appointments.slice().sort((x, y) => (x.date + x.start).localeCompare(y.date + y.start)) : agKeep.mine());
    AG.busy = (date, entId, stuId, ignoreAppId, ignoreKind) => {
      if (!agOn()) return agKeep.busy(date, entId, stuId, ignoreAppId, ignoreKind);
      return agenda.busy.filter((b) => b.date === date && (b.entreprise_id === entId || b.student_id === stuId) && !(b.application_id === ignoreAppId && b.kind === ignoreKind))
        .map((b) => ({ start: b.start, end: b.end, who: b.entreprise_id === entId ? "entreprise" : "candidat", label: b.kind === "convocation" ? "Convocation" : "Entretien", mine: b.entreprise_id === entId }));
    };
    AG.cancel = async (id, motif) => {
      if (!agOn()) return agKeep.cancel(id, motif);
      const r = await A.send("POST", `/jobs/rendez-vous/${String(id).replace(/^sr-/, "")}/annuler/`, { motif }); if (!r.ok) return KO(r);
      await pull(true); return { ok: true };
    };

    /* ── Cohorte 1 ── */
    const CO = SU.Cohorte, coKeep = { mine: CO.mine, saveDraft: CO.saveDraft, submit: CO.submit, list: CO.list, get: CO.get, saveEval: CO.saveEval, setChecks: CO.setChecks, advance: CO.advance, counts: CO.counts };
    const coOn = () => active() && !!cohorte;
    const coId = (id) => String(id || "").replace(/^sd-/, "");
    const withUni = (d) => d && Object.assign({}, d, { university: SU.Ref.university(d.form.B.university_id) || (d.university_name ? { name: d.university_name } : null) });
    let draftTimer = 0, draftPush = null, adopted = false;
    function adoptLocalDraft() { // brouillon commencé sur l'appareil avant la phase 3d : repris une fois sur le serveur (sans les fichiers, à rejoindre)
      const me = SU.current(), m = cohorte && cohorte.mine; if (adopted || !me || !m || m.status !== "brouillon") return;
      adopted = true;
      const loc = ((db().cohorte || {}).dossiers || []).find((x) => x.user_id === me.id && x.status === "brouillon");
      const blank = (f) => !f || (!f.A.sexe && !f.A.naissance_date && !String(f.F.motivation || "").trim() && !f.C.volet1);
      if (!loc || blank(loc.form) || !blank(m.form)) return;
      m.form = JSON.parse(JSON.stringify(loc.form)); m.pieces = loc.pieces && loc.pieces.cv && loc.pieces.cv.online ? { cv: loc.pieces.cv } : {};
      cohDirty = true; pushDraft();
    }
    async function pushDraft() {
      clearTimeout(draftTimer); draftTimer = 0;
      const d = cohorte && cohorte.mine; if (!d) return;
      draftPush = A.send("POST", "/cohorte/brouillon/", { form: d.form, pieces: d.pieces });
      const r = await draftPush; draftPush = null; cohDirty = !!draftTimer;
      if (!r.ok) console.warn("Brouillon Cohorte non enregistré :", r.err);
      return r;
    }
    CO.mine = () => (coOn() ? (cohorte.mine ? withUni(cohorte.mine) : null) : coKeep.mine()); // null : candidatures fermées, pas encore de dossier
    /* Plusieurs cohortes : libellés, seuils et calendrier de la cohorte affichée (étudiant : la sienne ; Coordination : celle choisie). */
    const coBase = { name: CO.name, annee: CO.annee, seuil: CO.seuil, seuil_etranger: CO.seuil_etranger, STATUS: Object.assign({}, CO.STATUS) };
    function cohortLabels() {
      const c = cohorte && ((cohorte.mine && cohorte.mine.cohort) || (cohorte.cohorts || []).find((x) => x.number === cohorte.selected) || cohorte.open);
      Object.assign(CO, c ? { name: c.name, annee: c.year, seuil: c.seuil, seuil_etranger: c.seuil_etranger, cohort: c } : coBase);
      CO.STATUS = Object.assign({}, coBase.STATUS, { admis: `Admis en ${CO.name}` });
    }
    CO.open = () => (coOn() ? cohorte.open : null);
    CO.cohorts = () => (coOn() ? cohorte.cohorts || [] : []);
    CO.selected = () => (coOn() ? cohorte.selected : null);
    CO.select = async (n) => { localStorage.setItem("stepup.cohorte.sel", String(n)); cohorte.list = []; await pull(true); };
    CO.createNext = async () => { const r = await A.send("POST", "/cohorte/cohortes/", {}); if (!r.ok) return KO(r); await pull(true); return { ok: true, cohort: r.data.cohort }; };
    CO.updateCohort = async (id, patch) => { const r = await A.send("PATCH", `/cohorte/cohortes/${id}/`, patch); if (!r.ok) return KO(r); await pull(true); return { ok: true, cohort: r.data.cohort }; };
    CO.saveDraft = (form, pieces) => {
      if (!coOn() || !cohorte.mine) return coKeep.saveDraft(form, pieces);
      if (cohorte.mine.status !== "brouillon") return { ok: false, err: "Le dossier déposé ne peut plus être modifié." };
      cohorte.mine.form = JSON.parse(JSON.stringify(form)); cohorte.mine.pieces = JSON.parse(JSON.stringify(pieces || {}));
      cohDirty = true; clearTimeout(draftTimer); draftTimer = setTimeout(pushDraft, 800);
      return { ok: true, updated_at: new Date().toISOString() };
    };
    CO.putPiece = async (kind, file) => {
      if (!cohorte && active()) await pull(true); // dossier pas encore chargé : on le charge d'abord
      if (!coOn()) return { ok: false, err: active() ? "Votre dossier n’a pas pu être chargé : vérifiez votre connexion, puis réessayez." : EXPIRED };
      const f = new FormData(); f.append("kind", kind); f.append("file", file, file.name);
      const r = await A.upload("/cohorte/piece/", f); return r.ok ? { ok: true, piece: r.data.piece } : KO(r);
    };
    CO.pieceFile = async (srvId) => {
      const w = window.open("", "_blank"); const r = await A.blob(`/cohorte/piece/${srvId}/`);
      if (!r.ok) { if (w) w.close(); return; } const url = URL.createObjectURL(r.blob); if (w) w.location.href = url; setTimeout(() => URL.revokeObjectURL(url), 60000);
    };
    CO.submit = async () => {
      if (!coOn()) return coKeep.submit();
      if (draftTimer || draftPush) await (draftPush || pushDraft());
      const d = cohorte.mine, uni = d && SU.Ref.university(d.form.B.university_id);
      const r = await A.send("POST", "/cohorte/deposer/", { university_name: uni ? uni.name : "" });
      if (!r.ok) return { ok: false, err: (r.data && r.data.detail) || r.err || "Serveur STEP-Up injoignable : réessayez.", issues: r.data && r.data.issues };
      cohDirty = false; await pull(true); return { ok: true };
    };
    CO.list = () => (coOn() ? (cohorte.list || []).map(withUni) : coKeep.list());
    CO.get = (id) => { if (!coOn()) return coKeep.get(id); const m = cohorte.mine; return withUni((cohorte.list || []).find((x) => x.id === id) || (m && m.id === id ? m : null)) || null; };
    CO.counts = () => (coOn() ? cohorte.counts || 0 : coKeep.counts());
    const coAct = async (id, body) => { const r = await A.send("POST", `/cohorte/${coId(id)}/`, body); if (!r.ok) return KO(r); await pull(true); return { ok: true, ...r.data }; };
    CO.saveEval = async (id, scores, comment) => (!coOn() ? coKeep.saveEval(id, scores, comment) : coAct(id, { action: "eval", scores, comment }));
    CO.setChecks = (id, kind, values) => {
      if (!coOn()) return coKeep.setChecks(id, kind, values);
      const d = (cohorte.list || []).find((x) => x.id === id); if (d) d[kind] = Object.assign({}, d[kind], values);
      A.send("POST", `/cohorte/${coId(id)}/`, { action: "checks", kind, values });
    };
    CO.advance = async (id, to, o = {}) => (!coOn() ? coKeep.advance(id, to, o) : coAct(id, { action: "advance", to, motif: o.motif || "" }));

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
      const d = db(); d.offres = []; d.applications = []; d.messages = []; d.news = []; stg = null; valve = null; cvDirty = false; agenda = null; cohorte = null; cohDirty = false; meSrv = null; adopted = false;
      if (d.cvs) Object.keys(d.cvs).forEach((k) => { if (d.cvs[k] && d.cvs[k].srv) delete d.cvs[k]; }); // CV venus du serveur : retirés de l'appareil
      SU.save();
      if (now) pull(true);
    });
  });
})();
