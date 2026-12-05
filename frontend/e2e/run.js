/* Tests E2E de STEP-Up : pilotent app.html (iframe, même origine) comme un utilisateur.
   Lancement : serveur Vite démarré, ouvrir http://localhost:5173/e2e/index.html puis « Lancer les tests »
   (ou /e2e/index.html?run=1 pour démarrer automatiquement). Le titre de l'onglet donne le résultat.
   Les données locales sont sauvegardées avant et restaurées après (localStorage + sessionStorage). */
const frame = document.getElementById("app"), out = document.getElementById("out"), sum = document.getElementById("sum"), btn = document.getElementById("run");
const W = () => frame.contentWindow, D = () => frame.contentWindow.document, SU = () => frame.contentWindow.SU;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let errors = [];

/* ── outils ── */
async function waitFor(fn, what, ms = 6000) {
  const t0 = Date.now();
  for (;;) { let v; try { v = fn(); } catch (_) { v = null; } if (v) return v; if (Date.now() - t0 > ms) throw new Error("Délai dépassé : " + what); await sleep(50); }
}
const $ = (sel, root) => (root || D()).querySelector(sel);
const $$ = (sel, root) => [...(root || D()).querySelectorAll(sel)];
const byText = (sel, text, root) => $$(sel, root).find((e) => e.textContent.trim() === text || e.textContent.includes(text));
function fill(el, value) {
  const proto = el.tagName === "TEXTAREA" ? W().HTMLTextAreaElement.prototype : el.tagName === "SELECT" ? W().HTMLSelectElement.prototype : W().HTMLInputElement.prototype;
  Object.getOwnPropertyDescriptor(proto, "value").set.call(el, value);
  el.dispatchEvent(new (W().Event)(el.tagName === "SELECT" ? "change" : "input", { bubbles: true }));
}
const click = (el) => { el.scrollIntoView({ block: "center" }); el.click(); };
async function go(hash) { W().location.hash = hash; await sleep(80); await waitFor(() => $("main h1, main .view, .auth-form"), "rendu de " + hash); }
function hookConsole() {
  const w = W(); if (w.__e2eHooked) return; w.__e2eHooked = true;
  const oe = w.console.error.bind(w.console);
  w.console.error = (...a) => { errors.push(a.map(String).join(" ").slice(0, 200)); oe(...a); };
  w.addEventListener("error", (e) => errors.push("window: " + e.message));
  w.addEventListener("unhandledrejection", (e) => errors.push("promise: " + ((e.reason && e.reason.message) || e.reason)));
}
async function reloadFrame(hash = "#/connexion") {
  // paramètre unique : sinon, à URL identique (hors ancre), l'iframe ne se recharge pas et « load » ne part jamais
  await new Promise((res) => { frame.onload = res; frame.src = `/app.html?e2e=${Date.now()}${hash}`; });
  await waitFor(() => W().SU && $("#root").children.length, "démarrage de l’application", 15000); hookConsole();
  // Banc de test : l'écran d'activation obligatoire des notifications masquerait l'application (testé à part).
  W().SUPushBypass = true;
}
async function logout() {
  const b = $('button[aria-label="Se déconnecter"]');
  if (b) { click(b); await waitFor(() => W().location.hash.startsWith("#/connexion"), "retour à la connexion"); }
}
/** Connexion par le formulaire, via le bouton « Comptes de démonstration » n° i. */
async function login(i) {
  await logout(); await go("#/connexion");
  const det = await waitFor(() => $("details.demo"), "comptes de démonstration"); det.open = true;
  click($$(".demo-list .chip")[i]);
  await waitFor(() => $("#lEmail").value === SU().DEMO_ACCOUNTS[i], "e-mail prérempli");
  // Le backend limite les connexions (10/min, ScopedRateThrottle « login ») : la suite en enchaîne davantage.
  // Plutôt que d'assouplir ce contrôle de sécurité, on attend le délai annoncé par l'alerte puis on réessaie.
  for (let attempt = 0; ; attempt++) {
    const old = $(".auth-form .alert.err"); // alerte d'un essai précédent : l'envoi la retire (setErr("")), on attend qu'elle parte
    click(byText("button", "Se connecter"));
    if (old) await waitFor(() => !old.isConnected, "effacement de l’alerte précédente", 3000);
    const res = await waitFor(() => (!W().location.hash.startsWith("#/connexion") && SU().current()) ? "ok" : $(".auth-form .alert.err"), "connexion du compte " + i, 15000)
      .catch((e) => { throw new Error(e.message + ` (hash ${W().location.hash}, session ${!!SU().current()})`); });
    if (res === "ok") break;
    const m = res.textContent.match(/(\d+)\s*s/);
    if (!m || attempt >= 3) throw new Error("Délai dépassé : connexion du compte " + i + " (" + res.textContent + ")");
    await sleep((+m[1] + 1) * 1000);
  }
  await waitFor(() => $("main h1"), "page d’accueil");
  return SU().current();
}
const toastSeen = (txt) => waitFor(() => $$(".toasts .toast").some((t) => t.textContent.includes(txt)), "notification « " + txt + " »");

