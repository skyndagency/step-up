import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { join, resolve } from "node:path";
import { readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";

// En-têtes de sécurité du serveur de développement (repris de l'ancien serve.ps1).
// accounts.google.com : bouton « Continuer avec Google » (Google Identity Services).
const CSP = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline' https://cdnjs.cloudflare.com https://accounts.google.com",
  "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com https://accounts.google.com",
  "font-src 'self' https://fonts.gstatic.com",
  "img-src 'self' data: blob: https://*.googleusercontent.com https://i.ytimg.com",
  // Discours des candidats (module Élections) : lecteur YouTube sans cookie publicitaire.
  "frame-src 'self' blob: https://accounts.google.com https://www.youtube-nocookie.com",
  // Firebase Cloud Messaging (notifications push) : enregistrement de l'appareil et jeton.
  "connect-src 'self' ws: data: blob: https://accounts.google.com https://fcmregistrations.googleapis.com https://firebaseinstallations.googleapis.com https://fcm.googleapis.com",
  "worker-src 'self'", "manifest-src 'self'",
  "object-src 'none'", "base-uri 'self'", "frame-ancestors 'self'",
].join("; ");

// /cv/<slug> sert la page publique du CV (le slug est lu côté navigateur)
const cvRewrite = {
  name: "cv-public-route",
  configureServer(server) {
    server.middlewares.use((req, _res, next) => { if (/^\/cv\/[a-z0-9-]+\/?(\?.*)?$/.test(req.url)) req.url = "/cv.html"; next(); });
    // /c/<CODE> : lien court d'une campagne d'inscription (QR code) → parcours de l'application
    // /p/<CODE> : lien court d'une activité payante → écran de paiement
    server.middlewares.use((req, res, next) => { const m = /^\/p\/(PAY-[A-Za-z0-9]{5})\/?(\?.*)?$/i.exec(req.url); if (!m) return next(); res.statusCode = 302; res.setHeader("Location", `/app.html#/payer/${m[1].toUpperCase()}`); res.end(); });
    server.middlewares.use((req, res, next) => { const m = /^\/c\/([A-Za-z0-9]{4,12})\/?(\?.*)?$/.exec(req.url); if (!m) return next(); res.statusCode = 302; res.setHeader("Location", `/app.html#/campagne/${m[1].toUpperCase()}`); res.end(); });
  },
};

// Application installable (PWA) : à la construction, public/sw.js reçoit un numéro de version (nouveau cache,
// anciens supprimés) et la liste des fichiers à mettre en cache dès l'installation (fonctionnement hors ligne).
// Exclus : grosses pièces jointes (PDF), cartes de sources, et sw.js lui-même.
const pwaServiceWorker = {
  name: "pwa-sw",
  apply: "build",
  writeBundle: { sequential: true, order: "post", handler(opts) {
    const out = opts.dir;
    const list = [];
    const walk = (dir, base = "") => {
      for (const e of readdirSync(dir, { withFileTypes: true })) {
        const rel = base + "/" + e.name;
        if (e.isDirectory()) walk(join(dir, e.name), rel);
        else if (!/\.(pdf|map)$/i.test(e.name) && rel !== "/sw.js" && !rel.startsWith("/e2e/")) list.push(rel);
      }
    };
    walk(out);
    const urls = list.map((u) => u.replace(/\/index\.html$/, "/")).sort(); // pages servies à l'adresse du dossier
    const build = createHash("sha256").update(urls.join("\n") + list.map((u) => statSync(join(out, u)).size).join(",")).digest("hex").slice(0, 10);
    const swPath = join(out, "sw.js");
    let sw = readFileSync(swPath, "utf8");
    if (!sw.includes('const BUILD = "dev";') || !sw.includes("const PRECACHE = [];")) throw new Error("sw.js : repères BUILD / PRECACHE introuvables");
    sw = sw.replace('const BUILD = "dev";', `const BUILD = "${build}";`).replace("const PRECACHE = [];", `const PRECACHE = ${JSON.stringify(urls)};`);
    writeFileSync(swPath, sw);
    this.info?.(`sw.js : version ${build}, ${urls.length} fichiers en cache hors ligne`);
  } },
};

export default defineConfig({
  plugins: [react(), cvRewrite, pwaServiceWorker],
  appType: "mpa", // adresse inconnue = 404 (pas de page de repli trompeuse)
  server: {
    port: 5173,
    strictPort: true,
    // Même origine pour l'API : pas de CORS, cookie de rafraîchissement JWT transmis naturellement.
    // STEPUP_API_PORT : autre port si 8000 est déjà pris par une autre application.
    proxy: { "/api": { target: `http://127.0.0.1:${process.env.STEPUP_API_PORT || 8000}`, changeOrigin: false },
      // Lien de partage court → page d'aperçu publique servie par l'API (comme nginx en production)
      "^/s/(n|a)/": { target: `http://127.0.0.1:${process.env.STEPUP_API_PORT || 8000}`, changeOrigin: false, rewrite: (p) => p.replace(/^\/s\/(n|a)\/([A-Za-z0-9-]+)\/?.*$/, "/api/partage/$1/$2/") } },
    headers: { "Content-Security-Policy": CSP, "X-Content-Type-Options": "nosniff", "X-Frame-Options": "SAMEORIGIN", "Referrer-Policy": "no-referrer" },
  },
  build: {
    rollupOptions: {
      input: {
        site: resolve(__dirname, "index.html"),
        app: resolve(__dirname, "app.html"),
        connexion: resolve(__dirname, "connexion.html"),
        cv: resolve(__dirname, "cv.html"),
        confidentialite: resolve(__dirname, "confidentialite.html"),
        conditions: resolve(__dirname, "conditions.html"),
        suppression: resolve(__dirname, "suppression-compte.html"),
        demo: resolve(__dirname, "presentation-mobile.html"),
        partenariat: resolve(__dirname, "partenariat/index.html"),
      },
    },
  },
});
