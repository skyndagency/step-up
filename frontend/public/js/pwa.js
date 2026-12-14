/* STEP-Up · application installable (PWA) : enregistrement du service worker sur toutes les pages,
   proposition d'installation et annonce des nouvelles versions. Script classique, chargé tôt dans chaque page
   pour ne pas manquer l'événement « beforeinstallprompt » (émis une seule fois, souvent avant React).

   window.SUPwa :
     state()     → { canInstall, installed, ios, standalone, update, offline }
     install()   → Promise<"accepted" | "dismissed" | "unavailable">
     reload()    → recharge sur la nouvelle version
     on(fn)      → abonnement aux changements (renvoie la fonction de désabonnement)
   Événement DOM « su:pwa » à chaque changement. */
(function () {
  if (window.SUPwa) return;
  var ua = navigator.userAgent || "";
  var ios = /iPhone|iPad|iPod/i.test(ua) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  var standalone = function () {
    return window.matchMedia("(display-mode: standalone)").matches || window.matchMedia("(display-mode: minimal-ui)").matches || navigator.standalone === true;
  };
  var deferred = null, update = false, subs = [];
  var S = { canInstall: false, installed: standalone(), ios: ios, standalone: standalone(), update: false, offline: !navigator.onLine };
  function emit() {
    S.canInstall = !!deferred; S.standalone = standalone(); S.installed = S.installed || S.standalone; S.update = update; S.offline = !navigator.onLine;
    subs.slice().forEach(function (f) { try { f(S); } catch (_) {} });
    try { window.dispatchEvent(new CustomEvent("su:pwa", { detail: S })); } catch (_) {}
  }

  window.addEventListener("beforeinstallprompt", function (e) { e.preventDefault(); deferred = e; emit(); });
  window.addEventListener("appinstalled", function () { deferred = null; S.installed = true; emit(); });
  window.addEventListener("online", emit);
  window.addEventListener("offline", emit);

  window.SUPwa = {
    state: function () { return S; },
    on: function (f) { subs.push(f); return function () { subs = subs.filter(function (x) { return x !== f; }); }; },
    install: function () {
      if (!deferred) return Promise.resolve("unavailable");
      var ev = deferred; deferred = null;
      ev.prompt();
      return ev.userChoice.then(function (c) { if (c.outcome === "accepted") S.installed = true; emit(); return c.outcome; }, function () { emit(); return "dismissed"; });
    },
    reload: function () { location.reload(); },
    registration: null,
  };

  // Service worker : HTTPS (ou localhost) obligatoire.
  if (!("serviceWorker" in navigator) || !window.isSecureContext) return;
  var hadController = !!navigator.serviceWorker.controller;
  navigator.serviceWorker.addEventListener("controllerchange", function () {
    // Première installation : pas d'annonce. Ensuite : une nouvelle version a pris la main.
    if (hadController) { update = true; emit(); }
    hadController = true;
  });
  function register() {
    navigator.serviceWorker.register("/sw.js", { scope: "/" }).then(function (reg) {
      window.SUPwa.registration = reg;
      // Vérifie les nouvelles versions au retour sur l'application (au plus une fois par heure).
      var last = Date.now();
      document.addEventListener("visibilitychange", function () {
        if (document.visibilityState === "visible" && Date.now() - last > 3600e3) { last = Date.now(); reg.update().catch(function () {}); }
      });
    }).catch(function () {});
  }
  if (document.readyState === "complete") register(); else window.addEventListener("load", register);
})();
