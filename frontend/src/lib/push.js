/* Notifications push (Firebase Cloud Messaging) côté navigateur : autorisation, abonnement de l'appareil,
   réception application ouverte. Le service worker /sw.js affiche les notifications application fermée.
   La configuration web Firebase (publique) vient de l'API : GET /api/auth/config/ → firebase. */
const TOKEN_KEY = "stepup.fcm";
const ua = () => navigator.userAgent || "";
export const platform = () => (/Android/i.test(ua()) ? "android" : /iPhone|iPad|iPod/i.test(ua()) ? "ios" : "web");
const standalone = () => window.matchMedia("(display-mode: standalone)").matches || navigator.standalone === true;

/** Le push est-il possible sur cet appareil ? Sur iPhone, seulement une fois l'app ajoutée à l'écran d'accueil. */
export function supported() {
  return "Notification" in window && "serviceWorker" in navigator && "PushManager" in window && window.isSecureContext;
}
/** "granted" | "denied" | "default" | "unsupported" | "ios-install" */
export function permission() {
  if (!supported()) return platform() === "ios" && !standalone() ? "ios-install" : "unsupported";
  return Notification.permission;
}

let registration = null;
async function swRegistration() {
  if (!registration) registration = await navigator.serviceWorker.register("/sw.js", { scope: "/" });
  await navigator.serviceWorker.ready;
  return registration;
}

/** Abonne l'appareil (jeton FCM) au compte connecté. Sans configuration Firebase : notifications dans l'application seulement.
    Un seul abonnement à la fois : deux demandes simultanées créeraient deux abonnements push, le second annulant le premier
    (jeton « UNREGISTERED » côté serveur). Les appels concurrents partagent donc la même promesse. */
let inflight = null;
export function subscribe() {
  if (!inflight) inflight = doSubscribe().finally(() => { inflight = null; });
  return inflight;
}
async function doSubscribe() {
  if (permission() !== "granted") return { ok: false, reason: "permission" };
  const cfg = window.SUApi && (await window.SUApi.config());
  const fb = cfg && cfg.firebase;
  await swRegistration();
  if (!fb) return { ok: false, reason: "unconfigured" };
  const [{ initializeApp, getApps }, { getMessaging, getToken }] = await Promise.all([import("firebase/app"), import("firebase/messaging")]);
  const app = getApps()[0] || initializeApp({ apiKey: fb.apiKey, appId: fb.appId, messagingSenderId: fb.messagingSenderId, projectId: fb.projectId });
  const token = await getToken(getMessaging(app), { vapidKey: fb.vapidKey, serviceWorkerRegistration: registration });
  if (!token) return { ok: false, reason: "token" };
  const r = await window.SUApi.send("POST", "/notifications/devices/", { token, platform: platform() });
  if (!r.ok) return { ok: false, reason: "api", err: r.err };
  localStorage.setItem(TOKEN_KEY, token);
  return { ok: true, token };
}

/** Demande l'autorisation (doit suivre un clic) puis abonne l'appareil. */
export async function enable() {
  if (!supported()) return { ok: false, state: permission() };
  const state = Notification.permission === "default" ? await Notification.requestPermission() : Notification.permission;
  if (state !== "granted") return { ok: false, state };
  try { return { ...(await subscribe()), state }; } catch (e) { return { ok: false, state, reason: "error", err: e.message }; }
}

/** À la déconnexion : l'appareil ne reçoit plus les notifications de ce compte. */
export async function unsubscribe() {
  const token = localStorage.getItem(TOKEN_KEY);
  localStorage.removeItem(TOKEN_KEY);
  if (token && window.SUApi) { try { await window.SUApi.send("DELETE", "/notifications/devices/", { token }); } catch (_) {} }
}

/** Messages du service worker : notification reçue application ouverte, ou clic sur une notification. */
export function listen() {
  if (!("serviceWorker" in navigator) || listen.done) return;
  listen.done = true;
  navigator.serviceWorker.addEventListener("message", (e) => {
    const m = e.data || {};
    // La notification système est déjà affichée par le service worker : ici, simple mise à jour de la cloche.
    if (m.type === "su:push") window.dispatchEvent(new Event("su:notif"));
    if (m.type === "su:open" && m.link) location.hash = m.link.replace(/^#/, "");
  });
}
