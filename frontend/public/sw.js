/* STEP-Up · service worker des notifications push (Firebase Cloud Messaging).
   Le serveur envoie des messages « data » (title, body, link, kind) : ce fichier les affiche lui-même,
   application ouverte ou fermée, sur ordinateur comme sur mobile (PWA). Un clic ouvre la bonne page.
   Aucun script externe n'est chargé ici (pas de SDK Firebase dans le service worker). */
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

function payload(event) {
  let p = {};
  try { p = event.data ? event.data.json() : {}; } catch (_) { p = { data: { body: event.data && event.data.text() } }; }
  const d = p.data || {}, n = p.notification || {};
  return { title: d.title || n.title || "STEP-Up", body: d.body || n.body || "", link: d.link || "#/", kind: d.kind || "systeme" };
}

self.addEventListener("push", (event) => {
  const n = payload(event);
  event.waitUntil((async () => {
    // Chrome exige qu'un push affiche toujours une notification (sinon message générique, puis abonnement révoqué).
    // Application ouverte : on lui signale aussi l'arrivée pour mettre la cloche à jour.
    const wins = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    wins.forEach((c) => c.postMessage({ type: "su:push", notification: n }));
    await self.registration.showNotification(n.title, {
      body: n.body, icon: "/icons/icon-192.png", badge: "/icons/badge-72.png", tag: "su-" + n.kind + "-" + Date.now(),
      data: { link: n.link }, lang: "fr",
    });
  })());
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const target = "/app.html" + ((event.notification.data && event.notification.data.link) || "#/");
  event.waitUntil((async () => {
    const wins = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const app = wins.find((c) => new URL(c.url).pathname.endsWith("/app.html"));
    if (app) { await app.focus(); app.postMessage({ type: "su:open", link: event.notification.data.link }); return; }
    await self.clients.openWindow(target);
  })());
});