/* ── scénarios ── */
const TESTS = [];
const test = (name, fn) => TESTS.push({ name, fn });
const STAMP = "E2E " + new Date().toISOString().slice(11, 19);

test("Connexion refusée avec un mauvais mot de passe", async () => {
  await logout(); await go("#/connexion");
  fill($("#lEmail"), SU().DEMO_ACCOUNTS[2]); fill($("#lPw"), "mauvais-mot-de-passe-1");
  click(byText("button", "Se connecter"));
  await waitFor(() => $(".auth-form .alert.err"), "message d’erreur");
  if (SU().current()) throw new Error("connecté malgré un mauvais mot de passe");
});

test("Chaque rôle de démonstration parcourt tous ses écrans sans erreur", async () => {
  const report = [];
  for (let i = 0; i < SU().DEMO_ACCOUNTS.length; i++) {
    const me = await login(i), e0 = errors.length;
    const links = [...new Set($$("nav a[href^='#/']").map((a) => a.getAttribute("href")))];
    for (const h of links) {
      await go(h); await sleep(150);
      const al = $("main .alert.err");
      if (al) throw new Error(`${me.role} ${h} : ${al.textContent.slice(0, 80)}`);
    }
    if (errors.length > e0) throw new Error(`${me.role} : ${errors.slice(e0).join(" | ")}`);
    report.push(`${me.role} ${links.length}`);
  }
  return report.join(", ");
});

test("Accès refusé : un étudiant est renvoyé hors de l’administration", async () => {
  await login(2); await go("#/admin/utilisateurs");
  await waitFor(() => W().location.hash === "#/tableau", "redirection vers l’accueil étudiant");
});

let OFFER = null;
test("Parcours candidature : l’étudiant postule, la Coordination transmet, l’entreprise traite", async () => {
  // préparation : une offre dédiée, publiée par l'entreprise de démonstration
  const ent = await login(3), lvl = SU().Ref.levels()[0];
  const r = SU().Jobs.saveOffer({ id: null, titre: `${STAMP} Analyste`, contrat: "CDD", desc: "Offre créée par les tests de bout en bout pour vérifier le parcours de candidature complet.", profil: "", niveau_min: lvl && lvl.id, filieres: ["Informatique"], pays: "CD", ville: "Kinshasa", limite: new Date(Date.now() + 20 * 864e5).toISOString().slice(0, 10), salaire: "" }, true);
  if (!r.ok) throw new Error("préparation de l’offre : " + r.err);
  OFFER = SU().Jobs.myOffers().find((o) => o.titre === `${STAMP} Analyste`);
  // 1. l'étudiant postule
  await login(5); await go("#/emplois");
  const card = await waitFor(() => $$(".ofr").find((a) => a.querySelector("h3").textContent === OFFER.titre), "offre visible par l’étudiant");
  click(byText("button", "Postuler", card));
  const modal = await waitFor(() => $(".modal #aL") && $(".modal"), "fenêtre de candidature");
  fill($("#aL"), "Je souhaite rejoindre votre équipe : mes études et mes stages m’ont préparé à l’analyse de données et au travail en équipe.");
  click($('label.check input[type="checkbox"]', modal));
  click(byText(".modal button", "Envoyer ma candidature"));
  await toastSeen("Candidature envoyée");
  const app = await waitFor(() => SU().Jobs.mine().find((a) => a.offer_id === OFFER.id), "candidature enregistrée");
  // 2. la Coordination vérifie et transmet
  await login(1); await go("#/coord/candidatures");
  click(await waitFor(() => $$(".tbl tbody tr").find((tr) => tr.textContent.includes(app.ref)), "candidature dans la liste de la Coordination"));
  await waitFor(() => $(".drawer .chk"), "tiroir d’examen");
  $$('.drawer .chk input[type="checkbox"]').filter((c) => !c.checked).forEach((c) => click(c));
  click(await waitFor(() => $('.drawer input[name="dec"][value="validee"]'), "décision"));
  click(await waitFor(() => byText(".drawer footer button", "Valider et transmettre"), "bouton Valider"));
  await toastSeen("Transmise");
  // 3. l'entreprise reçoit et passe en examen
  await login(3); await go("#/candidatures");
  click(await waitFor(() => $$(".kcard").find((c) => c.textContent.includes(OFFER.titre)), "carte dans le kanban de l’entreprise"));
  click(await waitFor(() => byText(".drawer .stseg button", SU().Jobs.ENT_ST.examen), "statut Examen"));
  await waitFor(() => SU().Jobs.forEntreprise().find((a) => a.id === app.id).ent.status === "examen", "statut enregistré");
  return app.ref;
});

