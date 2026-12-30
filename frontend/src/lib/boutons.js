const QUI = ".btn,.ind-seg button,.ev-seg button,.stseg button,.chips-f button,.pay-chip,.puce";
export const surTelephone = () => matchMedia("(max-width:600px)").matches;

/** Téléphone : onde au point touché, forme resserrée même sur un appui bref, petite vibration (Android). */
export function installButtonTouch() {
  const calme = matchMedia("(prefers-reduced-motion:reduce)");
  document.addEventListener("pointerdown", (e) => {
    const b = surTelephone() && e.isPrimary && e.button === 0 && e.target.closest?.(QUI);
    if (!b || b.disabled) return;
    b.classList.add("appui");
    let o = null;
    if (!calme.matches) {
      const r = b.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top, d = Math.hypot(Math.max(x, r.width - x), Math.max(y, r.height - y));
      o = document.createElement("span"); o.className = "onde"; o.setAttribute("aria-hidden", "true");
      Object.assign(o.style, { width: `${2 * d}px`, height: `${2 * d}px`, left: `${x - d}px`, top: `${y - d}px` });
      b.append(o);
    }
    const fin = () => {
      ["pointerup", "pointercancel"].forEach((n) => removeEventListener(n, fin));
      setTimeout(() => { b.classList.remove("appui"); o?.classList.add("fin"); setTimeout(() => o?.remove(), 320); }, 130);
    };
    ["pointerup", "pointercancel"].forEach((n) => addEventListener(n, fin));
  }, { passive: true });
  document.addEventListener("click", (e) => {
    if (surTelephone() && e.isTrusted && e.target.closest?.(".btn-primary,.btn-danger")) navigator.vibrate?.(10);
  }, { passive: true });
}
