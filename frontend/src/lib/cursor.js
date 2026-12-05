/* Halo indigo qui suit le curseur sur les cartes (DESIGN.md : profondeur par la teinte, jamais par l'ombre).
   Un seul écouteur pour toute l'application : la position du pointeur dans la carte survolée est passée
   au CSS (--mx, --my) au plus une fois par image. Désactivé si l'utilisateur limite les animations. */
const SEL = ".card, .kpi, .ind-card";
export function installCursorGlow() {
  if (installCursorGlow.done || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  installCursorGlow.done = true;
  let pending = null;
  document.addEventListener("pointermove", (e) => {
    if (e.pointerType === "touch") return;
    const card = e.target.closest && e.target.closest(SEL);
    if (!card) return;
    pending = { card, x: e.clientX, y: e.clientY };
    if (installCursorGlow.raf) return;
    installCursorGlow.raf = requestAnimationFrame(() => {
      installCursorGlow.raf = 0;
      const { card: c, x, y } = pending, r = c.getBoundingClientRect();
      c.style.setProperty("--mx", `${x - r.left}px`);
      c.style.setProperty("--my", `${y - r.top}px`);
    });
  }, { passive: true });
}