test("Messagerie : un message envoyé arrive dans la boîte du destinataire", async () => {
  const subj = `${STAMP} question`;
  await login(5); await go("#/messages");
  click(byText("main button", "Écrire"));
  await waitFor(() => $("#cTo"), "fenêtre Nouveau message");
  fill($("#cTo"), SU().DEMO_ACCOUNTS[1]); fill($("#cSub"), subj); fill($("#cBody"), "Bonjour, ceci est un message de test.");
  click(byText(".modal button", "Envoyer"));
  await toastSeen("Message envoyé");
  await login(1); await go("#/messages");
  click(await waitFor(() => $$(".msg-row").find((r) => r.textContent.includes(subj)), "message reçu"));
  await waitFor(() => $(".msg-body") && $(".msg-body").textContent.includes("message de test"), "lecture du message");
});

test("Actualités : publication par la Coordination, lecture par un étudiant, suppression", async () => {
  const title = `${STAMP} annonce`;
  await login(1); await go("#/actualites");
  click(byText("main button", "Publier une actualité"));
  await waitFor(() => $(".drawer #eT"), "éditeur d’actualité");
  click($('.drawer input[name="nwC"]'));
  fill($("#eT"), title); fill($("#eB"), "Texte de l’annonce publiée par les tests de bout en bout.");
  click(byText(".drawer footer button", "Publier"));
  await waitFor(() => $("article.nw-a h1") && $("article.nw-a h1").textContent === title, "article publié");
  await login(2); await go("#/actualites");
  await waitFor(() => $$(".nw-card h3").some((h) => h.textContent === title), "actualité visible par l’étudiant");
  await login(1); await go("#/actualites");
  const id = SU().News.list().find((n) => n.title === title).id;
  await go("#/actualites?id=" + id);
  click(await waitFor(() => byText(".nw-acts button", "Supprimer"), "bouton Supprimer"));
  click(await waitFor(() => byText(".modal button", "Supprimer"), "confirmation"));
  await toastSeen("Actualité supprimée");
  if (SU().News.list().some((n) => n.title === title)) throw new Error("actualité toujours présente");
});

test("CV : la saisie met à jour l’aperçu et s’enregistre automatiquement", async () => {
  await login(5); await go("#/cv");
  const input = await waitFor(() => $("#fpersonal_title"), "champ Titre professionnel");
  const title = `${STAMP} Data analyst`;
  fill(input, title);
  await waitFor(() => $(".cvx-pv .cv-title") && $(".cvx-pv .cv-title").textContent === title, "aperçu mis à jour");
  await waitFor(() => SU().CV.mine().personal.title === title, "enregistrement automatique", 4000);
});

