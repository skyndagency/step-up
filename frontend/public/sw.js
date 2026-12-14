/* STEP-Up · service worker unique : application installable (PWA), mode hors ligne et notifications push
   (Firebase Cloud Messaging). Un seul fichier : deux service workers sur la même portée se remplaceraient.

   Mise en cache (aucune donnée personnelle n'est jamais conservée) :
   - pages (site, application, connexion…) : réseau d'abord, copie de secours hors ligne, sinon /offline.html ;
   - fichiers de build à empreinte (/assets/…) : cache d'abord (leur nom change à chaque version) ;
   - autres fichiers statiques (/css, /js, /icons…) : réseau d'abord, copie de secours hors ligne ;
   - jamais : /api/ (données, jetons, fichiers d'auditoire protégés), /media/, /admin/, autres domaines,
     requêtes autres que GET, et le serveur de développement Vite (/@vite, /src/, /node_modules/).

   BUILD et PRECACHE sont remplacés à la construction (vite.config.js → plugin « pwa-sw ») :
   nouvelle version = nouveau cache, les anciens sont supprimés à l'activation. */
const BUILD = "dev";
const PRECACHE = [];
const CACHE = "stepup-" + BUILD;
const SHELL = ["/offline.html", "/manifest.webmanifest", "/icons/icon-192.png", "/icons/icon-512.png"];

self.addEventListener("install", (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    // Un fichier manquant ne doit pas empêcher l'installation : ajout un par un.
    await Promise.all([...new Set([...SHELL, ...PRECACHE])].map((u) => cache.add(new Request(u, { cache: "reload" })).catch(() => {})));
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter((k) => k.startsWith("stepup-") && k !== CACHE).map((k) => caches.delete(k)));
    if (self.registration.navigationPreload) { try { await self.registration.navigationPreload.enable(); } catch (_) {} }
    await self.clients.claim();
  })());
});

const NEVER = /^\/(api|media|admin|@vite|@react-refresh|@id|@fs|src|node_modules|e2e)(\/|$)/;

function cacheable(res) { return res && res.ok && res.type === "basic" && !res.redirected; }

async function put(req, res) {
  try { const c = await caches.open(CACHE); await c.put(req, res); } catch (_) {}
}

async function networkFirst(event, fallback) {
  const req = event.request;
  // Pages : une seule copie par adresse, sans paramètres (?e2e=…, ?utm=…), pour ne pas remplir le cache.
  const key = req.mode === "navigate" ? new URL(req.url).origin + new URL(req.url).pathname : req;
  try {
    const res = (await event.preloadResponse) || (await fetch(req));
    if (cacheable(res)) event.waitUntil(put(key, res.clone()));
    return res;
  } catch (err) {
    const hit = (await caches.match(key, { ignoreSearch: req.mode === "navigate" })) || (fallback && (await caches.match(fallback)));
    if (hit) return hit;
    throw err;
  }
}

async function cacheFirst(event) {
  const hit = await caches.match(event.request);
  if (hit) return hit;
  const res = await fetch(event.request);
  if (cacheable(res)) event.waitUntil(put(event.request, res.clone()));
  return res;
}

self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET" || req.headers.has("range")) return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin || NEVER.test(url.pathname) || url.pathname === "/sw.js") return;
  if (url.searchParams.has("import") || url.searchParams.has("t") || url.searchParams.has("v")) return; // modules du serveur de dev
  if (req.mode === "navigate") { event.respondWith(networkFirst(event, "/offline.html")); return; }
  if (url.pathname.startsWith("/assets/")) { event.respondWith(cacheFirst(event)); return; }
  event.respondWith(networkFirst(event, null));
});

/* La page demande l'état du cache (diagnostic, tests). */
self.addEventListener("message", (event) => {
  if (event.data && event.data.type === "su:version" && event.source) event.source.postMessage({ type: "su:version", build: BUILD, cache: CACHE });
});

/* ── Notifications push ──
   Le serveur envoie des messages « data » (title, body, link, kind) : ce fichier les affiche lui-même,
   application ouverte ou fermée, sur ordinateur comme sur mobile. Un clic ouvre la bonne page.
   Aucun script externe n'est chargé ici (pas de SDK Firebase dans le service worker). */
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
