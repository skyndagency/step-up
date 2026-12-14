import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { resolve } from "node:path";

// En-têtes de sécurité du serveur de développement (repris de l'ancien serve.ps1).
// accounts.google.com : bouton « Continuer avec Google » (Google Identity Services).
const CSP = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline' https://cdnjs.cloudflare.com https://accounts.google.com",
  "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com https://accounts.google.com",
  "font-src 'self' https://fonts.gstatic.com",
  "img-src 'self' data: blob: https://*.googleusercontent.com",
  "frame-src 'self' blob: https://accounts.google.com",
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
  },
};

export default defineConfig({
  plugins: [react(), cvRewrite],
  appType: "mpa", // adresse inconnue = 404 (pas de page de repli trompeuse)
  server: {
    port: 5173,
    strictPort: true,
    // Même origine pour l'API : pas de CORS, cookie de rafraîchissement JWT transmis naturellement.
    // STEPUP_API_PORT : autre port si 8000 est déjà pris par une autre application.
    proxy: { "/api": { target: `http://127.0.0.1:${process.env.STEPUP_API_PORT || 8000}`, changeOrigin: false } },
    headers: { "Content-Security-Policy": CSP, "X-Content-Type-Options": "nosniff", "X-Frame-Options": "SAMEORIGIN", "Referrer-Policy": "no-referrer" },
  },
  build: {
    rollupOptions: {
      input: {
        site: resolve(__dirname, "index.html"),
        app: resolve(__dirname, "app.html"),
        connexion: resolve(__dirname, "connexion.html"),
        cv: resolve(__dirname, "cv.html"),
        demo: resolve(__dirname, "presentation-mobile.html"),
        partenariat: resolve(__dirname, "partenariat/index.html"),
      },
    },
  },
});