test("Téléphone : un numéro local est converti au format international", async () => {
  await login(2); await go("#/profil");
  const tel = await waitFor(() => $("#pTel"), "champ téléphone");
  fill(tel, "0812345678");
  await waitFor(() => $("#pTel").value === "812 345 678" && $(".tel-cc-v").textContent.includes("+243"), "mise en forme +243");
});

test("Confirmation et menu : Annuler ne supprime rien", async () => {
  await login(1); await go("#/actualites");
  const n0 = SU().News.list().length;
  // la liste se recharge depuis l'API juste après l'affichage et referme un menu ouvert trop tôt : on le rouvre au besoin
  let del = null;
  for (let k = 0; k < 5 && !del; k++) {
    click(await waitFor(() => $(".nw-card .mg button"), "menu d’une actualité"));
    del = await waitFor(() => byText(".menu button", "Supprimer"), "entrée Supprimer", 1500).catch(() => null);
  }
  if (!del) throw new Error("Délai dépassé : entrée Supprimer");
  click(del);
  click(await waitFor(() => byText(".modal button", "Annuler"), "bouton Annuler"));
  await waitFor(() => !$(".modal"), "fermeture de la confirmation");
  if (SU().News.list().length !== n0) throw new Error("une actualité a été supprimée");
});

/** Liste à saisie assistée (Combo) repérée par son libellé : tape `text` puis choisit la première proposition. */
async function pickCombo(label, text) {
  const box = await waitFor(() => $$(".cb").find((b) => (($(".cb-l", b) || {}).textContent || "").includes(label)), "liste « " + label + " »");
  const input = $("input", box); input.focus(); fill(input, text);
  const opt = await waitFor(() => $(".cb-opt[data-i]", box), "proposition pour « " + label + " »");
  opt.dispatchEvent(new (W().MouseEvent)("mousedown", { bubbles: true, cancelable: true }));
  await sleep(80);
}

test("Google : l’inscription doit être complétée avant l’accès, sans mot de passe", async () => {
  await logout(); await go("#/connexion");
  // Le jeton Google ne peut pas être produit ici : on simule la réponse du serveur (vérifiée par les tests Django)
  // pour un nouveau compte Google dont le profil est incomplet, et on capture l'envoi de la fin d'inscription.
  const Api = W().SUApi, realGoogle = Api.google, realSend = Api.send, email = "e2e.google." + Date.now() + "@gmail.com";
  let sent = null;
  Api.google = async () => ({ ok: true, user: { id: 990001, email, first_name: "Amani", last_name: "Lukusa", role: "etudiant", statut: "actif",
    has_password: false, profile_completed: false, date_joined: new Date().toISOString() } });
  Api.send = async (method, path, body) => path === "/auth/complete-profile/"
    ? (sent = body, { ok: true, status: 200, data: { user: { email, profile_completed: true } } }) : realSend(method, path, body);
  try {
    const r = await SU().loginGoogle("jeton-simule", false, "etudiant");
    if (!r.ok || !SU().current().profileIncomplete) throw new Error("connexion Google simulée : profil non marqué incomplet");
    // Toute page de l'espace renvoie vers la fin d'inscription.
    for (const h of ["#/tableau", "#/cv", "#/emplois"]) {
      W().location.hash = h;
      await waitFor(() => W().location.hash === "#/completer-inscription" && $(".auth-form"), "redirection depuis " + h);
    }
    if ($('input[type="password"]')) throw new Error("un champ mot de passe est demandé");
    if ($("#cPrenom").value !== "Amani" || $("#cNom").value !== "Lukusa") throw new Error("nom Google non prérempli");
    // Envoi incomplet : refusé, on reste sur la page.
    click(byText("button", "Terminer mon inscription"));
    await waitFor(() => $(".auth-form .alert.err"), "refus du formulaire incomplet");
    if (sent) throw new Error("formulaire incomplet envoyé au serveur");
    await pickCombo("Université", "Kinshasa");
    await pickCombo("Niveau", "L3");
    await pickCombo("Filière", "Sciences");
    click($(".auth-form .check input"));
    click(byText("button", "Terminer mon inscription"));
    await waitFor(() => W().location.hash === "#/tableau" && $("main h1"), "arrivée sur le tableau de bord");
    const me = SU().current();
    if (me.profileIncomplete || !me.univ || !me.niveau || !me.filiere || me.pays !== "CD")
      throw new Error("profil local incomplet : " + JSON.stringify({ univ: me.univ, niveau: me.niveau, filiere: me.filiere, pays: me.pays }));
    if (!sent || !sent.accept_terms || !sent.universite || !sent.niveau || !sent.filiere || sent.ville !== "Kinshasa" || "password" in sent)
      throw new Error("données envoyées au serveur : " + JSON.stringify(sent));
    W().location.hash = "#/completer-inscription";
    await waitFor(() => W().location.hash === "#/tableau", "fin d’inscription inaccessible une fois terminée");
    return me.univ + " · " + me.niveau + " · " + me.filiere;
  } finally {
    Api.google = realGoogle; Api.send = realSend;
    await logout();
  }
});

