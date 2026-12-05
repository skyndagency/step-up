/* ─────────────────────────────────────────────────────────────
   STEP-Up · couche données du prototype
   Tout est stocké dans le navigateur (localStorage). En production,
   chaque fonction de ce fichier devient un appel à l'API serveur :
   renseignez CONFIG.apiBase et implémentez les routes indiquées.
   ───────────────────────────────────────────────────────────── */
(function () {
  const CONFIG = {
    apiBase: null, // ex. "https://api.stepup.example" → active les vrais appels réseau
  };
  // Mot de passe des comptes de démonstration (prototype uniquement).
  const DEMO_PASSWORD = "StepUp-027!";

  const KEY = "stepup.db.v2", SKEY = "stepup.session", FKEY = "stepup.fails";
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const uid = (p = "u") => p + Math.random().toString(36).slice(2, 8) + Date.now().toString(36).slice(-4);
  const now = () => new Date().toISOString();
  const ago = (days, h = 0) => new Date(Date.now() - days * 864e5 - h * 36e5).toISOString();

  const ROLES = { etudiant: "Étudiant", entreprise: "Entreprise", universite: "Université / Institut", coordination: "Coordination", superadmin: "Super administrateur" };
  const STATUTS = { actif: "Actif", en_attente: "En attente", suspendu: "Suspendu" };
  const PROVIDERS = {
    gmail: { name: "Gmail", api: "Gmail API", scope: "gmail.send" },
    relay: { name: "Relais STEP-Up", api: "SMTP STEP-Up", scope: "Reply-To" },
  };

  // Hachage lent (PBKDF2-SHA256) : rend l'attaque hors-ligne coûteuse. En production : argon2id côté serveur.
  const PBKDF2_ITER = 100000;
  const hex = (b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
  function needCrypto() {
    if (!(window.crypto && crypto.subtle)) throw new Error("Ouvrez STEP-Up via http://localhost (contexte sécurisé requis).");
  }
  async function hash(pw, salt) {
    needCrypto();
    const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(String(pw)), "PBKDF2", false, ["deriveBits"]);
    const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt: new TextEncoder().encode(salt), iterations: PBKDF2_ITER }, key, 256);
    return "p2$" + PBKDF2_ITER + "$" + hex(bits);
  }
  async function legacyHash(pw, salt) { // ancien format (SHA-256 un tour), conservé pour migrer les données existantes
    needCrypto();
    return hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(salt + ":" + pw)));
  }
  // Comparaison à temps constant
  const sameStr = (a, b) => { a = String(a); b = String(b); let d = a.length ^ b.length; for (let i = 0; i < Math.max(a.length, b.length); i++) d |= (a.charCodeAt(i) || 0) ^ (b.charCodeAt(i) || 0); return d === 0; };
  async function checkPw(pw, u) {
    if (String(u.pw).startsWith("p2$")) return sameStr(await hash(pw, u.salt), u.pw);
    if (!sameStr(await legacyHash(pw, u.salt), u.pw)) return false;
    u.pw = await hash(pw, u.salt); // migration transparente vers PBKDF2
    return true;
  }
  function detectProvider(email) {
    const d = (email.split("@")[1] || "").toLowerCase();
    if (/(^|\.)(gmail|googlemail)\./.test(d)) return "gmail";
    return "relay";
  }
  const pad = (n) => String(n).padStart(4, "0");

  /* ── base ── */
  let db = null;
  const save = () => localStorage.setItem(KEY, JSON.stringify(db));
  // Points d'extension (js/team.js : membres d'équipe, journal, notifications ciblées)
  const hooks = { member: null, actor: null, fanout: null };

  async function seed() {
    const U = [
      { prenom: "Admin", nom: "STEP-Up", email: "admin@stepup.example", role: "superadmin", statut: "actif", org: "STEP-Up Program", tel: "+243 810 000 001", last: 0 },
      { prenom: "Équipe", nom: "Coordination", email: "coordination@stepup.example", role: "coordination", statut: "actif", org: "The Colibri Student", tel: "+243 810 000 002", last: 1 },
      { prenom: "Grâce", nom: "Mbuyi", email: "grace.mbuyi@example.com", role: "etudiant", statut: "actif", univ: "Université de Kinshasa", suId: "SU-C1-027-0001", tel: "+243 820 111 222", mail: { provider: "gmail", connected: true, connectedAt: ago(9) }, last: 0 },
      { prenom: "Patrick", nom: "Kabongo", email: "patrick.kabongo@example.com", role: "etudiant", statut: "actif", univ: "Université Protestante au Congo", suId: "SU-C1-027-0002", mail: { provider: "relay", connected: false }, last: 2 },
      { prenom: "Ruth", nom: "Ilunga", email: "ruth.ilunga@example.com", role: "etudiant", statut: "en_attente", univ: "ISC Kinshasa", last: null },
      { prenom: "Junior", nom: "Tshibangu", email: "junior.tshibangu@example.com", role: "etudiant", statut: "actif", univ: "ISTA", last: 4 },
      { prenom: "Sarah", nom: "Kalonji", email: "sarah.kalonji@example.com", role: "etudiant", statut: "suspendu", univ: "UNIKIN", last: 21 },
      { prenom: "Service", nom: "RH", email: "rh@horizon-finance.example", role: "entreprise", statut: "actif", org: "Horizon Finance SA", mail: { provider: "relay", connected: false }, last: 1 },
      { prenom: "Recrutement", nom: "Lumen", email: "jobs@lumen-telecom.example", role: "entreprise", statut: "actif", org: "Lumen Télécom", last: 3 },
      { prenom: "Direction", nom: "Nzela", email: "contact@nzela-logistique.example", role: "entreprise", statut: "en_attente", org: "Nzela Logistique", last: null },
    ];
    // Hachages calculés en parallèle (PBKDF2 est volontairement lent)
    const users = await Promise.all(U.map(async (u, i) => {
      const salt = uid("s");
      return {
        id: "u" + (i + 1), prenom: u.prenom, nom: u.nom, email: u.email, tel: u.tel || "", role: u.role, statut: u.statut,
        org: u.org || "", univ: u.univ || "", suId: u.suId || "", salt, pw: await hash(DEMO_PASSWORD, salt),
        mail: u.mail || { provider: detectProvider(u.email), connected: false },
        createdAt: ago(30 - i * 2), lastLogin: u.last === null ? null : ago(u.last, 3), mustChangePw: false,
      };
    }));
    const m = (from, to, subject, body, d, read = false, via = "gmail") => ({
      id: uid("m"), from, to: [to], subject, body, date: ago(d, 2), read: read ? [to] : [], trash: [], gone: [], via, status: "envoyé",
    });
    db = {
      users,
      messages: [
        m("coordination@stepup.example", "grace.mbuyi@example.com", "Convocation · entretien Horizon Finance", "Bonjour Grâce,\n\nVotre profil a été retenu dans la short-list pour le poste d’assistante administrative chez Horizon Finance SA. L’entretien aura lieu jeudi à 10 h.\n\nMerci de confirmer votre présence.\n\nLa Coordination STEP-Up", 0, false, "relay"),
        m("rh@horizon-finance.example", "grace.mbuyi@example.com", "Votre candidature · Comptable junior", "Bonjour,\n\nNous avons bien reçu votre candidature au poste de comptable junior. Nous reviendrons vers vous après le comité du 30 juin.\n\nService RH · Horizon Finance SA", 1, true, "relay"),
        m("grace.mbuyi@example.com", "coordination@stepup.example", "Atelier Excel · attestation", "Bonjour,\n\nPourriez-vous m’envoyer l’attestation de présence de l’atelier « Excel pour l’entreprise » ?\n\nMerci,\nGrâce", 2, true, "gmail"),
        m("coordination@stepup.example", "rh@horizon-finance.example", "Short-list · Assistant(e) administratif(ve)", "Bonjour,\n\nVous trouverez dans votre espace la short-list de deux profils formés et vérifiés pour le volet 2B.\n\nLa Coordination STEP-Up", 1, false, "relay"),
        m("contact@nzela-logistique.example", "admin@stepup.example", "Validation de notre compte entreprise", "Bonjour,\n\nNous venons de créer notre compte sur STEP-Up et souhaitons publier une offre d’agent de saisie. Pouvez-vous valider notre accès ?\n\nCordialement,\nNzela Logistique", 0, false, "relay"),
      ],
      audit: [
        { id: uid("a"), at: ago(2, 1), actor: "Admin STEP-Up", action: "Compte suspendu", target: "Sarah Kalonji", detail: "Pièces justificatives incomplètes" },
        { id: uid("a"), at: ago(5), actor: "Admin STEP-Up", action: "Rôle modifié", target: "Équipe Coordination", detail: "Étudiant → Coordination" },
        { id: uid("a"), at: ago(8), actor: "Admin STEP-Up", action: "Compte validé", target: "Horizon Finance SA", detail: "" },
      ],
      settings: { inscriptions: true, validationEntreprises: true },
    };
    save();
  }

  /* ── session ── */
  function getSession() {
    try { return JSON.parse(sessionStorage.getItem(SKEY) || localStorage.getItem(SKEY) || "null"); } catch (_) { return null; }
  }
  function setSession(s, remember) {
    sessionStorage.removeItem(SKEY); localStorage.removeItem(SKEY);
    if (s) (remember ? localStorage : sessionStorage).setItem(SKEY, JSON.stringify(s));
  }

  /* ── Journal de sécurité et sessions ──
     Tentatives échouées (connexion, inscription), sessions ouvertes avec appareil,
     navigateur et durée. Le mot de passe saisi n'est JAMAIS enregistré : seuls
     l'identifiant tapé et le motif du refus le sont. */
  function device(ua = navigator.userAgent) {
    const browser = /Edg\//.test(ua) ? "Edge" : /OPR\/|Opera/.test(ua) ? "Opera" : /SamsungBrowser/.test(ua) ? "Samsung Internet"
      : /Firefox\//.test(ua) ? "Firefox" : /Chrome\//.test(ua) ? "Chrome" : /Safari\//.test(ua) ? "Safari" : "Autre";
    const os = /Windows/.test(ua) ? "Windows" : /Android/.test(ua) ? "Android" : /iPhone|iPad|iPod/.test(ua) ? "iOS" : /Mac OS X/.test(ua) ? "macOS" : /Linux/.test(ua) ? "Linux" : "Autre";
    const kind = /iPad|Tablet/.test(ua) ? "Tablette" : /Mobi|Android|iPhone/.test(ua) ? "Mobile" : "Ordinateur";
    return { browser, os, device: kind };
  }
  function secLog(kind, email, reason, userId = null) {
    db.authEvents = db.authEvents || [];
    db.authEvents.unshift(Object.assign({ id: uid("ev"), at: now(), kind, email: String(email || "").trim().toLowerCase().slice(0, 120), reason, userId }, device()));
    db.authEvents = db.authEvents.slice(0, 500);
    save();
  }
  function startSession(u, remember, via = "local") {
    db.sessions = db.sessions || [];
    const sid = uid("ss");
    db.sessions.unshift(Object.assign({ id: sid, userId: u.id, startedAt: now(), lastSeen: now(), endedAt: null, endReason: "", via }, device()));
    db.sessions = db.sessions.slice(0, 300);
    save();
    setSession({ userId: u.id, at: now(), sid, via }, remember);
    return sid;
  }
  const sessionOf = (sid) => (db.sessions || []).find((x) => x.id === sid);

  const name = (u) => u ? ((u.role === "entreprise" || u.role === "universite") && u.org ? u.org : `${u.prenom} ${u.nom}`) : "";
  const user = (id) => db.users.find((u) => u.id === id);
  /** Auteur d'une action, tel qu'inscrit dans les historiques : « Jean K. (Horizon Finance SA) » pour un membre d'équipe. */
  const who = (u) => (u && hooks.actor && hooks.actor(u)) || name(u);
  const byEmail = (e) => db.users.find((u) => u.email.toLowerCase() === String(e).trim().toLowerCase());

  function current() {
    const s = getSession(); if (!s) return null;
    const u = user(s.userId);
    if (!u || u.statut !== "actif") { setSession(null); return null; }
    const ss = s.sid && sessionOf(s.sid);
    if (ss && ss.endedAt) { setSession(null); return null; } // session révoquée par un administrateur
    if (u.team_of) { const v = hooks.member && hooks.member(u); if (!v) setSession(null); return v || null; } // membre d'équipe : agit au nom de son organisation
    return u;
  }
  function audit(action, target, detail = "") {
    const a = current();
    db.audit.unshift({ id: uid("a"), at: now(), actor: a ? ((hooks.actor && hooks.actor(a)) || name(a)) : "Système", action, target, detail });
    db.audit = db.audit.slice(0, 400); save();
  }

  /* ── auth ── */
  const validEmail = (e) => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e);
  function pwIssues(pw) {
    const out = [];
    if (pw.length < 8) out.push("8 caractères minimum");
    if (!/[a-zA-Z]/.test(pw)) out.push("une lettre");
    if (!/\d/.test(pw)) out.push("un chiffre");
    return out;
  }
  function pwScore(pw) {
    let s = 0; if (pw.length >= 8) s++; if (pw.length >= 12) s++; if (/[A-Z]/.test(pw) && /[a-z]/.test(pw)) s++; if (/\d/.test(pw)) s++; if (/[^\w]/.test(pw)) s++;
    return Math.min(4, s);
  }

  async function login(email, pw, remember) {
    const f = JSON.parse(sessionStorage.getItem(FKEY) || '{"n":0,"until":0}');
    if (f.until > Date.now()) return { ok: false, err: `Trop de tentatives. Réessayez dans ${Math.ceil((f.until - Date.now()) / 1000)} s.` };
    await wait(500);
    const u = byEmail(email);
    // Verrou par compte, conservé avec le compte (et non plus seulement dans l'onglet) : 5 échecs → 5 min.
    const lock = u && (u.lock || { n: 0, until: 0 });
    if (lock && lock.until > Date.now()) { secLog("login_fail", email, "Compte verrouillé", u.id); return { ok: false, err: `Trop de tentatives. Réessayez dans ${Math.ceil((lock.until - Date.now()) / 1000)} s.` }; }
    if (!u || !(await checkPw(pw, u))) {
      secLog("login_fail", email, u ? "Mot de passe incorrect" : "Compte inconnu", u ? u.id : null);
      f.n++; if (f.n >= 5) { f.until = Date.now() + 30000; f.n = 0; }
      sessionStorage.setItem(FKEY, JSON.stringify(f));
      if (u) {
        lock.n++; if (lock.n >= 5) { lock.until = Date.now() + 5 * 60000; lock.n = 0; audit("Compte verrouillé (échecs de connexion)", name(u)); }
        u.lock = lock; save();
      }
      return { ok: false, err: "E-mail ou mot de passe incorrect." };
    }
    sessionStorage.removeItem(FKEY); u.lock = { n: 0, until: 0 };
    if (u.statut === "suspendu") { secLog("login_fail", email, "Compte suspendu", u.id); return { ok: false, err: "Ce compte est suspendu. Contactez la Coordination STEP-Up." }; }
    if (u.statut === "en_attente") { secLog("login_fail", email, "Compte en attente de validation", u.id); return { ok: false, err: "Votre compte est en attente de validation par le Super administrateur STEP-Up." }; }
    if (u.team_of && !(hooks.member && hooks.member(u))) { secLog("login_fail", email, "Organisation inactive", u.id); return { ok: false, err: "L’organisation de ce compte n’est pas active sur STEP-Up." }; }
    u.lastLogin = now(); save();
    startSession(u, remember);
    return { ok: true, user: u };
  }
  function logout() {
    const s = getSession(), ss = s && s.sid && sessionOf(s.sid);
    if (ss && !ss.endedAt) { ss.endedAt = now(); ss.endReason = "Déconnexion"; save(); }
    setSession(null);
  }
  /** Signal d'activité (appelé périodiquement par l'interface) : met à jour « dernière activité ». */
  function touch() {
    const s = getSession(), ss = s && s.sid && sessionOf(s.sid);
    if (ss && !ss.endedAt && Date.now() - new Date(ss.lastSeen).getTime() > 25000) { ss.lastSeen = now(); save(); }
  }

  async function register(d, pw) {
    const r = await registerCore(d, pw);
    if (!r.ok) secLog("signup_fail", d && d.email, r.err);
    return r;
  }
  async function registerCore(d, pw) {
    if (!db.settings.inscriptions) return { ok: false, err: "Les inscriptions sont fermées pour le moment." };
    if (!validEmail(d.email)) return { ok: false, err: "Adresse e-mail invalide.", field: "email" };
    if (byEmail(d.email)) return { ok: false, err: "Un compte existe déjà avec cette adresse e-mail.", field: "email" };
    const issues = pwIssues(pw); if (issues.length) return { ok: false, err: "Mot de passe : " + issues.join(", ") + ".", field: "pw" };
    if (!Ref.country(d.pays)) return { ok: false, err: "Choisissez votre pays.", field: "pays" };
    if (!String(d.ville || "").trim()) return { ok: false, err: "Indiquez votre ville.", field: "ville" };
    if (d.role === "etudiant") {
      if (!d.university_id && !d.university_other) return { ok: false, err: "Choisissez votre université ou « Autre ».", field: "univ" };
      if (!Ref.level(d.niveau)) return { ok: false, err: "Choisissez votre niveau d’étude.", field: "niveau" };
      if (!String(d.filiere || "").trim()) return { ok: false, err: "Indiquez votre filière.", field: "filiere" };
    }
    if (d.role === "entreprise" && String(d.adresse || "").trim().length < 8) return { ok: false, err: "Indiquez l’adresse du siège.", field: "adresse" };
    await wait(600);
    const salt = uid("s");
    const statut = d.role === "entreprise" && db.settings.validationEntreprises ? "en_attente" : "actif";
    const u = {
      id: uid("u"), prenom: d.prenom.trim(), nom: d.nom.trim(), email: d.email.trim().toLowerCase(), tel: d.tel || "", role: d.role, statut,
      org: d.org || "", univ: "", suId: "", salt, pw: await hash(pw, salt),
      pays: d.pays, ville: Ref.addCity(d.pays, d.ville) || d.ville, adresse: String(d.adresse || "").trim(),
      mail: { provider: detectProvider(d.email), connected: false }, createdAt: now(), lastLogin: null, mustChangePw: false,
    };
    if (d.role === "etudiant") {
      let uniId = d.university_id;
      if (!uniId) { const r = Ref.proposeUniversity(d.university_other, u.id); if (!r.ok) return { ok: false, err: r.err, field: "univ" }; uniId = r.id; }
      Object.assign(u, { university_id: uniId, univ: (Ref.university(uniId) || {}).name || "", niveau: d.niveau, filiere: Ref.addField(d.filiere).name });
    }
    db.users.push(u);
    db.audit.unshift({ id: uid("a"), at: now(), actor: name(u), action: "Inscription", target: name(u), detail: ROLES[u.role] });
    if (statut !== "actif") notify(admins().map((a) => a.email), { kind: "compte", title: "Inscription d’entreprise à valider", body: `${u.org || name(u)} · ${u.email}`, link: "#/admin/utilisateurs" });
    save();
    if (statut === "actif") { u.lastLogin = now(); save(); setSession({ userId: u.id, at: now() }, false); }
    return { ok: true, user: u, pending: statut !== "actif" };
  }

  async function forgot(email) {
    await wait(700);
    const u = byEmail(email);
    if (u) audit("Lien de réinitialisation envoyé", name(u), u.email);
    return { ok: true }; // même réponse que le compte existe ou non
  }

  /* ── utilisateurs (super admin) ── */
  function requireAdmin() { const a = current(); if (!a || a.role !== "superadmin") throw new Error("Action réservée au super administrateur."); return a; }
  function nextSuId() {
    const n = db.users.map((u) => +(u.suId.split("-")[3] || 0)).reduce((a, b) => Math.max(a, b), 0);
    return "SU-C1-027-" + pad(n + 1);
  }
  function tempPassword() {
    const c = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789";
    const a = new Uint32Array(10); crypto.getRandomValues(a);
    return [...a].map((x) => c[x % c.length]).join("").replace(/^(.{5})/, "$1-") + "7";
  }
  async function createUser(d) {
    requireAdmin();
    if (!validEmail(d.email)) return { ok: false, err: "Adresse e-mail invalide." };
    if (byEmail(d.email)) return { ok: false, err: "Cette adresse e-mail est déjà utilisée." };
    const salt = uid("s"), temp = tempPassword();
    const u = {
      id: uid("u"), prenom: d.prenom.trim(), nom: d.nom.trim(), email: d.email.trim().toLowerCase(), tel: d.tel || "", role: d.role, statut: d.statut || "actif",
      org: d.role === "universite" ? ((Ref.university(d.university_id) || {}).name || d.org || "") : d.org || "", univ: d.univ || "", suId: d.role === "etudiant" && d.suId === "auto" ? nextSuId() : (d.suId || ""), salt, pw: await hash(temp, salt),
      university_id: d.university_id || null,
      mail: { provider: detectProvider(d.email), connected: false }, createdAt: now(), lastLogin: null, mustChangePw: true,
    };
    db.users.push(u);
    notify(u.email, { kind: "compte", title: "Votre compte STEP-Up a été créé", body: `Profil ${ROLES[u.role]}. Connectez-vous avec le mot de passe temporaire reçu.`, link: "#/" });
    save();
    audit("Compte créé", name(u), ROLES[u.role]);
    await Mail.deliver({ to: [u.email], subject: "Votre compte STEP-Up", body: "Un compte a été créé pour vous." }, current());
    return { ok: true, user: u, temp };
  }
  function updateUser(id, patch) {
    const a = current(), u = a && a.member && a.id === id ? a.member : user(id); if (!u) return { ok: false, err: "Utilisateur introuvable." };
    const self = a && a.id === id;
    if (!self) requireAdmin();
    if ("email" in patch) {
      patch.email = patch.email.trim().toLowerCase();
      if (!validEmail(patch.email)) return { ok: false, err: "Adresse e-mail invalide." };
      const o = byEmail(patch.email); if (o && o.id !== id) return { ok: false, err: "Cette adresse e-mail est déjà utilisée." };
    }
    if (("role" in patch || "statut" in patch) && !(a.role === "superadmin")) return { ok: false, err: "Modification non autorisée." };
    if (u.role === "superadmin" && ((patch.role && patch.role !== "superadmin") || (patch.statut && patch.statut !== "actif")) && admins().length <= 1)
      return { ok: false, err: "Impossible : c’est le dernier super administrateur actif." };
    const changes = [];
    for (const k of Object.keys(patch)) if (u[k] !== patch[k]) {
      if (k === "role") changes.push(`Rôle : ${ROLES[u.role]} → ${ROLES[patch.role]}`);
      else if (k === "statut") changes.push(`Statut : ${STATUTS[u.statut]} → ${STATUTS[patch.statut]}`);
      else changes.push(k);
    }
    if (patch.email && patch.email !== u.email) {
      const old = u.email;
      db.messages.forEach((m) => { m.to = m.to.map((e) => e === old ? patch.email : e); if (m.from === old) m.from = patch.email; ["read", "trash", "gone"].forEach((f) => m[f] = m[f].map((e) => e === old ? patch.email : e)); });
      u.mail = { provider: detectProvider(patch.email), connected: false };
    }
    Object.assign(u, patch); save();
    if (changes.length) audit(self ? "Profil mis à jour" : "Compte modifié", name(u), changes.join(" · "));
    return { ok: true, user: u };
  }
  const admins = () => db.users.filter((u) => u.role === "superadmin" && u.statut === "actif");
  function setStatus(ids, statut) {
    requireAdmin(); const me = current(); let n = 0, skipped = 0;
    ids.forEach((id) => {
      const u = user(id); if (!u || u.statut === statut) return;
      if (u.id === me.id && statut !== "actif") { skipped++; return; }
      if (u.role === "superadmin" && statut !== "actif" && admins().length <= 1) { skipped++; return; }
      const old = u.statut; u.statut = statut; n++;
      notify(u.email, statut === "actif" ? { kind: "compte", title: old === "en_attente" ? "Votre compte STEP-Up est validé" : "Votre compte STEP-Up est réactivé", body: "Vous pouvez vous connecter et utiliser votre espace.", link: "#/" }
        : { kind: "compte", title: statut === "suspendu" ? "Votre compte STEP-Up est suspendu" : "Votre compte STEP-Up est en attente", body: "Contactez la Coordination STEP-Up pour en savoir plus.", link: "#/" });
      audit(statut === "actif" ? (old === "en_attente" ? "Compte validé" : "Compte réactivé") : statut === "suspendu" ? "Compte suspendu" : "Compte mis en attente", name(u));
    });
    save(); return { n, skipped };
  }
  const ONLINE_MS = 2 * 60000; // en ligne = activité dans les 2 dernières minutes
  const Security = {
    device, log: secLog, startSession, touch, ONLINE_MS,
    overview(hours = 24) {
      requireAdmin();
      const since = Date.now() - hours * 3600e3, prev = since - hours * 3600e3, ts = (x) => new Date(x).getTime();
      const ev = db.authEvents || [], ss = db.sessions || [];
      const inWin = (k, a, b) => ev.filter((e) => e.kind === k && ts(e.at) > a && ts(e.at) <= b).length;
      const sessions = ss.map((x) => Object.assign({}, x, { user: user(x.userId) || null,
        online: !x.endedAt && Date.now() - ts(x.lastSeen) < ONLINE_MS,
        durationMin: Math.max(0, Math.round(((x.endedAt ? ts(x.endedAt) : ts(x.lastSeen)) - ts(x.startedAt)) / 60000)) }));
      const locked = db.users.filter((u) => u.lock && u.lock.until > Date.now());
      return {
        summary: { online: new Set(sessions.filter((x) => x.online).map((x) => x.userId)).size,
          loginFails: inWin("login_fail", since, Date.now()), loginFailsPrev: inWin("login_fail", prev, since),
          signupFails: inWin("signup_fail", since, Date.now()), signupFailsPrev: inWin("signup_fail", prev, since),
          locked: locked.length, suspended: db.users.filter((u) => u.statut === "suspendu").length,
          pending: db.users.filter((u) => u.statut === "en_attente").length },
        events: ev.filter((e) => ts(e.at) > since).map((e) => Object.assign({}, e, { account: byEmail(e.email) || null })),
        sessions: sessions.filter((x) => !x.endedAt || ts(x.endedAt) > since),
        accounts: db.users.filter((u) => u.statut !== "actif" || (u.lock && u.lock.until > Date.now())),
      };
    },
    unlock(id) {
      requireAdmin(); const u = user(id); if (!u) return { ok: false, err: "Compte introuvable." };
      u.lock = { n: 0, until: 0 }; save(); audit("Compte déverrouillé", name(u)); return { ok: true };
    },
    revoke(sid) {
      const a = requireAdmin(), ss = sessionOf(sid); if (!ss) return { ok: false, err: "Session introuvable." };
      const cur = getSession(); if (cur && cur.sid === sid) return { ok: false, err: "Impossible de révoquer votre propre session." };
      if (!ss.endedAt) { ss.endedAt = now(); ss.endReason = "Révoquée par " + name(a); save(); audit("Session révoquée", name(user(ss.userId)), `${ss.browser} · ${ss.os}`); }
      return { ok: true };
    },
  };
  function deleteUsers(ids) {
    requireAdmin(); const me = current(); let n = 0, skipped = 0;
    ids.forEach((id) => {
      const u = user(id); if (!u) return;
      if (u.id === me.id || (u.role === "superadmin" && admins().length <= 1)) { skipped++; return; }
      db.users = db.users.filter((x) => x.id !== id); n++;
      (db.sessions || []).forEach((x) => { if (x.userId === id && !x.endedAt) { x.endedAt = now(); x.endReason = "Compte supprimé"; } });
      if (db.cvs) delete db.cvs[id]; // le CV et sa page publique disparaissent avec le compte
      if (db.applications) db.applications = db.applications.filter((a) => a.student_id !== id); // ses candidatures aussi
      audit("Compte supprimé", name(u), u.email);
    });
    save(); return { n, skipped };
  }
  async function resetPassword(id) {
    requireAdmin(); const u = user(id), temp = tempPassword();
    u.pw = await hash(temp, u.salt); u.mustChangePw = true;
    notify(u.email, { kind: "securite", title: "Votre mot de passe a été réinitialisé", body: "Un mot de passe temporaire vous a été attribué : changez-le à la connexion.", link: "#/profil" });
    save();
    audit("Mot de passe réinitialisé", name(u));
    await Mail.deliver({ to: [u.email], subject: "Réinitialisation de votre mot de passe STEP-Up", body: "Un mot de passe temporaire vous a été attribué." }, current());
    return { ok: true, temp };
  }
  async function changePassword(oldPw, newPw) {
    const u = current();
    if (!u) return { ok: false, err: "Session expirée : reconnectez-vous." };
    if (!(await checkPw(oldPw, u))) return { ok: false, err: "Mot de passe actuel incorrect." };
    const issues = pwIssues(newPw); if (issues.length) return { ok: false, err: "Nouveau mot de passe : " + issues.join(", ") + "." };
    u.pw = await hash(newPw, u.salt); u.mustChangePw = false; save(); audit("Mot de passe modifié", name(u));
    return { ok: true };
  }
  function impersonate(id) {
    const a = requireAdmin(), u = user(id);
    if (!u || u.statut !== "actif") return { ok: false, err: "Seul un compte actif peut être ouvert." };
    audit("Connexion en tant que", name(u));
    const s = getSession(); setSession({ userId: u.id, at: now(), impersonator: a.id }, !!localStorage.getItem(SKEY) || s?.remember);
    return { ok: true };
  }
  function stopImpersonating() {
    const s = getSession(); if (!s || !s.impersonator) return;
    setSession({ userId: s.impersonator, at: now() }, !!localStorage.getItem(SKEY));
  }

  /* ── e-mail : adaptateur fournisseur ──
     Chaque utilisateur envoie depuis l'adresse renseignée à l'inscription.
     · Gmail   : OAuth 2.0 (scope gmail.send) → POST gmail.googleapis.com/gmail/v1/users/me/messages/send
     · Autres  : relais SMTP du serveur STEP-Up, avec Reply-To = adresse de l'utilisateur
     Les jetons OAuth restent côté serveur ; le navigateur n'appelle que /api/mail/*. */
  const Mail = {
    async connect(provider) {
      const u = current();
      if (CONFIG.apiBase) { location.href = `${CONFIG.apiBase}/mail/oauth/${provider}/start`; return { ok: true, redirect: true }; }
      await wait(1100);
      u.mail = { provider, connected: true, connectedAt: now() }; save();
      audit("Boîte mail connectée", name(u), PROVIDERS[provider].api);
      return { ok: true };
    },
    disconnect() {
      const u = current(); u.mail = { provider: detectProvider(u.email), connected: false }; save();
      audit("Boîte mail déconnectée", name(u));
    },
    route(sender) { return sender && sender.mail && sender.mail.connected ? sender.mail.provider : "relay"; },
    async deliver(msg, sender) {
      const via = Mail.route(sender);
      if (CONFIG.apiBase) {
        const r = await fetch(`${CONFIG.apiBase}/mail/send`, {
          method: "POST", credentials: "include", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ via, from: sender && sender.email, to: msg.to, subject: msg.subject, text: msg.body }),
        });
        if (!r.ok) throw new Error("Le serveur d’envoi a refusé le message.");
      } else await wait(700);
      return via;
    },
  };

  /* ── messagerie ── */
  // Contrôle d'accès : on ne lit que SA propre boîte (≈ le serveur déduit l'utilisateur de la session, jamais d'un paramètre).
  const mbox = (u) => { const me = current(); return me && (!u || u.id === me.id) ? me : null; };
  const mine = (m, me) => m.to.includes(me.email) || m.from === me.email;
  const Msg = {
    inbox: (u) => { const me = mbox(u); return me ? db.messages.filter((m) => m.to.includes(me.email) && !m.trash.includes(me.email) && !m.gone.includes(me.email)) : []; },
    sent: (u) => { const me = mbox(u); return me ? db.messages.filter((m) => m.from === me.email && !m.trash.includes(me.email) && !m.gone.includes(me.email)) : []; },
    trash: (u) => { const me = mbox(u); return me ? db.messages.filter((m) => mine(m, me) && m.trash.includes(me.email) && !m.gone.includes(me.email)) : []; },
    unread: (u) => { const me = mbox(u); return me ? Msg.inbox(me).filter((m) => !m.read.includes(me.email)).length : 0; },
    get: (id) => { const me = current(); const m = me && db.messages.find((x) => x.id === id); return m && mine(m, me) && !m.gone.includes(me.email) ? m : undefined; },
    async send({ to, subject, body }) {
      const u = current(); if (!u) return { ok: false, err: "Session expirée : reconnectez-vous." };
      const list = to.map((e) => e.trim().toLowerCase()).filter(Boolean);
      const bad = list.filter((e) => !validEmail(e));
      if (!list.length) return { ok: false, err: "Ajoutez au moins un destinataire." };
      if (bad.length) return { ok: false, err: "Adresse invalide : " + bad.join(", ") };
      if (!subject.trim()) return { ok: false, err: "Ajoutez un objet." };
      try {
        const via = await Mail.deliver({ to: list, subject, body }, u);
        const m = { id: uid("m"), from: u.email, to: list, subject: subject.trim(), body, date: now(), read: [u.email], trash: [], gone: [], via, status: "envoyé" };
        db.messages.unshift(m);
        notify(list.filter((e) => e !== u.email), { kind: "message", title: `Nouveau message de ${name(u)}`, body: subject.trim(), link: "#/messages" });
        save();
        return { ok: true, msg: m };
      } catch (e) { return { ok: false, err: e.message }; }
    },
    markRead(id, v = true) { const u = current(), m = Msg.get(id); if (!m) return; m.read = m.read.filter((e) => e !== u.email); if (v) m.read.push(u.email); save(); },
    toTrash(id) { const u = current(), m = Msg.get(id); if (m && !m.trash.includes(u.email)) { m.trash.push(u.email); save(); } },
    restore(id) { const u = current(), m = Msg.get(id); if (m) { m.trash = m.trash.filter((e) => e !== u.email); save(); } },
    destroy(id) { const u = current(), m = Msg.get(id); if (m) { m.gone.push(u.email); save(); } },
  };

  /* ── CV en ligne ──
     Miroir des routes REST (voir docs/cv-module/API.md) :
       CV.mine()          ≈ GET    /api/cv/me
       CV.save(cv)        ≈ PUT    /api/cv/me            (auto-save)
       CV.save(cv,{manual})≈ PUT   /api/cv/me?version=1  (crée une version)
       CV.putPhoto(data)  ≈ POST   /api/cv/me/photo      (multipart)
       CV.setVisibility() ≈ PATCH  /api/cv/me/visibility
       CV.setSlug()       ≈ PATCH  /api/cv/me/slug
       CV.restore(n)      ≈ POST   /api/cv/me/versions/:n/restore
       CV.bySlug(slug)    ≈ GET    /api/public/cv/:slug
     Les photos sont stockées à part (db.photos) et référencées par une URL « photo:<id> ». */
  const CV_KEYS = ["experience", "education", "skills", "languages", "projects", "references"];
  const CV_CONTENT = ["template", "color", "photo_frame", "passport_photo_url", "passport_crop_data", "show_passport_photo", "personal", "sections"];
  const clone = (o) => JSON.parse(JSON.stringify(o));
  const slugify = (s) => String(s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 48) || "cv";
  function uniqueSlug(base, userId) {
    let s = slugify(base), i = 2; const taken = (x) => Object.values(db.cvs).some((c) => c.slug === x && c.user_id !== userId);
    while (taken(s)) s = slugify(base) + "-" + i++;
    return s;
  }
  function blankCV(u) {
    return {
      user_id: u.id, slug: uniqueSlug(`${u.prenom} ${u.nom}`, u.id), is_public: false,
      template: "moderne", color: "#533afd", photo_frame: "rect",
      passport_photo_url: null, passport_crop_data: null, show_passport_photo: true,
      personal: { full_name: `${u.prenom} ${u.nom}`, title: "", summary: "", phone: u.tel || "", email: u.email, city: "Kinshasa", country: "RDC", linkedin: "", github: "", portfolio: "" },
      sections: CV_KEYS.map((key) => ({ key, visible: true, items: [] })),
      version: 0, created_at: now(), updated_at: null, versions: [],
    };
  }
  function seedCVs() {
    db.cvs = db.cvs || {}; db.photos = db.photos || {};
    const g = byEmail("grace.mbuyi@example.com");
    if (!g || db.cvs[g.id]) return;
    const cv = blankCV(g), it = (o) => Object.assign({ id: uid("i"), visible: true }, o);
    Object.assign(cv.personal, { title: "Comptable junior · Sciences économiques", summary: "Jeune diplômée en sciences économiques, formée à la comptabilité générale et aux outils bureautiques avancés. Rigoureuse, à l’aise avec les chiffres et le travail en équipe, je recherche un premier poste en finance d’entreprise.", linkedin: "linkedin.com/in/grace-mbuyi" });
    const S = Object.fromEntries(cv.sections.map((s) => [s.key, s]));
    S.experience.items = [
      it({ role: "Stagiaire comptable", company: "Horizon Finance SA", city: "Kinshasa", start: "2026-02", end: "2026-07", current: false, description: "Saisie et contrôle des pièces comptables.\nRapprochements bancaires mensuels.\nPréparation des déclarations fiscales avec le responsable financier." }),
      it({ role: "Trésorière", company: "Association des étudiants en économie (UNIKIN)", city: "Kinshasa", start: "2024-10", end: "", current: true, description: "Suivi du budget annuel et des cotisations de 300 membres." }),
    ];
    S.education.items = [
      it({ diploma: "Licence en sciences économiques", school: "Université de Kinshasa", city: "Kinshasa", start: "2022-10", end: "2026-07", current: false, description: "Option gestion financière. Mémoire : l’épargne collective (likelemba) à l’ère du mobile money." }),
      it({ diploma: "Programme STEP-Up · Cohorte 1", school: "The Colibri Student", city: "Kinshasa", start: "2027-04", end: "", current: true, description: "Mentorat, ateliers Excel pour l’entreprise et préparation à l’entretien." }),
    ];
    S.skills.items = [it({ name: "Comptabilité générale (OHADA)", level: 4 }), it({ name: "Excel avancé · tableaux croisés", level: 5 }), it({ name: "Analyse financière", level: 3 }), it({ name: "Sage Comptabilité", level: 3 })];
    S.languages.items = [it({ name: "Français", level: "C2 · Bilingue" }), it({ name: "Lingala", level: "Langue maternelle" }), it({ name: "Anglais", level: "B1 · Intermédiaire" })];
    S.projects.items = [it({ title: "Likelemba digital", link: "", date: "2027-03", description: "Application d’épargne collective sécurisée pour les étudiants, publiée dans la vitrine STEP-Up." })];
    S.references.items = [it({ name: "Coordination STEP-Up", role: "Programme STEP-Up", company: "The Colibri Student", contact: "coordination@stepup.example" })];
    cv.is_public = true; cv.version = 1; cv.updated_at = ago(1, 2);
    db.cvs[g.id] = cv;
  }
  const CV = {
    KEYS: CV_KEYS,
    mine() {
      const u = current(); if (!u) return null;
      if (!db.cvs[u.id]) { db.cvs[u.id] = blankCV(u); save(); }
      return clone(db.cvs[u.id]);
    },
    save(cv, { manual = false } = {}) {
      const u = current(); if (!u || cv.user_id !== u.id) return { ok: false, err: "Ce CV n’appartient pas à votre compte." };
      const prev = db.cvs[u.id];
      const next = Object.assign(clone(prev || blankCV(u)), clone(cv), { slug: prev ? prev.slug : cv.slug, is_public: prev ? prev.is_public : false, versions: prev ? prev.versions : [] });
      next.updated_at = now();
      if (manual) {
        next.version = (prev ? prev.version : 0) + 1;
        const snap = { version: next.version, saved_at: next.updated_at };
        CV_CONTENT.forEach((k) => (snap[k] = clone(next[k])));
        next.versions = [snap, ...next.versions].slice(0, 10);
      }
      db.cvs[u.id] = next;
      try { save(); } catch (e) { db.cvs[u.id] = prev; return { ok: false, err: "Espace de stockage du navigateur plein : utilisez une photo plus légère." }; }
      if (manual) audit("CV mis à jour", name(u), "Version " + next.version);
      gcPhotos();
      return { ok: true, cv: clone(next) };
    },
    putPhoto(dataUrl) {
      const id = uid("p"); db.photos[id] = dataUrl;
      try { save(); } catch (e) { delete db.photos[id]; return { ok: false, err: "Image trop lourde pour le stockage du navigateur." }; }
      return { ok: true, url: "photo:" + id };
    },
    photoSrc(url) { if (!url) return null; if (url.startsWith("photo:")) return db.photos[url.slice(6)] || null; return url; },
    setVisibility(pub) {
      const u = current(), cv = db.cvs[u.id]; cv.is_public = !!pub; save();
      audit(pub ? "CV rendu public" : "CV rendu privé", name(u), "/cv/" + cv.slug);
      return { ok: true, cv: clone(cv) };
    },
    setSlug(s) {
      const u = current(), cv = db.cvs[u.id], clean = slugify(s);
      if (clean.length < 3) return { ok: false, err: "3 caractères minimum (lettres, chiffres, tirets)." };
      if (Object.values(db.cvs).some((c) => c.slug === clean && c.user_id !== u.id)) return { ok: false, err: "Cette adresse est déjà prise." };
      cv.slug = clean; save(); return { ok: true, cv: clone(cv) };
    },
    restore(version) {
      const u = current(), cv = db.cvs[u.id], snap = cv && cv.versions.find((v) => v.version === version);
      if (!snap) return { ok: false, err: "Version introuvable." };
      const draft = clone(cv); CV_CONTENT.forEach((k) => (draft[k] = clone(snap[k])));
      return CV.save(draft, { manual: true });
    },
    bySlug(slug) {
      const cv = Object.values(db.cvs || {}).find((c) => c.slug === slug); if (!cv) return null;
      const u = current(), owner = u && u.id === cv.user_id, author = user(cv.user_id);
      if (!author || author.statut === "suspendu") return null;
      if (!cv.is_public && !owner) return { private: true };
      return { cv: clone(cv), owner };
    },
  };
  function gcPhotos() { // supprime les photos qui ne sont plus référencées (ni CV, ni versions)
    const used = new Set();
    Object.values(db.cvs).forEach((c) => { [c, ...c.versions].forEach((x) => { if (x.passport_photo_url && x.passport_photo_url.startsWith("photo:")) used.add(x.passport_photo_url.slice(6)); }); });
    let n = 0; Object.keys(db.photos).forEach((id) => { if (!used.has(id)) { delete db.photos[id]; n++; } });
    if (n) save();
  }

  /* ── Offres et candidatures ──
     Circuit : l'étudiant postule → la Coordination examine (valider / demander un complément / refuser)
     → seules les candidatures validées sont transmises à l'entreprise, qui les traite
     (nouvelle → en examen → entretien → retenue / non retenue).
     Routes équivalentes : voir docs/candidatures/API.md */
  const SYS = "notifications@stepup.example";
  const COORD_ST = { a_examiner: "À examiner", complement: "Complément demandé", validee: "Transmise à l’entreprise", refusee: "Non transmise" };
  const ENT_ST = { nouvelle: "Nouvelle", examen: "En examen", entretien: "Entretien", retenue: "Retenu par l’entreprise", non_retenue: "Non retenue" };
  const CONTRATS = { CDI: "CDI", CDD: "CDD", STAGE_ACA: "Stage académique", STAGE_PRO: "Stage professionnel", PREMIER: "Premier emploi" };
  const CHECKS = { profil: "Profil conforme à l’offre", cv: "CV complet et à jour", lettre: "Lettre de motivation pertinente", eligibilite: "Éligibilité vérifiée (statut, identifiant)" };
  /* ═════════ NOTIFICATIONS (docs/notifications.md) ═════════
     notify(destinataires, { kind, title, body, link, audience }) : cloche locale + diffusion serveur (push FCM).
     audience : "all" ou un rôle (diffusion gérée par le serveur, réservée aux rôles autorisés). */
  const NOTIF_KIND = [
    [/message de /i, "message"],
    [/auditoire|[Cc]hef de promotion/, "valve"],
    [/[Cc]otation|[Rr]ectification/, "cotation"],
    [/[Cc]andidat|[Cc]omplément|[Cc]onvocation|^Entretien|Votre candidature/, "candidature"],
    [/[Rr]endez-vous/, "agenda"],
    [/Cohorte|[Dd]ossier/, "cohorte"],
    [/[Ss]tage|[Cc]ode|[Aa]dmission|[Aa]utorisation/, "stage"],
    [/[Uu]niversité à valider/, "referentiel"],
  ];
  const notifKind = (subject) => (NOTIF_KIND.find(([re]) => re.test(subject)) || [, "systeme"])[1];
  // Extrait lisible d'un message : sans la formule d'appel, premier paragraphe, 180 caractères.
  const excerpt = (body) => { const t = String(body || "").replace(/^Bonjour[^\n]*\n+/, "").split(/\n\s*\n/).find((x) => x.trim()) || ""; const one = t.replace(/\s+/g, " ").trim(); return one.length > 180 ? one.slice(0, 177) + "…" : one; };
  function notify(to, n) {
    const list = [...new Set((Array.isArray(to) ? to : [to]).filter(Boolean).map((e) => String(e).trim().toLowerCase()))];
    if (!list.length && !n.audience) return;
    const me = current(), at = now(), item = { kind: n.kind || "systeme", title: String(n.title || "").slice(0, 140), body: String(n.body || "").slice(0, 500), link: n.link || "#/" };
    let local = n.audience ? db.users.filter((u) => u.statut === "actif" && (n.audience === "all" || u.role === n.audience) && (!me || u.id !== me.id)).map((u) => u.email) : list;
    if (!n.audience && hooks.fanout) local = hooks.fanout(local, item);
    db.notifications = db.notifications || [];
    local.forEach((email) => db.notifications.unshift({ id: uid("n"), to: email, at, read: false, ...item }));
    if (db.notifications.length > 600) db.notifications.length = 600;
    if (window.SUNotify) window.SUNotify.dispatch({ ...item, to: n.audience ? [] : list, audience: n.audience || null });
    window.dispatchEvent(new Event("su:notif"));
  }
  const Notifs = {
    list(u = current()) { return u ? (db.notifications || []).filter((n) => n.to === u.email) : []; },
    unread(u = current()) { return Notifs.list(u).filter((n) => !n.read).length; },
    markRead(ids) { const u = current(); (db.notifications || []).forEach((n) => { if (u && n.to === u.email && (!ids || ids.includes(n.id))) n.read = true; }); save(); },
  };
  function sysMessage(to, subject, body, link) {
    if (!to) return;
    db.messages.unshift({ id: uid("m"), from: SYS, to: [to], subject, body, date: now(), read: [], trash: [], gone: [], via: "relay", status: "envoyé" });
    notify(to, { kind: notifKind(subject), title: subject, body: excerpt(body), link: link || "#/messages" });
  }
  function seedJobs() {
    const ent = (email) => (byEmail(email) || {}).id;
    const hf = ent("rh@horizon-finance.example"), lu = ent("jobs@lumen-telecom.example");
    db.offres = [
      { id: "o1", ref: "EMP-2027-0007", entreprise_id: hf, titre: "Comptable junior", contrat: "CDD", lieu: "Kinshasa", secteur: "Banque et finance", salaire: "650 à 800 USD / mois", limite: "2027-06-30", statut: "publiee",
        desc: "Saisie et contrôle des pièces comptables.\nRapprochements bancaires mensuels.\nPréparation des déclarations fiscales avec le responsable financier.", profil: "Licence en sciences comptables ou économiques. Excel intermédiaire. Rigueur, discrétion. Jeunes diplômés bienvenus." },
      { id: "o2", ref: "EMP-2027-0009", entreprise_id: lu, titre: "Chargé(e) de clientèle digitale", contrat: "CDI", lieu: "Kinshasa", secteur: "Télécoms", salaire: "Selon profil", limite: "2027-07-15", statut: "publiee",
        desc: "Répondre aux clients sur les réseaux sociaux et le chat.\nSuivre les réclamations jusqu’à leur résolution.\nProposer des améliorations du parcours client.", profil: "Excellente expression écrite en français, lingala apprécié. Aisance avec les outils numériques." },
      { id: "o3", ref: "EMP-2027-0012", entreprise_id: hf, titre: "Analyste crédit", contrat: "CDI", lieu: "Kinshasa", secteur: "Banque et finance", salaire: "Selon profil", limite: "2027-07-31", statut: "publiee",
        desc: "Analyse des dossiers de crédit PME.\nNotes de recommandation au comité.", profil: "Master en finance. Maîtrise de l’analyse financière." },
    ];
    const st = (e) => (byEmail(e) || {}).id;
    const g = st("grace.mbuyi@example.com"), p = st("patrick.kabongo@example.com"), j = st("junior.tshibangu@example.com");
    const H = (d, actor, role, action, detail = "") => ({ at: ago(d), actor, role, action, detail });
    const allChecks = { profil: true, cv: true, lettre: true, eligibilite: true };
    const A = (n, o) => Object.assign({ id: "a" + n, ref: "CAN-027-" + pad(n), withdrawn: false, coord: { status: "a_examiner", checklist: {}, note: "", motif: "", message_entreprise: "" }, ent: { status: null, note: "", interview: null } }, o);
    db.applications = [
      A(1, { offer_id: "o1", student_id: g, letter: "Diplômée en sciences économiques, je souhaite mettre ma rigueur au service de votre équipe comptable. Mon stage chez Horizon Finance et les ateliers STEP-Up m’ont formée à la saisie, aux rapprochements bancaires et à Excel.", submitted_at: ago(9),
        coord: { status: "validee", checklist: allChecks, note: "Très bon dossier, stage réussi chez le même employeur.", motif: "", message_entreprise: "Profil solide, déjà connu de vos équipes (stage 2B). Recommandée.", reviewed_at: ago(8), reviewed_by: "Équipe Coordination" },
        ent: { status: "entretien", note: "Bonne lettre. À rencontrer avec le DAF.", interview: { at: (() => { const d = new Date(Date.now() + 2 * 864e5); if (d.getDay() === 0) d.setDate(d.getDate() + 1); if (d.getDay() === 6) d.setDate(d.getDate() + 2); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}T10:00`; })(), mode: "Sur site", lieu: "Siège Horizon Finance, Gombe" }, updated_at: ago(2) },
        history: [H(9, "Grâce Mbuyi", "etudiant", "Candidature envoyée"), H(8, "Équipe Coordination", "coordination", "Validée et transmise"), H(5, "Horizon Finance SA", "entreprise", "Passée en examen"), H(2, "Horizon Finance SA", "entreprise", "Entretien planifié")] }),
      A(2, { offer_id: "o1", student_id: p, letter: "Étudiant finaliste en droit, attiré par la finance d’entreprise, je suis disponible à temps plein dès juillet. Je maîtrise Excel et j’ai suivi l’atelier STEP-Up « Excel pour l’entreprise ».", submitted_at: ago(6),
        coord: { status: "validee", checklist: allChecks, note: "", motif: "", message_entreprise: "Profil juridique, intéressant pour la partie fiscale.", reviewed_at: ago(4), reviewed_by: "Équipe Coordination" },
        ent: { status: "nouvelle", note: "", interview: null, updated_at: ago(4) },
        history: [H(6, "Patrick Kabongo", "etudiant", "Candidature envoyée"), H(4, "Équipe Coordination", "coordination", "Validée et transmise")] }),
      A(3, { offer_id: "o2", student_id: g, letter: "Passionnée de communication numérique, je gère depuis deux ans les réseaux sociaux de l’association des étudiants en économie. J’aime résoudre les problèmes des usagers avec patience et précision.", submitted_at: ago(1),
        history: [H(1, "Grâce Mbuyi", "etudiant", "Candidature envoyée")] }),
      A(4, { offer_id: "o1", student_id: j, letter: "Diplômé en informatique de gestion, je souhaite rejoindre votre service comptable pour automatiser les rapprochements avec Excel et Power Query.", submitted_at: ago(2),
        history: [H(2, "Junior Tshibangu", "etudiant", "Candidature envoyée")] }),
      A(5, { offer_id: "o2", student_id: p, letter: "Je suis intéressé par ce poste.", submitted_at: ago(5),
        coord: { status: "complement", checklist: { eligibilite: true }, note: "Lettre trop courte.", motif: "Votre lettre de motivation est trop courte : précisez vos expériences avec les clients et les outils numériques.", message_entreprise: "", reviewed_at: ago(3), reviewed_by: "Équipe Coordination" },
        history: [H(5, "Patrick Kabongo", "etudiant", "Candidature envoyée"), H(3, "Équipe Coordination", "coordination", "Complément demandé", "Lettre trop courte")] }),
      A(6, { offer_id: "o2", student_id: j, letter: "Habitué aux outils numériques et au support utilisateur (2 ans de dépannage informatique au campus), je souhaite accompagner les clients de Lumen Télécom.", submitted_at: ago(7),
        coord: { status: "validee", checklist: allChecks, note: "", motif: "", message_entreprise: "Bon profil technique, à l’aise à l’écrit.", reviewed_at: ago(6), reviewed_by: "Équipe Coordination" },
        ent: { status: "examen", note: "", interview: null, updated_at: ago(3) },
        history: [H(7, "Junior Tshibangu", "etudiant", "Candidature envoyée"), H(6, "Équipe Coordination", "coordination", "Validée et transmise"), H(3, "Lumen Télécom", "entreprise", "Passée en examen")] }),
    ];
  }
  const canCoord = (u) => u && (u.role === "coordination" || u.role === "superadmin");
  function appView(a) {
    const o = db.offres.find((x) => x.id === a.offer_id) || {}, s = user(a.student_id), e = user(o.entreprise_id);
    const sc = a.stage_code_id && (db.stageCodes || []).find((x) => x.id === a.stage_code_id);
    return Object.assign(clone(a), { stage_code: sc ? { id: sc.id, code: sc.code, status: sc.status, uses: sc.current_uses, max: sc.max_uses, university: (Ref.university(sc.university_id) || {}).name } : null, offer: clone(o), student: s ? { id: s.id, name: name(s), prenom: s.prenom, nom: s.nom, email: s.email, tel: s.tel, univ: s.univ, suId: s.suId, statut: s.statut, role: s.role } : null, entreprise: e ? { id: e.id, name: name(e), email: e.email } : null });
  }
  function push(a, action, detail = "") { const u = current(); a.history.push({ at: now(), actor: who(u), role: u.role, action, detail }); }
  const Jobs = {
    COORD_ST, ENT_ST, CHECKS, SYS,
    offers() {
      const today = new Date().toISOString().slice(0, 10);
      return db.offres.filter((o) => o.statut === "publiee" && (!o.limite || o.limite >= today)).map((o) => Object.assign(clone(o), { entreprise: name(user(o.entreprise_id)) || "Entreprise partenaire" }));
    },
    /* étudiant */
    mine() { const u = current(); return db.applications.filter((a) => a.student_id === u.id).map(appView).sort((x, y) => y.submitted_at.localeCompare(x.submitted_at)); },
    apply(offerId, letter, code) {
      const u = current(); if (!u || u.role !== "etudiant") return { ok: false, err: "Seuls les comptes étudiants peuvent postuler." };
      const o = db.offres.find((x) => x.id === offerId && x.statut === "publiee" && (!x.limite || x.limite >= new Date().toISOString().slice(0, 10))); if (!o) return { ok: false, err: "Cette offre n’est plus disponible (clôturée ou date limite dépassée)." };
      if (db.applications.some((a) => a.offer_id === offerId && a.student_id === u.id && !a.withdrawn)) return { ok: false, err: "Vous avez déjà postulé à cette offre." };
      if (String(letter).trim().length < 100) return { ok: false, err: "Votre lettre doit contenir au moins 100 caractères." };
      // Stage académique : code d'autorisation obligatoire (vaut lettre de stage, 2 entreprises maximum)
      let sc = null;
      if (o.contrat === "STAGE_ACA") {
        const v = Stage.verify(code, o.entreprise_id); if (v.state !== "ok") return { ok: false, err: v.msg, field: "code" };
        sc = db.stageCodes.find((x) => x.id === v.id);
      }
      const n = db.applications.reduce((m, a) => Math.max(m, +a.ref.split("-")[2] || 0), 0) + 1;
      const a = { id: uid("a"), ref: "CAN-027-" + pad(n), offer_id: offerId, student_id: u.id, letter: letter.trim(), submitted_at: now(), withdrawn: false,
        coord: { status: "a_examiner", checklist: {}, note: "", motif: "", message_entreprise: "" }, ent: { status: null, note: "", interview: null }, history: [] };
      push(a, "Candidature envoyée"); db.applications.push(a);
      if (sc) {
        const uni = Ref.university(sc.university_id) || {};
        sc.current_uses += 1; sc.uses.push({ application_id: a.id, offer_id: o.id, entreprise_id: o.entreprise_id, at: now() });
        a.stage_code_id = sc.id;
        Object.assign(a.coord, { status: "validee", checklist: { profil: true, cv: true, lettre: true, eligibilite: true }, reviewed_at: now(), reviewed_by: `Code ${sc.code} (${uni.sigle || uni.name})`,
          message_entreprise: `Stage académique autorisé par ${uni.name} : le code ${sc.code} vaut lettre officielle de stage. Étape Coordination validée automatiquement.` });
        a.ent = { status: "nouvelle", note: "", interview: null, updated_at: now() };
        push(a, "Étape Coordination validée par code de stage académique", `${sc.code} · utilisation ${sc.current_uses}/${sc.max_uses}`);
        const e = user(o.entreprise_id);
        sysMessage(e && e.email, `Candidature de stage académique · ${o.titre}`, `${name(u)} postule à « ${o.titre} » avec le code d’autorisation ${sc.code} délivré par ${uni.name}.\nCe code vaut lettre officielle de stage académique.\n\nÀ traiter dans votre espace > Candidatures reçues.`);
        sysMessage(u.email, `Candidature envoyée · ${o.titre}`, `Bonjour ${u.prenom},\n\nVotre code ${sc.code} a été accepté : votre candidature est transmise directement à ${name(e)}.\nUtilisations du code : ${sc.current_uses} sur ${sc.max_uses}.\n\nL’équipe STEP-Up`);
      } else sysMessage("coordination@stepup.example", `Nouvelle candidature à examiner · ${o.titre}`, `${name(u)} a postulé à l’offre ${o.ref} (${o.titre}).\nRéférence : ${a.ref}.\n\nÀ examiner dans l’espace Coordination > Candidatures.`);
      save(); return { ok: true, app: appView(a), auto: !!sc };
    },
    resubmit(id, letter) {
      const u = current(), a = db.applications.find((x) => x.id === id && x.student_id === u.id);
      if (!a || a.coord.status !== "complement") return { ok: false, err: "Cette candidature ne peut pas être modifiée." };
      if (String(letter).trim().length < 100) return { ok: false, err: "Votre lettre doit contenir au moins 100 caractères." };
      a.letter = letter.trim(); a.coord.status = "a_examiner"; a.coord.motif = ""; push(a, "Complément envoyé");
      sysMessage("coordination@stepup.example", `Complément reçu · ${a.ref}`, `${name(u)} a complété sa candidature ${a.ref}.`);
      save(); return { ok: true };
    },
    withdraw(id) {
      const u = current(), a = db.applications.find((x) => x.id === id && x.student_id === u.id);
      if (!a || a.withdrawn || ["retenue", "non_retenue"].includes(a.ent.status) || a.coord.status === "refusee") return { ok: false, err: "Cette candidature ne peut plus être retirée." };
      a.withdrawn = true; push(a, "Candidature retirée par l’étudiant"); save(); return { ok: true };
    },
    /* coordination */
    forCoord() { if (!canCoord(current())) return []; return db.applications.map(appView).sort((x, y) => y.submitted_at.localeCompare(x.submitted_at)); },
    review(id, decision, { checklist = {}, note = "", motif = "", message = "" } = {}) {
      const u = current(); if (!canCoord(u)) return { ok: false, err: "Action réservée à la Coordination." };
      const a = db.applications.find((x) => x.id === id); if (!a) return { ok: false, err: "Candidature introuvable." };
      if (a.withdrawn) return { ok: false, err: "L’étudiant a retiré cette candidature." };
      if (a.coord.status === "validee") return { ok: false, err: "Déjà transmise à l’entreprise." };
      if (!["validee", "complement", "refusee"].includes(decision)) return { ok: false, err: "Décision inconnue." };
      if (decision !== "validee" && !motif.trim()) return { ok: false, err: "Indiquez un motif pour l’étudiant." };
      const o = db.offres.find((x) => x.id === a.offer_id), s = user(a.student_id), e = user(o.entreprise_id);
      Object.assign(a.coord, { status: decision, checklist, note, motif: motif.trim(), message_entreprise: message.trim(), reviewed_at: now(), reviewed_by: who(u) });
      if (decision === "validee") {
        a.ent = { status: "nouvelle", note: "", interview: null, updated_at: now() };
        push(a, "Validée et transmise", message.trim());
        sysMessage(s && s.email, `Candidature transmise · ${o.titre}`, `Bonjour ${s.prenom},\n\nLa Coordination STEP-Up a validé votre candidature ${a.ref} et l’a transmise à ${name(e)}.\nVous serez informé(e) de la suite directement dans votre espace.\n\nL’équipe STEP-Up`);
        sysMessage(e && e.email, `Nouvelle candidature vérifiée · ${o.titre}`, `Bonjour,\n\nLa Coordination STEP-Up vous transmet la candidature de ${name(s)} pour l’offre ${o.ref} (${o.titre}).${message.trim() ? "\n\nMot de la Coordination : " + message.trim() : ""}\n\nÀ traiter dans votre espace > Candidatures.`);
      } else {
        push(a, decision === "complement" ? "Complément demandé" : "Refusée par la Coordination", motif.trim());
        sysMessage(s && s.email, decision === "complement" ? `Complément demandé · ${o.titre}` : `Candidature non transmise · ${o.titre}`,
          `Bonjour ${s.prenom},\n\n${decision === "complement" ? "Avant de transmettre votre candidature " + a.ref + ", la Coordination vous demande un complément :" : "Votre candidature " + a.ref + " n’a pas été transmise à l’entreprise :"}\n${motif.trim()}\n\n${decision === "complement" ? "Complétez-la depuis votre espace > Offres et candidatures." : "N’hésitez pas à postuler à d’autres offres."}\n\nL’équipe STEP-Up`);
      }
      audit("Candidature " + (decision === "validee" ? "transmise" : decision === "complement" ? "à compléter" : "refusée"), `${a.ref} · ${name(s)}`, o.titre);
      save(); return { ok: true };
    },
    saveCoordNote(id, note, checklist) { if (!canCoord(current())) return; const a = db.applications.find((x) => x.id === id); if (a) { a.coord.note = note; if (checklist) a.coord.checklist = checklist; save(); } },
    /* entreprise */
    forEntreprise() {
      const u = current(); if (!u || u.role !== "entreprise") return [];
      const mine = new Set(db.offres.filter((o) => o.entreprise_id === u.id).map((o) => o.id));
      return db.applications.filter((a) => mine.has(a.offer_id) && a.coord.status === "validee").map(appView).sort((x, y) => (y.coord.reviewed_at || "").localeCompare(x.coord.reviewed_at || ""));
    },
    myOffers() { const u = current(); return db.offres.filter((o) => o.entreprise_id === u.id).map(clone); },
    /* « Entretien » et « Retenu par l'entreprise » exigent un rendez-vous (créneau vérifié, lieu précis, note de convocation) */
    entUpdate(id, status, { note, appointment, message } = {}) {
      const u = current(), a = db.applications.find((x) => x.id === id), o = a && db.offres.find((x) => x.id === a.offer_id);
      if (!a || !u || u.role !== "entreprise" || o.entreprise_id !== u.id || a.coord.status !== "validee") return { ok: false, err: "Candidature introuvable." };
      if (a.withdrawn) return { ok: false, err: "Le candidat a retiré sa candidature." };
      if (note !== undefined) a.ent.note = note;
      if (status && (status !== a.ent.status || appointment)) {
        if (!ENT_ST[status]) return { ok: false, err: "Statut inconnu." };
        const s = user(a.student_id);
        let rdv = null;
        if (status === "entretien" || status === "retenue") {
          const kind = status === "retenue" ? "convocation" : "entretien";
          const chk = Agenda.check(appointment, o.entreprise_id, a.student_id, a.id, kind);
          if (!chk.ok) return chk;
          rdv = Agenda.book(a, o, kind, appointment);
        }
        const prev = a.ent.status;
        a.ent.status = status; a.ent.updated_at = now();
        const label = { examen: "Passée en examen", entretien: prev === "entretien" ? "Entretien reprogrammé" : "Entretien planifié", retenue: prev === "retenue" ? "Convocation modifiée" : "Retenu par l’entreprise · convocation envoyée", non_retenue: "Candidature non retenue", nouvelle: "Remise en « Nouvelle »" }[status];
        push(a, label, rdv ? Agenda.summary(rdv) : (message || ""));
        const sayFn = {
          entretien: () => `${name(u)} vous invite à un entretien pour le poste « ${o.titre} ».\n\n${Agenda.recap(rdv)}`,
          retenue: () => `Bonne nouvelle : ${name(u)} a retenu votre candidature pour le poste « ${o.titre} ».\nVous êtes convoqué(e) :\n\n${Agenda.recap(rdv)}\n\nLa Coordination STEP-Up vous accompagnera pour la convention.`,
          non_retenue: () => `${name(u)} n’a pas retenu votre candidature pour le poste « ${o.titre} ».${message ? "\n\nMessage de l’entreprise : " + message : ""}\n\nContinuez : d’autres offres vous attendent sur STEP-Up.`,
        }[status];
        const say = sayFn && sayFn();
        if (say) sysMessage(s && s.email, `${status === "retenue" ? "Convocation" : status === "entretien" ? "Entretien" : "Votre candidature"} · ${o.titre}`, `Bonjour ${s.prenom},\n\n${say}\n\nLe rendez-vous figure dans votre agenda STEP-Up.\n\nL’équipe STEP-Up`);
        if (rdv) sysMessage(u.email, `Confirmation · rendez-vous ${a.ref}`, `Rendez-vous enregistré dans votre agenda STEP-Up avec ${name(s)} (« ${o.titre} »).\n\n${Agenda.recap(rdv)}`);
        if (status === "retenue") sysMessage("coordination@stepup.example", `Candidat retenu · ${a.ref}`, `${name(u)} a retenu ${name(s)} pour « ${o.titre} ».\n\n${Agenda.recap(rdv)}\n\nPréparer la convention tripartite.`);
        if (status === "retenue" && prev !== "retenue") {
          if (a.stage_code_id) Stage.lock(a); // admission en stage académique : code définitivement verrouillé
          if (o.contrat === "STAGE_ACA" || o.contrat === "STAGE_PRO") Interns.fromApplication(a, o, rdv);
        }
      }
      save(); return { ok: true, app: appView(a) };
    },
    /* ── offres : création, modification, publication, clôture (espace entreprise) ── */
    CONTRATS,
    offerIssues(o) {
      const I = [];
      if (!String(o.titre || "").trim()) I.push("titre du poste");
      if (!CONTRATS[o.contrat]) I.push("type de contrat");
      if (String(o.desc || "").trim().length < 50) I.push("description (50 caractères minimum)");
      if (!Ref.level(o.niveau_min)) I.push("niveau d’étude minimum");
      if (!(o.filieres || []).length) I.push("au moins une filière ciblée");
      if (!Ref.country(o.pays)) I.push("pays");
      if (!String(o.ville || "").trim()) I.push("ville");
      if (!/^\d{4}-\d{2}-\d{2}$/.test(o.limite || "")) I.push("date limite");
      else if (o.limite < new Date().toISOString().slice(0, 10)) I.push("date limite future");
      return I;
    },
    saveOffer(data, publish = false) {
      const u = current(); if (!u || u.role !== "entreprise") return { ok: false, err: "Action réservée aux entreprises." };
      let o = data.id && db.offres.find((x) => x.id === data.id);
      if (o && o.entreprise_id !== u.id) return { ok: false, err: "Offre introuvable." };
      if (o && o.statut === "cloturee") return { ok: false, err: "Une offre clôturée ne peut plus être modifiée. Dupliquez-la." };
      if (!String(data.titre || "").trim()) return { ok: false, err: "Indiquez au moins le titre du poste." };
      const fields = ["titre", "contrat", "desc", "profil", "niveau_min", "filieres", "pays", "ville", "limite", "salaire"];
      const clean = {}; fields.forEach((k) => (clean[k] = k === "filieres" ? (data.filieres || []).map((f) => Ref.addField(f).name) : String(data[k] ?? "").trim()));
      if (clean.pays && clean.ville) Ref.addCity(clean.pays, clean.ville);
      const target = Object.assign({}, o || {}, clean);
      if (publish || (o && o.statut === "publiee")) { const I = Jobs.offerIssues(target); if (I.length) return { ok: false, err: "Pour publier, complétez : " + I.join(", ") + "." }; }
      if (!o) {
        const n = db.offres.reduce((m, x) => Math.max(m, +String(x.ref).split("-")[2] || 0), 0) + 1;
        o = { id: uid("o"), ref: "EMP-2027-" + pad(n), entreprise_id: u.id, statut: "brouillon", created_at: now() };
        db.offres.push(o);
      }
      Object.assign(o, clean, { updated_at: now() });
      if (publish && o.statut !== "publiee") { o.statut = "publiee"; o.published_at = now(); audit("Offre publiée", o.ref, o.titre); }
      save(); return { ok: true, offer: clone(o) };
    },
    setOfferStatus(id, statut) {
      const u = current(), o = db.offres.find((x) => x.id === id && x.entreprise_id === (u && u.id));
      if (!o) return { ok: false, err: "Offre introuvable." };
      if (statut === "publiee") { const I = Jobs.offerIssues(o); if (I.length) return { ok: false, err: "Pour publier, complétez : " + I.join(", ") + "." }; o.published_at = now();
        notify([], { audience: "etudiant", kind: "offre", title: `Nouvelle offre · ${o.titre}`, body: `${name(u)} · ${o.contrat}${o.lieu ? " · " + o.lieu : ""}`, link: "#/emplois" }); }
      if (statut === "cloturee") o.closed_at = now();
      if (statut === "brouillon" && db.applications.some((a) => a.offer_id === id)) return { ok: false, err: "Cette offre a déjà reçu des candidatures : clôturez-la plutôt." };
      o.statut = statut; o.updated_at = now(); audit(statut === "publiee" ? "Offre publiée" : statut === "cloturee" ? "Offre clôturée" : "Offre repassée en brouillon", o.ref, o.titre);
      save(); return { ok: true };
    },
    deleteOffer(id) {
      const u = current(), o = db.offres.find((x) => x.id === id && x.entreprise_id === (u && u.id));
      if (!o || o.statut !== "brouillon" || db.applications.some((a) => a.offer_id === id)) return { ok: false, err: "Seul un brouillon sans candidature peut être supprimé." };
      db.offres = db.offres.filter((x) => x.id !== id); save(); return { ok: true };
    },
    offerStats(id) { const L = db.applications.filter((a) => a.offer_id === id && !a.withdrawn); return { total: L.length, transmises: L.filter((a) => a.coord.status === "validee").length, retenues: L.filter((a) => a.ent.status === "retenue").length }; },
    /* CV joint : lisible par l'étudiant, la Coordination, et l'entreprise destinataire après validation */
    cvFor(id) {
      const u = current(), a = db.applications.find((x) => x.id === id); if (!a || !u) return null;
      const o = db.offres.find((x) => x.id === a.offer_id);
      const ok = !!u && (u.id === a.student_id || canCoord(u) || (u.role === "entreprise" && o.entreprise_id === u.id && a.coord.status === "validee"));
      if (!ok || !db.cvs[a.student_id]) return null;
      return clone(db.cvs[a.student_id]);
    },
    counts() {
      const u = current(); if (!u) return 0;
      if (canCoord(u)) return db.applications.filter((a) => !a.withdrawn && a.coord.status === "a_examiner").length;
      if (u.role === "entreprise") return Jobs.forEntreprise().filter((a) => !a.withdrawn && a.ent.status === "nouvelle").length;
      if (u.role === "etudiant") return db.applications.filter((a) => a.student_id === u.id && !a.withdrawn && a.coord.status === "complement").length;
      return 0;
    },
    /* statut lisible côté étudiant */
    studentStatus(a) {
      if (a.withdrawn) return { label: a.closed_reason ? "Clôturée (code de stage verrouillé)" : "Retirée", tone: "neutral", step: 0 };
      if (a.coord.status === "a_examiner") return { label: "En vérification par la Coordination", tone: "warn", step: 1 };
      if (a.coord.status === "complement") return { label: "Complément demandé", tone: "info", step: 1 };
      if (a.coord.status === "refusee") return { label: "Non transmise", tone: "err", step: 1 };
      const m = { nouvelle: ["Transmise à l’entreprise", "ok", 2], examen: ["En cours d’examen", "info", 3], entretien: ["Entretien planifié", "info", 4], retenue: ["Retenue", "ok", 5], non_retenue: ["Non retenue", "err", 5] }[a.ent.status] || ["Transmise", "ok", 2];
      return { label: m[0], tone: m[1], step: m[2] };
    },
  };

  /* ═════════ RÉFÉRENTIELS : pays, villes, universités, niveaux, filières ═════════
     Données statiques : js/ref-data.js (seeder). Données vivantes (db) : universités
     proposées via « Autre », filières ajoutées, villes saisies. */
  const SD = window.SUData || { countries: [], cities: {}, levels: [], promotions: [], fields: [], universities: [] };
  const fold = (s) => String(s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[’']/g, " ").replace(/[^a-z0-9]+/g, " ").trim();
  function normalizeLabel(raw) {
    const s = String(raw || "").replace(/\s+/g, " ").replace(/^[\s,.;:-]+|[\s,.;:-]+$/g, "").trim();
    if (!s) return "";
    const words = s.split(" ").map((w, i) => (/^[A-Z0-9&]{2,6}$/.test(w) ? w : i === 0 ? w.charAt(0).toUpperCase() + w.slice(1).toLowerCase() : w.toLowerCase()));
    return words.join(" ").replace(/\bd ([aeiouéèh])/gi, "d’$1").replace(/'/g, "’");
  }
  function seedRef() {
    db.universities = SD.universities.map((u) => Object.assign(clone(u), { created_at: ago(60) }));
    if (!db.universities.some((x) => x.id === "un21")) db.universities.push({ id: "un21", name: "Institut Supérieur Pédagogique de la Gombe", sigle: "ISP Gombe", country: "CD", city: "Kinshasa", type: "public",
      address: { avenue: "", numero: "", commune: "Gombe" }, website: "", status: "en_attente_validation", created_by: (byEmail("ruth.ilunga@example.com") || {}).id || null, created_at: ago(2) });
    db.fields = SD.fields.map((n, i) => ({ id: "f" + (i + 1), name: n, key: fold(n), source: "referentiel", uses: 0 }));
    db.fields.push({ id: "f" + (SD.fields.length + 1), name: "Fintech et monnaie mobile", key: fold("Fintech et monnaie mobile"), source: "utilisateur", uses: 1, created_at: ago(3) });
    db.customCities = {};
    const map = { "Université de Kinshasa": "un1", UNIKIN: "un1", "Université Protestante au Congo": "un2", "ISC Kinshasa": "un5", ISTA: "un6" };
    db.users.forEach((u) => {
      if (u.role === "etudiant") Object.assign(u, { pays: u.pays || "CD", ville: u.ville || "Kinshasa", university_id: u.university_id || map[u.univ] || null });
      if (u.role === "entreprise") Object.assign(u, { pays: u.pays || "CD", ville: u.ville || "Kinshasa", adresse: u.adresse || "" });
    });
    const hf = byEmail("rh@horizon-finance.example"); if (hf && !hf.adresse) hf.adresse = "Boulevard du 30 Juin, Gombe, Kinshasa";
    const lu = byEmail("jobs@lumen-telecom.example"); if (lu && !lu.adresse) lu.adresse = "Avenue de la Justice, Gombe, Kinshasa";
    const g = byEmail("grace.mbuyi@example.com"); if (g) Object.assign(g, { niveau: "bac5", filiere: "Sciences économiques" });
    const p = byEmail("patrick.kabongo@example.com"); if (p) Object.assign(p, { niveau: "bac3", filiere: "Droit privé et judiciaire" });
    const j = byEmail("junior.tshibangu@example.com"); if (j) Object.assign(j, { niveau: "bac3", filiere: "Informatique de gestion" });
  }
  const Ref = {
    fold, normalizeLabel,
    countries: () => SD.countries,
    country: (iso) => SD.countries.find((c) => c.iso === iso) || null,
    cities(iso) { const base = SD.cities[iso] || []; const extra = ((db.customCities || {})[iso] || []).filter((c) => !base.some((b) => fold(b) === fold(c))); return [...base, ...extra]; },
    addCity(iso, raw) {
      const name = normalizeLabel(raw).replace(/(^|[\s-])([a-zà-ÿ])/g, (m, a, b) => a + b.toUpperCase()); // Villes : majuscule à chaque mot
      if (!iso || !name) return null;
      const hit = Ref.cities(iso).find((c) => fold(c) === fold(name)); if (hit) return hit;
      db.customCities = db.customCities || {}; (db.customCities[iso] = db.customCities[iso] || []).push(name); save(); return name;
    },
    levels: () => SD.levels, level: (id) => SD.levels.find((l) => l.id === id) || null, promotions: () => SD.promotions,
    universities({ includePending = false } = {}) {
      const u = current();
      return (db.universities || []).filter((x) => x.status === "validee" || (includePending && x.status === "en_attente_validation") || (x.status === "en_attente_validation" && u && x.created_by === u.id));
    },
    university: (id) => (db.universities || []).find((x) => x.id === id) || null,
    proposeUniversity(d, by) {
      const name = String(d.name || "").replace(/\s+/g, " ").trim();
      if (name.length < 4) return { ok: false, err: "Indiquez le nom complet de l’établissement." };
      if (!Ref.country(d.country)) return { ok: false, err: "Choisissez le pays de l’établissement." };
      if (!String(d.city || "").trim()) return { ok: false, err: "Indiquez la ville de l’établissement." };
      if (!String((d.address || {}).commune || "").trim() || !String((d.address || {}).avenue || "").trim()) return { ok: false, err: "Adresse : avenue et commune/quartier sont obligatoires." };
      const dup = db.universities.find((x) => x.status !== "rejetee" && x.country === d.country && (fold(x.name) === fold(name) || (d.sigle && x.sigle && fold(x.sigle) === fold(d.sigle))));
      if (dup) return { ok: true, id: dup.id, existing: true };
      Ref.addCity(d.country, d.city);
      const u = { id: uid("un"), name, sigle: String(d.sigle || "").trim(), country: d.country, city: normalizeLabel(d.city), type: d.type || "",
        address: { avenue: String(d.address.avenue || "").trim(), numero: String(d.address.numero || "").trim(), commune: String(d.address.commune || "").trim() },
        website: String(d.website || "").trim(), status: "en_attente_validation", created_by: by || (current() || {}).id || null, created_at: now() };
      db.universities.push(u);
      sysMessage("admin@stepup.example", `Université à valider · ${u.name}`, `Un utilisateur a ajouté « ${u.name} » (${u.city}, ${Ref.country(u.country).name}).\nÀ valider dans Administration > Référentiels.`);
      save(); return { ok: true, id: u.id };
    },
    reviewUniversity(id, decision, { mergeInto, edits } = {}) {
      requireAdmin(); const u = Ref.university(id); if (!u) return { ok: false, err: "Établissement introuvable." };
      if (edits) Object.assign(u, edits);
      if (decision === "merge") {
        const t = Ref.university(mergeInto); if (!t || t.id === id) return { ok: false, err: "Choisissez l’établissement de destination." };
        db.users.forEach((x) => { if (x.university_id === id) x.university_id = t.id; });
        (db.cohorte ? db.cohorte.dossiers : []).forEach((dd) => { if (dd.form.B && dd.form.B.university_id === id) dd.form.B.university_id = t.id; });
        db.universities = db.universities.filter((x) => x.id !== id); audit("Université fusionnée", u.name, "→ " + t.name);
      } else { u.status = decision; u.reviewed_at = now(); audit(decision === "validee" ? "Université validée" : "Université rejetée", u.name); }
      save(); return { ok: true };
    },
    usage(id) { return db.users.filter((x) => x.university_id === id).length + (db.cohorte ? db.cohorte.dossiers.filter((d) => d.form.B && d.form.B.university_id === id).length : 0); },
    fields: () => db.fields || [],
    addField(raw) {
      const name = normalizeLabel(raw); if (!name) return { name: "" };
      const key = fold(name), hit = db.fields.find((f) => f.key === key);
      if (hit) { hit.uses = (hit.uses || 0) + 1; save(); return { name: hit.name, created: false }; }
      const f = { id: uid("f"), name, key, source: "utilisateur", uses: 1, created_at: now() }; db.fields.push(f); save();
      return { name, created: true };
    },
    mergeField(id, intoId) {
      requireAdmin(); const f = db.fields.find((x) => x.id === id), t = db.fields.find((x) => x.id === intoId); if (!f || !t) return { ok: false };
      db.users.forEach((u) => { if (u.filiere === f.name) u.filiere = t.name; });
      db.offres.forEach((o) => { o.filieres = [...new Set((o.filieres || []).map((x) => (x === f.name ? t.name : x)))]; });
      db.fields = db.fields.filter((x) => x.id !== id); audit("Filière fusionnée", f.name, "→ " + t.name); save(); return { ok: true };
    },
    removeField(id) { requireAdmin(); const f = db.fields.find((x) => x.id === id); db.fields = db.fields.filter((x) => x.id !== id); audit("Filière supprimée", f ? f.name : id); save(); },
    flag: (iso) => (iso && iso.length === 2 ? String.fromCodePoint(...[...iso.toUpperCase()].map((c) => 127397 + c.charCodeAt(0))) : ""),
  };

  /* ═════════ AGENDA : rendez-vous partagés entreprise / candidat ═════════ */
  const toMin = (t) => { const m = /^(\d{2}):(\d{2})$/.exec(t || ""); return m ? +m[1] * 60 + +m[2] : NaN; };
  const Agenda = {
    HOURS: { from: "07:00", to: "20:00" },
    check(p, entId, stuId, appId, kind) {
      if (!p) return { ok: false, err: "Choisissez un créneau dans le calendrier." };
      if (!/^\d{4}-\d{2}-\d{2}$/.test(p.date || "")) return { ok: false, err: "Choisissez une date." };
      const s = toMin(p.start), e = toMin(p.end);
      if (isNaN(s) || isNaN(e)) return { ok: false, err: "Indiquez l’heure de début et de fin." };
      if (e <= s) return { ok: false, err: "L’heure de fin doit être après l’heure de début." };
      if (e - s < 15) return { ok: false, err: "Durée minimale : 15 minutes." };
      if (s < toMin(Agenda.HOURS.from) || e > toMin(Agenda.HOURS.to)) return { ok: false, err: "Créneau hors des heures d’ouverture (07:00 – 20:00)." };
      if (new Date(`${p.date}T${p.start}`) <= new Date()) return { ok: false, err: "Le rendez-vous doit être dans le futur." };
      const clash = Agenda.busy(p.date, entId, stuId, appId, kind).find((b) => s < toMin(b.end) && e > toMin(b.start));
      if (clash) return { ok: false, err: `Créneau indisponible : ${clash.who === "candidat" ? "le candidat" : "votre agenda"} a déjà « ${clash.label} » de ${clash.start} à ${clash.end}.`, clash };
      if (p.mode === "visio") { if (!/^https?:\/\/\S+\.\S+/.test(p.lien || "")) return { ok: false, err: "Indiquez un lien de visioconférence valide (https://…)." }; }
      else {
        if (String(p.adresse || "").trim().length < 8) return { ok: false, err: "Indiquez l’adresse précise du lieu de rendez-vous." };
        if (!String(p.contact || "").trim()) return { ok: false, err: "Indiquez la personne à contacter sur place." };
      }
      if (String(p.note || "").trim().length < 20) return { ok: false, err: "La note de convocation est obligatoire (20 caractères minimum)." };
      return { ok: true };
    },
    busy(date, entId, stuId, ignoreAppId, ignoreKind) {
      return (db.appointments || []).filter((a) => a.status === "confirme" && a.date === date && (a.entreprise_id === entId || a.student_id === stuId) && !(a.application_id === ignoreAppId && a.kind === ignoreKind))
        .map((a) => ({ id: a.id, start: a.start, end: a.end, who: a.entreprise_id === entId ? "entreprise" : "candidat", label: a.kind === "convocation" ? "Convocation" : "Entretien", mine: a.entreprise_id === entId }));
    },
    book(app, o, kind, p) {
      db.appointments = db.appointments || [];
      db.appointments.forEach((x) => { if (x.application_id === app.id && x.kind === kind && x.status === "confirme") { x.status = "remplace"; x.updated_at = now(); } });
      const r = { id: uid("rdv"), kind, application_id: app.id, entreprise_id: o.entreprise_id, student_id: app.student_id, offer_id: o.id,
        date: p.date, start: p.start, end: p.end, mode: p.mode === "visio" ? "visio" : "site",
        lieu: p.mode === "visio" ? { lien: p.lien.trim() } : { adresse: p.adresse.trim(), salle: String(p.salle || "").trim(), contact: p.contact.trim(), contact_tel: String(p.contact_tel || "").trim() },
        note: p.note.trim(), status: "confirme", created_at: now(), created_by: (current() || {}).id };
      db.appointments.push(r);
      app.ent.appointment_id = r.id; app.ent.interview = { at: `${r.date}T${r.start}`, end: r.end, mode: r.mode === "visio" ? "Visioconférence" : "Sur site", lieu: r.mode === "visio" ? r.lieu.lien : [r.lieu.adresse, r.lieu.salle].filter(Boolean).join(" · "), kind };
      return r;
    },
    when(r) { return `${new Date(r.date + "T12:00").toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long", year: "numeric" })}, ${r.start} – ${r.end}`; },
    summary(r) { return `${Agenda.when(r)} · ${r.mode === "visio" ? "Visioconférence" : r.lieu.adresse}`; },
    recap(r) {
      const L = [`📅 ${Agenda.when(r)}`];
      if (r.mode === "visio") L.push(`💻 Visioconférence : ${r.lieu.lien}`);
      else { L.push(`📍 ${r.lieu.adresse}${r.lieu.salle ? " · " + r.lieu.salle : ""}`); L.push(`👤 Contact sur place : ${r.lieu.contact}${r.lieu.contact_tel ? " (" + r.lieu.contact_tel + ")" : ""}`); }
      L.push(`\nNote de convocation :\n${r.note}`); return L.join("\n");
    },
    view(r) {
      const a = db.applications.find((x) => x.id === r.application_id) || {}, o = db.offres.find((x) => x.id === r.offer_id) || {};
      return Object.assign(clone(r), { student: name(user(r.student_id)) || "Compte supprimé", student_email: (user(r.student_id) || {}).email, entreprise: name(user(r.entreprise_id)), offer: o.titre, ref: a.ref });
    },
    mine() {
      const u = current(); if (!u) return [];
      return (db.appointments || []).filter((r) => r.status !== "remplace" && (canCoord(u) || r.entreprise_id === u.id || r.student_id === u.id)).map(Agenda.view).sort((x, y) => (x.date + x.start).localeCompare(y.date + y.start));
    },
    cancel(id, motif) {
      const u = current(), r = (db.appointments || []).find((x) => x.id === id);
      if (!r || !(r.entreprise_id === u.id || canCoord(u))) return { ok: false, err: "Rendez-vous introuvable." };
      if (!String(motif || "").trim()) return { ok: false, err: "Indiquez le motif de l’annulation." };
      r.status = "annule"; r.cancel_motif = motif.trim(); r.updated_at = now();
      const a = db.applications.find((x) => x.id === r.application_id); if (a) push(a, "Rendez-vous annulé", motif.trim());
      const s = user(r.student_id); sysMessage(s && s.email, "Rendez-vous annulé", `Bonjour ${s.prenom},\n\nLe rendez-vous du ${Agenda.when(r)} est annulé.\nMotif : ${motif.trim()}\n\nL’équipe STEP-Up`);
      save(); return { ok: true };
    },
    ics(r) {
      const d = (t) => r.date.replace(/-/g, "") + "T" + t.replace(":", "") + "00";
      const esc2 = (s) => String(s || "").replace(/[\\;,]/g, (c) => "\\" + c).replace(/\n/g, "\\n");
      const where = r.mode === "visio" ? r.lieu.lien : [r.lieu.adresse, r.lieu.salle].filter(Boolean).join(", ");
      return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//STEP-Up//Agenda//FR", "BEGIN:VEVENT", `UID:${r.id}@stepup.example`, `DTSTAMP:${new Date().toISOString().replace(/[-:]/g, "").slice(0, 15)}Z`,
        `DTSTART;TZID=Africa/Kinshasa:${d(r.start)}`, `DTEND;TZID=Africa/Kinshasa:${d(r.end)}`, `SUMMARY:${esc2((r.kind === "convocation" ? "Convocation · " : "Entretien · ") + (r.offer || ""))}`,
        `LOCATION:${esc2(where)}`, `DESCRIPTION:${esc2(r.note + (r.lieu.contact ? "\nContact : " + r.lieu.contact + " " + (r.lieu.contact_tel || "") : ""))}`, "END:VEVENT", "END:VCALENDAR"].join("\r\n");
    },
  };

  /* ═════════ COHORTE 1 : formulaire officiel + grille de sélection ═════════ */
  const COHORTE = {
    name: "Cohorte 1", annee: "2026-2027", seuil: 65, seuil_etranger: 80,
    VOLETS: {
      "2A": ["Pilier 2A — Stage académique (RDC)", "Validation du cursus universitaire (1 à 3 mois)."],
      "2B": ["Pilier 2B — Stage professionnel (RDC)", "Immersion pratique et pré-embauche (3 à 6 mois)."],
      "2C": ["Pilier 2C — Stage à l’étranger", "Immersion professionnelle hors RDC (critères renforcés, section E)."],
      P3: ["Pilier 3 — Emploi étudiant à mi-temps", "Travail flexible / vacations compatibles avec les cours."],
      P4: ["Pilier 4 — Training & Mentorat", "Renforcement des compétences pratiques et accompagnement par un mentor."],
      P5: ["Pilier 5 — Projets & Entrepreneuriat", "Développement ou incubation d’un projet d’entreprise ou d’auto-emploi."],
    },
    CRITERIA: [
      { id: "c1", label: "Parcours académique & rigueur", max: 20, hint: "Régularité du cursus, résultats/mentions récentes, sérieux dans l’organisation des études, cohérence entre la filière et le volet choisi." },
      { id: "c2", label: "Motivation, clarté du projet & engagement", max: 25, hint: "Pertinence de la motivation, compréhension des objectifs du programme, réalisme des attentes professionnelles ou entrepreneuriales." },
      { id: "c3", label: "Compétences pratiques, numériques & langues", max: 20, hint: "Outils bureautiques et numériques, expression écrite et orale en français, anglais ou autres langues utiles." },
      { id: "c4", label: "Expérience, initiative & vie associative", max: 20, hint: "Activités estudiantines, associatives, bénévoles ou professionnelles ; initiative et travail en équipe." },
      { id: "c5", label: "Posture professionnelle (entretien / pitch)", max: 15, hint: "Ponctualité, présentation, écoute, analyse, éthique, aptitude à représenter le programme.", step: "entretien" },
    ],
    ELIM: { statut: "Statut académique vérifiable (carte, attestation ou relevé authentifiable)", integrite: "Intégrité du dossier : aucune fausse déclaration ni pièce falsifiée", disponibilite: "Disponibilité minimale pour le Training, le mentorat et le stage/emploi" },
    MOBILITE: { excellence: "Excellence académique et discipline irréprochable", langues: "Maîtrise linguistique adaptée à la destination", interculturel: "Compétences interculturelles et adaptabilité (vérifiées en entretien)",
      passeport: "Passeport valide ou calendrier réaliste pour l’obtenir", conformite: "Capacité à respecter visa, assurance santé et hébergement", financement: "Faisabilité financière démontrée", accueil: "Adéquation avec une place d’accueil confirmée" },
    STATUS: { brouillon: "Brouillon", deposee: "Dossier déposé", preselection: "Présélection documentaire", entretien: "Entretien & test pratique", deliberation: "Délibération",
      admis: "Admis en Cohorte 1", attente: "Liste d’attente", non_retenu: "Non retenu", elimine: "Éliminé (critères de base)" },
  };
  function blankForm(u) {
    return {
      A: { nom: (u.nom || "").toUpperCase(), postnom: "", prenom: u.prenom || "", sexe: "", naissance_date: "", naissance_pays: "CD", naissance_ville: "", nationalites: ["CD"],
        adresse: { commune: "", quartier: "", avenue: "", numero: "" }, pays: u.pays || "CD", ville: u.ville || "Kinshasa", tel: u.tel || "", email: u.email, liens: "" },
      B: { statut: "", university_id: u.university_id || null, faculte: "", filiere: u.filiere || "", niveau: u.niveau || "", promotion: "", annee_acad: "2026-2027", resultat: "", dispo_heures: "", dispo_jours: [] },
      C: { volet1: "", volet2: "" },
      D: { bureautique: "", digital: "", francais: "", anglais: "", autres_langues: [], experiences: "" },
      E: { zones: [], passeport: "", passeport_num: "", passeport_exp: "", cofinancement: "", justification: "" },
      F: { motivation: "", honneur: false, fait_a: "Kinshasa", signature: "" },
    };
  }
  const wantsAbroad = (f) => f.C.volet1 === "2C" || f.C.volet2 === "2C";
  function formIssues(f, pieces) {
    const I = [], A = f.A, B = f.B, D = f.D, E = f.E, F = f.F;
    if (!A.nom || !A.prenom) I.push("A · nom et prénom");
    if (!A.sexe) I.push("A · sexe");
    if (!A.naissance_date || !A.naissance_ville) I.push("A · date et lieu de naissance");
    if (!(A.nationalites || []).length) I.push("A · nationalité");
    if (!A.adresse.commune || !A.adresse.avenue) I.push("A · adresse (commune, avenue)");
    if (!A.tel) I.push("A · téléphone");
    if (!validEmail(A.email || "")) I.push("A · e-mail");
    if (!B.statut) I.push("B · statut actuel");
    if (!B.university_id) I.push("B · université / institut");
    if (!B.filiere) I.push("B · filière");
    if (!B.niveau) I.push("B · niveau d’étude");
    if (!B.promotion) I.push("B · promotion / année d’études");
    if (!B.resultat) I.push("B · résultat de la dernière année");
    if (!B.dispo_heures) I.push("B · disponibilité hebdomadaire");
    if (!f.C.volet1) I.push("C · volet principal");
    if (f.C.volet2 && f.C.volet2 === f.C.volet1) I.push("C · le volet secondaire doit être différent");
    if (!D.bureautique || !D.digital || !D.francais || !D.anglais) I.push("D · niveaux (outils et langues)");
    if (wantsAbroad(f)) {
      if (!(E.zones || []).length) I.push("E · pays ou zones souhaités");
      if (!E.passeport) I.push("E · passeport");
      if (E.passeport === "oui" && (!E.passeport_num || !E.passeport_exp)) I.push("E · numéro et expiration du passeport");
      if (!E.cofinancement) I.push("E · cofinancement");
      if (String(E.justification || "").trim().length < 200) I.push("E · justification (200 caractères minimum)");
    }
    if (String(F.motivation || "").trim().length < 300) I.push("F · motivation (300 caractères minimum)");
    if (!F.honneur) I.push("F · déclaration sur l’honneur");
    if (fold(F.signature) !== fold(`${A.prenom} ${A.postnom} ${A.nom}`) && fold(F.signature) !== fold(`${A.prenom} ${A.nom}`)) I.push("F · signature (votre nom complet)");
    ["identite", "statut_acad", "cv"].forEach((k) => { if (!(pieces || {})[k]) I.push("Pièce · " + { identite: "pièce d’identité", statut_acad: "justificatif académique", cv: "CV" }[k]); });
    return I;
  }
  function dossierView(d) {
    const u = user(d.user_id), avg = Cohorte.score(d);
    return Object.assign(clone(d), { student: u ? { id: u.id, name: name(u), prenom: u.prenom, nom: u.nom, email: u.email, suId: u.suId, statut: u.statut } : null,
      university: Ref.university(d.form.B.university_id), score: avg, abroad: wantsAbroad(d.form), eligible_abroad: wantsAbroad(d.form) && avg.total >= COHORTE.seuil_etranger && Object.keys(COHORTE.MOBILITE).every((k) => d.mobilite[k]) });
  }
  function dpush(d, action, detail = "") { const u = current(); d.history.push({ at: now(), actor: u ? who(u) : "Système", role: u ? u.role : "systeme", action, detail }); }
  const Cohorte = Object.assign({}, COHORTE, {
    formIssues, wantsAbroad,
    mine() {
      const u = current(); if (!u || u.role !== "etudiant") return null;
      let d = db.cohorte.dossiers.find((x) => x.user_id === u.id);
      if (!d) { d = { id: uid("d"), ref: "", user_id: u.id, status: "brouillon", form: blankForm(u), pieces: {}, created_at: now(), updated_at: now(), submitted_at: null, elim: {}, mobilite: {}, evals: {}, decision: null, history: [] }; db.cohorte.dossiers.push(d); save(); }
      return dossierView(d);
    },
    saveDraft(form, pieces) {
      const u = current(); if (!u) return { ok: false, err: "Session expirée." };
      const d = db.cohorte.dossiers.find((x) => x.user_id === u.id);
      if (!d || d.status !== "brouillon") return { ok: false, err: "Le dossier déposé ne peut plus être modifié." };
      d.form = clone(form); d.pieces = clone(pieces || {}); d.updated_at = now();
      try { save(); } catch (e) { return { ok: false, err: "Stockage du navigateur plein." }; }
      return { ok: true, updated_at: d.updated_at };
    },
    submit() {
      const u = current(), d = db.cohorte.dossiers.find((x) => x.user_id === u.id);
      if (!d || d.status !== "brouillon") return { ok: false, err: "Dossier déjà déposé." };
      const I = formIssues(d.form, d.pieces); if (I.length) return { ok: false, err: "Dossier incomplet", issues: I };
      const n = db.cohorte.dossiers.reduce((m, x) => Math.max(m, +String(x.ref || "").split("-")[2] || 0), 0) + 1;
      d.ref = "C1-027-" + pad(n); d.status = "deposee"; d.submitted_at = now(); dpush(d, "Dossier déposé");
      if (d.form.B.filiere) Ref.addField(d.form.B.filiere);
      Object.assign(u, { university_id: d.form.B.university_id, filiere: d.form.B.filiere, niveau: d.form.B.niveau, pays: d.form.A.pays, ville: d.form.A.ville, univ: (Ref.university(d.form.B.university_id) || {}).name || u.univ });
      sysMessage("coordination@stepup.example", `Nouveau dossier Cohorte 1 · ${d.ref}`, `${name(u)} a déposé son dossier de candidature (volet principal ${d.form.C.volet1}).\nÀ traiter dans Coordination > Cohorte 1.`);
      sysMessage(u.email, `Dossier déposé · ${d.ref}`, `Bonjour ${u.prenom},\n\nVotre dossier de candidature à la Cohorte 1 a bien été déposé (référence ${d.ref}).\nÉtapes : présélection documentaire, entretien individuel et test pratique, délibération.\n\nL’équipe STEP-Up`);
      save(); return { ok: true };
    },
    list() { if (!canCoord(current())) return []; return db.cohorte.dossiers.filter((d) => d.status !== "brouillon").map(dossierView).sort((a, b) => (b.submitted_at || "").localeCompare(a.submitted_at || "")); },
    get(id) { const u = current(), d = db.cohorte.dossiers.find((x) => x.id === id); if (!d || !(canCoord(u) || d.user_id === u.id)) return null; return dossierView(d); },
    score(d) {
      const E = Object.values(d.evals || {}).filter((e) => COHORTE.CRITERIA.every((c) => e.scores[c.id] !== "" && e.scores[c.id] != null));
      const per = {}; COHORTE.CRITERIA.forEach((c) => { const vals = Object.values(d.evals || {}).map((e) => e.scores[c.id]).filter((x) => x !== "" && x != null); per[c.id] = vals.length ? Math.round((vals.reduce((a, b) => a + +b, 0) / vals.length) * 10) / 10 : null; });
      const partial = Object.values(per).reduce((a, b) => a + (b || 0), 0);
      return { total: E.length ? Math.round((E.reduce((a, e) => a + COHORTE.CRITERIA.reduce((s, c) => s + +e.scores[c.id], 0), 0) / E.length) * 10) / 10 : Math.round(partial * 10) / 10, complete: E.length, jurors: Object.keys(d.evals || {}).length, per };
    },
    saveEval(id, scores, comment) {
      const u = current(); if (!canCoord(u)) return { ok: false, err: "Réservé au jury." };
      const d = db.cohorte.dossiers.find((x) => x.id === id); if (!d) return { ok: false };
      if (["admis", "attente", "non_retenu", "elimine"].includes(d.status)) return { ok: false, err: "Dossier déjà délibéré." };
      const clean = {}; for (const c of COHORTE.CRITERIA) { const v = scores[c.id]; if (v === "" || v == null) { clean[c.id] = ""; continue; } const n = +v; if (!(n >= 0 && n <= c.max)) return { ok: false, err: `${c.label} : note entre 0 et ${c.max}.` }; clean[c.id] = n; }
      d.evals[u.id] = { scores: clean, comment: String(comment || ""), juror: name(u), at: now() }; save(); return { ok: true, score: Cohorte.score(d) };
    },
    setChecks(id, kind, values) { const u = current(); if (!canCoord(u)) return; const d = db.cohorte.dossiers.find((x) => x.id === id); if (d) { d[kind] = Object.assign({}, d[kind], values); save(); } },
    advance(id, to, { motif = "" } = {}) {
      const u = current(); if (!canCoord(u)) return { ok: false, err: "Réservé à la Coordination." };
      const d = db.cohorte.dossiers.find((x) => x.id === id); if (!d) return { ok: false, err: "Dossier introuvable." };
      const s = user(d.user_id), sc = Cohorte.score(d), allElim = Object.keys(COHORTE.ELIM).every((k) => d.elim[k]);
      const rules = {
        preselection: () => d.status === "deposee" || "Étape impossible.",
        entretien: () => (d.status === "preselection" ? (allElim ? true : "Les trois critères éliminatoires doivent être validés.") : "Étape impossible."),
        elimine: () => (["deposee", "preselection"].includes(d.status) ? (motif.trim() ? true : "Indiquez le motif d’élimination.") : "Étape impossible."),
        deliberation: () => (d.status === "entretien" ? (sc.complete ? true : "Au moins une grille complète (5 critères) est nécessaire.") : "Étape impossible."),
        admis: () => (d.status === "deliberation" ? (sc.total >= COHORTE.seuil ? true : `Score ${sc.total}/100 inférieur au seuil de ${COHORTE.seuil}.`) : "Étape impossible."),
        attente: () => (d.status === "deliberation" ? (sc.total >= COHORTE.seuil ? true : `Score inférieur au seuil de ${COHORTE.seuil} : choisissez « Non retenu ».`) : "Étape impossible."),
        non_retenu: () => (d.status === "deliberation" ? (motif.trim() ? true : "Indiquez le motif communiqué au candidat.") : "Étape impossible."),
      };
      const ok = rules[to] ? rules[to]() : "Étape inconnue."; if (ok !== true) return { ok: false, err: ok };
      d.status = to; d.updated_at = now();
      if (["admis", "attente", "non_retenu", "elimine"].includes(to)) d.decision = { at: now(), by: who(u), motif: motif.trim(), score: sc.total };
      const label = { preselection: "Présélection documentaire ouverte", entretien: "Présélection validée · convoqué(e) à l’entretien", elimine: "Éliminé (critères de base)", deliberation: "Passage en délibération", admis: "Admis en Cohorte 1", attente: "Placé(e) sur liste d’attente", non_retenu: "Non retenu" }[to];
      dpush(d, label, to === "admis" || to === "attente" ? `Score ${sc.total}/100` : motif.trim());
      if (to === "admis") { if (!s.suId) s.suId = nextSuId(); if (s.statut === "en_attente") s.statut = "actif"; }
      const msgs = {
        entretien: `Votre dossier ${d.ref} a passé la présélection documentaire. Vous serez convoqué(e) à un entretien individuel et à un test pratique${wantsAbroad(d.form) ? " (avec un entretien complémentaire pour la mobilité internationale)" : ""}.`,
        elimine: `Votre dossier ${d.ref} ne remplit pas les critères de base du programme :\n${motif.trim()}`,
        admis: `Félicitations ! Vous êtes admis(e) en Cohorte 1 du STEP-Up Program (score ${sc.total}/100).\nVotre identifiant : ${s.suId}.\nLa liste officielle sera publiée avant le lancement d’avril 2027 au Centre Wallonie-Bruxelles.`,
        attente: `Votre dossier ${d.ref} atteint le seuil d’admission (${sc.total}/100) et figure sur la liste d’attente, sous réserve des quotas disponibles.`,
        non_retenu: `Votre dossier ${d.ref} n’a pas été retenu pour la Cohorte 1.\n${motif.trim()}`,
      };
      if (msgs[to]) sysMessage(s.email, `Cohorte 1 · ${COHORTE.STATUS[to]}`, `Bonjour ${s.prenom},\n\n${msgs[to]}\n\nL’équipe STEP-Up`);
      audit("Cohorte 1 · " + COHORTE.STATUS[to], `${d.ref} · ${name(s)}`, to === "admis" ? s.suId : motif.trim());
      save(); return { ok: true, suId: s.suId };
    },
    counts() { const u = current(); if (!canCoord(u)) return 0; return db.cohorte.dossiers.filter((d) => ["deposee", "preselection"].includes(d.status)).length; },
  });
  function seedCohorte() {
    const mk = (email, status, form, evals, extra = {}) => {
      const u = byEmail(email); if (!u) return null;
      const f = blankForm(u); ["A", "B", "C", "D", "E", "F"].forEach((k) => Object.assign(f[k], form[k] || {}));
      f.F.signature = `${u.prenom} ${u.nom}`; f.F.honneur = true;
      return Object.assign({ id: uid("d"), user_id: u.id, status, form: f, pieces: { identite: { name: "carte_identite.pdf", size: 412000 }, statut_acad: { name: "attestation_inscription.pdf", size: 288000 }, cv: { name: "CV STEP-Up en ligne", online: true } },
        created_at: ago(30), updated_at: ago(5), submitted_at: ago(28), elim: {}, mobilite: {}, evals: evals || {}, decision: null, history: [] }, extra);
    };
    const coordId = (byEmail("coordination@stepup.example") || {}).id || "u2";
    const ev = (c1, c2, c3, c4, c5, comment = "") => ({ [coordId]: { scores: { c1, c2, c3, c4, c5 }, comment, juror: "Équipe Coordination", at: ago(10) } });
    const H = (d, a, det = "") => ({ at: ago(d), actor: d > 20 ? "Candidat" : "Équipe Coordination", role: d > 20 ? "etudiant" : "coordination", action: a, detail: det });
    const elimOk = { statut: true, integrite: true, disponibilite: true };
    const motiv = "J’attends du STEP-Up Program un cadre exigeant pour passer de la théorie à la pratique : un mentor, des ateliers concrets et une première expérience en entreprise. J’apporterai ma rigueur, mon sens de l’organisation et mon expérience associative. Je souhaite aussi aider les autres membres de la cohorte en partageant mes compétences sur Excel et la gestion budgétaire.";
    const D = [
      mk("grace.mbuyi@example.com", "admis", { A: { sexe: "F", naissance_date: "2002-03-14", naissance_ville: "Kinshasa", adresse: { commune: "Lemba", quartier: "Salongo", avenue: "Av. de l’Université", numero: "12" }, tel: "+243 820 111 222" },
        B: { statut: "jeune_diplome", university_id: "un1", faculte: "Faculté des sciences économiques et de gestion", filiere: "Sciences économiques", niveau: "bac5", promotion: "dip", resultat: "72 % · Distinction", dispo_heures: "20", dispo_jours: ["lun", "mar", "mer", "jeu", "ven"] },
        C: { volet1: "2B", volet2: "P4" }, D: { bureautique: "avance", digital: "intermediaire", francais: "courant", anglais: "intermediaire", autres_langues: ["Lingala", "Tshiluba"], experiences: "Trésorière de l’association des étudiants en économie (2 ans). Stage de 6 mois chez Horizon Finance SA." }, F: { motivation: motiv } },
        ev(16, 21, 15, 15, 11, "Dossier solide, très bonne posture."), { ref: "C1-027-0001", elim: elimOk, decision: { at: ago(12), by: "Équipe Coordination", motif: "", score: 78 }, history: [H(28, "Dossier déposé"), H(20, "Présélection validée · convoqué(e) à l’entretien"), H(14, "Passage en délibération"), H(12, "Admis en Cohorte 1", "Score 78/100")] }),
      mk("patrick.kabongo@example.com", "admis", { A: { sexe: "M", naissance_date: "2003-07-02", naissance_ville: "Kinshasa", adresse: { commune: "Lingwala", quartier: "", avenue: "Av. Kasa-Vubu", numero: "45" }, tel: "+243 810 222 333" },
        B: { statut: "finaliste", university_id: "un2", faculte: "Faculté de droit", filiere: "Droit privé et judiciaire", niveau: "bac3", promotion: "l3", resultat: "65 % · Satisfaction", dispo_heures: "15", dispo_jours: ["mar", "jeu", "sam"] },
        C: { volet1: "2A", volet2: "" }, D: { bureautique: "intermediaire", digital: "intermediaire", francais: "courant", anglais: "bases", autres_langues: ["Lingala"], experiences: "Bénévole à la clinique juridique de l’université." }, F: { motivation: motiv } },
        ev(14, 18, 13, 14, 12), { ref: "C1-027-0002", elim: elimOk, decision: { at: ago(12), by: "Équipe Coordination", motif: "", score: 71 }, history: [H(27, "Dossier déposé"), H(19, "Présélection validée · convoqué(e) à l’entretien"), H(14, "Passage en délibération"), H(12, "Admis en Cohorte 1", "Score 71/100")] }),
      mk("junior.tshibangu@example.com", "entretien", { A: { sexe: "M", naissance_date: "2001-11-20", naissance_ville: "Lubumbashi", adresse: { commune: "Ngaliema", quartier: "Binza", avenue: "Av. Pumbu", numero: "8" }, tel: "+243 990 444 555" },
        B: { statut: "jeune_diplome", university_id: "un6", faculte: "Section informatique", filiere: "Informatique de gestion", niveau: "bac3", promotion: "dip", resultat: "78 % · Grande distinction", dispo_heures: "30", dispo_jours: ["lun", "mar", "mer", "jeu", "ven"] },
        C: { volet1: "2C", volet2: "2B" }, D: { bureautique: "avance", digital: "avance", francais: "courant", anglais: "courant", autres_langues: ["Swahili", "Lingala"], experiences: "Support informatique au campus (2 ans), développement d’outils Excel/Power Query pour des PME." },
        E: { zones: ["BE", "CA", "Afrique"], passeport: "oui", passeport_num: "OP0123456", passeport_exp: "2029-05-31", cofinancement: "partiellement", justification: "Je souhaite découvrir les pratiques de transformation numérique des PME en Belgique ou au Canada pour les adapter au contexte congolais. Mon expérience de support et mon niveau d’anglais me permettent d’être opérationnel rapidement, et je dispose d’un passeport valide et d’un soutien familial partiel." },
        F: { motivation: motiv } },
        ev(18, 22, 18, 16, ""), { ref: "C1-027-0003", elim: elimOk, mobilite: { excellence: true, langues: true, passeport: true, financement: true }, history: [H(26, "Dossier déposé"), H(6, "Présélection validée · convoqué(e) à l’entretien")] }),
      mk("ruth.ilunga@example.com", "deposee", { A: { sexe: "F", naissance_date: "2004-01-09", naissance_ville: "Kinshasa", adresse: { commune: "Gombe", quartier: "", avenue: "Av. du Commerce", numero: "3" }, tel: "+243 840 666 777" },
        B: { statut: "en_cours", university_id: "un21", faculte: "Section commerciale", filiere: "Gestion financière", niveau: "bac2", promotion: "l2", resultat: "68 %", dispo_heures: "12", dispo_jours: ["sam"] },
        C: { volet1: "P3", volet2: "P4" }, D: { bureautique: "intermediaire", digital: "debutant", francais: "courant", anglais: "aucune", autres_langues: ["Lingala", "Kikongo"], experiences: "Vente au détail dans le commerce familial." }, F: { motivation: motiv } },
        {}, { ref: "C1-027-0004", submitted_at: ago(2), history: [H(22, "Dossier déposé")] }),
    ].filter(Boolean);
    db.cohorte = { session: { name: COHORTE.name, annee: COHORTE.annee }, dossiers: D };
  }
  function migrateV4() {
    if (!db.universities) seedRef();
    db.appointments = db.appointments || [];
    (db.offres || []).forEach((o) => {
      if (o.contrat === "INTERIM" || o.contrat === "CONSULTANCE") o.contrat = "CDD";
      if (!o.pays) Object.assign(o, { pays: "CD", ville: o.lieu || "Kinshasa" });
      if (!o.niveau_min) o.niveau_min = { o1: "bac3", o2: "bac3", o3: "bac5" }[o.id] || "bac3";
      if (!o.filieres) o.filieres = { o1: ["Comptabilité et audit", "Sciences économiques", "Gestion financière"], o2: ["Communication et journalisme", "Marketing", "Informatique de gestion"], o3: ["Banque et finance", "Gestion financière"] }[o.id] || [];
      if (!o.created_at) o.created_at = ago(20);
    });
    // anciens entretiens (date seule) → vrais rendez-vous de l'agenda
    (db.applications || []).forEach((a) => {
      const iv = a.ent && a.ent.interview;
      if (iv && iv.at && !a.ent.appointment_id) {
        const o = db.offres.find((x) => x.id === a.offer_id), ent = user(o.entreprise_id);
        const [date, time] = iv.at.split("T"), start = (time || "10:00").slice(0, 5), e = toMin(start) + 60;
        const r = { id: uid("rdv"), kind: a.ent.status === "retenue" ? "convocation" : "entretien", application_id: a.id, entreprise_id: o.entreprise_id, student_id: a.student_id, offer_id: o.id,
          date, start, end: String(Math.floor(e / 60)).padStart(2, "0") + ":" + String(e % 60).padStart(2, "0"), mode: "site",
          lieu: { adresse: (ent && ent.adresse) || iv.lieu || "Siège de l’entreprise", salle: "Accueil, rez-de-chaussée", contact: "Service RH", contact_tel: "" },
          note: "Merci de vous présenter 15 minutes en avance avec une pièce d’identité et votre carte STEP-Up.", status: "confirme", created_at: now() };
        db.appointments.push(r); a.ent.appointment_id = r.id; a.ent.interview = Object.assign({}, iv, { end: r.end });
      }
    });
    if (!db.cohorte) seedCohorte();
  }

  /* ═════════ STAGES ACADÉMIQUES : code d'autorisation (vaut lettre de stage) ═════════
     Généré par la Coordination de l'établissement (rôle universite). 2 entreprises maximum ;
     verrouillé définitivement dès qu'une entreprise admet l'étudiant. */
  const isUni = (u) => u && u.role === "universite";
  const CODE_ST = { active: "Actif", validated_and_locked: "Validé et verrouillé", revoked: "Révoqué", expired: "Expiré" };
  const B36 = "0123456789ABCDEFGHJKLMNPQRSTUVWXYZ"; // sans I ni O (confusion avec 1 et 0)
  const checkChar = (s) => B36[[...s].reduce((a, c, i) => a + (B36.indexOf(c) + 1) * (i + 3), 0) % B36.length];
  const sigleOf = (uniId) => { const u = Ref.university(uniId) || {}; return (fold(u.sigle || u.name || "UNIV").replace(/[^a-z0-9]/g, "").toUpperCase().slice(0, 8)) || "UNIV"; };
  function newCode(uniId) {
    for (;;) {
      const a = new Uint32Array(6); crypto.getRandomValues(a);
      const body = "27" + [...a].map((x) => B36[x % B36.length]).join("");
      const code = `SA-${sigleOf(uniId)}-${body}-${checkChar(body)}`;
      if (!(db.stageCodes || []).some((c) => c.code === code)) return code;
    }
  }
  const normCode = (s) => String(s || "").toUpperCase().replace(/[^A-Z0-9]/g, "").replace(/^SA/, "");
  const Stage = {
    CODE_ST,
    format(raw) { // mise en forme pendant la frappe : SA-SIGLE-27XXXXXX-C
      const s = String(raw || "").toUpperCase().replace(/[^A-Z0-9-]/g, "");
      return s;
    },
    verify(raw, entrepriseId) {
      const u = current(), s = String(raw || "").toUpperCase().trim();
      if (!s) return { state: "empty", msg: "Saisissez le code d’autorisation remis par votre établissement." };
      const m = /^SA-([A-Z0-9]{2,8})-(27[A-Z0-9]{6})-([A-Z0-9])$/.exec(s);
      if (!m) return { state: "format", msg: "Format attendu : SA-SIGLE-27XXXXXX-X." };
      if (checkChar(m[2]) !== m[3]) return { state: "typo", msg: "Code invalide : vérifiez la saisie (caractère de contrôle incorrect)." };
      const c = (db.stageCodes || []).find((x) => x.code === s);
      if (!c) return { state: "unknown", msg: "Code inconnu : il n’a pas été délivré par un établissement partenaire." };
      if (!u || c.student_id !== u.id) return { state: "not_yours", msg: "Ce code a été délivré à un autre étudiant." };
      if (c.status === "validated_and_locked") return { state: "locked", msg: "Code définitivement verrouillé : une entreprise a déjà validé votre admission en stage." };
      if (c.status === "revoked") return { state: "revoked", msg: "Ce code a été révoqué par votre établissement." };
      if (c.expires_at && c.expires_at < new Date().toISOString().slice(0, 10)) return { state: "expired", msg: "Ce code a expiré." };
      if (entrepriseId && (c.allowed_company_ids || []).length && !c.allowed_company_ids.includes(entrepriseId)) return { state: "not_allowed", msg: `Ce code n’est valable qu’auprès de ${c.allowed_company_ids.map((id) => name(user(id))).join(" et ")}.` };
      if (c.current_uses >= c.max_uses) return { state: "quota", msg: `Quota atteint : ce code a déjà été utilisé auprès de ${c.max_uses} entreprises.` };
      if (entrepriseId && c.uses.some((x) => x.entreprise_id === entrepriseId && !(db.applications.find((a) => a.id === x.application_id) || {}).withdrawn)) return { state: "same_company", msg: "Ce code est déjà utilisé auprès de cette entreprise." };
      return { state: "ok", id: c.id, remaining: c.max_uses - c.current_uses, msg: `Code valide · ${c.max_uses - c.current_uses} utilisation${c.max_uses - c.current_uses > 1 ? "s" : ""} restante${c.max_uses - c.current_uses > 1 ? "s" : ""} sur ${c.max_uses}` };
    },
    lock(app) {
      const c = db.stageCodes.find((x) => x.id === app.stage_code_id); if (!c || c.status === "validated_and_locked") return;
      const o = db.offres.find((x) => x.id === app.offer_id);
      Stage.lockCode(c, { app, companyId: o.entreprise_id, label: `« ${o.titre} »` });
    },
    /* verrouillage définitif : par candidature retenue OU par validation directe d'une des 2 entreprises autorisées */
    lockCode(c, { app = null, companyId, label = "" }) {
      c.status = "validated_and_locked"; c.locked_at = now(); c.locked_application = app ? app.id : null; c.locked_by_company = companyId;
      c.company_responses = Object.assign({}, c.company_responses, { [companyId]: "validee" });
      const e = user(companyId), s = user(c.student_id), o = { titre: label || "stage académique" };
      // clôture des autres candidatures liées à ce code
      db.applications.filter((x) => x.stage_code_id === c.id && (!app || x.id !== app.id) && !x.withdrawn && !["retenue", "non_retenue"].includes(x.ent.status)).forEach((x) => {
        x.withdrawn = true; x.closed_reason = `Clôturée automatiquement : admission en stage académique confirmée par ${name(e)} (code ${c.code} verrouillé).`;
        x.history.push({ at: now(), actor: "Système", role: "systeme", action: "Candidature clôturée (code de stage verrouillé)", detail: name(e) });
        const ox = db.offres.find((y) => y.id === x.offer_id), ex = user(ox.entreprise_id);
        sysMessage(ex && ex.email, `Candidature clôturée · ${ox.titre}`, `La candidature de ${name(s)} (${x.ref}) est clôturée : l’étudiant(e) a été admis(e) en stage académique dans une autre structure.`);
      });
      if (app) push(app, "Code de stage verrouillé", c.code);
      (c.allowed_company_ids || []).filter((id) => id !== companyId).forEach((id) => { const ox = user(id); if (ox) sysMessage(ox.email, `Autorisation de stage clôturée · ${name(s)}`, `${name(s)} a été admis(e) en stage académique dans une autre structure. Le code ${c.code} est désormais verrouillé.`); });
      const uni = Ref.university(c.university_id) || {};
      db.users.filter((x) => isUni(x) && x.university_id === c.university_id).forEach((x) => sysMessage(x.email, `Admission en stage académique · ${name(s)}`, `${name(e)} a validé l’admission de ${name(s)} en stage académique (${o.titre}).\nLe code ${c.code} est désormais verrouillé.`));
      sysMessage(s.email, "Admission en stage académique confirmée", `Bonjour ${s.prenom},\n\n${name(e)} a validé votre admission en stage académique. Votre code ${c.code} est désormais verrouillé et vos autres candidatures de stage académique sont clôturées.\n\nL’équipe STEP-Up`);
      audit("Code de stage verrouillé", c.code, `${name(s)} → ${name(e)} · ${uni.sigle || ""}`);
    },
    /* côté établissement */
    students() { const u = current(); if (!isUni(u)) return []; return db.users.filter((x) => x.role === "etudiant" && x.university_id === u.university_id).map((x) => Object.assign({ id: x.id, name: name(x), email: x.email, filiere: x.filiere, niveau: x.niveau, suId: x.suId }, { codes: Stage.codesOf(x.id) })); },
    codesOf(studentId) { return (db.stageCodes || []).filter((c) => c.student_id === studentId).map(Stage.view); },
    view(c) { const s = user(c.student_id), u = Ref.university(c.university_id) || {}; return Object.assign(clone(c), {
      companies: (c.allowed_company_ids || []).map((id, i) => { const e = user(id) || {}; return { id, rank: i + 1, name: name(e) || "Entreprise supprimée", ville: e.ville || "", pays: e.pays || "", adresse: e.adresse || "", response: (c.company_responses || {})[id] || (c.status === "validated_and_locked" ? "cloturee" : "en_attente") }; }), student: s ? { id: s.id, name: name(s), prenom: s.prenom, nom: s.nom, email: s.email, filiere: s.filiere, niveau: s.niveau, suId: s.suId } : null, university: clone(u), uses_detail: c.uses.map((x) => { const a = db.applications.find((y) => y.id === x.application_id) || {}, o = db.offres.find((y) => y.id === x.offer_id) || {}; return { at: x.at, entreprise: name(user(x.entreprise_id)), offre: o.titre, statut: a.withdrawn ? (a.closed_reason ? "Clôturée" : "Retirée") : ENT_ST[a.ent && a.ent.status] || "—" }; }) }); },
    list() { const u = current(); if (!isUni(u) && !canCoord(u)) return []; return (db.stageCodes || []).filter((c) => canCoord(u) || c.university_id === u.university_id).map(Stage.view).sort((a, b) => b.created_at.localeCompare(a.created_at)); },
    generate(studentId, d) {
      const u = current(); if (!isUni(u)) return { ok: false, err: "Réservé à la Coordination de l’établissement." };
      const s = user(studentId); if (!s || s.role !== "etudiant" || s.university_id !== u.university_id) return { ok: false, err: "Étudiant introuvable dans votre établissement." };
      if ((db.stageCodes || []).some((c) => c.student_id === studentId && c.status === "active")) return { ok: false, err: "Cet étudiant a déjà un code actif. Révoquez-le avant d’en générer un nouveau." };
      if (!d.debut || !d.fin || d.fin <= d.debut) return { ok: false, err: "Indiquez une période de stage valide (début et fin)." };
      if (!String(d.encadreur || "").trim()) return { ok: false, err: "Indiquez l’encadreur académique." };
      const comp = d.companies || [];
      if (comp.length !== 2 || !comp[0] || !comp[1]) return { ok: false, err: "Choisissez les 2 entreprises autorisées." };
      if (comp[0] === comp[1]) return { ok: false, err: "Les 2 entreprises doivent être différentes." };
      const avail = new Set(Companies.available().map((x) => x.id)); const bad = comp.filter((id) => !avail.has(id));
      if (bad.length) return { ok: false, err: `${bad.map((id) => name(user(id)) || "Entreprise").join(", ")} n’est plus disponible pour le stage académique.` };
      const c = { id: uid("sc"), code: newCode(u.university_id), student_id: s.id, university_id: u.university_id, created_by: u.id, created_at: now(),
        allowed_company_ids: comp.slice(), company_responses: {}, request_id: d.request_id || null,
        expires_at: d.fin, max_uses: 2, current_uses: 0, status: "active", uses: [], locked_at: null, locked_application: null,
        letter: { ref: `LSA/${sigleOf(u.university_id)}/027/${pad((db.stageCodes || []).filter((x) => x.university_id === u.university_id).length + 1)}`, debut: d.debut, fin: d.fin, duree: String(d.duree || "").trim(),
          faculte: String(d.faculte || "").trim(), promotion: String(d.promotion || "").trim(), encadreur: String(d.encadreur).trim(), objet: String(d.objet || "").trim(), signataire: name(u) } };
      db.stageCodes = db.stageCodes || []; db.stageCodes.push(c);
      c.letter_url = `lettre:${c.id}`; // en production : URL du PDF généré (stockage)
      const uni = Ref.university(u.university_id) || {};
      sysMessage(s.email, `Votre code d’autorisation de stage académique · ${uni.sigle || uni.name}`, Stage.letterText(c) + "\n\nVotre lettre est téléchargeable en PDF depuis votre espace STEP-Up > Mon stage académique.");
      comp.forEach((id, i) => { const e = user(id); if (e) sysMessage(e.email, `Autorisation de stage académique · ${name(s)}`, `${uni.name} autorise ${name(s)} (${s.filiere || "—"}) à effectuer un stage académique dans votre structure (choix n° ${i + 1}), du ${new Date(d.debut + "T12:00").toLocaleDateString("fr-FR")} au ${new Date(d.fin + "T12:00").toLocaleDateString("fr-FR")}.\nCode d’autorisation : ${c.code}\n\nValidez ou déclinez ce stage dans votre espace > Stagiaires et cotations.`); });
      audit("Code de stage généré", c.code, `${name(s)} · ${uni.sigle || ""} · ${comp.map((id) => name(user(id))).join(" / ")}`);
      save(); return { ok: true, code: Stage.view(c) };
    },
    /* côté entreprise : autorisations de stage académique où l'entreprise figure parmi les 2 choix */
    forCompany() {
      const u = current(); if (!u || u.role !== "entreprise") return [];
      return (db.stageCodes || []).filter((c) => (c.allowed_company_ids || []).includes(u.id) && c.status !== "revoked").map(Stage.view).map((v) => Object.assign(v, { my_response: (v.company_responses || {})[u.id] || null, my_rank: v.allowed_company_ids.indexOf(u.id) + 1 })).sort((a, b) => b.created_at.localeCompare(a.created_at));
    },
    companyDecline(codeId, motif) {
      const u = current(), c = (db.stageCodes || []).find((x) => x.id === codeId);
      if (!c || !u || u.role !== "entreprise" || !(c.allowed_company_ids || []).includes(u.id)) return { ok: false, err: "Autorisation introuvable." };
      if (c.status !== "active") return { ok: false, err: "Ce code n’est plus actif." };
      if (!String(motif || "").trim()) return { ok: false, err: "Indiquez un motif pour l’étudiant." };
      c.company_responses = Object.assign({}, c.company_responses, { [u.id]: "declinee" }); c.company_motifs = Object.assign({}, c.company_motifs, { [u.id]: motif.trim() });
      const s = user(c.student_id); sysMessage(s.email, `Stage académique · réponse de ${name(u)}`, `Bonjour ${s.prenom},\n\n${name(u)} ne peut pas vous accueillir en stage académique.\nMotif : ${motif.trim()}\n\nVotre code reste valable auprès de l’autre entreprise autorisée.\n\nL’équipe STEP-Up`);
      db.users.filter((x) => isUni(x) && x.university_id === c.university_id).forEach((x) => sysMessage(x.email, `Stage déclinée · ${name(s)}`, `${name(u)} a décliné le stage académique de ${name(s)} (code ${c.code}). Motif : ${motif.trim()}`));
      audit("Stage académique décliné", c.code, name(u)); save(); return { ok: true };
    },
    companyValidate(codeId, d) {
      const u = current(), c = (db.stageCodes || []).find((x) => x.id === codeId);
      if (!c || !u || u.role !== "entreprise" || !(c.allowed_company_ids || []).includes(u.id)) return { ok: false, err: "Autorisation introuvable." };
      if (c.status !== "active") return { ok: false, err: c.status === "validated_and_locked" ? "Code déjà verrouillé : le stage a été validé par une entreprise." : "Ce code n’est plus actif." };
      if (!d.debut || !d.fin || d.fin <= d.debut) return { ok: false, err: "Indiquez les dates de début et de fin du stage." };
      if (!String(d.maitre || "").trim()) return { ok: false, err: "Indiquez le maître de stage." };
      Stage.lockCode(c, { companyId: u.id, label: d.intitule ? `« ${d.intitule} »` : "stage académique" });
      Interns.createDirect({ student_id: c.student_id, entreprise_id: u.id, university_id: c.university_id, intitule: String(d.intitule || "Stage académique").trim(), debut: d.debut, fin: d.fin, maitre: { nom: d.maitre.trim(), fonction: "Maître de stage", email: u.email, tel: String(d.tel || "").trim() }, code_id: c.id });
      save(); return { ok: true };
    },
    revoke(id, motif) {
      const u = current(), c = (db.stageCodes || []).find((x) => x.id === id);
      if (!c || !isUni(u) || c.university_id !== u.university_id) return { ok: false, err: "Code introuvable." };
      if (c.status !== "active") return { ok: false, err: "Seul un code actif peut être révoqué." };
      if (!String(motif || "").trim()) return { ok: false, err: "Indiquez le motif." };
      c.status = "revoked"; c.revoked_at = now(); c.revoke_motif = motif.trim();
      const s = user(c.student_id); sysMessage(s.email, "Code de stage révoqué", `Bonjour ${s.prenom},\n\nVotre code ${c.code} a été révoqué par votre établissement.\nMotif : ${motif.trim()}`);
      audit("Code de stage révoqué", c.code, motif.trim()); save(); return { ok: true };
    },
    mine() { const u = current(); return u ? Stage.codesOf(u.id) : []; },
    letterText(c) {
      const s = user(c.student_id), uni = Ref.university(c.university_id) || {}, L = c.letter, d = (x) => new Date(x + "T12:00").toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" });
      return `${uni.name}${uni.sigle ? " (" + uni.sigle + ")" : ""}\nCoordination des stages · Réf. ${L.ref}\n\nLETTRE D’AUTORISATION DE STAGE ACADÉMIQUE\n\nNous certifions que ${s.prenom} ${s.nom}, étudiant(e) régulièrement inscrit(e) en ${L.promotion || "—"} (${L.faculte || s.filiere || ""}), est autorisé(e) à effectuer un stage académique${L.duree ? " d’une durée de " + L.duree : ""}, du ${d(L.debut)} au ${d(L.fin)}, dans le cadre de la validation de son cursus.\nEncadreur académique : ${L.encadreur}.${L.objet ? "\nObjet du stage : " + L.objet : ""}${(c.allowed_company_ids || []).length ? `\n\nStructures d’accueil autorisées :\n${c.allowed_company_ids.map((id, i) => { const e = user(id) || {}; return `  ${i + 1}. ${name(e)}${e.ville ? " (" + e.ville + ")" : ""}`; }).join("\n")}` : ""}\n\nCODE D’AUTORISATION : ${c.code}\n\nCe code vaut lettre officielle de stage académique. Il n’est valable qu’auprès des ${(c.allowed_company_ids || []).length ? "deux structures ci-dessus" : "deux (2) structures d’accueil au maximum"} et devient définitivement inutilisable dès que l’une d’elles valide le stage. Il est vérifiable sur la plateforme STEP-Up.\n\nFait à ${uni.city || "Kinshasa"}, le ${new Date(c.created_at).toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" })}\nPour la Coordination de l’établissement : ${L.signataire}`;
    },
    /* lettre consultable par l'étudiant, son établissement, la Coordination STEP-Up et les entreprises qui ont reçu le code */
    letterFor(id) {
      const u = current(), c = (db.stageCodes || []).find((x) => x.id === id); if (!c || !u) return null;
      const ok = !!u && (u.id === c.student_id || canCoord(u) || (isUni(u) && u.university_id === c.university_id) || (u.role === "entreprise" && (c.uses.some((x) => x.entreprise_id === u.id) || (c.allowed_company_ids || []).includes(u.id))));
      return ok ? Stage.view(c) : null;
    },
  };

  /* ═════════ STAGES, COTATIONS PAR LOT, RECTIFICATIONS ═════════ */
  const MENTION = (t) => (t >= 18 ? "La plus grande distinction" : t >= 16 ? "Grande distinction" : t >= 14 ? "Distinction" : t >= 10 ? "Satisfaction" : "Ajourné");
  const RECO = { embauche: "Recommandé pour une embauche", prolongation: "Prolongation / nouveau stage souhaité", recommande: "Recommandé sans réserve", reserve: "Recommandé avec réserves", non: "Non recommandé" };
  const COT_ST = { a_faire: "À coter", brouillon: "Brouillon", transmitted_locked: "Transmise · verrouillée", unlocked: "Déverrouillée pour rectification" };
  const RECT_MOTIFS = { saisie: "Erreur de saisie", oubli: "Élément d’évaluation omis", periode: "Réévaluation sur la fin de période", contestation: "Contestation justifiée de l’étudiant", autre: "Autre" };
  const CRIT = [{ id: "savoir_etre", label: "Savoir-être / Discipline", max: 8 }, { id: "competences", label: "Compétences techniques / Exécution", max: 8 }, { id: "initiative", label: "Initiative / Autonomie", max: 4 }];
  const totalOf = (sc) => Math.round(CRIT.reduce((a, c) => a + (+sc[c.id] || 0), 0) * 10) / 10;
  function caudit(it, action, before, after, motif = "") { const u = current(); (db.cotationAudit = db.cotationAudit || []).unshift({ id: uid("ca"), internship_id: it.id, at: now(), actor: u ? name(u) : "Système", role: u ? u.role : "systeme", action, before: before ? clone(before) : null, after: after ? clone(after) : null, motif }); }
  function relockExpired() {
    let ch = false;
    (db.internships || []).forEach((it) => {
      const c = it.cotation;
      if (c.status === "unlocked" && c.unlock_until && c.unlock_until < now()) {
        c.status = "transmitted_locked"; c.unlock_until = null; ch = true;
        const r = (db.rectifications || []).find((x) => x.internship_id === it.id && x.status === "approuvee"); if (r) { r.status = "expiree"; r.closed_at = now(); }
        caudit(it, "Reverrouillage automatique (délai de rectification expiré)", null, { scores: c.scores, total: c.total }, "");
      }
    });
    if (ch) save();
  }
  function itView(it) {
    const s = user(it.student_id), e = user(it.entreprise_id), uni = Ref.university(it.university_id) || {};
    const rect = (db.rectifications || []).filter((r) => r.internship_id === it.id).sort((a, b) => b.at.localeCompare(a.at));
    return Object.assign(clone(it), { student: s ? { id: s.id, name: name(s), prenom: s.prenom, nom: s.nom, email: s.email, filiere: s.filiere, suId: s.suId } : { name: "Compte supprimé" },
      entreprise: e ? { id: e.id, name: name(e), email: e.email } : { name: "—" }, university: { id: uni.id, name: uni.name, sigle: uni.sigle },
      rectifications: clone(rect), pending_rect: rect.find((r) => r.status === "en_attente") || null, batch: clone((db.cotBatches || []).find((b) => b.id === it.cotation.batch_id) || null),
      audit: (db.cotationAudit || []).filter((x) => x.internship_id === it.id).map(clone) });
  }
  const Interns = {
    CRIT, RECO, COT_ST, RECT_MOTIFS, MENTION, totalOf,
    createDirect(d) { // stage validé directement sur autorisation (sans offre publiée)
      db.internships = db.internships || [];
      db.internships.push({ id: uid("st"), ref: "STG-027-" + pad(db.internships.length + 1), application_id: null, code_id: d.code_id || null, student_id: d.student_id, entreprise_id: d.entreprise_id, university_id: d.university_id, offer_id: null, intitule: d.intitule, type: "STAGE_ACA",
        debut: d.debut, fin: d.fin, maitre: d.maitre, status: "en_cours", created_at: now(), cotation: { status: "a_faire", scores: {}, total: null, mention: "", appreciations: { points_forts: "", axes: "", commentaire: "" }, recommandation: "", version: 0, univ: null } });
    },
    fromApplication(a, o, rdv) {
      db.internships = db.internships || [];
      if (db.internships.some((x) => x.application_id === a.id)) return;
      const s = user(a.student_id), e = user(o.entreprise_id), start = rdv ? rdv.date : new Date().toISOString().slice(0, 10);
      const end = new Date(start + "T12:00"); end.setMonth(end.getMonth() + (o.contrat === "STAGE_ACA" ? 2 : 4));
      const n = db.internships.length + 1;
      db.internships.push({ id: uid("st"), ref: "STG-027-" + pad(n), application_id: a.id, student_id: s.id, entreprise_id: e.id, university_id: s.university_id || null, offer_id: o.id, intitule: o.titre, type: o.contrat,
        debut: start, fin: end.toISOString().slice(0, 10), maitre: { nom: rdv && rdv.lieu && rdv.lieu.contact ? rdv.lieu.contact : `${e.prenom} ${e.nom}`, fonction: "Maître de stage", email: e.email, tel: e.tel || "" },
        status: "en_cours", created_at: now(), cotation: { status: "a_faire", scores: {}, total: null, mention: "", appreciations: { points_forts: "", axes: "", commentaire: "" }, recommandation: "", version: 0, univ: null } });
    },
    /* entreprise */
    mine() { relockExpired(); const u = current(); if (!u) return []; return (db.internships || []).filter((it) => (u.role === "entreprise" && it.entreprise_id === u.id) || canCoord(u)).map(itView).sort((a, b) => a.debut.localeCompare(b.debut)); },
    saveCotation(id, d) {
      relockExpired();
      const u = current(), it = (db.internships || []).find((x) => x.id === id);
      if (!it || !u || u.role !== "entreprise" || it.entreprise_id !== u.id) return { ok: false, err: "Stage introuvable." };
      const c = it.cotation;
      if (c.status === "transmitted_locked") return { ok: false, err: "Cotation transmise et verrouillée : demandez une rectification." };
      const sc = {}; for (const k of CRIT) { const v = d.scores[k.id]; if (v === "" || v == null || isNaN(+v)) return { ok: false, err: `${k.label} : note manquante.` }; if (+v < 0 || +v > k.max) return { ok: false, err: `${k.label} : note entre 0 et ${k.max}.` }; sc[k.id] = Math.round(+v * 2) / 2; }
      const before = { scores: clone(c.scores), total: c.total };
      Object.assign(c, { scores: sc, total: totalOf(sc), mention: MENTION(totalOf(sc)), appreciations: { points_forts: String(d.appreciations.points_forts || "").trim(), axes: String(d.appreciations.axes || "").trim(), commentaire: String(d.appreciations.commentaire || "").trim() }, recommandation: d.recommandation || "", updated_at: now() });
      if (c.status === "a_faire") c.status = "brouillon";
      if (c.status === "unlocked") { // rectification : retransmission immédiate et reverrouillage
        if (!c.appreciations.commentaire && !c.appreciations.points_forts) return { ok: false, err: "Appréciation qualitative obligatoire." };
        c.status = "transmitted_locked"; c.unlock_until = null; c.version += 1; c.transmitted_at = now(); c.univ = Object.assign({}, c.univ, { status: "recue", validated_at: null, validated_by: null });
        const r = (db.rectifications || []).find((x) => x.internship_id === id && x.status === "approuvee"); if (r) { r.status = "appliquee"; r.closed_at = now(); }
        caudit(it, "Cotation rectifiée et reverrouillée", before, { scores: c.scores, total: c.total }, r ? r.justification : "");
        db.users.filter((x) => isUni(x) && x.university_id === it.university_id).forEach((x) => sysMessage(x.email, `Cotation rectifiée · ${name(user(it.student_id))}`, `${name(u)} a rectifié la cotation de ${name(user(it.student_id))} : ${before.total}/20 → ${c.total}/20 (${c.mention}).\nLa cotation est de nouveau verrouillée et attend votre validation académique.`));
        save(); return { ok: true, relocked: true };
      }
      caudit(it, "Cotation enregistrée (brouillon)", before.total == null ? null : before, { scores: c.scores, total: c.total });
      save(); return { ok: true };
    },
    sendBatch(ids) {
      const u = current(); if (!u || u.role !== "entreprise") return { ok: false, err: "Réservé aux entreprises." };
      const L = ids.map((id) => (db.internships || []).find((x) => x.id === id && x.entreprise_id === u.id)).filter(Boolean);
      const bad = L.filter((it) => it.cotation.status !== "brouillon" || it.cotation.total == null);
      if (!L.length) return { ok: false, err: "Sélectionnez au moins une cotation." };
      if (bad.length) return { ok: false, err: `Cotation incomplète ou déjà transmise : ${bad.map((x) => name(user(x.student_id))).join(", ")}.` };
      const noApp = L.filter((it) => !it.cotation.appreciations.commentaire && !it.cotation.appreciations.points_forts);
      if (noApp.length) return { ok: false, err: `Appréciation qualitative manquante : ${noApp.map((x) => name(user(x.student_id))).join(", ")}.` };
      db.cotBatches = db.cotBatches || [];
      const groups = {}; L.forEach((it) => (groups[it.university_id || "none"] = groups[it.university_id || "none"] || []).push(it));
      const refs = [];
      Object.entries(groups).forEach(([uniId, items]) => { // un lot par établissement destinataire
        const b = { id: uid("lot"), ref: "LOT-027-" + pad(db.cotBatches.length + 1), entreprise_id: u.id, university_id: uniId === "none" ? null : uniId, sent_at: now(), sent_by: who(u), count: items.length, internship_ids: items.map((x) => x.id) };
        db.cotBatches.push(b); refs.push(b.ref);
        items.forEach((it) => { Object.assign(it.cotation, { status: "transmitted_locked", batch_id: b.id, transmitted_at: now(), version: (it.cotation.version || 0) + 1, univ: { status: "recue", validated_at: null, validated_by: null } }); caudit(it, `Transmise dans le lot ${b.ref} et verrouillée`, null, { scores: it.cotation.scores, total: it.cotation.total }); });
        const uni = Ref.university(b.university_id) || {};
        db.users.filter((x) => isUni(x) && x.university_id === b.university_id).forEach((x) => sysMessage(x.email, `Lot de cotations reçu · ${b.ref}`, `${name(u)} vous transmet ${items.length} cotation${items.length > 1 ? "s" : ""} de stage :\n${items.map((it) => `· ${name(user(it.student_id))} : ${it.cotation.total}/20 (${it.cotation.mention})`).join("\n")}\n\nÀ valider dans votre espace > Cotations reçues.`));
        audit("Lot de cotations envoyé", b.ref, `${items.length} → ${uni.sigle || uni.name || "—"}`);
      });
      save(); return { ok: true, refs };
    },
    requestRectification(id, d) {
      const u = current(), it = (db.internships || []).find((x) => x.id === id);
      if (!it || !u || u.role !== "entreprise" || it.entreprise_id !== u.id) return { ok: false, err: "Stage introuvable." };
      if (it.cotation.status !== "transmitted_locked") return { ok: false, err: "Seule une cotation transmise et verrouillée peut faire l’objet d’une rectification." };
      if ((db.rectifications || []).some((r) => r.internship_id === id && ["en_attente", "approuvee"].includes(r.status))) return { ok: false, err: "Une demande est déjà en cours pour cette cotation." };
      if (!RECT_MOTIFS[d.motif]) return { ok: false, err: "Choisissez un motif." };
      if (String(d.justification || "").trim().length < 30) return { ok: false, err: "Justification obligatoire (30 caractères minimum)." };
      const sc = {}; for (const k of CRIT) { const v = +d.proposed[k.id]; if (isNaN(v) || v < 0 || v > k.max) return { ok: false, err: `Note proposée invalide : ${k.label} (0 à ${k.max}).` }; sc[k.id] = Math.round(v * 2) / 2; }
      if (totalOf(sc) === it.cotation.total && CRIT.every((k) => sc[k.id] === it.cotation.scores[k.id])) return { ok: false, err: "La note proposée est identique à la note transmise." };
      const r = { id: uid("rq"), internship_id: id, requested_by: who(u), at: now(), motif: d.motif, justification: d.justification.trim(), current: { scores: clone(it.cotation.scores), total: it.cotation.total }, proposed: { scores: sc, total: totalOf(sc), mention: MENTION(totalOf(sc)) }, status: "en_attente" };
      (db.rectifications = db.rectifications || []).push(r);
      caudit(it, "Demande de rectification soumise", r.current, r.proposed, `${RECT_MOTIFS[d.motif]} · ${r.justification}`);
      db.users.filter((x) => isUni(x) && x.university_id === it.university_id).forEach((x) => sysMessage(x.email, `Demande de rectification · ${name(user(it.student_id))}`, `${name(u)} demande à rectifier la cotation de ${name(user(it.student_id))} : ${r.current.total}/20 → ${r.proposed.total}/20.\nMotif : ${RECT_MOTIFS[d.motif]}\n${r.justification}\n\nÀ traiter dans votre espace > Cotations reçues > Rectifications.`));
      save(); return { ok: true };
    },
    /* établissement */
    received() { relockExpired(); const u = current(); if (!isUni(u) && !canCoord(u)) return []; return (db.internships || []).filter((it) => (canCoord(u) || it.university_id === u.university_id) && ["transmitted_locked", "unlocked"].includes(it.cotation.status)).map(itView).sort((a, b) => (b.cotation.transmitted_at || "").localeCompare(a.cotation.transmitted_at || "")); },
    ongoing() { const u = current(); if (!isUni(u)) return []; return (db.internships || []).filter((it) => it.university_id === u.university_id).map(itView); },
    batches() { const u = current(); return (db.cotBatches || []).filter((b) => canCoord(u) || (isUni(u) && b.university_id === u.university_id) || (u.role === "entreprise" && b.entreprise_id === u.id)).map((b) => Object.assign(clone(b), { entreprise: name(user(b.entreprise_id)) })).sort((a, b) => b.sent_at.localeCompare(a.sent_at)); },
    validate(ids, note = "") {
      const u = current(); if (!isUni(u)) return { ok: false, err: "Réservé à l’établissement." };
      let n = 0, skipped = 0;
      ids.forEach((id) => {
        const it = (db.internships || []).find((x) => x.id === id && x.university_id === u.university_id);
        if (!it || it.cotation.status !== "transmitted_locked" || (it.cotation.univ && it.cotation.univ.status === "validee")) { skipped++; return; }
        it.cotation.univ = { status: "validee", validated_at: now(), validated_by: who(u), note }; n++;
        caudit(it, "Validation académique", null, { total: it.cotation.total, mention: it.cotation.mention }, note);
        const s = user(it.student_id); sysMessage(s.email, "Cotation de stage validée", `Bonjour ${s.prenom},\n\nVotre cotation de stage chez ${name(user(it.entreprise_id))} a été validée par votre établissement : ${it.cotation.total}/20 (${it.cotation.mention}).\n\nL’équipe STEP-Up`);
      });
      if (n) audit("Validation académique groupée", name(u), `${n} cotation(s)`); save(); return { ok: true, n, skipped };
    },
    rectifications() { relockExpired(); const u = current(); return (db.rectifications || []).filter((r) => { const it = db.internships.find((x) => x.id === r.internship_id); return it && (canCoord(u) || (isUni(u) && it.university_id === u.university_id) || (u.role === "entreprise" && it.entreprise_id === u.id)); }).map((r) => Object.assign(clone(r), { internship: itView(db.internships.find((x) => x.id === r.internship_id)) })).sort((a, b) => b.at.localeCompare(a.at)); },
    decideRectification(rid, approve, note, hours = 48) {
      const u = current(), r = (db.rectifications || []).find((x) => x.id === rid), it = r && db.internships.find((x) => x.id === r.internship_id);
      if (!r || !isUni(u) || it.university_id !== u.university_id) return { ok: false, err: "Demande introuvable." };
      if (r.status !== "en_attente") return { ok: false, err: "Demande déjà traitée." };
      if (!approve && !String(note || "").trim()) return { ok: false, err: "Indiquez le motif du refus." };
      r.status = approve ? "approuvee" : "refusee"; r.decided_by = name(u); r.decided_at = now(); r.decision_note = String(note || "").trim();
      const e = user(it.entreprise_id), s = user(it.student_id);
      if (approve) {
        it.cotation.status = "unlocked"; it.cotation.unlock_until = new Date(Date.now() + hours * 36e5).toISOString(); r.unlock_until = it.cotation.unlock_until;
        caudit(it, `Rectification approuvée · déverrouillage temporaire (${hours} h)`, r.current, r.proposed, r.decision_note);
        sysMessage(e.email, `Rectification approuvée · ${name(s)}`, `${name(u)} a approuvé votre demande de rectification pour ${name(s)}.\nLa cotation est déverrouillée jusqu’au ${new Date(r.unlock_until).toLocaleString("fr-FR", { dateStyle: "long", timeStyle: "short" })}. Enregistrez la note corrigée : elle sera retransmise et reverrouillée automatiquement.${r.decision_note ? "\n\n" + r.decision_note : ""}`);
      } else {
        caudit(it, "Rectification refusée", r.current, r.proposed, r.decision_note);
        sysMessage(e.email, `Rectification refusée · ${name(s)}`, `${name(u)} a refusé la demande de rectification pour ${name(s)}.\nMotif : ${r.decision_note}`);
      }
      audit(approve ? "Rectification approuvée" : "Rectification refusée", `${it.ref} · ${name(s)}`, r.decision_note);
      save(); return { ok: true };
    },
    counts() {
      relockExpired(); const u = current(); if (!u) return 0;
      if (isUni(u)) return (db.internships || []).filter((it) => it.university_id === u.university_id && it.cotation.status === "transmitted_locked" && !(it.cotation.univ && it.cotation.univ.status === "validee")).length + (db.rectifications || []).filter((r) => r.status === "en_attente" && (db.internships.find((x) => x.id === r.internship_id) || {}).university_id === u.university_id).length;
      if (u.role === "entreprise") return (db.internships || []).filter((it) => it.entreprise_id === u.id && (["a_faire", "brouillon", "unlocked"].includes(it.cotation.status))).length;
      return 0;
    },
  };

  /* ═════════ MESSAGERIE Université ↔ Maître de stage (fils individuels et de groupe) ═════════ */
  function ensureThreads() {
    db.threads = db.threads || [];
    (db.internships || []).forEach((it) => {
      if (!it.university_id) return;
      if (!db.threads.some((t) => t.type === "groupe" && t.university_id === it.university_id && t.entreprise_id === it.entreprise_id))
        db.threads.push({ id: uid("th"), type: "groupe", university_id: it.university_id, entreprise_id: it.entreprise_id, internship_id: null, messages: [], read: {}, created_at: now() });
      if (!db.threads.some((t) => t.type === "individuel" && t.internship_id === it.id))
        db.threads.push({ id: uid("th"), type: "individuel", university_id: it.university_id, entreprise_id: it.entreprise_id, internship_id: it.id, messages: [], read: {}, created_at: now() });
    });
  }
  const Threads = {
    list() {
      ensureThreads(); const u = current(); if (!u) return [];
      return db.threads.filter((t) => (isUni(u) && t.university_id === u.university_id) || (u.role === "entreprise" && t.entreprise_id === u.id)).map((t) => {
        const it = t.internship_id && db.internships.find((x) => x.id === t.internship_id), uni = Ref.university(t.university_id) || {};
        const members = [...new Set(db.internships.filter((x) => x.university_id === t.university_id && x.entreprise_id === t.entreprise_id).map((x) => name(user(x.student_id))))];
        const last = t.messages[t.messages.length - 1], seen = t.read[u.id] || "";
        return Object.assign(clone(t), { entreprise: name(user(t.entreprise_id)), university: uni.name, university_sigle: uni.sigle, student: it ? name(user(it.student_id)) : null, stage: it ? it.intitule : null, members, last,
          unread: t.messages.filter((m) => m.at > seen && m.from !== u.id).length });
      }).sort((a, b) => (a.last && b.last ? b.last.at.localeCompare(a.last.at) : (!!b.last - !!a.last) || (a.type === b.type ? 0 : a.type === "groupe" ? -1 : 1)));
      // fils actifs d'abord (dernier message le plus récent), puis groupes, puis fils individuels vides
    },
    send(threadId, body) {
      const u = current(), t = (db.threads || []).find((x) => x.id === threadId);
      if (!t || !u || !((isUni(u) && t.university_id === u.university_id) || (u.role === "entreprise" && t.entreprise_id === u.id))) return { ok: false, err: "Fil introuvable." };
      if (!String(body || "").trim()) return { ok: false, err: "Message vide." };
      const m = { id: uid("tm"), from: u.id, from_name: name(u), role: u.role, at: now(), body: body.trim() }; t.messages.push(m); t.read[u.id] = m.at;
      const it = t.internship_id && db.internships.find((x) => x.id === t.internship_id);
      const subject = `${t.type === "groupe" ? "Groupe de stagiaires" : "Stage de " + name(user(it.student_id))} · message de ${name(u)}`;
      const to = isUni(u) ? [user(t.entreprise_id)] : db.users.filter((x) => isUni(x) && x.university_id === t.university_id);
      to.forEach((x) => x && sysMessage(x.email, subject, `${body.trim()}\n\n— Répondez depuis votre espace STEP-Up > ${isUni(x) ? "Messagerie maîtres de stage" : "Messagerie établissements"}.`));
      save(); return { ok: true };
    },
    markRead(threadId) { const u = current(), t = (db.threads || []).find((x) => x.id === threadId); if (t && u) { t.read[u.id] = now(); save(); } },
    unread() { return Threads.list().reduce((a, t) => a + t.unread, 0); },
  };

  /* ═════════ ENTREPRISES : « Ouvert aux demandes de stage académique » ═════════
     ≈ PATCH /api/company/internship-availability · GET /api/companies/available-for-academic-internship?q= */
  const Companies = {
    availability(u) { u = u || current(); return Object.assign({ open: false, capacity: null, fields: [] }, (u && u.academic) || {}); },
    setAvailability(patch) {
      const u = current(); if (!u || u.role !== "entreprise") return { ok: false, err: "Réservé aux entreprises." };
      const a = Companies.availability(u);
      if ("open" in patch) a.open = !!patch.open;
      if ("capacity" in patch) {
        const v = patch.capacity === "" || patch.capacity == null ? null : +patch.capacity;
        if (v !== null && (!Number.isInteger(v) || v < 1 || v > 200)) return { ok: false, err: "Nombre de places : entier entre 1 et 200, ou vide." };
        a.capacity = v;
      }
      if ("fields" in patch) a.fields = [...new Set((patch.fields || []).map((f) => Ref.addField(f).name).filter(Boolean))];
      a.updated_at = now(); u.academic = a; save();
      if ("open" in patch) audit(a.open ? "Ouvert aux demandes de stage académique" : "Fermé aux demandes de stage académique", name(u));
      return { ok: true, academic: clone(a) };
    },
    available(q = "") {
      const today = new Date().toISOString().slice(0, 10), k = fold(q);
      return db.users.filter((u) => u.role === "entreprise" && u.statut === "actif").map((u) => {
        const a = Companies.availability(u), offers = (db.offres || []).filter((o) => o.entreprise_id === u.id && o.contrat === "STAGE_ACA" && o.statut === "publiee" && (!o.limite || o.limite >= today));
        return { id: u.id, name: name(u), ville: u.ville || "", pays: u.pays || "", open: a.open, capacity: a.capacity, fields: a.fields, offers: offers.length,
          badges: [a.open ? "Ouvert aux demandes de stage" : null, offers.length ? `Offre active${offers.length > 1 ? " (" + offers.length + ")" : ""}` : null].filter(Boolean) };
      }).filter((c) => (c.open || c.offers) && (!k || fold(`${c.name} ${c.ville}`).includes(k))).sort((a, b) => a.name.localeCompare(b.name, "fr"));
    },
  };

  /* ═════════ DEMANDES D'AUTORISATION DE STAGE ACADÉMIQUE (étudiant → Département des stages) ═════════ */
  const REQ_ST = { pending_department: "En attente de validation du Département des stages", approved: "Validée · code généré", rejected: "Refusée" };
  function reqView(r) {
    const s = user(r.student_id), uni = Ref.university(r.university_id) || {}, c = r.code_id && (db.stageCodes || []).find((x) => x.id === r.code_id);
    const comp = (id) => { const e = user(id) || {}, av = Companies.available().find((x) => x.id === id); return { id, name: name(e) || "Entreprise supprimée", ville: e.ville || "", badges: av ? av.badges : [], available: !!av, response: c ? ((c.company_responses || {})[id] || (c.status === "validated_and_locked" ? "cloturee" : "en_attente")) : null }; };
    return Object.assign(clone(r), { status_label: REQ_ST[r.status], student: s ? { id: s.id, name: name(s), prenom: s.prenom, nom: s.nom, email: s.email, filiere: s.filiere, niveau: s.niveau, suId: s.suId } : null,
      university: { id: uni.id, name: uni.name, sigle: uni.sigle }, company_1: comp(r.company_choice_1_id), company_2: comp(r.company_choice_2_id), code: c ? Stage.view(c) : null, validated_by: r.validated_by_user_id ? name(user(r.validated_by_user_id)) : null });
  }
  const Requests = {
    REQ_ST,
    context() { // ce que le formulaire affiche en lecture seule + éligibilité
      const u = current(); if (!u || u.role !== "etudiant") return null;
      const uni = Ref.university(u.university_id), dept = db.users.some((x) => isUni(x) && x.university_id === u.university_id && x.statut === "actif");
      const activeCode = (db.stageCodes || []).find((c) => c.student_id === u.id && c.status === "active");
      const open = (db.stageRequests || []).find((r) => r.student_id === u.id && r.status === "pending_department");
      return { university: uni ? { id: uni.id, name: uni.name, sigle: uni.sigle, status: uni.status } : null, filiere: u.filiere || "", niveau: (Ref.level(u.niveau) || {}).label || "", department: dept,
        can_request: !!uni && uni.status === "validee" && dept && !activeCode && !open,
        block: !uni ? "Renseignez votre université dans votre profil." : uni.status !== "validee" ? "Votre établissement est en attente de validation par l’administrateur STEP-Up." : !dept ? "Le Département des stages de votre établissement n’est pas encore inscrit sur STEP-Up." : activeCode ? "Vous avez déjà un code d’autorisation actif." : open ? "Une demande est déjà en attente de validation." : "" };
    },
    create(d) {
      const u = current(), ctx = Requests.context(); if (!ctx) return { ok: false, err: "Réservé aux étudiants." };
      if (!ctx.can_request) return { ok: false, err: ctx.block };
      const c1 = d.company_choice_1_id, c2 = d.company_choice_2_id;
      if (!c1 || !c2) return { ok: false, err: "Choisissez 2 entreprises." };
      if (c1 === c2) return { ok: false, err: "Les deux entreprises doivent être différentes." };
      const avail = new Set(Companies.available().map((x) => x.id));
      const bad = [c1, c2].filter((id) => !avail.has(id)); if (bad.length) return { ok: false, err: `${bad.map((id) => name(user(id))).join(", ")} n’accepte pas de stage académique pour le moment.` };
      if (!d.debut || !d.fin || d.fin <= d.debut) return { ok: false, err: "Indiquez une période souhaitée valide." };
      if (d.debut < new Date().toISOString().slice(0, 10)) return { ok: false, err: "La période doit commencer dans le futur." };
      const r = { id: uid("rq"), student_id: u.id, university_id: u.university_id, company_choice_1_id: c1, company_choice_2_id: c2, academic_year: d.academic_year || "2026-2027",
        desired_period: { debut: d.debut, fin: d.fin }, motivation: String(d.motivation || "").trim(), status: "pending_department", rejection_reason: null, generated_code: null, code_id: null, authorization_letter_url: null,
        validated_by_user_id: null, validated_at: null, created_at: now() };
      (db.stageRequests = db.stageRequests || []).push(r);
      db.users.filter((x) => isUni(x) && x.university_id === u.university_id).forEach((x) => sysMessage(x.email, `Demande d’autorisation de stage · ${name(u)}`, `${name(u)} (${u.filiere || "—"}) demande un code d’autorisation de stage académique pour :\n  1. ${name(user(c1))}\n  2. ${name(user(c2))}\nPériode souhaitée : du ${new Date(d.debut + "T12:00").toLocaleDateString("fr-FR")} au ${new Date(d.fin + "T12:00").toLocaleDateString("fr-FR")}.\n\nÀ traiter dans votre espace > Codes de stage > Demandes d’autorisation.`));
      audit("Demande d’autorisation de stage", name(u), `${name(user(c1))} / ${name(user(c2))}`);
      save(); return { ok: true, request: reqView(r) };
    },
    mine() { const u = current(); return (db.stageRequests || []).filter((r) => r.student_id === u.id).sort((a, b) => b.created_at.localeCompare(a.created_at)).map(reqView); },
    forUniversity() { const u = current(); if (!isUni(u)) return []; return (db.stageRequests || []).filter((r) => r.university_id === u.university_id).sort((a, b) => (a.status === "pending_department" ? -1 : 0) - (b.status === "pending_department" ? -1 : 0) || b.created_at.localeCompare(a.created_at)).map(reqView); },
    /* « Valider & Générer le Code » : une seule opération (code limité aux 2 entreprises + lettre + notifications) */
    approve(id, letter) {
      const u = current(), r = (db.stageRequests || []).find((x) => x.id === id);
      if (!r || !isUni(u) || r.university_id !== u.university_id) return { ok: false, err: "Demande introuvable." };
      if (r.status !== "pending_department") return { ok: false, err: "Demande déjà traitée." };
      const snapshot = JSON.stringify(db); // transaction : tout ou rien
      try {
        const g = Stage.generate(r.student_id, Object.assign({}, letter, { debut: letter.debut || r.desired_period.debut, fin: letter.fin || r.desired_period.fin, companies: [r.company_choice_1_id, r.company_choice_2_id], request_id: r.id }));
        if (!g.ok) { db = JSON.parse(snapshot); return g; }
        Object.assign(r, { status: "approved", code_id: g.code.id, generated_code: g.code.code, authorization_letter_url: `lettre:${g.code.id}`, validated_by_user_id: u.id, validated_at: now() });
        save(); return { ok: true, request: reqView(r), code: g.code };
      } catch (e) { db = JSON.parse(snapshot); return { ok: false, err: "Échec de la génération : aucune modification enregistrée." }; }
    },
    reject(id, reason) {
      const u = current(), r = (db.stageRequests || []).find((x) => x.id === id);
      if (!r || !isUni(u) || r.university_id !== u.university_id) return { ok: false, err: "Demande introuvable." };
      if (r.status !== "pending_department") return { ok: false, err: "Demande déjà traitée." };
      if (!String(reason || "").trim()) return { ok: false, err: "Indiquez le motif du refus." };
      Object.assign(r, { status: "rejected", rejection_reason: reason.trim(), validated_by_user_id: u.id, validated_at: now() });
      const s = user(r.student_id); sysMessage(s.email, "Demande d’autorisation de stage refusée", `Bonjour ${s.prenom},\n\nLe Département des stages de votre établissement n’a pas validé votre demande.\nMotif : ${reason.trim()}\n\nVous pouvez déposer une nouvelle demande depuis votre espace > Mon stage académique.\n\nL’équipe STEP-Up`);
      audit("Demande d’autorisation refusée", name(s), reason.trim()); save(); return { ok: true };
    },
    pendingCount() { const u = current(); return isUni(u) ? (db.stageRequests || []).filter((r) => r.university_id === u.university_id && r.status === "pending_department").length : 0; },
  };
  /* ═════════ FICHIERS (IndexedDB : les binaires ne tiennent pas dans localStorage) ═════════ */
  const Files = (() => {
    let dbp = null;
    const open = () => dbp || (dbp = new Promise((res, rej) => { const r = indexedDB.open("stepup.files", 1); r.onupgradeneeded = () => r.result.createObjectStore("f"); r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error); }));
    const tx = async (mode, fn) => { const d = await open(); return new Promise((res, rej) => { const t = d.transaction("f", mode), s = t.objectStore("f"), r = fn(s); t.oncomplete = () => res(r && r.result); t.onerror = () => rej(t.error); }); };
    return {
      async put(blob, id = uid("fi")) { await tx("readwrite", (s) => s.put(blob, id)); return id; },
      get: (id) => tx("readonly", (s) => s.get(id)),
      del: (id) => tx("readwrite", (s) => s.delete(id)),
      clear: () => tx("readwrite", (s) => s.clear()),
    };
  })();
  /* Contrôle strict du format : extension + type MIME + signature binaire (on ne se fie pas au nom du fichier) */
  const VALVE_MAX = 10 * 1024 * 1024;
  async function checkValveFile(file) {
    if (!file) return { ok: false, err: "Choisissez un fichier." };
    const ext = (/\.([a-z0-9]+)$/i.exec(file.name || "") || [])[1];
    const kind = /^(jpe?g)$/i.test(ext || "") ? "jpeg" : /^pdf$/i.test(ext || "") ? "pdf" : null;
    if (!kind) return { ok: false, err: "Format refusé : seuls les fichiers .jpeg, .jpg et .pdf sont acceptés." };
    if (file.type && file.type !== (kind === "pdf" ? "application/pdf" : "image/jpeg")) return { ok: false, err: `Le contenu du fichier ne correspond pas à l’extension .${ext.toLowerCase()}.` };
    if (file.size > VALVE_MAX) return { ok: false, err: "Fichier trop volumineux : 10 Mo maximum." };
    if (!file.size) return { ok: false, err: "Le fichier est vide." };
    const head = new Uint8Array(await file.slice(0, 5).arrayBuffer());
    const sig = kind === "pdf" ? String.fromCharCode(...head) === "%PDF-" : head[0] === 0xff && head[1] === 0xd8 && head[2] === 0xff;
    if (!sig) return { ok: false, err: kind === "pdf" ? "Ce fichier n’est pas un PDF valide." : "Ce fichier n’est pas une image JPEG valide." };
    return { ok: true, kind, mime: kind === "pdf" ? "application/pdf" : "image/jpeg" };
  }

  /* ═════════ ACTUALITÉS (publication : Coordination STEP-Up uniquement) ═════════ */
  const NEWS_CAT = { officielle: "Annonce officielle", opportunites: "Opportunités", partenariats: "Partenariats", evenements: "Événements", success: "Success Story" };
  const isCoord = (u) => u && u.role === "coordination"; // STEPUP_COORDINATION
  function newsView(n) { const a = user(n.author_id); return Object.assign(clone(n), { category_label: NEWS_CAT[n.category], author: a ? name(a) : "Coordination STEP-Up" }); }
  const News = {
    CAT: NEWS_CAT,
    canPublish() { return isCoord(current()); },
    list({ cat = "", q = "" } = {}) {
      const u = current(); if (!u) return [];
      const k = fold(q);
      return (db.news || []).filter((n) => (n.status === "publie" || (isCoord(u) && n.status === "brouillon")) && (!cat || n.category === cat) && (!k || fold(`${n.title} ${n.excerpt} ${n.body}`).includes(k)))
        .sort((a, b) => (b.published_at || b.updated_at).localeCompare(a.published_at || a.updated_at)).map(newsView);
    },
    featured() { return News.list().filter((n) => n.is_featured && n.status === "publie").slice(0, 6); },
    get(id, { count = false } = {}) {
      const u = current(), n = (db.news || []).find((x) => x.id === id);
      if (!u || !n || (n.status !== "publie" && !isCoord(u))) return null;
      if (count && n.status === "publie") { n.views = (n.views || 0) + 1; n.viewers = n.viewers || []; if (!n.viewers.includes(u.id)) n.viewers.push(u.id); save(); }
      return newsView(n);
    },
    async save(d, coverFile) {
      const u = current(); if (!isCoord(u)) return { ok: false, err: "Publication réservée à la Coordination STEP-Up." };
      const title = String(d.title || "").trim(), body = String(d.body || "").trim();
      if (title.length < 6) return { ok: false, err: "Titre trop court (6 caractères minimum)." };
      if (!NEWS_CAT[d.category]) return { ok: false, err: "Choisissez un type d’actualité." };
      if (body.length < 40) return { ok: false, err: "Le contenu de l’article est trop court." };
      let n = d.id && (db.news || []).find((x) => x.id === d.id);
      let cover = n ? n.cover_file_id : null;
      if (coverFile) {
        if (!/^image\/(jpeg|png|webp)$/.test(coverFile.type)) return { ok: false, err: "Image de couverture : JPEG, PNG ou WebP." };
        if (coverFile.size > 4 * 1024 * 1024) return { ok: false, err: "Image de couverture : 4 Mo maximum." };
        if (cover) await Files.del(cover); cover = await Files.put(coverFile);
      } else if (d.remove_cover && cover) { await Files.del(cover); cover = null; }
      const status = d.status === "brouillon" ? "brouillon" : "publie";
      const fields = { title, category: d.category, excerpt: String(d.excerpt || "").trim() || body.split(/\n/)[0].slice(0, 180), body, is_featured: !!d.is_featured, status, cover_file_id: cover,
        event: d.category === "evenements" ? { date: d.event_date || "", lieu: String(d.event_lieu || "").trim() } : null, updated_at: now() };
      const firstPublish = status === "publie" && !(n && n.published_at);
      if (n) { if (status === "publie" && !n.published_at) fields.published_at = now(); Object.assign(n, fields); }
      else { n = Object.assign({ id: uid("nw"), author_id: u.id, created_at: now(), published_at: status === "publie" ? now() : null, views: 0, viewers: [] }, fields); (db.news = db.news || []).push(n); }
      audit(status === "publie" ? "Actualité publiée" : "Actualité enregistrée en brouillon", title, NEWS_CAT[d.category] + (fields.is_featured ? " · à la une" : ""));
      if (firstPublish) notify([], { audience: "all", kind: "actualite", title: `Actualité · ${title}`, body: fields.excerpt, link: "#/actualites" });
      save(); return { ok: true, news: newsView(n) };
    },
    toggleFeatured(id) { const u = current(), n = (db.news || []).find((x) => x.id === id); if (!isCoord(u) || !n) return { ok: false, err: "Action réservée à la Coordination STEP-Up." }; n.is_featured = !n.is_featured; n.updated_at = now(); save(); return { ok: true, is_featured: n.is_featured }; },
    async remove(id) {
      const u = current(), n = (db.news || []).find((x) => x.id === id); if (!isCoord(u) || !n) return { ok: false, err: "Action réservée à la Coordination STEP-Up." };
      if (n.cover_file_id) await Files.del(n.cover_file_id);
      db.news = db.news.filter((x) => x.id !== id); audit("Actualité supprimée", n.title); save(); return { ok: true };
    },
    unseen() { const u = current(); return u ? (db.news || []).filter((n) => n.status === "publie" && !(n.viewers || []).includes(u.id) && n.published_at > ago(14)).length : 0; },
    cover: (id) => Files.get(id),
  };

  /* ═════════ MON AUDITOIRE : troisième valve, propre à une promotion et à une année académique ═════════
     - Un étudiant crée l'auditoire de sa promotion pour l'année en cours : il en devient le chef de promotion.
     - Accès : invitation du chef (lien), demande de l'étudiant au chef (lien que le chef confirme),
       ou lien d'invitation partagé par le chef. Seuls les membres voient les avis ; seul le chef publie.
     - Durée de vie : une année académique (1er octobre → 30 septembre). Ensuite l'auditoire, ses avis et
       leurs fichiers disparaissent (purge au démarrage et à chaque consultation). */
  const AUD_LINK = "#/e-valve?t=auditoire";
  function academicYear(d = new Date()) {
    const y = d.getFullYear(), start = d.getMonth() >= 9 ? y : y - 1; // l'année académique commence le 1er octobre
    return { label: `${start}-${start + 1}`, expires_at: new Date(start + 1, 8, 30, 23, 59, 59).toISOString() };
  }
  const audAlive = (a) => !!a && a.expires_at > now();
  const audOf = (u) => u && (db.auditoires || []).find((a) => audAlive(a) && a.members.includes(u.id));
  const isAudChef = (u, a) => !!u && !!a && a.chef_id === u.id;
  function audView(a, u) {
    if (!a) return null;
    const uni = Ref.university(a.university_id), chef = user(a.chef_id);
    return { id: a.id, name: a.name, academic_year: a.academic_year, expires_at: a.expires_at, university: uni ? (uni.sigle || uni.name) : "",
      chef: chef ? { id: chef.id, name: name(chef), email: chef.email } : null, is_chef: isAudChef(u, a), member_count: a.members.length,
      join_link: isAudChef(u, a) ? `${AUD_LINK}&join=${a.join_token}` : null,
      members: isAudChef(u, a) || a.members.includes(u && u.id) ? a.members.map((id) => user(id)).filter(Boolean).map((x) => ({ id: x.id, name: name(x), email: x.email, chef: x.id === a.chef_id })) : [],
      pending: isAudChef(u, a) ? a.invites.filter((i) => i.status === "pending").map((i) => ({ ...i, who: i.kind === "request" ? name(user(i.from_id)) : i.to_email })) : [] };
  }
  /** Supprime les auditoires de l'année écoulée, leurs avis et leurs fichiers. */
  async function purgeAuditoires() {
    const dead = (db.auditoires || []).filter((a) => !audAlive(a));
    if (!dead.length) return 0;
    const ids = new Set(dead.map((a) => a.id));
    for (const n of (db.valve || []).filter((x) => x.category === "auditoire" && ids.has(x.auditoire_id))) { try { await Files.del(n.file.id); } catch (_) {} }
    db.valve = (db.valve || []).filter((x) => !(x.category === "auditoire" && ids.has(x.auditoire_id)));
    db.auditoires = db.auditoires.filter((a) => !ids.has(a.id));
    dead.forEach((a) => audit("Auditoire expiré et supprimé", a.name, a.academic_year));
    save(); return dead.length;
  }
  function audInviteFind(token, kind) {
    for (const a of (db.auditoires || []).filter(audAlive)) { const i = a.invites.find((x) => x.token === token && (!kind || x.kind === kind)); if (i) return { a, i }; }
    return null;
  }
  function audJoin(a, s) {
    if (!a.members.includes(s.id)) a.members.push(s.id);
    a.invites.forEach((i) => { if (i.status === "pending" && (i.from_id === s.id || i.to_email === s.email)) i.status = "accepted"; });
  }
  const Auditoire = {
    year: () => academicYear(),
    mine() { const u = current(); return audView(audOf(u), u); },
    /** Auditoires de mon établissement pour l'année en cours (pour en demander l'accès). */
    joinable() {
      const u = current(); if (!u || u.role !== "etudiant" || audOf(u)) return [];
      return (db.auditoires || []).filter((a) => audAlive(a) && a.university_id === u.university_id)
        .map((a) => ({ ...audView(a, u), requested: a.invites.some((i) => i.kind === "request" && i.from_id === u.id && i.status === "pending") }));
    },
    /** Crée l'auditoire de ma promotion pour l'année : je deviens chef de promotion. */
    create(d) {
      const u = current();
      if (!u || u.role !== "etudiant") return { ok: false, err: "Seul un étudiant peut créer l’auditoire de sa promotion." };
      if (audOf(u)) return { ok: false, err: "Vous faites déjà partie d’un auditoire cette année." };
      if (!u.university_id) return { ok: false, err: "Indiquez d’abord votre établissement dans votre profil." };
      const nm = String(d.name || "").replace(/\s+/g, " ").trim();
      if (nm.length < 3) return { ok: false, err: "Donnez le nom de votre promotion (ex. L3 Sciences économiques)." };
      const y = academicYear();
      if ((db.auditoires || []).some((a) => audAlive(a) && a.university_id === u.university_id && fold(a.name) === fold(nm)))
        return { ok: false, err: "Cet auditoire existe déjà cette année : demandez à le rejoindre." };
      const a = { id: uid("au"), university_id: u.university_id, name: nm, academic_year: y.label, expires_at: y.expires_at, chef_id: u.id, members: [u.id],
        invites: [], join_token: uid("aj") + uid(""), created_at: now() };
      (db.auditoires = db.auditoires || []).push(a);
      audit("Auditoire créé", nm, `${y.label} · chef : ${name(u)}`); save();
      return { ok: true, auditoire: audView(a, u) };
    },
    /** Le chef invite des étudiants par e-mail : chacun reçoit une notification et un lien d'acceptation. */
    invite(emails) {
      const u = current(), a = audOf(u);
      if (!isAudChef(u, a)) return { ok: false, err: "Seul le chef de promotion peut inviter." };
      const list = [...new Set(String(emails || "").split(/[\s,;]+/).map((e) => e.trim().toLowerCase()).filter(Boolean))];
      if (!list.length) return { ok: false, err: "Indiquez au moins une adresse e-mail." };
      const bad = list.filter((e) => !validEmail(e)); if (bad.length) return { ok: false, err: "Adresse invalide : " + bad.join(", ") };
      let sent = 0; const skipped = [];
      for (const e of list) {
        const s = byEmail(e);
        if (s && (s.role !== "etudiant" || (s.university_id && s.university_id !== a.university_id))) { skipped.push(e); continue; }
        if (s && a.members.includes(s.id)) { skipped.push(e); continue; }
        if (a.invites.some((i) => i.kind === "invite" && i.to_email === e && i.status === "pending")) { skipped.push(e); continue; }
        const inv = { id: uid("ai"), token: uid("t") + uid(""), kind: "invite", from_id: u.id, to_email: e, status: "pending", created_at: now() };
        a.invites.push(inv); sent++;
        sysMessage(e, `Invitation · auditoire ${a.name}`, `Bonjour,\n\n${name(u)}, chef de promotion, vous invite à rejoindre l’auditoire « ${a.name} » (${a.academic_year}) sur STEP-Up : la valve des avis de votre promotion.\n\nOuvrez l’invitation : ${AUD_LINK}&inv=${inv.token}\n\nCet auditoire disparaîtra à la fin de l’année académique.`, `${AUD_LINK}&inv=${inv.token}`);
      }
      audit("Invitations envoyées · auditoire", a.name, `${sent} invitation(s)`); save();
      return { ok: true, sent, skipped };
    },
    /** L'étudiant demande à rejoindre un auditoire (choisi dans la liste ou désigné par l'e-mail du chef). */
    request({ auditoireId, chefEmail } = {}) {
      const u = current();
      if (!u || u.role !== "etudiant") return { ok: false, err: "Réservé aux étudiants." };
      if (audOf(u)) return { ok: false, err: "Vous faites déjà partie d’un auditoire cette année." };
      let a = auditoireId && (db.auditoires || []).find((x) => x.id === auditoireId && audAlive(x));
      if (!a && chefEmail) { const c = byEmail(String(chefEmail).trim()); a = c && (db.auditoires || []).find((x) => audAlive(x) && x.chef_id === c.id); }
      if (!a) return { ok: false, err: chefEmail ? "Aucun auditoire de cette année n’est dirigé par cette adresse." : "Auditoire introuvable." };
      if (a.university_id !== u.university_id) return { ok: false, err: "Cet auditoire appartient à un autre établissement." };
      if (a.invites.some((i) => i.kind === "request" && i.from_id === u.id && i.status === "pending")) return { ok: false, err: "Votre demande est déjà en attente de confirmation." };
      const r = { id: uid("ar"), token: uid("t") + uid(""), kind: "request", from_id: u.id, to_email: (user(a.chef_id) || {}).email, status: "pending", created_at: now() };
      a.invites.push(r);
      const chef = user(a.chef_id);
      if (chef) sysMessage(chef.email, `Demande d’accès · auditoire ${a.name}`, `Bonjour ${chef.prenom},\n\n${name(u)} (${u.email}) demande à rejoindre l’auditoire « ${a.name} » (${a.academic_year}).\n\nConfirmez et activez son accès : ${AUD_LINK}&req=${r.token}`, `${AUD_LINK}&req=${r.token}`);
      audit("Demande d’accès · auditoire", a.name, name(u)); save();
      return { ok: true, auditoire: a.name, chef: chef ? name(chef) : "" };
    },
    /** Lecture d'un lien : invitation (inv), demande (req) ou lien partagé (join). */
    link({ inv, req, join }) {
      const u = current();
      if (inv) { const f = audInviteFind(inv, "invite"); if (!f) return { kind: "invalid" }; return { kind: "invite", token: inv, status: f.i.status, auditoire: f.a.name, year: f.a.academic_year, from: name(user(f.i.from_id)), mine: !!u && u.email === f.i.to_email }; }
      if (req) { const f = audInviteFind(req, "request"); if (!f) return { kind: "invalid" }; return { kind: "request", token: req, status: f.i.status, auditoire: f.a.name, year: f.a.academic_year, student: name(user(f.i.from_id)), email: (user(f.i.from_id) || {}).email, chef: isAudChef(u, f.a) }; }
      if (join) { const a = (db.auditoires || []).find((x) => audAlive(x) && x.join_token === join); if (!a) return { kind: "invalid" }; return { kind: "join", token: join, auditoire: a.name, year: a.academic_year, chef: name(user(a.chef_id)), member: !!u && a.members.includes(u.id) }; }
      return { kind: "none" };
    },
    /** L'étudiant invité accepte (ou refuse) l'invitation du chef. */
    answerInvite(token, accept) {
      const u = current(), f = audInviteFind(token, "invite");
      if (!f || f.i.status !== "pending") return { ok: false, err: "Invitation introuvable ou déjà traitée." };
      if (!u || u.email !== f.i.to_email) return { ok: false, err: "Cette invitation a été envoyée à une autre adresse." };
      if (accept && audOf(u)) return { ok: false, err: "Vous faites déjà partie d’un auditoire cette année." };
      if (accept && u.university_id && u.university_id !== f.a.university_id) return { ok: false, err: "Cet auditoire appartient à un autre établissement." };
      f.i.status = accept ? "accepted" : "declined";
      if (accept) audJoin(f.a, u);
      const chef = user(f.a.chef_id);
      if (chef) sysMessage(chef.email, `${accept ? "Invitation acceptée" : "Invitation déclinée"} · ${f.a.name}`, `${name(u)} a ${accept ? "rejoint" : "décliné l’invitation à"} l’auditoire « ${f.a.name} ».`);
      audit(accept ? "Auditoire rejoint (invitation)" : "Invitation déclinée · auditoire", f.a.name, name(u)); save();
      return { ok: true };
    },
    /** Le chef confirme (active l'accès) ou refuse une demande. */
    answerRequest(token, accept) {
      const u = current(), f = audInviteFind(token, "request");
      if (!f || f.i.status !== "pending") return { ok: false, err: "Demande introuvable ou déjà traitée." };
      if (!isAudChef(u, f.a)) return { ok: false, err: "Seul le chef de promotion peut confirmer cette demande." };
      const s = user(f.i.from_id); if (!s) return { ok: false, err: "Étudiant introuvable." };
      if (accept && audOf(s)) { f.i.status = "declined"; save(); return { ok: false, err: "Cet étudiant fait déjà partie d’un autre auditoire." }; }
      f.i.status = accept ? "accepted" : "declined";
      if (accept) audJoin(f.a, s);
      sysMessage(s.email, accept ? `Accès activé · auditoire ${f.a.name}` : `Demande refusée · auditoire ${f.a.name}`,
        accept ? `Bonjour ${s.prenom},\n\n${name(u)} a confirmé votre accès à l’auditoire « ${f.a.name} » (${f.a.academic_year}).\n\nOuvrez la valve : ${AUD_LINK}` : `Bonjour ${s.prenom},\n\nLe chef de promotion n’a pas confirmé votre demande d’accès à l’auditoire « ${f.a.name} ».`, AUD_LINK);
      audit(accept ? "Accès activé · auditoire" : "Demande refusée · auditoire", f.a.name, name(s)); save();
      return { ok: true };
    },
    /** Lien d'invitation partagé par le chef : un étudiant du même établissement rejoint directement. */
    joinByLink(token) {
      const u = current(), a = (db.auditoires || []).find((x) => audAlive(x) && x.join_token === token);
      if (!a) return { ok: false, err: "Lien d’invitation invalide ou expiré." };
      if (!u || u.role !== "etudiant") return { ok: false, err: "Réservé aux étudiants." };
      if (a.members.includes(u.id)) return { ok: true, already: true };
      if (audOf(u)) return { ok: false, err: "Vous faites déjà partie d’un autre auditoire cette année." };
      if (u.university_id && u.university_id !== a.university_id) return { ok: false, err: "Cet auditoire appartient à un autre établissement." };
      audJoin(a, u);
      const chef = user(a.chef_id); if (chef) sysMessage(chef.email, `Nouveau membre · ${a.name}`, `${name(u)} a rejoint l’auditoire « ${a.name} » avec votre lien d’invitation.`);
      audit("Auditoire rejoint (lien)", a.name, name(u)); save();
      return { ok: true };
    },
    /** Le chef génère un nouveau lien (l'ancien cesse de fonctionner). */
    renewLink() { const u = current(), a = audOf(u); if (!isAudChef(u, a)) return { ok: false }; a.join_token = uid("aj") + uid(""); save(); return { ok: true, link: `${AUD_LINK}&join=${a.join_token}` }; },
    removeMember(id) {
      const u = current(), a = audOf(u);
      if (!isAudChef(u, a) || id === a.chef_id) return { ok: false, err: "Action impossible." };
      a.members = a.members.filter((x) => x !== id); audit("Membre retiré · auditoire", a.name, name(user(id))); save(); return { ok: true };
    },
    leave() {
      const u = current(), a = audOf(u);
      if (!a) return { ok: false };
      if (isAudChef(u, a) && a.members.length > 1) return { ok: false, err: "Transmettez d’abord le rôle de chef de promotion à un autre membre." };
      a.members = a.members.filter((x) => x !== u.id);
      if (!a.members.length) { db.auditoires = db.auditoires.filter((x) => x.id !== a.id); db.valve = (db.valve || []).filter((x) => x.auditoire_id !== a.id); }
      audit("Auditoire quitté", a.name, name(u)); save(); return { ok: true };
    },
    transferChef(id) {
      const u = current(), a = audOf(u);
      if (!isAudChef(u, a) || !a.members.includes(id) || id === u.id) return { ok: false, err: "Action impossible." };
      a.chef_id = id; const c = user(id);
      if (c) sysMessage(c.email, `Vous êtes chef de promotion · ${a.name}`, `${name(u)} vous a confié le rôle de chef de promotion de l’auditoire « ${a.name} ».`);
      audit("Chef de promotion transmis", a.name, name(c)); save(); return { ok: true };
    },
    purge: purgeAuditoires,
  };

  /* ═════════ e-VALVE : Student Valve (université → ses étudiants) · Public Valve (Coordination → tous) ═════════ */
  const VALVE_CAT = { student: "Student Valve", auditoire: "Mon auditoire", public: "Public Valve" };
  function valveCanSee(n, u) {
    if (!u || !n) return false;
    if (n.category === "public") return true; // tout utilisateur connecté
    // Mon auditoire : uniquement les membres de l'auditoire, et seulement pendant son année académique
    if (n.category === "auditoire") { const a = (db.auditoires || []).find((x) => x.id === n.auditoire_id); return audAlive(a) && a.members.includes(u.id); }
    // Student Valve : uniquement les étudiants de l'établissement émetteur (+ son Département des stages qui gère les avis)
    return (u.role === "etudiant" || isUni(u)) && !!u.university_id && u.university_id === n.university_id;
  }
  const valveCanManage = (n, u) => !!u && (n.category === "public" ? isCoord(u)
    : n.category === "auditoire" ? isAudChef(u, (db.auditoires || []).find((x) => x.id === n.auditoire_id)) : isUni(u) && u.university_id === n.university_id);
  function valveView(n, u) {
    const uni = n.university_id && Ref.university(n.university_id);
    const aud = n.category === "auditoire" && (db.auditoires || []).find((x) => x.id === n.auditoire_id);
    return Object.assign(clone(n), { category_label: VALVE_CAT[n.category], publisher: n.category === "public" ? "Coordination STEP-Up" : aud ? `Chef de promotion · ${aud.name}` : (uni ? uni.name : "Établissement"), publisher_sigle: uni ? uni.sigle : "STEP-Up",
      can_manage: valveCanManage(n, u), seen: (n.seen_by || []).includes(u.id), is_new: !(n.seen_by || []).includes(u.id) && n.published_at > ago(10) });
  }
  const Valve = {
    CAT: VALVE_CAT, MAX: VALVE_MAX, check: checkValveFile,
    canPublish(cat) { const u = current(); return cat === "public" ? isCoord(u) : cat === "student" ? isUni(u) && !!u.university_id : cat === "auditoire" ? isAudChef(u, audOf(u)) : false; },
    tabs() { const u = current(); if (!u) return []; return [u.role === "etudiant" || isUni(u) ? "student" : null, u.role === "etudiant" ? "auditoire" : null, "public"].filter(Boolean); },
    list(cat, q = "") {
      const u = current(), k = fold(q); if (!u) return [];
      return (db.valve || []).filter((n) => n.category === cat && valveCanSee(n, u) && (!k || fold(`${n.title} ${n.description} ${n.file.name}`).includes(k)))
        .sort((a, b) => (!!b.pinned - !!a.pinned) || b.published_at.localeCompare(a.published_at)).map((n) => valveView(n, u));
    },
    async publish(d, file) {
      const u = current(), cat = d.category;
      if (!Valve.canPublish(cat)) return { ok: false, err: cat === "public" ? "La Public Valve est réservée à la Coordination STEP-Up." : cat === "auditoire" ? "Seul le chef de promotion publie dans l’auditoire." : "La Student Valve est réservée aux comptes Université / Institut." };
      const title = String(d.title || "").trim(); if (title.length < 4) return { ok: false, err: "Donnez un titre à l’avis." };
      const chk = await checkValveFile(file); if (!chk.ok) return chk;
      const fid = await Files.put(new Blob([file], { type: chk.mime }));
      const aud = cat === "auditoire" ? audOf(u) : null;
      const n = { id: uid("va"), category: cat, university_id: cat === "public" ? null : u.university_id, auditoire_id: aud ? aud.id : null, title, description: String(d.description || "").trim(), pinned: !!d.pinned,
        file: { id: fid, name: file.name.replace(/[\\/:*?"<>|]+/g, "_"), kind: chk.kind, mime: chk.mime, size: file.size }, author_id: u.id, published_at: now(), downloads: 0, seen_by: [u.id] };
      (db.valve = db.valve || []).push(n);
      audit(`Avis publié · ${VALVE_CAT[cat]}`, title, aud ? aud.name : cat === "student" ? (Ref.university(u.university_id) || {}).sigle || "" : "Tous les utilisateurs");
      const vn = { kind: "valve", title: `Nouvel avis · ${title}`, body: n.description || VALVE_CAT[cat], link: "#/e-valve" };
      if (cat === "public") notify([], { ...vn, audience: "all" });
      else if (aud) notify(aud.members.filter((id) => id !== u.id).map((id) => (user(id) || {}).email), { ...vn, link: AUD_LINK });
      else notify(db.users.filter((x) => x.role === "etudiant" && x.university_id === u.university_id).map((x) => x.email), vn);
      save(); return { ok: true, notice: valveView(n, u) };
    },
    async remove(id) {
      const u = current(), n = (db.valve || []).find((x) => x.id === id);
      if (!n || !valveCanManage(n, u)) return { ok: false, err: "Vous ne pouvez pas retirer cet avis." };
      await Files.del(n.file.id); db.valve = db.valve.filter((x) => x.id !== id); audit(`Avis retiré · ${VALVE_CAT[n.category]}`, n.title); save(); return { ok: true };
    },
    togglePin(id) { const u = current(), n = (db.valve || []).find((x) => x.id === id); if (!n || !valveCanManage(n, u)) return { ok: false }; n.pinned = !n.pinned; save(); return { ok: true, pinned: n.pinned }; },
    /* ≈ GET /api/valve/{id}/file : l'accès est revérifié à chaque lecture (aperçu ou téléchargement) */
    async file(id, { download = false, thumb = false } = {}) {
      const u = current(), n = (db.valve || []).find((x) => x.id === id);
      if (!n || !valveCanSee(n, u)) { audit("Accès refusé à un avis e-Valve", u ? name(u) : "anonyme", id); return { ok: false, err: "Accès refusé : cet avis est réservé aux étudiants de l’établissement qui l’a publié." }; }
      const blob = await Files.get(n.file.id); if (!blob) return { ok: false, err: "Fichier introuvable." };
      if (!thumb) {
        if (!(n.seen_by || []).includes(u.id)) (n.seen_by = n.seen_by || []).push(u.id);
        if (download) n.downloads = (n.downloads || 0) + 1;
        save();
      }
      return { ok: true, blob, name: n.file.name, mime: n.file.mime, kind: n.file.kind };
    },
    unseen() { const u = current(); return u ? (db.valve || []).filter((n) => valveCanSee(n, u) && !(n.seen_by || []).includes(u.id)).length : 0; },
  };

  /* Petit générateur PDF (texte Helvetica) pour les avis de démonstration */
  function demoPdf(title, lines, org) {
    const t = (s) => String(s).replace(/[’‘]/g, "'").replace(/[«»]/g, '"').replace(/[–—]/g, "-").replace(/…/g, "...").replace(/[^\x00-\xff]/g, "?").replace(/([\\()])/g, "\\$1");
    let y = 760, ops = `0.325 0.227 0.992 rg 56 790 483 3 re f BT /F2 11 Tf 0.4 0.45 0.55 rg 56 800 Td (${t(org)}) Tj ET BT /F2 20 Tf 0.1 0.15 0.3 rg 56 ${y} Td (${t(title)}) Tj ET `;
    y -= 34;
    lines.forEach((l) => { const bold = l.startsWith("# "); ops += `BT /${bold ? "F2" : "F1"} ${bold ? 12 : 11} Tf 0.2 0.25 0.35 rg 56 ${y} Td (${t(bold ? l.slice(2) : l)}) Tj ET `; y -= bold ? 22 : l ? 17 : 10; });
    ops += `BT /F1 9 Tf 0.5 0.55 0.6 rg 56 40 Td (${t("Document de démonstration · plateforme STEP-Up · e-Valve")}) Tj ET`;
    const objs = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>", "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>",
      "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>", "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>", `<< /Length ${ops.length} >>\nstream\n${ops}\nendstream`];
    let out = "%PDF-1.4\n", offs = [];
    objs.forEach((o, i) => { offs.push(out.length); out += `${i + 1} 0 obj\n${o}\nendobj\n`; });
    const x = out.length; out += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n${offs.map((o) => String(o).padStart(10, "0") + " 00000 n \n").join("")}trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n${x}\n%%EOF`;
    const b = new Uint8Array(out.length); for (let i = 0; i < out.length; i++) b[i] = out.charCodeAt(i) & 255;
    return new Blob([b], { type: "application/pdf" });
  }
  function demoJpeg(draw) {
    return new Promise((res) => { const c = document.createElement("canvas"); c.width = 900; c.height = 1200; const g = c.getContext("2d"); draw(g, c); c.toBlob((b) => res(b), "image/jpeg", 0.86); });
  }
  async function migrateV7() {
    db.news = db.news || []; db.valve = db.valve || [];
    const co = byEmail("coordination@stepup.example") || db.users.find((u) => u.role === "coordination");
    const uk = byEmail("stages@unikin.example"), upc = byEmail("stages@upc.example");
    if (!db.news.length && co) {
      const N = (d, days, o) => db.news.push(Object.assign({ id: uid("nw"), author_id: co.id, created_at: ago(days), published_at: ago(days), updated_at: ago(days), status: "publie", views: 12 + days * 7, viewers: [], cover_file_id: null, is_featured: false, event: null }, o));
      N(1, 1, { category: "officielle", is_featured: true, title: "Les candidatures à la Cohorte 1 sont ouvertes jusqu’au 15 janvier", excerpt: "Étudiants et jeunes diplômés de toute la RDC : déposez votre dossier en ligne, CV et pièces jointes compris.",
        body: "La Coordination STEP-Up ouvre officiellement les candidatures à la Cohorte 1 du programme.\n\nLe dossier se remplit entièrement en ligne depuis votre espace : formulaire en six rubriques, CV en ligne joint automatiquement, pièces justificatives au format PDF ou JPEG.\n\nLa sélection se fait sur une grille de 100 points. Les candidats présélectionnés seront convoqués à un entretien entre le 20 et le 31 janvier.\n\nAucun frais n’est demandé à aucune étape du processus. Méfiez-vous de toute personne qui vous réclamerait de l’argent au nom de STEP-Up." });
      N(2, 3, { category: "opportunites", is_featured: true, title: "Horizon Finance ouvre 3 places de stage académique en finance et en droit", excerpt: "Les étudiants de L3 et de Master peuvent désormais choisir Horizon Finance dans leur demande d’autorisation de stage.",
        body: "Horizon Finance SA a activé l’option « Ouvert aux demandes de stage académique » sur STEP-Up, avec trois places pour l’année 2026-2027.\n\nFilières recherchées : sciences économiques, gestion financière, droit privé et judiciaire.\n\nPour candidater : menu « Mon stage académique », choisissez Horizon Finance parmi vos deux entreprises, puis soumettez la demande au Département des stages de votre établissement." });
      N(3, 6, { category: "evenements", is_featured: true, title: "Forum Emploi STEP-Up : 30 entreprises à la rencontre des étudiants", excerpt: "Une journée d’entretiens éclair, d’ateliers CV et de conférences au Centre Wallonie-Bruxelles.",
        body: "Le Forum Emploi STEP-Up réunira une trentaine d’entreprises membres de la FEC et du réseau Makutano.\n\nAu programme : entretiens éclair de 10 minutes, ateliers de relecture de CV, conférence « Réussir son premier emploi ».\n\nInscription obligatoire depuis votre espace. Pensez à mettre votre CV en ligne à jour : les recruteurs le consulteront avant les entretiens.",
        event: { date: new Date(Date.now() + 24 * 864e5).toISOString().slice(0, 10), lieu: "Centre Wallonie-Bruxelles, Gombe, Kinshasa" } });
      N(4, 10, { category: "partenariats", title: "Convention signée avec l’Université Protestante au Congo", excerpt: "Les codes d’autorisation de stage de l’UPC sont désormais délivrés directement sur la plateforme.",
        body: "STEP-Up et l’Université Protestante au Congo ont signé une convention de partenariat.\n\nLe Département des stages de l’UPC délivre désormais ses codes d’autorisation de stage académique et ses lettres officielles depuis STEP-Up, et reçoit les cotations de fin de stage par lot.\n\nD’autres établissements suivront au cours du semestre." });
      N(5, 16, { category: "success", title: "De stagiaire à comptable junior : le parcours de Grâce", excerpt: "Six mois de stage chez Horizon Finance, une cotation de 16,5/20 et une recommandation d’embauche.",
        body: "Grâce a rejoint Horizon Finance pour un stage professionnel en comptabilité.\n\n« J’ai appris à faire des rapprochements bancaires en conditions réelles. Mon maître de stage m’a fait confiance très vite », raconte-t-elle.\n\nSa cotation de fin de stage, 16,5/20 avec mention Grande distinction, s’accompagne d’une recommandation d’embauche.\n\nUne preuve que la marche entre l’amphi et l’emploi peut se franchir." });
      N(6, 22, { category: "opportunites", title: "Lumen Télécom recrute en relation client digitale", excerpt: "Un stage académique de six semaines, ouvert dès le niveau L2.",
        body: "Lumen Télécom publie une offre « Stage académique · relation client digitale » de six semaines.\n\nMissions : réponses aux clients, analyse des réclamations, propositions d’amélioration du parcours client.\n\nPostulez depuis « Offres et candidatures » avec votre code d’autorisation de stage." });
    }
    if (!db.valve.length) {
      const V = async (o, blob, fname, days) => { const fid = await Files.put(blob); db.valve.push(Object.assign({ id: uid("va"), description: "", pinned: false, published_at: ago(days), downloads: 3 + days, seen_by: [] },
        o, { file: { id: fid, name: fname, kind: blob.type === "application/pdf" ? "pdf" : "jpeg", mime: blob.type, size: blob.size } })); };
      if (uk) {
        await V({ category: "student", university_id: "un1", author_id: uk.id, title: "Calendrier des examens · 2e session", description: "Horaire officiel des épreuves de la seconde session, toutes facultés. Présentez votre carte d’étudiant à l’entrée.", pinned: true },
          demoPdf("Calendrier des examens - 2e session", ["# Faculté des sciences économiques et de gestion", "L3 Gestion financière : lundi 8 h, auditoire 2", "M1 Économie : mardi 9 h, auditoire 4", "", "# Faculté de droit", "L3 Droit privé et judiciaire : mercredi 8 h, auditoire 1", "M1 Droit économique et social : jeudi 10 h, auditoire 3", "", "Toute absence non justifiée vaut zéro.", "Le Département des stages et la Coordination académique"], "Université de Kinshasa - Département des stages"), "calendrier-examens-2e-session.pdf", 2);
        await V({ category: "student", university_id: "un1", author_id: uk.id, title: "Affiche · séance d’information sur les stages académiques", description: "Comment obtenir son code d’autorisation de stage sur STEP-Up. Jeudi, 14 h, salle des promotions." },
          await demoJpeg((g, c) => { const gr = g.createLinearGradient(0, 0, 0, c.height); gr.addColorStop(0, "#1c1e54"); gr.addColorStop(1, "#533afd"); g.fillStyle = gr; g.fillRect(0, 0, c.width, c.height); g.fillStyle = "#fff"; g.font = "300 44px sans-serif"; g.fillText("UNIKIN · Département des stages", 70, 120); g.font = "300 96px sans-serif"; ["Séance", "d’information", "stages", "académiques"].forEach((w, i) => g.fillText(w, 70, 330 + i * 110)); g.font = "300 40px sans-serif"; g.fillText("Jeudi · 14 h · salle des promotions", 70, 900); g.fillText("Obtenir son code d’autorisation sur STEP-Up", 70, 960); g.fillStyle = "rgba(255,255,255,.25)"; [0, 1, 2, 3].forEach((k) => g.fillRect(620 + k * 55, 1100 - k * 70, 45, 70 + k * 70)); }), "affiche-info-stages.jpg", 5);
      }
      if (upc) await V({ category: "student", university_id: "un2", author_id: upc.id, title: "Liste des encadreurs académiques 2026-2027", description: "Répartition des encadreurs par promotion pour les stages de fin de cycle." },
        demoPdf("Encadreurs académiques 2026-2027", ["# Faculté de droit", "L3 Droit : Prof. Mukendi (droit des affaires)", "M1 Droit : Prof. Ilunga (droit social)", "", "# Faculté d'administration des affaires", "L3 Gestion : Prof. Tshibanda", "Contact : Département des stages, bâtiment B"], "Université Protestante au Congo - Département des stages"), "encadreurs-2026-2027.pdf", 4);
      if (co) {
        await V({ category: "public", university_id: null, author_id: co.id, title: "Communiqué · ouverture des candidatures Cohorte 1", description: "Conditions d’éligibilité, calendrier de sélection et pièces à fournir.", pinned: true },
          demoPdf("Communiqué - Cohorte 1", ["# Éligibilité", "Étudiants de L2 à M2 et jeunes diplômés de moins de 2 ans, en RDC.", "", "# Calendrier", "Dépôt des dossiers : jusqu'au 15 janvier", "Entretiens : du 20 au 31 janvier", "Publication des résultats : 7 février", "", "# Pièces à fournir", "Carte d'étudiant ou diplôme, relevé de notes, CV en ligne STEP-Up.", "", "Aucun frais n'est demandé. La Coordination STEP-Up"], "Coordination STEP-Up"), "communique-cohorte-1.pdf", 1);
        await V({ category: "public", university_id: null, author_id: co.id, title: "Affiche · Forum Emploi STEP-Up", description: "30 entreprises, entretiens éclair, ateliers CV." },
          await demoJpeg((g, c) => { g.fillStyle = "#f6f9fc"; g.fillRect(0, 0, c.width, c.height); g.fillStyle = "#533afd"; g.fillRect(0, 0, c.width, 14); g.fillStyle = "#061b31"; g.font = "300 40px sans-serif"; g.fillText("STEP-Up · Coordination", 70, 120); g.font = "300 120px sans-serif"; g.fillStyle = "#533afd"; ["Forum", "Emploi"].forEach((w, i) => g.fillText(w, 70, 360 + i * 130)); g.fillStyle = "#273951"; g.font = "300 44px sans-serif"; ["30 entreprises partenaires", "Entretiens éclair de 10 minutes", "Ateliers CV et conférences", "Centre Wallonie-Bruxelles · Gombe"].forEach((w, i) => g.fillText(w, 70, 700 + i * 70)); g.fillStyle = "#533afd"; [0, 1, 2, 3, 4].forEach((k) => g.fillRect(560 + k * 60, 1140 - k * 60, 50, 40 + k * 60)); }), "affiche-forum-emploi.jpg", 6);
      }
    }
  }

  async function migrateV6() {
    db.stageRequests = db.stageRequests || [];
    const hf = byEmail("rh@horizon-finance.example"), lu = byEmail("jobs@lumen-telecom.example"), g = byEmail("grace.mbuyi@example.com");
    if (hf && !hf.academic) hf.academic = { open: true, capacity: 3, fields: ["Sciences économiques", "Gestion financière", "Droit privé et judiciaire"], updated_at: ago(15) };
    if (lu && !lu.academic) lu.academic = { open: false, capacity: null, fields: [] };
    // les codes existants deviennent limités à 2 entreprises
    (db.stageCodes || []).forEach((c) => { if (!c.allowed_company_ids) { c.allowed_company_ids = [hf && hf.id, lu && lu.id].filter(Boolean); c.company_responses = c.status === "validated_and_locked" ? { [hf.id]: "validee" } : {}; if (c.status === "validated_and_locked") c.locked_by_company = hf.id; } });
    if (g && hf && lu && !db.stageRequests.some((r) => r.student_id === g.id) && !(db.stageCodes || []).some((c) => c.student_id === g.id)) {
      const d0 = new Date(Date.now() + 40 * 864e5).toISOString().slice(0, 10), d1 = new Date(Date.now() + 100 * 864e5).toISOString().slice(0, 10);
      db.stageRequests.push({ id: uid("rq"), student_id: g.id, university_id: g.university_id || "un1", company_choice_1_id: hf.id, company_choice_2_id: lu.id, academic_year: "2026-2027", desired_period: { debut: d0, fin: d1 },
        motivation: "Je souhaite valider mon Master 1 par un stage en finance d’entreprise.", status: "pending_department", rejection_reason: null, generated_code: null, code_id: null, authorization_letter_url: null, validated_by_user_id: null, validated_at: null, created_at: ago(1) });
    }
  }

  async function migrateV5() {
    if (!db.universities) return; // nécessite les référentiels (migrateV4)
    db.stageCodes = db.stageCodes || []; db.internships = db.internships || []; db.cotBatches = db.cotBatches || []; db.rectifications = db.rectifications || []; db.cotationAudit = db.cotationAudit || []; db.threads = db.threads || [];
    const addUser = async (o) => { if (byEmail(o.email)) return byEmail(o.email); const salt = uid("s"); const u = Object.assign({ id: uid("u"), tel: "", statut: "actif", univ: "", suId: "", salt, pw: await hash(DEMO_PASSWORD, salt), mail: { provider: "relay", connected: false }, createdAt: ago(20), lastLogin: null, mustChangePw: false, pays: "CD", ville: "Kinshasa" }, o); db.users.push(u); return u; };
    await addUser({ prenom: "Service des stages", nom: "UNIKIN", email: "stages@unikin.example", role: "universite", org: "Université de Kinshasa", university_id: "un1" });
    await addUser({ prenom: "Service des stages", nom: "UPC", email: "stages@upc.example", role: "universite", org: "Université Protestante au Congo", university_id: "un2" });
    const div = await addUser({ prenom: "Divine", nom: "Nsimba", email: "divine.nsimba@example.com", role: "etudiant", university_id: "un1", univ: "Université de Kinshasa", niveau: "bac3", filiere: "Gestion financière", suId: nextSuId() });
    const hf = byEmail("rh@horizon-finance.example"), lu = byEmail("jobs@lumen-telecom.example"), g = byEmail("grace.mbuyi@example.com"), p = byEmail("patrick.kabongo@example.com"), uniU = byEmail("stages@unikin.example"), upcU = byEmail("stages@upc.example");
    if (!db.offres.some((o) => o.id === "o4")) db.offres.push(
      { id: "o4", ref: "EMP-2027-0014", entreprise_id: hf.id, titre: "Stagiaire juriste d’entreprise", contrat: "STAGE_ACA", pays: "CD", ville: "Kinshasa", niveau_min: "bac3", filieres: ["Droit privé et judiciaire", "Droit économique et social"], salaire: "", limite: "2027-07-31", statut: "publiee", created_at: ago(10),
        desc: "Stage académique de deux mois au sein de la direction juridique : veille réglementaire, préparation de contrats types, suivi des dossiers de recouvrement.", profil: "Étudiant(e) en droit, L3 ou Master. Rédaction soignée." },
      { id: "o5", ref: "EMP-2027-0015", entreprise_id: lu.id, titre: "Stage académique · relation client digitale", contrat: "STAGE_ACA", pays: "CD", ville: "Kinshasa", niveau_min: "bac2", filieres: ["Communication et journalisme", "Marketing", "Droit privé et judiciaire"], salaire: "", limite: "2027-07-15", statut: "publiee", created_at: ago(9),
        desc: "Stage académique de six semaines au centre de relation client : réponses aux clients, analyse des réclamations, propositions d’amélioration du parcours.", profil: "Aisance rédactionnelle, sens du service." });
    // codes : Patrick (UPC) actif, 1 utilisation sur 2 ; Divine (UNIKIN) verrouillé après admission
    const mkCode = (s, uniId, by, d, extra) => { const c = { id: uid("sc"), code: newCode(uniId), student_id: s.id, university_id: uniId, created_by: by.id, created_at: ago(d), expires_at: "2027-08-31", max_uses: 2, current_uses: 0, status: "active", uses: [], locked_at: null, locked_application: null,
      letter: { ref: `LSA/${sigleOf(uniId)}/027/${pad(db.stageCodes.filter((x) => x.university_id === uniId).length + 1)}`, debut: "2027-05-02", fin: "2027-06-30", duree: "deux mois", faculte: extra.faculte, promotion: extra.promotion, encadreur: extra.encadreur, objet: extra.objet || "", signataire: name(by) } }; db.stageCodes.push(c); return c; };
    if (!db.stageCodes.length) {
      const cp = mkCode(p, "un2", upcU, 6, { faculte: "Faculté de droit", promotion: "L3 Droit", encadreur: "Prof. Mukendi (droit des affaires)" });
      const ref = "CAN-027-" + pad(db.applications.reduce((m, a) => Math.max(m, +a.ref.split("-")[2] || 0), 0) + 1);
      const ap = { id: "a7", ref, offer_id: "o4", student_id: p.id, letter: "Étudiant finaliste en droit, je souhaite effectuer mon stage académique à la direction juridique d’Horizon Finance pour approfondir le droit des contrats et du recouvrement.", submitted_at: ago(3), withdrawn: false, stage_code_id: cp.id,
        coord: { status: "validee", checklist: { profil: true, cv: true, lettre: true, eligibilite: true }, note: "", motif: "", message_entreprise: `Stage académique autorisé par Université Protestante au Congo : le code ${cp.code} vaut lettre officielle de stage. Étape Coordination validée automatiquement.`, reviewed_at: ago(3), reviewed_by: `Code ${cp.code} (UPC)` },
        ent: { status: "nouvelle", note: "", interview: null, updated_at: ago(3) }, history: [{ at: ago(3), actor: name(p), role: "etudiant", action: "Candidature envoyée" }, { at: ago(3), actor: "Système", role: "systeme", action: "Étape Coordination validée par code de stage académique", detail: `${cp.code} · utilisation 1/2` }] };
      db.applications.push(ap); cp.current_uses = 1; cp.uses.push({ application_id: ap.id, offer_id: "o4", entreprise_id: hf.id, at: ago(3) });
      const cd = mkCode(div, "un1", uniU, 40, { faculte: "Faculté des sciences économiques et de gestion", promotion: "L3 Gestion financière", encadreur: "Prof. Kabasele (finance d’entreprise)" });
      cd.status = "validated_and_locked"; cd.current_uses = 1; cd.locked_at = ago(30); cd.uses.push({ application_id: null, offer_id: null, entreprise_id: hf.id, at: ago(35) });
    }
    // stages + cotations : Grâce (transmise, verrouillée, lot reçu par UNIKIN) et Divine (en cours, à coter) chez Horizon Finance
    if (!db.internships.length) {
      const mk = (s, d) => Object.assign({ id: uid("st"), application_id: null, student_id: s.id, entreprise_id: hf.id, university_id: "un1", offer_id: null, maitre: { nom: "Mme Kalala, responsable comptable", fonction: "Maître de stage", email: hf.email, tel: "+243 810 555 000" }, created_at: ago(120) }, d);
      const it1 = mk(g, { ref: "STG-027-0001", intitule: "Stage professionnel · comptabilité", type: "STAGE_PRO", debut: "2026-02-02", fin: "2026-07-31", status: "termine",
        cotation: { status: "transmitted_locked", scores: { savoir_etre: 7, competences: 6.5, initiative: 3 }, total: 16.5, mention: MENTION(16.5), appreciations: { points_forts: "Rigueur, ponctualité, excellente maîtrise d’Excel.", axes: "Prendre davantage la parole en réunion.", commentaire: "Stagiaire fiable, rapidement autonome sur les rapprochements bancaires." }, recommandation: "embauche", version: 1, batch_id: null, transmitted_at: ago(4), univ: { status: "recue", validated_at: null, validated_by: null } } });
      const it2 = mk(div, { ref: "STG-027-0002", intitule: "Stage académique · contrôle de gestion", type: "STAGE_ACA", debut: "2026-10-05", fin: "2026-11-30", status: "termine", created_at: ago(60),
        cotation: { status: "a_faire", scores: {}, total: null, mention: "", appreciations: { points_forts: "", axes: "", commentaire: "" }, recommandation: "", version: 0, univ: null } });
      db.internships.push(it1, it2);
      const b = { id: uid("lot"), ref: "LOT-027-0001", entreprise_id: hf.id, university_id: "un1", sent_at: ago(4), sent_by: name(hf), count: 1, internship_ids: [it1.id] }; db.cotBatches.push(b); it1.cotation.batch_id = b.id;
      db.cotationAudit.push({ id: uid("ca"), internship_id: it1.id, at: ago(4), actor: name(hf), role: "entreprise", action: "Transmise dans le lot LOT-027-0001 et verrouillée", before: null, after: { total: 16.5 }, motif: "" });
      ensureThreads();
      const grp = db.threads.find((t) => t.type === "groupe" && t.university_id === "un1" && t.entreprise_id === hf.id);
      grp.messages.push({ id: uid("tm"), from: uniU.id, from_name: name(uniU), role: "universite", at: ago(6), body: "Bonjour, merci d’accueillir nos deux étudiantes. Pourriez-vous nous transmettre les cotations de fin de stage avant le 15 décembre ?" },
        { id: uid("tm"), from: hf.id, from_name: name(hf), role: "entreprise", at: ago(4), body: "Bonjour, la cotation de Grâce Mbuyi vient de partir dans le lot LOT-027-0001. Celle de Divine Nsimba suivra cette semaine." });
      grp.read[hf.id] = ago(4);
    }
  }

  function dropMicrosoft() { // Microsoft/Outlook retiré : bascule des anciennes données vers le relais STEP-Up
    let n = 0;
    (db.users || []).forEach((u) => { if (u.mail && u.mail.provider === "outlook") { u.mail = { provider: "relay", connected: false }; n++; } });
    (db.messages || []).forEach((m) => { if (m.via === "outlook") { m.via = "relay"; n++; } });
    if (n) save();
  }
  async function ready() {
    try { db = JSON.parse(localStorage.getItem(KEY) || "null"); } catch (_) { db = null; }
    if (!db) await seed();
    if (!db.cvs) { seedCVs(); save(); } // migrations des données existantes
    if (!db.applications) { seedJobs(); save(); }
    // Les référentiels ont besoin de js/ref-data.js : la migration n'a lieu que sur les pages qui le chargent.
    if (window.SUData && (!db.universities || !db.cohorte || !db.appointments)) { migrateV4(); save(); }
    if (db.universities && !db.stageCodes) { await migrateV5(); save(); }
    if (db.stageCodes && !db.stageRequests) { await migrateV6(); save(); }
    if (db.stageRequests && !db.valve && window.indexedDB) { try { await migrateV7(); save(); } catch (e) { console.warn("e-Valve : stockage des fichiers indisponible", e); } }
    if (window.SUData && db.universities && syncUniversities()) save();
    try { await purgeAuditoires(); } catch (e) { console.warn("Auditoires : purge impossible", e); }
    dropMicrosoft();
    return api;
  }
  /* Référentiel des établissements : ajoute ceux du fichier statique absents de la base locale (nouvel annuaire ESURSI)
     et met à jour leurs informations publiques. Les établissements proposés par les utilisateurs ne sont pas touchés ;
     un établissement proposé qui figure désormais dans l'annuaire est simplement conservé (l'administrateur peut le fusionner). */
  function syncUniversities() {
    const byId = new Map(db.universities.map((u) => [u.id, u])); let changed = false;
    for (const ref of SD.universities) {
      const cur = byId.get(ref.id);
      if (!cur) { db.universities.push(Object.assign(clone(ref), { created_at: now() })); changed = true; continue; }
      if (cur.created_by || cur.source === ref.source && cur.name === ref.name && cur.province === ref.province) continue;
      Object.assign(cur, { name: ref.name, sigle: ref.sigle, city: ref.city, type: ref.type || cur.type, province: ref.province, category: ref.category,
        agrement: ref.agrement, source: ref.source, fiche: ref.fiche, keys: ref.keys, status: cur.status === "rejetee" ? cur.status : "validee" });
      if (ref.address.commune && !cur.address.commune) cur.address.commune = ref.address.commune;
      changed = true;
    }
    return changed;
  }
  async function resetDemo() { localStorage.removeItem(KEY); setSession(null); try { await Files.clear(); } catch (_) {} await seed(); seedCVs(); seedJobs(); migrateV4(); await migrateV5(); await migrateV6(); try { await migrateV7(); } catch (_) {} save(); }

  const api = {
    CONFIG, ROLES, STATUTS, PROVIDERS, DEMO_ACCOUNTS: ["admin@stepup.example", "coordination@stepup.example", "grace.mbuyi@example.com", "rh@horizon-finance.example", "stages@unikin.example", "patrick.kabongo@example.com"], DEMO_PASSWORD,
    ready, get db() { return db; }, save, name, user, byEmail, current, session: getSession,
    login, logout, register, forgot, pwIssues, pwScore, validEmail,
    createUser, updateUser, setStatus, deleteUsers, Security, resetPassword, changePassword, impersonate, stopImpersonating, nextSuId,
    _core: { hooks, hash, uid, now, login, startSession },
    audit, notify, Notifs, Mail, Msg, detectProvider, resetDemo, CV, slugify, Jobs, Ref, Agenda, Cohorte, Stage, Interns, Threads, Companies, Requests, News, Valve, Auditoire, Files,
  };
  window.SU = api;
})();
