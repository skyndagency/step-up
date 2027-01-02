/* ─────────────────────────────────────────────────────────────
   STEP-Up · Équipes : sous-utilisateurs et tâches attribuées
   Chaque compte principal (entreprise, université, Coordination, super admin)
   invite des membres et leur attribue une fonction et des tâches précises.
   · Le membre agit au nom de son organisation (mêmes données), avec son propre
     e-mail, son mot de passe, sa messagerie et ses notifications.
   · Il ne voit que les pages et ne fait que les actions de ses tâches.
   · Pages publiques, toujours accessibles : Accueil, Actualités, e-Valve
     (lecture), Messages, Profil.
   En production, le contrôle est refait côté serveur (accounts/team.py).
   ───────────────────────────────────────────────────────────── */
(function () {
  const SU = window.SU; if (!SU || !SU._core) return;
  const C = SU._core;
  const INVITE_DAYS = 7;

  /* ── Catalogue des tâches, par rôle ── */
  const G = (key, label, page, tasks) => ({ key, label, page, tasks: tasks.map(([id, l, o]) => Object.assign({ id, label: l, page, group: key }, o || {})) });
  const S = { sensitive: true }; // action sensible : jamais dans un modèle partiel, à cocher à la main
  const TEAM = () => G("equipe", "Équipe", "/equipe", [["team.manage", "Inviter et gérer les membres de l’équipe", S]]);

  const COORD_CAND = G("cand", "Candidatures emploi", "/coord/candidatures", [
    ["coord.cand.view", "Consulter les candidatures et les CV"],
    ["coord.cand.note", "Remplir la grille de contrôle et les notes"],
    ["coord.cand.validate", "Valider et transmettre à l’entreprise"],
    ["coord.cand.complement", "Demander un complément au candidat"],
    ["coord.cand.refuse", "Refuser une candidature"],
  ]);
  const COORD_COH = G("cohorte", "Cohorte 1", "/coord/cohorte", [
    ["coord.coh.view", "Consulter les dossiers"],
    ["coord.coh.eval", "Évaluer et noter (grille, critères éliminatoires)"],
    ["coord.coh.advance", "Faire avancer un dossier d’étape (présélection, entretien, délibération)"],
    ["coord.coh.decide", "Admettre, mettre en liste d’attente ou refuser", S],
  ]);

  const COORD_AUD = G("aud", "Auditoires (valves de promotion)", "/coord/auditoires", [
    ["coord.aud.view", "Consulter les auditoires, les chefs et les demandes en retard"],
    ["coord.aud.chefs", "Valider ou refuser un chef de promotion, remplacer un chef"],
    ["coord.aud.close", "Clôturer l’année académique (vide les valves d’auditoire)", S],
  ]);

  const COORD_INSC = G("insc", "Inscriptions étudiantes (matricules)", "/coord/inscriptions", [
    ["coord.insc.view", "Consulter les inscriptions en attente"],
    ["coord.insc.validate", "Valider ou refuser une inscription (attribue le matricule)"],
  ]);

  const COORD_ACT = G("act", "Demandes d’activation (stages, e-Valve)", "/coord/activations", [
    ["coord.act.view", "Consulter les demandes d’activation des étudiants"],
    ["coord.act.resolve", "Traiter une demande (département ou e-Valve créé)"],
  ]);

  const COORD_PAY = G("pay", "Activités payantes et paiements", "/coord/activites", [
    ["coord.pay.view", "Consulter les activités payantes et les paiements"],
    ["coord.pay.manage", "Créer une activité, confirmer un virement, annuler une participation", S],
  ]);
  const COORD_MOD = G("mod", "Signalements", "/coord/signalements", [
    ["coord.mod.view", "Consulter les signalements"],
    ["coord.mod.act", "Traiter un signalement (retirer un contenu, classer)", S],
  ]);
  const COORD_ELEC = G("elec", "Élections", "/coord/elections", [
    ["coord.elec.view", "Consulter les élections, la participation et l’urne"],
    ["coord.elec.manage", "Organiser une élection : postes, candidatures, codes d’enrôlement, clôture", S],
  ]);
  const COORD_SOND = G("sond", "Sondages", "/coord/sondages", [
    ["coord.sond.view", "Consulter les sondages et leurs résultats"],
    ["coord.sond.manage", "Créer, publier et clore un sondage"],
  ]);
  const COORD_POINTS = G("points", "Points des étudiants", "/coord/points", [
    ["coord.points.view", "Consulter les points, les missions, les événements et les échanges"],
    ["coord.points.manage", "Gérer les points : missions, événements, informations, ajustements, échanges en argent", S],
    ["coord.points.scan", "Contrôler les entrées des événements à points"],
  ]);
  const COORD_SCAN = G("scan", "Accueil des activités", "/scan", [["coord.pay.scan", "Scanner les entrées (codes Keyer)"]]);

  const CATALOG = {
    entreprise: [
      G("offres", "Offres d’emploi et de stage", "/offres", [
        ["ent.offres.view", "Consulter les offres"],
        ["ent.offres.edit", "Créer et modifier une offre (brouillon)"],
        ["ent.offres.publish", "Publier, suspendre ou clôturer une offre"],
        ["ent.offres.delete", "Supprimer une offre", S],
      ]),
      G("cand", "Candidatures", "/candidatures", [
        ["ent.cand.view", "Consulter les candidatures transmises et les CV"],
        ["ent.cand.triage", "Mettre en examen ou ne pas retenir (avec motif)"],
        ["ent.cand.interview", "Convoquer à un entretien"],
        ["ent.cand.hire", "Retenir un candidat"],
        ["ent.cand.note", "Ajouter des notes internes"],
      ]),
      G("agenda", "Agenda", "/agenda", [
        ["ent.agenda.view", "Consulter les rendez-vous"],
        ["ent.agenda.manage", "Annuler un rendez-vous"],
      ]),
      G("aca", "Stage académique", "/stagiaires", [
        ["ent.aca.dispo", "Gérer la disponibilité d’accueil (places, filières)", { page: "/profil" }],
        ["ent.aca.decide", "Valider ou décliner une admission en stage académique"],
      ]),
      G("stag", "Stagiaires et cotations", "/stagiaires", [
        ["ent.stag.view", "Consulter les stagiaires en cours"],
        ["ent.stag.cotation", "Saisir la cotation de fin de stage"],
        ["ent.stag.send", "Transmettre les cotations à l’établissement"],
        ["ent.stag.rectif", "Demander une rectification de cotation"],
      ]),
      G("etab", "Établissements", "/stages/messages", [
        ["ent.etab.threads", "Échanger avec les départements de stages"],
      ]),
      TEAM(),
    ],
    universite: [
      G("etu", "Étudiants", "/universite/codes", [
        ["uni.etu.view", "Consulter les étudiants de l’établissement"],
      ]),
      G("dem", "Demandes d’autorisation de stage", "/universite/codes", [
        ["uni.dem.view", "Consulter les demandes"],
        ["uni.dem.approve", "Approuver une demande (code et lettre)"],
        ["uni.dem.reject", "Refuser une demande (avec motif)"],
      ]),
      G("codes", "Codes de stage", "/universite/codes", [
        ["uni.codes.generate", "Générer un code de stage"],
        ["uni.codes.revoke", "Révoquer un code", S],
        ["uni.codes.letters", "Télécharger ou imprimer les lettres"],
      ]),
      G("cot", "Cotations", "/universite/cotations", [
        ["uni.cot.view", "Consulter les cotations et les lots reçus"],
        ["uni.cot.validate", "Valider les cotations"],
        ["uni.cot.rectif", "Accepter ou refuser une demande de rectification"],
      ]),
      G("suivi", "Suivi des stages", "/stages/messages", [
        ["uni.suivi.view", "Consulter les stages en cours", { page: "/universite" }],
        ["uni.suivi.threads", "Échanger avec les maîtres de stage"],
      ]),
      G("valve", "e-Valve étudiante", "/e-valve", [
        ["uni.valve.publish", "Publier sur la valve étudiante"],
        ["uni.valve.manage", "Épingler ou retirer un avis"],
      ]),
      G("rdv", "Rendez-vous et direction", "/rendez-vous", [
        ["uni.rdv.manage", "Accorder les rendez-vous des étudiants, régler les horaires et présenter la direction"],
      ]),
      G("fiche", "Mon université", "/universite/fiche", [
        ["uni.fiche.manage", "Tenir la fiche de l’université (logo, adresse, couleurs)"],
        ["uni.cp.view", "Consulter les chefs de promotion de l’université"],
        ["uni.cp.validate", "Valider ou refuser un chef de promotion"],
      ]),
      TEAM(),
    ],
    coordination: [
      COORD_CAND,
      COORD_COH,
      COORD_AUD,
      COORD_INSC,
      COORD_ACT,
      COORD_PAY,
      COORD_ELEC,
      COORD_SOND,
      COORD_MOD,
      COORD_POINTS,
      COORD_SCAN,
      G("agenda", "Agenda", "/agenda", [
        ["coord.agenda.view", "Consulter les rendez-vous"],
        ["coord.agenda.manage", "Accorder, déplacer ou annuler un rendez-vous"],
      ]),
      G("news", "Actualités", "/actualites", [
        ["coord.news.write", "Rédiger et modifier (brouillons)"],
        ["coord.news.publish", "Publier une actualité"],
        ["coord.news.feature", "Mettre une actualité à la une"],
        ["coord.news.delete", "Supprimer une actualité", S],
      ]),
      G("valve", "e-Valve publique", "/e-valve", [
        ["coord.valve.publish", "Publier sur la valve publique"],
        ["coord.valve.manage", "Épingler ou retirer un avis"],
      ]),
      TEAM(),
    ],
    superadmin: [
      G("users", "Utilisateurs", "/admin/utilisateurs", [
        ["admin.users.view", "Consulter les comptes"],
        ["admin.users.status", "Valider, réactiver ou suspendre un compte"],
        ["admin.users.edit", "Modifier un compte"],
        ["admin.users.password", "Réinitialiser un mot de passe", S],
        ["admin.users.delete", "Supprimer un compte", S],
      ]),
      G("sec", "Sécurité", "/admin/securite", [
        ["admin.sec.view", "Consulter le tableau de sécurité"],
        ["admin.sec.unlock", "Débloquer un compte"],
        ["admin.sec.revoke", "Révoquer une session"],
      ]),
      G("ref", "Référentiels", "/admin/referentiels", [
        ["admin.ref.univ", "Valider, fusionner ou rejeter les établissements"],
        ["admin.ref.fields", "Gérer les filières et les villes"],
      ]),
      G("journal", "Journal", "/admin/journal", [["admin.journal.view", "Consulter le journal d’audit"]]),
      G("settings", "Paramètres", "/admin/parametres", [["admin.settings", "Modifier les paramètres de la plateforme", S]]),
      G("budgets", "Budgets et barème des points", "/coord/points", [["admin.points.budget", "Fixer et valider les budgets de points et leur barème", S]]),
      COORD_CAND,
      COORD_COH,
      COORD_AUD,
      COORD_INSC,
      COORD_ACT,
      COORD_PAY,
      COORD_ELEC,
      COORD_SOND,
      COORD_MOD,
      COORD_POINTS,
      COORD_SCAN,
      TEAM(),
    ],
  };
  // Rôles sans équipe dont le super administrateur peut retirer des tâches une à une (miroir de USER_TASKS, accounts/team.py).
  const USER_TASKS = {
    etudiant: [
      G("emplois", "Offres d’emploi", "/emplois", [["etu.offres.view", "Consulter les offres d’emploi"], ["etu.offres.apply", "Candidater à une offre"]]),
      G("cohorte", "Cohorte 1", "/cohorte", [["etu.cohorte.apply", "Candidater à la Cohorte"]]),
      G("cv", "Mon CV", "/cv", [["etu.cv.edit", "Rédiger son CV"], ["etu.cv.share", "Publier et partager son CV"]]),
      G("stage", "Stage académique", "/stage-academique", [["etu.stage.request", "Demander un stage académique"]]),
      G("agenda", "Rendez-vous", "/agenda", [["etu.agenda", "Prendre et gérer ses rendez-vous"]]),
      G("aud", "e-Valve d’auditoire", "/e-valve", [["etu.aud.join", "Rejoindre une e-Valve d’auditoire"], ["etu.aud.chef", "Se porter candidat chef de promotion"]]),
      G("msg", "Messagerie", "/messages", [["etu.msg.send", "Envoyer des messages"]]),
    ],
  };
  // Pages ouvertes à tout membre, quelles que soient ses tâches.
  const PUBLIC = ["/tableau", "/admin", "/universite", "/actualites", "/e-valve", "/messages", "/profil", "/paiements", "/payer/:code", "/scan"];

  const groupsOf = (role) => CATALOG[role] || USER_TASKS[role] || [];
  const flat = (role) => groupsOf(role).flatMap((g) => g.tasks);
  const ALL = new Map([...Object.values(CATALOG), ...Object.values(USER_TASKS)].flat().flatMap((g) => g.tasks).map((t) => [t.id, t]));
  const ids = (role) => flat(role).map((t) => t.id);
  const pick = (role, test) => ids(role).filter(test);
  const views = (role) => flat(role).filter((t) => /\.view$/.test(t.id)).map((t) => t.id);

  /* ── Fonctions prêtes à l'emploi ── */
  const PRESETS = {
    entreprise: [
      { id: "rh", label: "Responsable RH", tasks: () => ids("entreprise") },
      { id: "recrutement", label: "Chargé de recrutement", tasks: () => [...pick("entreprise", (t) => /^ent\.(cand|agenda)\./.test(t)), "ent.offres.view", "ent.offres.edit", "ent.offres.publish"] },
      { id: "assistant", label: "Assistant recrutement", tasks: () => ["ent.offres.view", "ent.cand.view", "ent.cand.note", "ent.agenda.view"] },
      { id: "maitre", label: "Maître de stage", tasks: () => ["ent.stag.view", "ent.stag.cotation", "ent.etab.threads"] },
      { id: "stages", label: "Responsable des stages", tasks: () => [...pick("entreprise", (t) => /^ent\.(aca|stag)\./.test(t)), "ent.etab.threads"] },
      { id: "observateur", label: "Observateur", tasks: () => views("entreprise") },
    ],
    universite: [
      { id: "chef", label: "Chef du département des stages", tasks: () => ids("universite") },
      { id: "autorisations", label: "Gestionnaire des autorisations", tasks: () => ["uni.etu.view", "uni.dem.view", "uni.dem.approve", "uni.dem.reject", "uni.codes.generate", "uni.codes.letters"] },
      { id: "cotations", label: "Responsable des cotations", tasks: () => ["uni.cot.view", "uni.cot.validate", "uni.cot.rectif", "uni.suivi.view"] },
      { id: "suivi", label: "Agent de suivi des stages", tasks: () => ["uni.etu.view", "uni.suivi.view", "uni.suivi.threads"] },
      { id: "secretariat", label: "Secrétariat / valve", tasks: () => ["uni.etu.view", "uni.valve.publish", "uni.valve.manage", "uni.codes.letters"] },
      { id: "observateur", label: "Observateur", tasks: () => views("universite") },
    ],
    coordination: [
      { id: "principal", label: "Coordinateur principal", tasks: () => ids("coordination") },
      { id: "candidatures", label: "Chargé des candidatures", tasks: () => pick("coordination", (t) => /^coord\.(cand|agenda)\./.test(t)) },
      { id: "evaluateur", label: "Évaluateur Cohorte", tasks: () => ["coord.coh.view", "coord.coh.eval"] },
      { id: "jury", label: "Jury / responsable Cohorte", tasks: () => pick("coordination", (t) => /^coord\.(coh|agenda)\./.test(t)) },
      { id: "auditoires", label: "Chargé des auditoires", tasks: () => ["coord.aud.view", "coord.aud.chefs"] },
      { id: "inscriptions", label: "Chargé des inscriptions", tasks: () => ["coord.insc.view", "coord.insc.validate", "coord.act.view"] },
      { id: "communication", label: "Chargé de communication", tasks: () => pick("coordination", (t) => /^coord\.(news|valve)\./.test(t)) },
    ],
    superadmin: [
      { id: "adjoint", label: "Administrateur adjoint", tasks: () => ids("superadmin").filter((t) => t !== "admin.users.delete") },
      { id: "comptes", label: "Gestionnaire des comptes", tasks: () => ["admin.users.view", "admin.users.status", "admin.users.edit", "admin.users.password"] },
      { id: "securite", label: "Responsable sécurité", tasks: () => [...pick("superadmin", (t) => /^admin\.sec\./.test(t)), "admin.journal.view", "admin.users.view"] },
      { id: "referentiels", label: "Gestionnaire des référentiels", tasks: () => pick("superadmin", (t) => /^admin\.ref\./.test(t)) },
      { id: "auditeur", label: "Auditeur", tasks: () => ["admin.journal.view", "admin.sec.view", "admin.users.view"] },
    ],
  };

  /* ── Identité d'un membre : il agit au nom de son organisation ──
     Les champs personnels (nom, e-mail, mot de passe, messagerie…) restent les siens ;
     tout le reste (id, rôle, organisation, établissement…) vient du compte principal. */
  const PERSONAL = new Set(["prenom", "nom", "email", "tel", "mail", "pw", "salt", "mustChangePw", "lastLogin", "lock", "hasPassword", "createdAt", "statut"]);
  const cache = new Map();
  function memberView(m) {
    const owner = SU.user(m.team_of);
    if (!owner || owner.statut !== "actif" || owner.team_of) return null;
    const c = cache.get(m.id);
    if (c && c.m === m && c.owner === owner) return c.view;
    const view = new Proxy(owner, {
      get(t, k) { if (k === "member") return m; if (k === "teamOwner") return owner; return PERSONAL.has(k) ? m[k] : t[k]; },
      set(t, k, v) { if (PERSONAL.has(k)) m[k] = v; else t[k] = v; return true; },
    });
    cache.set(m.id, { m, owner, view });
    return view;
  }
  C.hooks.member = memberView;
  C.hooks.actor = (a) => a && a.member ? `${a.member.prenom} ${a.member.nom} (${SU.name(a.teamOwner)})` : null;

  /* ── Droits ── */
  const isMember = (u) => !!(u && u.member);
  /** Tâches retirées par le super administrateur (disabled_tasks du serveur), pour le compte ou le membre connecté. */
  const off = (u) => new Set(((u && (u.member ? u.member.disabled_tasks : u.disabled_tasks)) || []));
  function tasksOf(u = SU.current()) {
    if (!u) return [];
    const o = off(u);
    if (!u.member) return ids(u.role).filter((t) => !o.has(t));
    const allowed = new Set(ids(u.role));
    return (u.member.tasks || []).filter((t) => allowed.has(t) && !o.has(t));
  }
  const isOff = (need, u) => { const o = off(u); if (!o.size || !need) return false; if (typeof need === "string") return o.has(need); if (Array.isArray(need)) return need.some((t) => o.has(t)); return need.any ? need.any.every((t) => o.has(t)) : false; };
  /** need : tâche, liste (toutes requises) ou { any: [...] } (au moins une). */
  function can(need, u = SU.current()) {
    if (!u) return false;
    if (!u.member) return !isOff(need, u); // compte principal : tout son rôle, sauf les tâches retirées
    if (!need) return true;
    const mine = new Set(tasksOf(u));
    if (typeof need === "string") return mine.has(need);
    if (Array.isArray(need)) return need.every((t) => can(t, u));
    if (need.any) return need.any.some((t) => mine.has(t));
    return false;
  }
  function canPage(path, u = SU.current()) {
    if (!u) return true;
    if (path === "/rendez-vous" && u.role !== "universite") path = "/agenda"; // même tâche, deux écrans
    if (path === "/universite/administration") return can({ any: ["uni.etu.view", "uni.cp.view", "team.manage"] }, u); // un onglet par tâche
    if (path === "/admin/universites") return can("admin.ref.univ", u); // écran d’une seule tâche du groupe « Référentiels »
    if (!u.member) { // compte principal : page masquée seulement si toutes ses tâches sont retirées
      const o = off(u); if (!o.size) return true;
      const own = flat(u.role).filter((t) => t.page === path);
      return !own.length || own.some((t) => !o.has(t.id));
    }
    if (PUBLIC.includes(path)) return true;
    return tasksOf(u).some((t) => (ALL.get(t) || {}).page === path);
  }
  const label = (t) => (ALL.get(t) || {}).label || t;
  function missing(need, u) {
    const list = typeof need === "string" ? [need] : Array.isArray(need) ? need : need.any;
    const miss = list.filter((t) => !can(t, u));
    return need.any ? list : miss;
  }
  const denyMsg = (need, u) => isOff(need, u) ? `Action suspendue par l’administration STEP-Up : « ${missing(need, u).map(label).join(" » ou « ")} ». Contactez l’administration.` : `Tâche non attribuée : « ${missing(need, u).map(label).join(" » ou « ")} ». Demandez-la au responsable de votre équipe.`;

  /* ── Membres et invitations ── */
  const db = () => SU.db;
  const invitesAll = () => (db().teamInvites = db().teamInvites || []);
  const nameOf = (m) => `${m.prenom} ${m.nom}`.trim();
  const presetOf = (role, id) => (PRESETS[role] || []).find((p) => p.id === id);
  const sameSet = (a, b) => a.length === b.length && a.every((x) => b.includes(x));
  function fonctionLabel(role, d) {
    const p = presetOf(role, d.preset), custom = String(d.fonction || "").trim();
    if (custom) return custom;
    if (!p) return "Fonction personnalisée";
    return sameSet([...new Set(p.tasks())], [...new Set(d.tasks)]) ? p.label : `${p.label} (personnalisée)`;
  }
  function manager() {
    const u = SU.current();
    if (!u || !CATALOG[u.role]) return { err: "Votre compte ne gère pas d’équipe." };
    if (!can("team.manage", u)) return { err: denyMsg("team.manage", u) };
    return { u };
  }
  /** Tâches demandées, nettoyées et plafonnées à celles de l'inviteur. */
  function cleanTasks(u, tasks) {
    const allowed = new Set(ids(u.role)), mine = new Set(tasksOf(u));
    const L = [...new Set((tasks || []).filter((t) => allowed.has(t)))];
    const over = L.filter((t) => !mine.has(t));
    if (over.length) return { err: `Vous ne pouvez pas attribuer une tâche que vous n’avez pas : « ${over.map(label).join(" », « ")} ».` };
    if (!L.length) return { err: "Cochez au moins une tâche." };
    return { tasks: L };
  }
  /** Un membre ne peut gérer un autre membre que si toutes ses tâches sont incluses dans les siennes. */
  function canManageMember(u, m) {
    if (!u.member) return true;
    if (u.member.id === m.id) return false;
    const mine = new Set(tasksOf(u));
    return (m.tasks || []).every((t) => mine.has(t));
  }
  const memberRow = (m, u) => ({
    id: m.id, name: nameOf(m), email: m.email, tel: m.tel || "", fonction: m.fonction, preset: m.preset || "", tasks: [...(m.tasks || [])],
    statut: m.statut, lastLogin: m.lastLogin, createdAt: m.createdAt, invited_by: m.invited_by || "", self: !!(u.member && u.member.id === m.id),
    manageable: canManageMember(u, m),
  });
  const linkFor = (token) => `${location.origin}${location.pathname.replace(/[^/]*$/, "")}app.html#/invitation?t=${token}`;

  const Team = {
    CATALOG, PRESETS, PUBLIC,
    catalog(role = (SU.current() || {}).role) { return CATALOG[role] || []; },
    /** Toutes les tâches d'un rôle, par groupe (écran « Tâches » du super administrateur). */
    roleGroups(role) { return groupsOf(role); },
    presets(role = (SU.current() || {}).role) { return (PRESETS[role] || []).map((p) => ({ id: p.id, label: p.label, tasks: [...new Set(p.tasks())] })); },
    tasks: tasksOf, can, canPage, isMember, label,
    /** Le compte connecté peut-il avoir une équipe ? */
    supported(u = SU.current()) { return !!(u && CATALOG[u.role]); },
    fonction(u = SU.current()) { return u && u.member ? u.member.fonction : null; },
    members() {
      const u = SU.current(); if (!u || !can({ any: ["team.manage"] }, u)) return [];
      return db().users.filter((x) => x.team_of === u.id).map((m) => memberRow(m, u)).sort((a, b) => a.name.localeCompare(b.name));
    },
    invites() {
      const u = SU.current(); if (!u || !can("team.manage", u)) return [];
      const t = Date.now();
      return invitesAll().filter((i) => i.owner_id === u.id && i.status === "pending")
        .map((i) => Object.assign({}, i, { expired: new Date(i.expires_at).getTime() < t, link: linkFor(i.token), by: i.invited_by }))
        .sort((a, b) => b.created_at.localeCompare(a.created_at));
    },
    /** Invitation par e-mail : la personne ouvre le lien, choisit son mot de passe et rejoint l'équipe. */
    async invite(d) {
      const { u, err } = manager(); if (err) return { ok: false, err };
      const email = String(d.email || "").trim().toLowerCase();
      if (!SU.validEmail(email)) return { ok: false, err: "Adresse e-mail invalide.", field: "email" };
      if (SU.byEmail(email)) return { ok: false, err: "Un compte STEP-Up existe déjà avec cette adresse e-mail.", field: "email" };
      if (invitesAll().some((i) => i.email === email && i.status === "pending" && new Date(i.expires_at) > new Date())) return { ok: false, err: "Une invitation est déjà en attente pour cette adresse.", field: "email" };
      const prenom = String(d.prenom || "").trim(), nom = String(d.nom || "").trim();
      if (!prenom || !nom) return { ok: false, err: "Indiquez le prénom et le nom.", field: "nom" };
      const ct = cleanTasks(u, d.tasks); if (ct.err) return { ok: false, err: ct.err, field: "tasks" };
      const inv = {
        id: C.uid("ti"), token: C.uid("tk") + C.uid(""), owner_id: u.id, email, prenom, nom, preset: d.preset || "",
        fonction: fonctionLabel(u.role, { ...d, tasks: ct.tasks }), tasks: ct.tasks, invited_by: SU.name(u.member || u),
        status: "pending", created_at: C.now(), expires_at: new Date(Date.now() + INVITE_DAYS * 864e5).toISOString(),
      };
      invitesAll().unshift(inv); SU.save();
      SU.audit("Membre invité", `${prenom} ${nom}`, `${inv.fonction} · ${ct.tasks.length} tâche${ct.tasks.length > 1 ? "s" : ""}`);
      const org = SU.name(u.teamOwner || u), link = linkFor(inv.token);
      try { await SU.Mail.deliver({ to: [email], subject: `Invitation · équipe ${org} sur STEP-Up`, body: `Bonjour ${prenom},\n\n${inv.invited_by} vous invite à rejoindre l’équipe ${org} sur STEP-Up comme « ${inv.fonction} ».\n\nOuvrez ce lien pour créer votre accès (valable ${INVITE_DAYS} jours) :\n${link}` }, u); } catch (_) {}
      return { ok: true, invite: inv, link };
    },
    revokeInvite(id) {
      const { u, err } = manager(); if (err) return { ok: false, err };
      const i = invitesAll().find((x) => x.id === id && x.owner_id === u.id && x.status === "pending"); if (!i) return { ok: false, err: "Invitation introuvable." };
      i.status = "revoked"; SU.save(); SU.audit("Invitation annulée", `${i.prenom} ${i.nom}`, i.email);
      return { ok: true };
    },
    renewInvite(id) {
      const { u, err } = manager(); if (err) return { ok: false, err };
      const i = invitesAll().find((x) => x.id === id && x.owner_id === u.id && x.status === "pending"); if (!i) return { ok: false, err: "Invitation introuvable." };
      i.token = C.uid("tk") + C.uid(""); i.expires_at = new Date(Date.now() + INVITE_DAYS * 864e5).toISOString(); SU.save();
      return { ok: true, link: linkFor(i.token) };
    },
    /** Lecture d'un lien d'invitation (page publique). */
    inviteInfo(token) {
      const i = invitesAll().find((x) => x.token === token);
      if (!i) return { ok: false, err: "Lien d’invitation invalide ou renouvelé." };
      if (i.status === "accepted") return { ok: false, err: "Cette invitation a déjà été utilisée. Connectez-vous avec votre adresse e-mail.", used: true };
      if (i.status !== "pending") return { ok: false, err: "Cette invitation a été annulée." };
      if (new Date(i.expires_at) < new Date()) return { ok: false, err: "Cette invitation a expiré. Demandez-en une nouvelle." };
      const owner = SU.user(i.owner_id); if (!owner || owner.statut !== "actif") return { ok: false, err: "L’organisation qui vous invite n’est pas active." };
      return { ok: true, email: i.email, prenom: i.prenom, nom: i.nom, fonction: i.fonction, org: SU.name(owner), role: SU.ROLES[owner.role], by: i.invited_by,
        tasks: i.tasks.map((t) => ({ id: t, label: label(t), group: ((CATALOG[owner.role] || []).find((g) => g.key === (ALL.get(t) || {}).group) || {}).label || "" })) };
    },
    async accept(token, { pw, tel = "" } = {}) {
      const info = Team.inviteInfo(token); if (!info.ok) return info;
      const i = invitesAll().find((x) => x.token === token);
      if (SU.byEmail(i.email)) return { ok: false, err: "Un compte existe déjà avec cette adresse e-mail." };
      const issues = SU.pwIssues(pw || ""); if (issues.length) return { ok: false, err: "Mot de passe : " + issues.join(", ") + ".", field: "pw" };
      const salt = C.uid("s");
      const m = {
        id: C.uid("u"), prenom: i.prenom, nom: i.nom, email: i.email, tel: String(tel).trim(), role: "membre", statut: "actif",
        team_of: i.owner_id, fonction: i.fonction, preset: i.preset, tasks: [...i.tasks], invited_by: i.invited_by,
        org: "", univ: "", suId: "", salt, pw: await C.hash(pw, salt), mail: { provider: SU.detectProvider(i.email), connected: false },
        createdAt: C.now(), lastLogin: C.now(), mustChangePw: false,
      };
      db().users.push(m); i.status = "accepted"; i.accepted_at = C.now(); SU.save();
      const owner = SU.user(i.owner_id);
      SU.db.audit.unshift({ id: C.uid("a"), at: C.now(), actor: `${nameOf(m)} (${SU.name(owner)})`, action: "Invitation acceptée", target: nameOf(m), detail: m.fonction });
      SU.notify(owner.email, { kind: "compte", title: `${nameOf(m)} a rejoint votre équipe`, body: `Fonction : ${m.fonction}.`, link: "#/equipe" });
      SU.save();
      C.startSession(m, false);
      return { ok: true, user: m };
    },
    update(id, d) {
      const { u, err } = manager(); if (err) return { ok: false, err };
      const m = db().users.find((x) => x.id === id && x.team_of === u.id); if (!m) return { ok: false, err: "Membre introuvable." };
      if (!canManageMember(u, m)) return { ok: false, err: "Ce membre a des tâches que vous n’avez pas : seul un responsable plus large peut le modifier." };
      const ct = cleanTasks(u, d.tasks); if (ct.err) return { ok: false, err: ct.err, field: "tasks" };
      const before = new Set(m.tasks || []), added = ct.tasks.filter((t) => !before.has(t)), removed = [...before].filter((t) => !ct.tasks.includes(t));
      m.tasks = ct.tasks; m.preset = d.preset || ""; m.fonction = fonctionLabel(u.role, { ...d, tasks: ct.tasks }); SU.save();
      SU.audit("Tâches modifiées", nameOf(m), [m.fonction, added.length ? `+ ${added.map(label).join(", ")}` : "", removed.length ? `− ${removed.map(label).join(", ")}` : ""].filter(Boolean).join(" · "));
      SU.notify(m.email, { kind: "compte", title: "Vos tâches ont été mises à jour", body: `Fonction : ${m.fonction}.`, link: "#/profil" });
      SU.save();
      return { ok: true };
    },
    setStatus(id, statut) {
      const { u, err } = manager(); if (err) return { ok: false, err };
      const m = db().users.find((x) => x.id === id && x.team_of === u.id); if (!m) return { ok: false, err: "Membre introuvable." };
      if (!canManageMember(u, m)) return { ok: false, err: "Vous ne pouvez pas modifier ce membre." };
      if (!["actif", "suspendu"].includes(statut)) return { ok: false, err: "Statut inconnu." };
      m.statut = statut;
      if (statut === "suspendu") (db().sessions || []).forEach((s) => { if (s.userId === m.id && !s.endedAt) { s.endedAt = C.now(); s.endReason = "Accès suspendu par l’équipe"; } });
      SU.save(); SU.audit(statut === "actif" ? "Membre réactivé" : "Membre suspendu", nameOf(m), m.fonction);
      return { ok: true };
    },
    /** Retire le membre de l'équipe (son compte est supprimé ; le travail déjà fait reste). */
    remove(id) {
      const { u, err } = manager(); if (err) return { ok: false, err };
      const m = db().users.find((x) => x.id === id && x.team_of === u.id); if (!m) return { ok: false, err: "Membre introuvable." };
      if (!canManageMember(u, m)) return { ok: false, err: "Vous ne pouvez pas retirer ce membre." };
      db().users = db().users.filter((x) => x.id !== m.id);
      (db().sessions || []).forEach((s) => { if (s.userId === m.id && !s.endedAt) { s.endedAt = C.now(); s.endReason = "Retiré de l’équipe"; } });
      cache.delete(m.id); SU.save(); SU.audit("Membre retiré de l’équipe", nameOf(m), m.email);
      return { ok: true };
    },
    /** Pour la liste d'administration : organisation d'un membre. */
    ownerOf(m) { return m && m.team_of ? SU.user(m.team_of) : null; },
  };

  /* ── Contrôle des actions : chaque action de la couche données vérifie la tâche ──
     Les appels imbriqués (une action qui en déclenche une autre) ne sont pas re-contrôlés. */
  let depth = 0;
  const role = () => (SU.current() || {}).role;
  const byRole = (map) => () => map[role()] || null;
  const DENY = {
    list: () => [], res: (m) => ({ ok: false, err: m }), nul: () => null, zero: () => 0, no: () => false,
    bulk: (m, a) => ({ n: 0, skipped: (a[0] || []).length, err: m }),
  };
  function guard(path, need, deny = "res") {
    const [mod, fn] = path.includes(".") ? path.split(".") : [null, path];
    const host = mod ? SU[mod] : SU; if (!host || typeof host[fn] !== "function") return;
    const orig = host[fn];
    host[fn] = function (...args) {
      const u = depth ? null : SU.current();
      if (u && (u.member || off(u).size)) {
        const n = typeof need === "function" ? need(args, u) : need;
        if (n && !(Array.isArray(n) && !n.length) && !can(n, u)) {
          const out = DENY[deny](denyMsg(n, u), args);
          return orig.constructor.name === "AsyncFunction" ? Promise.resolve(out) : out;
        }
      }
      depth++;
      try { return orig.apply(this, args); } finally { depth--; }
    };
  }
  const any = (...a) => ({ any: a });
  const ENT_ST = { nouvelle: "ent.cand.triage", examen: "ent.cand.triage", non_retenue: "ent.cand.triage", entretien: "ent.cand.interview", retenue: "ent.cand.hire" };
  const FINAL = ["admis", "attente", "non_retenu", "elimine"];

  // Entreprise
  guard("Jobs.myOffers", any("ent.offres.view", "ent.offres.edit", "ent.offres.publish", "ent.offres.delete"), "list");
  guard("Jobs.saveOffer", (a) => a[1] ? ["ent.offres.edit", "ent.offres.publish"] : "ent.offres.edit");
  guard("Jobs.setOfferStatus", "ent.offres.publish");
  guard("Jobs.deleteOffer", "ent.offres.delete");
  guard("Jobs.forEntreprise", "ent.cand.view", "list");
  guard("Jobs.entUpdate", (a) => { const [, st, o = {}] = a, n = []; if (o.note !== undefined) n.push("ent.cand.note"); if (st) n.push(ENT_ST[st] || "ent.cand.triage"); return n; });
  guard("Jobs.cvFor", byRole({ entreprise: "ent.cand.view", coordination: "coord.cand.view", superadmin: "coord.cand.view" }), "nul");
  guard("Agenda.mine", byRole({ entreprise: any("ent.agenda.view", "ent.agenda.manage"), coordination: any("coord.agenda.view", "coord.agenda.manage") }), "list");
  guard("Agenda.cancel", byRole({ entreprise: "ent.agenda.manage", coordination: "coord.agenda.manage" }));
  guard("Companies.setAvailability", "ent.aca.dispo");
  guard("Stage.forCompany", "ent.aca.decide", "list");
  guard("Stage.companyValidate", "ent.aca.decide");
  guard("Stage.companyDecline", "ent.aca.decide");
  guard("Interns.mine", byRole({ entreprise: any("ent.stag.view", "ent.stag.cotation", "ent.stag.send", "ent.stag.rectif") }), "list");
  guard("Interns.saveCotation", "ent.stag.cotation");
  guard("Interns.sendBatch", "ent.stag.send");
  guard("Interns.requestRectification", "ent.stag.rectif");
  guard("Threads.list", byRole({ entreprise: "ent.etab.threads", universite: "uni.suivi.threads" }), "list");
  guard("Threads.send", byRole({ entreprise: "ent.etab.threads", universite: "uni.suivi.threads" }));
  // Université
  const UNI_CODES = any("uni.etu.view", "uni.codes.generate", "uni.codes.revoke", "uni.codes.letters");
  const UNI_DEM = any("uni.dem.view", "uni.dem.approve", "uni.dem.reject");
  const UNI_COT = any("uni.cot.view", "uni.cot.validate", "uni.cot.rectif");
  guard("Stage.students", byRole({ universite: UNI_CODES }), "list");
  guard("Stage.list", byRole({ universite: UNI_CODES }), "list");
  guard("Stage.generate", "uni.codes.generate");
  guard("Stage.revoke", "uni.codes.revoke");
  guard("Stage.letterFor", byRole({ universite: any("uni.codes.letters", "uni.dem.approve", "uni.codes.generate") }), "nul");
  guard("Requests.forUniversity", UNI_DEM, "list");
  guard("Requests.pendingCount", UNI_DEM, "zero");
  guard("Requests.approve", "uni.dem.approve");
  guard("Requests.reject", "uni.dem.reject");
  guard("Interns.received", byRole({ universite: UNI_COT }), "list");
  guard("Interns.batches", byRole({ universite: UNI_COT, entreprise: any("ent.stag.view", "ent.stag.send") }), "list");
  guard("Interns.rectifications", byRole({ universite: UNI_COT, entreprise: any("ent.stag.view", "ent.stag.rectif") }), "list");
  guard("Interns.validate", "uni.cot.validate");
  guard("Interns.decideRectification", "uni.cot.rectif");
  guard("Interns.ongoing", byRole({ universite: "uni.suivi.view" }), "list");
  // Coordination et super admin
  guard("Jobs.forCoord", "coord.cand.view", "list");
  guard("Jobs.review", (a) => ({ validee: "coord.cand.validate", complement: "coord.cand.complement", refusee: "coord.cand.refuse" })[a[1]] || "coord.cand.validate");
  guard("Jobs.saveCoordNote", "coord.cand.note");
  guard("Cohorte.list", any("coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide"), "list");
  guard("Cohorte.get", byRole({ coordination: any("coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide"), superadmin: any("coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide") }), "nul");
  guard("Cohorte.counts", any("coord.coh.view", "coord.coh.eval", "coord.coh.advance", "coord.coh.decide"), "zero");
  guard("Cohorte.saveEval", "coord.coh.eval");
  guard("Cohorte.setChecks", "coord.coh.eval");
  guard("Cohorte.advance", (a) => FINAL.includes(a[1]) ? "coord.coh.decide" : "coord.coh.advance");
  guard("News.canPublish", any("coord.news.write", "coord.news.publish"), "no");
  guard("News.save", (a) => (a[0] || {}).status === "brouillon" ? "coord.news.write" : ["coord.news.write", "coord.news.publish"]);
  guard("News.toggleFeatured", "coord.news.feature");
  guard("News.remove", "coord.news.delete");
  guard("Valve.canPublish", (a) => ({ public: "coord.valve.publish", student: "uni.valve.publish" })[a[0]] || null, "no");
  guard("Valve.publish", (a) => ({ public: "coord.valve.publish", student: "uni.valve.publish" })[(a[0] || {}).category] || null);
  guard("Valve.remove", byRole({ coordination: "coord.valve.manage", universite: "uni.valve.manage" }));
  guard("Valve.togglePin", byRole({ coordination: "coord.valve.manage", universite: "uni.valve.manage" }));
  // Étudiant (tâches retirables par le super administrateur)
  guard("Jobs.apply", "etu.offres.apply");
  guard("Cohorte.submit", "etu.cohorte.apply");
  guard("CV.save", "etu.cv.edit");
  guard("CV.setVisibility", (a) => (a[0] ? "etu.cv.share" : null));
  guard("Requests.create", "etu.stage.request");
  guard("Agenda.book", byRole({ etudiant: "etu.agenda" }));
  guard("setStatus", "admin.users.status", "bulk");
  guard("deleteUsers", "admin.users.delete", "bulk");
  guard("updateUser", (a, u) => a[0] === u.id ? null : "admin.users.edit");
  guard("resetPassword", "admin.users.password");
  guard("Security.unlock", "admin.sec.unlock");
  guard("Security.revoke", "admin.sec.revoke");
  guard("Ref.reviewUniversity", "admin.ref.univ");
  guard("Ref.proposeUniversity", byRole({ superadmin: "admin.ref.univ" }));
  guard("Ref.mergeField", "admin.ref.fields");
  guard("Ref.removeField", "admin.ref.fields");

  // Supprimer un compte principal retire aussi ses membres et leurs invitations.
  const delUsers = SU.deleteUsers;
  SU.deleteUsers = function (idList) {
    const r = delUsers.call(this, idList);
    if (r && r.n) {
      const gone = new Set(idList.filter((id) => !SU.user(id)));
      const orphans = db().users.filter((x) => x.team_of && gone.has(x.team_of));
      if (orphans.length) { db().users = db().users.filter((x) => !orphans.includes(x)); invitesAll().forEach((i) => { if (gone.has(i.owner_id) && i.status === "pending") i.status = "revoked"; }); SU.save(); }
    }
    return r;
  };

  /* ── Notifications ciblées : un membre reçoit celles de son organisation qui concernent ses pages ── */
  C.hooks.fanout = (emails, item) => {
    const out = new Set(emails);
    const path = String(item.link || "").replace(/^#/, "").split("?")[0];
    for (const e of emails) {
      const owner = SU.byEmail(e); if (!owner || owner.team_of) continue;
      db().users.filter((m) => m.team_of === owner.id && m.statut === "actif").forEach((m) => {
        const v = memberView(m); if (v && path && path !== "/" && canPage(path, v) && path !== "/messages") out.add(m.email.toLowerCase());
      });
    }
    return [...out];
  };

  /* ── Connexion d'un membre : toujours locale (comptes d'équipe gérés dans STEP-Up) ── */
  let innerLogin = SU.login;
  const wrapLogin = (inner) => async function (email, pw, remember) {
    const u = SU.byEmail(String(email || ""));
    if (!(u && u.team_of)) return inner(email, pw, remember);
    const r = await C.login(email, pw, remember);
    if (!r.ok && u.statut === "suspendu" && /suspendu/.test(r.err || "")) r.err = "Votre accès a été suspendu par le responsable de votre équipe.";
    return r;
  };
  Object.defineProperty(SU, "login", { configurable: true, enumerable: true, get: () => wrapLogin(innerLogin), set: (f) => { innerLogin = f; } });

  /* ── Démonstration : quelques membres d'équipe (ajoutés une seule fois, sans rien effacer) ── */
  const DEMO = [
    { owner: "rh@horizon-finance.example", prenom: "Jean", nom: "Kasongo", email: "recrutement@horizon-finance.example", preset: "recrutement" },
    { owner: "rh@horizon-finance.example", prenom: "Esther", nom: "Mavungu", email: "stages@horizon-finance.example", preset: "maitre" },
    { owner: "stages@unikin.example", prenom: "Daniel", nom: "Lukusa", email: "cotations@unikin.example", preset: "cotations" },
    { owner: "coordination@stepup.example", prenom: "Merveille", nom: "Ngoy", email: "evaluation@stepup.example", preset: "evaluateur" },
    { owner: "coordination@stepup.example", prenom: "Christian", nom: "Mulamba", email: "communication@stepup.example", preset: "communication" },
  ];
  async function seedDemo() {
    if (!db() || db().teamSeeded) return;
    let added = 0;
    for (const x of DEMO) {
      const owner = SU.byEmail(x.owner); if (!owner || SU.byEmail(x.email)) continue;
      const p = presetOf(owner.role, x.preset), salt = C.uid("s"), pw = await C.hash(SU.DEMO_PASSWORD, salt);
      if (SU.byEmail(x.email)) continue; // ajouté entre-temps (hachage asynchrone)
      db().users.push({ id: C.uid("u"), prenom: x.prenom, nom: x.nom, email: x.email, tel: "", role: "membre", statut: "actif", team_of: owner.id,
        fonction: p.label, preset: p.id, tasks: [...new Set(p.tasks())], invited_by: SU.name(owner), org: "", univ: "", suId: "", salt,
        pw, mail: { provider: "relay", connected: false }, createdAt: C.now(), lastLogin: null, mustChangePw: false });
      added++;
    }
    // Les comptes principaux attendus n'existent pas encore (référentiels non chargés) : on réessaiera.
    if (DEMO.every((x) => SU.byEmail(x.email) || !SU.byEmail(x.owner)) && SU.byEmail("stages@unikin.example")) db().teamSeeded = true;
    if (added || db().teamSeeded) SU.save();
  }
  // ready() peut être appelé plusieurs fois en parallèle (interface, pont API) : une seule démonstration à la fois.
  let seeding = Promise.resolve();
  const ready = SU.ready;
  SU.ready = async function () {
    const r = await ready.apply(this, arguments);
    seeding = seeding.then(seedDemo).catch((e) => console.warn("Équipe : démonstration non ajoutée", e));
    await seeding;
    return r;
  };

  SU.ROLES.membre = "Membre d’équipe";
  SU.DEMO_ACCOUNTS.push("recrutement@horizon-finance.example", "evaluation@stepup.example");
  SU.Team = Team;
  SU.can = can;
})();