test("Notifications : un message envoyé apparaît dans la cloche du destinataire", async () => {
  await login(2); // étudiante (Grâce)
  const subject = "E2E notification " + Date.now();
  const r = await SU().Msg.send({ to: ["coordination@stepup.example"], subject, body: "Vérification de la cloche." });
  if (!r.ok) throw new Error("envoi du message : " + r.err);
  await login(1); // Coordination
  const badge = await waitFor(() => $(".nb-count"), "badge de la cloche", 8000);
  click($(".nb-btn"));
  const item = await waitFor(() => $$(".nb-item").find((b) => b.textContent.includes(subject)), "notification dans la cloche", 8000);
  if (!item.classList.contains("unread")) throw new Error("notification non marquée comme non lue");
  click(item);
  await waitFor(() => W().location.hash === "#/messages", "ouverture de la messagerie depuis la notification");
  return "badge " + badge.textContent;
});

test("Notifications : l’activation est obligatoire après la connexion", async () => {
  W().SUPushBypass = false;
  try {
    await login(2);
    W().location.hash = "#/emplois"; await sleep(300);
    const gate = await waitFor(() => $(".ng-scrim"), "écran d’activation des notifications", 4000);
    if (!/Activez les notifications/.test(gate.textContent)) throw new Error("écran d’activation incomplet");
    return { denied: "instructions de déblocage", default: "bouton Activer", unsupported: "repli cloche", "ios-install": "repli iPhone" }[W().Notification ? W().Notification.permission : "unsupported"] || "affiché";
  } finally { W().SUPushBypass = true; }
});

