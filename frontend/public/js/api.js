/* ─────────────────────────────────────────────────────────────
   STEP-Up · client de l'API Django REST (JWT)
   · Jeton d'accès : en mémoire uniquement (jamais dans localStorage).
   · Jeton de rafraîchissement : cookie HttpOnly posé par l'API (illisible ici).
   · Si l'API répond, la connexion et l'inscription passent par elle (mots de passe
     vérifiés côté serveur, verrouillage, JWT). Si elle est injoignable, le prototype
     garde son mode local (navigateur) pour la démonstration.
   Adresse : <meta name="stepup-api" content="http://localhost:8000/api"> ou window.STEPUP_API.
   ───────────────────────────────────────────────────────────── */
(function () {
  const meta = document.querySelector('meta[name="stepup-api"]');
  const BASE = (window.STEPUP_API || (meta && meta.content) || "http://localhost:8000/api").replace(/\/$/, "");
  const PROBE_KEY = "stepup.api.probe";
  let access = null;     // JWT d'accès, mémoire uniquement
  let refreshing = null; // renouvellement de session en cours (promesse partagée)
  let probing = null;

  async function call(path, { method = "GET", body, auth = false, timeout = 8000 } = {}) {
    const ctl = new AbortController(), timer = setTimeout(() => ctl.abort(), timeout);
    const headers = { Accept: "application/json" };
    if (body !== undefined) headers["Content-Type"] = "application/json";
    if (auth && access) headers.Authorization = "Bearer " + access;
    try {
      const r = await fetch(BASE + path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body),
        credentials: "include", signal: ctl.signal, cache: "no-store" });
      const data = r.status === 204 ? {} : await r.json().catch(() => ({}));
      return { ok: r.ok, status: r.status, data };
    } catch (e) {
      return { ok: false, status: 0, data: {}, network: true };
    } finally { clearTimeout(timer); }
  }
  // Première erreur lisible d'une réponse DRF ({"detail": …} ou {"champ": ["…"]})
  function firstError(data) {
    if (!data) return "Erreur inconnue.";
    if (typeof data.detail === "string") return data.detail;
    for (const v of Object.values(data)) {
      const msg = Array.isArray(v) ? v[0] : typeof v === "string" ? v : null;
      if (msg) return msg;
    }
    return "Requête refusée.";
  }

  const Api = {
    base: BASE,
    get connected() { return !!access; },
    /** L'API est-elle joignable ? (résultat mis en cache 30 s pour l'onglet) */
    async available() {
      try {
        const c = JSON.parse(sessionStorage.getItem(PROBE_KEY) || "null");
        if (c && Date.now() - c.at < 30000) return c.on;
      } catch (_) {}
      if (!probing) probing = call("/offers/", { timeout: 1500 }).then((r) => {
        const on = !r.network && r.status > 0 && r.status < 500;
        try { sessionStorage.setItem(PROBE_KEY, JSON.stringify({ on, at: Date.now() })); } catch (_) {}
        probing = null; return on;
      });
      return probing;
    },
    async login(email, password, remember = false) {
      const r = await call("/auth/login/", { method: "POST", body: { email, password, remember: !!remember } });
      if (r.ok) access = r.data.access;
      return r.ok ? { ok: true, user: r.data.user } : { ok: false, status: r.status, network: r.network, err: firstError(r.data) };
    },
    async register(payload) {
      const r = await call("/auth/register/", { method: "POST", body: payload });
      if (r.ok && r.data.access) access = r.data.access;
      if (r.ok) return { ok: true, pending: !!r.data.pending, user: r.data.user };
      const field = Object.keys(r.data || {})[0];
      return { ok: false, status: r.status, network: r.network, err: firstError(r.data), field };
    },
    // Un seul renouvellement à la fois : le serveur fait tourner le jeton de session (l'ancien est mis en liste noire).
    // Des renouvellements simultanés présenteraient l'ancien jeton, seraient refusés et effaceraient la session.
    refresh() {
      if (!refreshing) refreshing = call("/auth/refresh/", { method: "POST" }).then((r) => { access = r.ok ? r.data.access : null; return r.ok; }).finally(() => { refreshing = null; });
      return refreshing;
    },
    async logout() { access = null; await call("/auth/logout/", { method: "POST" }); },
    /** Requête authentifiée ; renouvelle une fois le jeton d'accès s'il a expiré. */
    async get(path) {
      if (!access) await Api.refresh();
      if (!access) return { ok: false, status: 401, data: {} };
      let r = await call(path, { auth: true });
      if (r.status === 401 && (await Api.refresh())) r = await call(path, { auth: true });
      return r;
    },
    dashboard(days = 30) { return Api.get(`/dashboard/?days=${encodeURIComponent(days)}`); },
    /** Requête authentifiée d'écriture (POST / PATCH / DELETE), même renouvellement du jeton. */
    async send(method, path, body) {
      if (!access) await Api.refresh();
      if (!access) return { ok: false, status: 401, data: {}, err: "Session API expirée." };
      let r = await call(path, { method, body, auth: true });
      if (r.status === 401 && (await Api.refresh())) r = await call(path, { method, body, auth: true });
      if (!r.ok) r.err = firstError(r.data);
      return r;
    },
    /** Envoi multipart (fichiers) authentifié, même renouvellement du jeton. */
    async upload(path, form) {
      const go = () => fetch(BASE + path, { method: "POST", body: form, credentials: "include", headers: access ? { Authorization: "Bearer " + access } : {} })
        .then(async (r) => ({ ok: r.ok, status: r.status, data: await r.json().catch(() => ({})) })).catch(() => ({ ok: false, status: 0, data: {}, network: true }));
      if (!access) await Api.refresh();
      let r = await go(); if (r.status === 401 && (await Api.refresh())) r = await go();
      if (!r.ok) r.err = r.network ? "Serveur injoignable." : firstError(r.data);
      return r;
    },
    /** Fichier protégé (ex. communiqué d'auditoire) : récupéré avec le jeton, jamais par une URL publique. */
    async blob(path) {
      const go = () => fetch(BASE + path, { credentials: "include", cache: "no-store", headers: access ? { Authorization: "Bearer " + access } : {} });
      if (!access) await Api.refresh();
      let r = await go().catch(() => null); if (r && r.status === 401 && (await Api.refresh())) r = await go().catch(() => null);
      if (!r || !r.ok) return { ok: false, err: r ? firstError(await r.json().catch(() => ({}))) : "Serveur injoignable." };
      return { ok: true, blob: await r.blob() };
    },
    security(hours = 24) { return Api.get(`/auth/admin/security/?hours=${encodeURIComponent(hours)}`); },
    /** Campagne d'inscription ouverte par un QR code : nom et état, sans compte. */
    async campaign(code) {
      const r = await call(`/campagnes/c/${encodeURIComponent(code)}/`);
      return r.ok ? { ok: true, data: r.data } : { ok: false, status: r.status, network: r.network, err: r.network ? "Serveur STEP-Up injoignable." : firstError(r.data) };
    },
    /** Campagne, sans session : « déjà membre ? » (match) et « oui, c'est moi » (claim, mot de passe du compte). */
    async campaignPost(code, action, body) {
      const r = await call(`/campagnes/c/${encodeURIComponent(code)}/${action}/`, { method: "POST", body });
      return r.ok ? { ok: true, data: r.data } : { ok: false, status: r.status, err: r.network ? "Serveur STEP-Up injoignable." : firstError(r.data) };
    },
    /** Mot de passe oublié, sans session : demande du lien ("forgot"), puis contrôle du lien ou nouveau mot de passe ("reset"). */
    async password(action, body) {
      const r = await call(`/auth/password/${action}/`, { method: "POST", body });
      return r.ok ? { ok: true, data: r.data } : { ok: false, status: r.status, network: r.network, lien: r.status === 400 && !!r.data.detail, err: r.network ? "Serveur STEP-Up injoignable." : r.status === 429 ? "Trop de demandes. Patientez une minute, puis réessayez." : firstError(r.data) };
    },
    /** Invitation dans une équipe, sans session : lecture du lien, puis création de l'accès (body : password, password_confirm). */
    async invitation(token, body) {
      const r = await call(`/auth/invitation/${encodeURIComponent(token)}/`, body ? { method: "POST", body } : {});
      return r.ok ? { ok: true, data: r.data } : { ok: false, err: r.network ? "Serveur STEP-Up injoignable." : firstError(r.data) };
    },
    /** Configuration publique (ex. Client ID Google). */
    async config() { const r = await call("/auth/config/", { timeout: 2000 }); return r.ok ? r.data : null; },
    /** Connexion ou inscription avec Google : le jeton signé par Google est vérifié par le serveur. */
    async google(credential, role) {
      const r = await call("/auth/google/", { method: "POST", body: { credential, role } });
      if (r.ok && r.data.access) access = r.data.access;
      return r.ok ? { ok: true, user: r.data.user, pending: !!r.data.pending } : { ok: false, err: firstError(r.data) };
    },
  };
  window.SUApi = Api;

  /* ── Pont avec la couche locale (js/store.js) ── */
  const SKEY = "stepup.session";
  function mirrorLocalUser(SU, apiUser) {
    let u = SU.byEmail(apiUser.email);
    // Membre d'équipe (accounts/team.py) : reste un membre localement, rattaché au compte principal.
    let owner = apiUser.team_owner_email ? SU.byEmail(apiUser.team_owner_email) : null;
    // Nouvel appareil : l'organisation du membre n'est pas encore connue ici → fiche minimale (le serveur fait foi).
    if (apiUser.team_owner_email && !owner) {
      owner = { id: "api-org-" + apiUser.team_of, prenom: "", nom: "", email: apiUser.team_owner_email, tel: "", role: apiUser.role, statut: "actif",
        org: apiUser.organisation || "", univ: apiUser.role === "universite" ? (apiUser.universite || apiUser.organisation || "") : "", suId: "", salt: "", pw: "",
        mail: { provider: SU.detectProvider(apiUser.team_owner_email), connected: false }, createdAt: apiUser.date_joined, lastLogin: null, mustChangePw: false, pays: "", ville: "" };
      SU.db.users.push(owner);
    }
    const team = apiUser.team_owner_email ? { role: "membre", team_of: owner ? owner.id : "absent", fonction: apiUser.fonction || "", tasks: apiUser.tasks || [] } : {};
    if (!u) {
      u = { id: "api" + apiUser.id, prenom: apiUser.first_name, nom: apiUser.last_name, email: apiUser.email, tel: apiUser.telephone || "",
        role: apiUser.role, statut: apiUser.statut, org: apiUser.organisation || "", univ: apiUser.universite || "", suId: apiUser.su_id || "",
        salt: "", pw: "", mail: { provider: SU.detectProvider(apiUser.email), connected: false }, createdAt: apiUser.date_joined,
        lastLogin: new Date().toISOString(), mustChangePw: false, pays: apiUser.pays || "", ville: apiUser.ville || "" };
      Object.assign(u, team);
      SU.db.users.push(u);
    } else {
      // Le serveur fait foi pour le rôle, le statut et les tâches d'équipe.
      Object.assign(u, { role: apiUser.role, statut: apiUser.statut, lastLogin: new Date().toISOString() }, team);
    }
    // Compte créé avec Google : pas de mot de passe local tant que l'utilisateur n'en a pas défini un.
    u.hasPassword = apiUser.has_password !== false;
    // … et inscription à compléter (pays, université, filière…) avant d'accéder à l'espace.
    u.profileIncomplete = apiUser.profile_completed === false;
    // Étudiant : matricule STEP-Up (sert à rejoindre l'auditoire de son chef de promotion).
    if (apiUser.matricule) u.matricule = apiUser.matricule;
    // Matricule : identifiant unique et à vie (avec sa mention de Cohorte « · C1 » / « · C1-A »), postnom, validation par le CP.
    u.matriculeLabel = apiUser.matricule_label || apiUser.matricule || "";
    if (apiUser.matricule) u.suId = apiUser.matricule;
    u.postnom = apiUser.postnom || "";
    u.cpValidated = !!apiUser.cp_validated_at;
    // Inscription étudiante : validée par la Coordination (le matricule arrive à la validation), sauf campagne.
    u.inscription = apiUser.inscription || "validee";
    u.inscriptionNote = apiUser.inscription_note || "";
    // Tâches retirées par le super administrateur (accounts/team.py) : menus et actions masqués ou refusés.
    u.disabled_tasks = Array.isArray(apiUser.disabled_tasks) ? apiUser.disabled_tasks : [];
    SU.save();
    return u;
  }
  function setLocalSession(u, remember) {
    sessionStorage.removeItem(SKEY); localStorage.removeItem(SKEY);
    (remember ? localStorage : sessionStorage).setItem(SKEY, JSON.stringify({ userId: u.id, at: new Date().toISOString(), via: "api" }));
  }

  if (!window.SU || !window.SU.ready) return;
  window.SU.ready().then((SU) => {
    // Session déjà ouverte au démarrage : rôle, statut et tâches relus sur le serveur (changements faits par l'administrateur).
    setTimeout(async () => {
      if (!SU.current() || !(await Api.available())) return;
      const r = await Api.get("/auth/me/");
      if (r.ok && r.data && r.data.email && SU.current() && SU.current().email === r.data.email) { mirrorLocalUser(SU, r.data); window.dispatchEvent(new Event("su:refresh")); }
    }, 0);
    const localLogin = SU.login, localRegister = SU.register, localLogout = SU.logout, localChangePassword = SU.changePassword;

    // En ligne : jamais de connexion ni d'inscription locale de secours (seuls les comptes du serveur existent).
    const DOWN = { ok: false, err: "Serveur STEP-Up injoignable : vérifiez votre connexion, puis réessayez." };
    SU.login = async (email, pw, remember) => {
      if (!(await Api.available())) return SU.LIVE ? DOWN : localLogin(email, pw, remember);
      const r = await Api.login(String(email).trim(), pw, remember);
      if (r.network) return SU.LIVE ? DOWN : localLogin(email, pw, remember); // API tombée entre-temps
      if (!r.ok) { SU.Security.log("login_fail", email, r.err); return { ok: false, err: r.err }; } // refus du serveur : jamais de repli local
      const u = mirrorLocalUser(SU, r.user);
      SU.Security.startSession(u, remember, "api"); // session suivie (appareil, navigateur, durée)
      return { ok: true, user: u, via: "api" };
    };

    SU.register = async (d, pw) => {
      if (!(await Api.available())) return SU.LIVE ? DOWN : localRegister(d, pw);
      const fieldMap = { email: "email", password: "pw", password_confirm: "pw", first_name: "prenom", last_name: "nom", organisation: "org" };
      const r = await Api.register({ email: String(d.email || "").trim(), first_name: d.prenom, last_name: d.nom, role: d.role,
        organisation: d.org || "", telephone: d.tel || "", pays: d.pays || "", ville: d.ville || "", password: pw, password_confirm: pw,
        universite: d.role === "etudiant" ? ((d.university_id && (SU.Ref.university(d.university_id) || {}).name) || (d.university_other && d.university_other.name) || "") : "",
        vacation: d.role === "etudiant" ? d.vacation || "" : "", postnom: d.role === "etudiant" ? String(d.postnom || "").trim() : "",
        niveau: d.role === "etudiant" ? String(d.niveau || "").slice(0, 40) : "", filiere: d.role === "etudiant" ? String(d.filiere || "").slice(0, 120) : "",
        remember: true }); // inscription : session « rester connecté » (30 jours)
      if (r.network) return SU.LIVE ? DOWN : localRegister(d, pw);
      if (!r.ok) { SU.Security.log("signup_fail", d.email, r.err); return { ok: false, err: r.err, field: fieldMap[r.field] || r.field }; }
      // Profil métier détaillé (université, filière…) conservé localement pour les écrans du prototype.
      const loc = await localRegister(d, pw);
      if (!loc.ok && !SU.byEmail(d.email)) mirrorLocalUser(SU, r.user);
      // Inscription étudiante en attente de validation par la Coordination (sans matricule jusque-là).
      const mine = SU.byEmail(d.email);
      if (mine && r.user) { mine.inscription = r.user.inscription || "validee"; mine.inscriptionNote = r.user.inscription_note || ""; if (r.user.matricule) mine.matricule = r.user.matricule; SU.save(); }
      return { ok: true, user: SU.byEmail(d.email), pending: r.pending, via: "api" };
    };

    // Déconnexion : l'appareil cesse de recevoir les notifications de ce compte (jeton FCM retiré avant la fin de session).
    SU.logout = () => {
      const token = localStorage.getItem("stepup.fcm"); localStorage.removeItem("stepup.fcm");
      (token && Api.connected ? Api.send("DELETE", "/notifications/devices/", { token }) : Promise.resolve()).finally(() => Api.logout());
      return localLogout();
    };

    /* Notifications (docs/notifications.md) : store.js appelle SUNotify.dispatch à chaque événement ;
       le serveur enregistre la notification pour chaque destinataire et l'envoie en push (FCM). */
    window.SUNotify = {
      dispatch(n) {
        if (!Api.connected && !n.audience && !(n.to || []).length) return;
        Api.send("POST", "/notifications/send/", n).then((r) => { if (!r.ok && r.status !== 401) console.warn("Notification non diffusée :", r.err); });
      },
    };
    /** Cloche : notifications du serveur en session API, sinon celles de ce navigateur (mode local). */
    const localNotifs = SU.Notifs;
    SU.Notifs = {
      async list() {
        if (Api.connected || (await Api.available())) {
          const r = await Api.get("/notifications/");
          if (r.ok) return { source: "api", unread: r.data.unread, push: r.data.push, items: r.data.results.map((n) => ({ ...n, at: n.created_at })) };
        }
        const items = localNotifs.list();
        return { source: "local", unread: items.filter((n) => !n.read).length, push: false, items };
      },
      async markRead(ids) {
        localNotifs.markRead(ids);
        if (Api.connected) await Api.send("POST", "/notifications/read/", ids ? { ids: ids.filter((x) => typeof x === "number") } : { all: true });
      },
      test: () => Api.send("POST", "/notifications/test/", {}),
    };

    /** Fin d'inscription d'un compte Google : mêmes données obligatoires que le formulaire d'inscription, sans mot de passe.
        d : { prenom, nom, tel, pays, ville, university_id | university_other, niveau, filiere, org, adresse, cgu } */
    SU.completeProfile = async (d) => {
      const u = SU.current(), Ref = SU.Ref;
      if (!u) return { ok: false, err: "Session expirée : reconnectez-vous." };
      if (!String(d.prenom || "").trim() || !String(d.nom || "").trim()) return { ok: false, err: "Indiquez votre prénom et votre nom." };
      if (!Ref.country(d.pays)) return { ok: false, err: "Choisissez votre pays.", field: "pays" };
      if (!String(d.ville || "").trim()) return { ok: false, err: "Indiquez votre ville.", field: "ville" };
      let uniId = d.university_id;
      if (u.role === "etudiant") {
        if (!uniId && !d.university_other) return { ok: false, err: "Choisissez votre université ou « Autre ».", field: "univ" };
        if (!Ref.level(d.niveau)) return { ok: false, err: "Choisissez votre niveau d’étude.", field: "niveau" };
        if (!String(d.filiere || "").trim()) return { ok: false, err: "Indiquez votre filière.", field: "filiere" };
        if (!uniId) { const p = Ref.proposeUniversity(d.university_other, u.id); if (!p.ok) return { ok: false, err: p.err, field: "univ" }; uniId = p.id; }
      }
      if (u.role === "entreprise" && (!String(d.org || "").trim() || String(d.adresse || "").trim().length < 8))
        return { ok: false, err: "Indiquez la raison sociale et l’adresse du siège.", field: "adresse" };
      if (!d.cgu) return { ok: false, err: "Acceptez les conditions d’utilisation." };
      const uniName = uniId ? (Ref.university(uniId) || {}).name || "" : "";
      const r = await Api.send("POST", "/auth/complete-profile/", {
        first_name: d.prenom.trim(), last_name: d.nom.trim(), postnom: String(d.postnom || "").trim(), telephone: d.tel || "", pays: d.pays, ville: d.ville,
        universite: uniName, niveau: d.niveau || "", filiere: d.filiere || "", vacation: d.vacation || "", organisation: d.org || "", adresse: d.adresse || "", accept_terms: true });
      if (!r.ok) return { ok: false, err: r.err };
      Object.assign(u, { prenom: d.prenom.trim(), nom: d.nom.trim(), tel: d.tel || "", pays: d.pays, ville: Ref.addCity(d.pays, d.ville) || d.ville,
        adresse: String(d.adresse || "").trim(), org: d.org || u.org || "", profileIncomplete: false });
      if (u.role === "etudiant") Object.assign(u, { university_id: uniId, univ: uniName, niveau: d.niveau, filiere: Ref.addField(d.filiere).name, vacation: d.vacation || "" });
      SU.save(); SU.audit("Inscription complétée (Google)", SU.name(u));
      return { ok: true, user: u };
    };

    /** Mot de passe : changé sur le serveur quand la session est une session API (sinon, mode local).
        Sans mot de passe local (compte Google), l'ancien n'est pas demandé : on en définit un. */
    SU.changePassword = async (oldPw, newPw) => {
      if (await Api.available()) {
        const r = await Api.send("POST", "/auth/password/", { old_password: oldPw || "", new_password: newPw, new_password_confirm: newPw });
        if (r.ok) { const u = SU.current(); if (u) { u.hasPassword = true; u.mustChangePw = false; SU.save(); } return { ok: true }; }
        if (r.status !== 401) return { ok: false, err: r.err };
      }
      return localChangePassword(oldPw, newPw);
    };

    /** Google : nécessite l API (vérification du jeton côté serveur). */
    SU.loginGoogle = async (credential, remember, role) => {
      if (!(await Api.available())) return { ok: false, err: "Connexion Google indisponible : le serveur STEP-Up est hors ligne." };
      const r = await Api.google(credential, role);
      if (!r.ok) { SU.Security.log("login_fail", "", "Google : " + r.err); return r; }
      if (r.pending) return { ok: true, pending: true };
      const u = mirrorLocalUser(SU, r.user);
      SU.Security.startSession(u, remember, "google");
      return { ok: true, user: u, via: "google" };
    };
  });
})();
