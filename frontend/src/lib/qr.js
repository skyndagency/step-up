/* Lecture d'un QR code dans une vidéo : BarcodeDetector du navigateur, sinon jsQR (chargé au besoin). */
const JSQR = "https://cdnjs.cloudflare.com/ajax/libs/jsqr/1.4.0/jsQR.min.js";
export const loadJsQR = () => window.jsQR ? Promise.resolve(window.jsQR) : new Promise((res, rej) => { const s = document.createElement("script"); s.src = JSQR; s.onload = () => res(window.jsQR); s.onerror = rej; document.head.appendChild(s); });

/** Renvoie une fonction qui lit l'image courante : texte du code, ou rien. */
export async function lecteurQR(v) {
  if ("BarcodeDetector" in window) { const d = new window.BarcodeDetector({ formats: ["qr_code"] }); return async () => { const r = await d.detect(v); return r[0] && r[0].rawValue; }; }
  const jsQR = await loadJsQR(), c = document.createElement("canvas"), g = c.getContext("2d", { willReadFrequently: true });
  return async () => { if (!v.videoWidth) return null; c.width = 480; c.height = Math.round(480 * v.videoHeight / v.videoWidth); g.drawImage(v, 0, 0, c.width, c.height); const q = jsQR(g.getImageData(0, 0, c.width, c.height).data, c.width, c.height); return q && q.data; };
}