test("Mon auditoire : création, demande confirmée par le chef, invitation, accès réservé, expiration annuelle", async () => {
  // Comptes du prototype (Sarah, Divine…) absents du serveur de démo : scénario joué en mode local.
  const Api = W().SUApi, realAvail = Api.available;
  Api.available = async () => false;
  const A = () => SU().Auditoire, V = () => SU().Valve;
  const as = async (email) => { SU().logout(); await sleep(100); const r = await SU().login(email, SU().DEMO_PASSWORD, false); if (!r.ok) throw new Error("connexion " + email + " : " + r.err); };
  const pdf = new (W().File)([new Uint8Array([37, 80, 68, 70, 45, 49, 46, 52, 10, 37, 37, 69, 79, 70])], "horaire.pdf", { type: "application/pdf" });
  try {
    await as("grace.mbuyi@example.com");
    await go("#/e-valve?t=auditoire");
    const nm = await waitFor(() => $("#audNm"), "formulaire de création d’auditoire");
    fill(nm, "E2E L3 Économie " + Date.now().toString(36));
    click(byText("button", "Créer l’auditoire"));
    await waitFor(() => $(".aud-card"), "carte de l’auditoire (chef)");
    const aud = A().mine(); if (!aud.is_chef) throw new Error("le créateur n’est pas chef de promotion");
    if (!(await V().publish({ category: "auditoire", title: "Horaire E2E" }, pdf)).ok) throw new Error("publication du chef refusée");
    const inv = A().invite("divine.nsimba@example.com, patrick.kabongo@example.com");
    if (inv.sent !== 1 || inv.skipped.length !== 1) throw new Error("invitations : " + JSON.stringify(inv));
    // Divine refuse l'invitation puis demande l'accès : le chef confirme via son lien.
    await as("divine.nsimba@example.com");
    if (V().list("auditoire").length) throw new Error("avis visible avant l’adhésion");
    const db = SU().db, a = db.auditoires.find((x) => x.id === aud.id);
    if (!A().answerInvite(a.invites.find((i) => i.kind === "invite" && i.to_email === "divine.nsimba@example.com").token, false).ok) throw new Error("refus d’invitation");
    const rq = A().request({ chefEmail: "grace.mbuyi@example.com" }); if (!rq.ok) throw new Error("demande : " + rq.err);
    await as("grace.mbuyi@example.com");
    const req = a.invites.find((i) => i.kind === "request" && i.status === "pending");
    await go("#/e-valve?t=auditoire&req=" + req.token);
    click(await waitFor(() => byText(".aud-link button", "Confirmer et activer"), "bouton Confirmer et activer"));
    await waitFor(() => !$(".aud-link") && a.members.length === 2, "activation de l’accès");
    await as("divine.nsimba@example.com");
    if (V().list("auditoire").length !== 1) throw new Error("avis invisible après confirmation");
    if ((await V().publish({ category: "auditoire", title: "Essai" }, pdf)).ok) throw new Error("un membre non chef a pu publier");
    await as("patrick.kabongo@example.com");
    const nId = db.valve.find((x) => x.auditoire_id === aud.id).id;
    if (V().list("auditoire").length || (await V().file(nId)).ok) throw new Error("avis accessible hors de l’auditoire");
    // Fin de l'année académique : l'auditoire et ses avis disparaissent.
    a.expires_at = new Date(Date.now() - 1000).toISOString(); SU().save();
    await A().purge();
    if (db.auditoires.some((x) => x.id === aud.id) || db.valve.some((x) => x.auditoire_id === aud.id)) throw new Error("auditoire expiré encore présent");
    return aud.academic_year + " · disparaît le " + aud.expires_at.slice(0, 10);
  } finally {
    Api.available = realAvail;
    await logout();
  }
});

/* ── exécution ── */
async function run() {
  btn.disabled = true; out.innerHTML = ""; sum.className = ""; sum.textContent = "En cours…"; document.title = "E2E en cours…";
  const snap = { local: { ...localStorage }, session: { ...sessionStorage } };
  let ok = 0;
  try {
    await reloadFrame();
    const only = new URLSearchParams(location.search).get("only"); // ?only=CV : ne lance que les scénarios dont le nom contient ce texte
    for (const t of TESTS.filter((x) => !only || x.name.toLowerCase().includes(only.toLowerCase()))) {
      const li = document.createElement("li"); li.textContent = t.name; out.appendChild(li);
      const e0 = errors.length, t0 = performance.now();
      try {
        const info = await t.fn();
        if (errors.length > e0) throw new Error("erreur console : " + errors.slice(e0).join(" | "));
        li.className = "ok"; ok++;
        li.insertAdjacentHTML("beforeend", `<small>OK · ${Math.round(performance.now() - t0)} ms${info ? " · " + String(info).replace(/</g, "&lt;") : ""}</small>`);
      } catch (e) {
        li.className = "ko"; li.insertAdjacentHTML("beforeend", `<small>${String(e.message || e).replace(/</g, "&lt;")}</small>`);
      }
    }
  } finally {
    localStorage.clear(); Object.entries(snap.local).forEach(([k, v]) => localStorage.setItem(k, v));
    sessionStorage.clear(); Object.entries(snap.session).forEach(([k, v]) => sessionStorage.setItem(k, v));
    await reloadFrame("#/");
    const n = out.children.length; sum.className = ok === n ? "ok" : "ko";
    sum.textContent = `${ok} / ${n} tests réussis · données locales restaurées`;
    document.title = `E2E ${ok === n ? "OK" : "ÉCHEC"} ${ok}/${n}`;
    window.__e2e = { ok, total: n, results: [...out.children].map((li) => `${li.className.toUpperCase()} ${li.firstChild.textContent} — ${li.querySelector("small") ? li.querySelector("small").textContent : ""}`) };
    btn.disabled = false;
  }
}
btn.onclick = run;
if (new URLSearchParams(location.search).get("run")) frame.addEventListener("load", () => run(), { once: true });
