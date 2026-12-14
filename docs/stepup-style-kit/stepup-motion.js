/* ═══════════════════════════════════════════════════════════════
   STEP-Up Style Kit · effets (sans dépendance)
   Charger après stepup.css. Tout s'active par attributs data-su-* ;
   StepUp.init() est appelé automatiquement au chargement.
   Après avoir injecté du HTML dynamique : StepUp.init(conteneur).
   ═══════════════════════════════════════════════════════════════ */
(function () {
  const RM = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const FINE = matchMedia("(hover: hover) and (pointer: fine)").matches && window.top === window.self;
  const $$ = (s, c = document) => [...c.querySelectorAll(s)];
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const lerp = (a, b, t) => a + (b - a) * t;

  /* ── Révélations (data-su-reveal, data-su-split, .su-rule, .su-stairs, data-su-stagger) ── */
  const io = "IntersectionObserver" in window ? new IntersectionObserver((es) => es.forEach((e) => {
    if (e.isIntersecting) { e.target.classList.add("is-in"); io.unobserve(e.target); }
  }), { threshold: 0.15, rootMargin: "0px 0px -6% 0px" }) : null;

  /* Titre mot par mot : <h2 data-su-split>Texte <span class="su-grad">mot</span></h2> */
  function split(el) {
    if (el.dataset.suDone) return; el.dataset.suDone = 1;
    let i = 0;
    const walk = (node, cls) => {
      [...node.childNodes].forEach((ch) => {
        if (ch.nodeType === 3) {
          const f = document.createDocumentFragment();
          ch.textContent.split(/(\s+)/).forEach((t) => {
            if (!t) return;
            if (/^\s+$/.test(t)) { f.appendChild(document.createTextNode(" ")); return; }
            const w = document.createElement("span"); w.className = "su-w";
            const s = document.createElement("span"); s.textContent = t; if (cls) s.className = cls;
            s.style.transitionDelay = (i++ * 0.07) + "s"; w.appendChild(s); f.appendChild(w);
          });
          ch.replaceWith(f);
        } else if (ch.nodeType === 1 && ch.tagName !== "BR") {
          const c = ch.classList.contains("su-grad") ? "su-grad" : cls;
          ch.classList.remove("su-grad"); walk(ch, c);
        }
      });
    };
    walk(el, "");
  }

  /* Texte qui s'éclaire au défilement : <p data-su-scrub>… <em>mots clés</em> …</p> */
  const scrubs = [];
  function scrub(el) {
    if (el.dataset.suDone) return; el.dataset.suDone = 1;
    const out = [];
    el.childNodes.forEach((n) => {
      const hl = n.nodeType === 1;
      n.textContent.split(/\s+/).filter(Boolean).forEach((t) => out.push(`<span class="su-scrub-word${hl ? " is-hl" : ""}">${t.replace(/</g, "&lt;")}</span>`));
    });
    el.innerHTML = out.join(" ");
    scrubs.push({ el, words: $$(".su-scrub-word", el) });
  }

  /* Compteur : <span data-su-count="65">0</span> */
  function counter(el) {
    const run = () => {
      const to = +el.dataset.suCount, dec = (el.dataset.suCount.split(".")[1] || "").length, t0 = performance.now(), dur = RM ? 1 : +(el.dataset.suDuration || 1600);
      const step = (t) => { const p = clamp((t - t0) / dur, 0, 1), k = p === 1 ? 1 : 1 - Math.pow(2, -10 * p); el.textContent = (to * k).toFixed(dec); if (p < 1) requestAnimationFrame(step); };
      requestAnimationFrame(step);
    };
    if (!io) return run();
    const o = new IntersectionObserver(([e]) => { if (e.isIntersecting) { o.disconnect(); run(); } }, { threshold: 0.6 }); o.observe(el);
  }

  /* Bouton magnétique : class="su-magnetic" */
  function magnetic(b) {
    if (!FINE || RM || b.dataset.suMag) return; b.dataset.suMag = 1;
    b.addEventListener("pointermove", (e) => { const r = b.getBoundingClientRect(); b.style.transform = `translate(${(e.clientX - r.left - r.width / 2) * .22}px,${(e.clientY - r.top - r.height / 2) * .35}px)`; });
    b.addEventListener("pointerleave", () => b.style.transform = "");
  }

  /* Inclinaison 3D : data-su-tilt (ou data-su-tilt="4" pour l'angle max) */
  function tilt(el) {
    if (!FINE || RM || el.dataset.suTiltOn) return; el.dataset.suTiltOn = 1;
    const max = +(el.dataset.suTilt || 7), lift = el.hasAttribute("data-su-tilt-flat") ? 0 : -6;
    el.style.transformStyle = "preserve-3d";
    el.addEventListener("pointermove", (e) => {
      const r = el.getBoundingClientRect(), px = (e.clientX - r.left) / r.width - .5, py = (e.clientY - r.top) / r.height - .5;
      el.style.transition = "transform .15s linear, border-color .3s";
      el.style.transform = `perspective(900px) rotateY(${px * max}deg) rotateX(${-py * max}deg) translateY(${lift}px)`;
    });
    el.addEventListener("pointerleave", () => { el.style.transition = ""; el.style.transform = ""; });
  }

  /* ── Curseur personnalisé (data-su-cursor sur <body>, étiquette : data-su-cursor-label="Voir") ── */
  let cursorOn = false;
  function cursor() {
    if (cursorOn || !FINE || RM || !document.body.hasAttribute("data-su-cursor")) return; cursorOn = true;
    const dot = document.createElement("div"), ring = document.createElement("div");
    dot.className = "su-cursor-dot"; ring.className = "su-cursor-ring"; dot.setAttribute("aria-hidden", "true"); ring.setAttribute("aria-hidden", "true");
    document.body.append(dot, ring); document.body.classList.add("su-has-cursor");
    let cx = -100, cy = -100, rx = -100, ry = -100;
    addEventListener("pointermove", (e) => { cx = e.clientX; cy = e.clientY; });
    document.addEventListener("pointerleave", () => document.body.classList.remove("su-has-cursor"));
    document.addEventListener("pointerenter", () => document.body.classList.add("su-has-cursor"));
    document.addEventListener("pointerover", (e) => {
      const l = e.target.closest("[data-su-cursor-label]"), i = e.target.closest("a,button,input,select,textarea,[role=button],label");
      ring.classList.toggle("is-label", !!l); ring.classList.toggle("is-hover", !l && !!i);
      ring.textContent = l ? l.dataset.suCursorLabel : "";
    });
    (function loop() { rx = lerp(rx, cx, .18); ry = lerp(ry, cy, .18); dot.style.transform = `translate3d(${cx}px,${cy}px,0)`; ring.style.transform = `translate3d(${rx}px,${ry}px,0)`; requestAnimationFrame(loop); })();
  }

  /* ── Dégradé maillé vivant : <canvas class="su-mesh" data-su-mesh></canvas> dans un parent position:relative ── */
  const PALETTES = {
    light: { bg: "#e8e9ff", blobs: ["83,58,253", "115,137,255", "185,185,249", "24,38,89", "127,113,230", "232,233,255"] },
    indigo: { bg: "#533afd", blobs: ["83,58,253", "115,137,255", "24,38,89", "127,113,230", "185,185,249"] },
  };
  function mesh(cv) {
    if (cv.dataset.suDone) return; cv.dataset.suDone = 1;
    const ctx = cv.getContext("2d"), pal = PALETTES[cv.dataset.suMesh] || PALETTES.light;
    const B = pal.blobs.map((c, i) => ({ c, x: [.78, .55, .95, .7, .4, .3][i % 6], y: [.25, .1, .6, .55, .35, .05][i % 6], r: [.55, .5, .5, .35, .45, .5][i % 6], sx: .1 + (i % 3) * .05, sy: .09 + (i % 4) * .04, p: i }));
    let mx = .7, my = .3, tx = .7, ty = .3, visible = true;
    const host = cv.parentElement;
    host.addEventListener("pointermove", (e) => { const r = cv.getBoundingClientRect(); tx = (e.clientX - r.left) / r.width; ty = (e.clientY - r.top) / r.height; });
    const size = () => { cv.width = Math.ceil(cv.offsetWidth / 8) || 1; cv.height = Math.ceil(cv.offsetHeight / 8) || 1; };
    size(); addEventListener("resize", size);
    if (io) new IntersectionObserver(([e]) => visible = e.isIntersecting).observe(cv);
    function draw(t) {
      if (visible) {
        const W = cv.width, H = cv.height, s = Math.max(W, H);
        mx = lerp(mx, tx, .04); my = lerp(my, ty, .04);
        ctx.fillStyle = pal.bg; ctx.fillRect(0, 0, W, H);
        B.forEach((b, i) => {
          const k = t * .00025;
          let x = (b.x + Math.sin(k * (1 + b.sx * 4) + b.p) * b.sx) * W, y = (b.y + Math.cos(k * (1 + b.sy * 4) + b.p) * b.sy) * H;
          if (i === 0) { x = lerp(x, mx * W, .45); y = lerp(y, my * H, .45); }
          const g = ctx.createRadialGradient(x, y, 0, x, y, b.r * s);
          g.addColorStop(0, `rgba(${b.c},.95)`); g.addColorStop(1, `rgba(${b.c},0)`);
          ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
        });
      }
      if (!RM) requestAnimationFrame(draw);
    }
    draw(0);
  }

  /* ── Boucle de défilement : progression, nav, texte scrub, ligne de parcours, parallaxe ── */
  let loopOn = false, lastY = 0;
  function scrollLoop() {
    if (loopOn) return; loopOn = true;
    const frame = () => {
      const y = scrollY, H = innerHeight, docH = document.documentElement.scrollHeight - H;
      $$(".su-progress").forEach((b) => b.style.setProperty("--p", docH > 0 ? y / docH : 0));
      $$(".su-nav[data-su-autohide], .su-nav[data-su-glass]").forEach((n) => {
        n.classList.toggle("is-scrolled", y > 10);
        if (n.hasAttribute("data-su-autohide")) { if (y > 500 && y > lastY + 2) n.classList.add("is-hidden"); else if (y < lastY - 2) n.classList.remove("is-hidden"); }
      });
      lastY = y;
      scrubs.forEach(({ el, words }) => {
        const r = el.getBoundingClientRect(), p = clamp((H * .85 - r.top) / (r.height + H * .3), 0, 1), lit = Math.floor(p * words.length * 1.05);
        words.forEach((w, i) => w.classList.toggle("is-lit", RM || i < lit));
      });
      $$("[data-su-timeline]").forEach((tl) => {
        const r = tl.getBoundingClientRect(), line = tl.querySelector(".su-timeline-line");
        if (line) line.style.setProperty("--p", clamp((H * .6 - r.top) / r.height, 0, 1));
        $$(".su-step", tl).forEach((s) => s.classList.toggle("is-on", s.getBoundingClientRect().top < H * .6));
      });
      if (!RM) $$("[data-su-parallax]").forEach((el) => { el.style.transform = `translate3d(0,${y * (+el.dataset.suParallax || .18)}px,0)`; });
      requestAnimationFrame(frame);
    };
    requestAnimationFrame(frame);
  }

  /* projecteur : suit la souris sur .su-spot */
  document.addEventListener("pointermove", (e) => {
    const s = e.target.closest && e.target.closest(".su-spot"); if (!s) return;
    const r = s.getBoundingClientRect(); s.style.setProperty("--mx", e.clientX - r.left + "px"); s.style.setProperty("--my", e.clientY - r.top + "px");
  });

  /* ── API publique ── */
  function init(root = document) {
    $$("[data-su-split]", root).forEach((el) => { split(el); io ? io.observe(el) : el.classList.add("is-in"); });
    $$("[data-su-scrub]", root).forEach(scrub);
    $$("[data-su-stagger]", root).forEach((g) => [...g.children].forEach((c, i) => { if (!c.style.transitionDelay) c.style.transitionDelay = (i * (+g.dataset.suStagger || 100)) + "ms"; }));
    $$("[data-su-reveal], .su-rule:not(.is-static), .su-label:not(.is-static), .su-stairs, [data-su-in]", root).forEach((el) => io ? io.observe(el) : el.classList.add("is-in"));
    $$("[data-su-count]", root).forEach(counter);
    $$(".su-magnetic", root).forEach(magnetic);
    $$("[data-su-tilt]", root).forEach(tilt);
    $$("canvas[data-su-mesh]", root).forEach(mesh);
    $$("[data-su-enter]", root).forEach((g) => [...g.children].forEach((c, i) => { c.classList.add("su-enter"); c.style.animationDelay = i * 60 + "ms"; }));
    cursor(); scrollLoop();
  }

  /* Toast : StepUp.toast("Message envoyé") · StepUp.toast("Erreur", "err") */
  function toast(msg, type = "") {
    let box = document.querySelector(".su-toasts");
    if (!box) { box = document.createElement("div"); box.className = "su-toasts"; box.setAttribute("aria-live", "polite"); document.body.appendChild(box); }
    const t = document.createElement("div"); t.className = "su-toast" + (type ? " su-toast--" + type : ""); t.innerHTML = "<i></i><span></span>"; t.lastChild.textContent = msg;
    box.appendChild(t); setTimeout(() => { t.classList.add("is-out"); setTimeout(() => t.remove(), 400); }, 3200);
  }

  /* Modale : const m = StepUp.modal("<h3>Titre</h3><p>…</p>", { actions:[{label:"Annuler"},{label:"OK",cls:"su-btn--primary",onClick(){}}] }) */
  function layer(el) {
    const o = document.createElement("div"); o.className = "su-overlay"; document.body.append(o, el);
    const close = () => { el.classList.remove("is-open"); o.classList.remove("is-open"); setTimeout(() => { el.remove(); o.remove(); }, 450); document.removeEventListener("keydown", esc); };
    const esc = (e) => { if (e.key === "Escape") close(); };
    o.addEventListener("click", close); document.addEventListener("keydown", esc);
    requestAnimationFrame(() => { o.classList.add("is-open"); el.classList.add("is-open"); });
    el.querySelectorAll("[data-su-close]").forEach((b) => b.addEventListener("click", close));
    return close;
  }
  function modal(html, { actions = [] } = {}) {
    const m = document.createElement("div"); m.className = "su-modal"; m.setAttribute("role", "dialog"); m.setAttribute("aria-modal", "true");
    m.innerHTML = html + (actions.length ? `<div class="su-modal-actions"></div>` : "");
    const close = layer(m), bar = m.querySelector(".su-modal-actions");
    actions.forEach((a) => { const b = document.createElement("button"); b.className = "su-btn " + (a.cls || "su-btn--quiet"); b.textContent = a.label; b.onclick = () => { const keep = a.onClick && a.onClick(); if (keep !== false) close(); }; bar.appendChild(b); });
    return { el: m, close };
  }
  /* Confirmation : if (await StepUp.confirm("Supprimer ?", "Cette action est irréversible.", "Supprimer", true)) … */
  function confirm(title, text, ok = "Confirmer", danger = false) {
    return new Promise((res) => {
      let done = false;
      const m = modal(`<h3></h3><p></p>`, { actions: [{ label: "Annuler", onClick: () => { done = true; res(false); } }, { label: ok, cls: danger ? "su-btn--danger" : "su-btn--primary", onClick: () => { done = true; res(true); } }] });
      m.el.querySelector("h3").textContent = title; m.el.querySelector("p").textContent = text;
      new MutationObserver((_, obs) => { if (!document.body.contains(m.el)) { obs.disconnect(); if (!done) res(false); } }).observe(document.body, { childList: true });
    });
  }
  /* Tiroir : StepUp.drawer("Titre", "<div class='su-field'>…</div>", "<button class='su-btn su-btn--primary'>Enregistrer</button>") */
  function drawer(title, body, foot = "") {
    const d = document.createElement("aside"); d.className = "su-drawer"; d.setAttribute("role", "dialog"); d.setAttribute("aria-modal", "true");
    d.innerHTML = `<header><h3 class="su-h3" style="font-size:20px"></h3><button class="su-icon-btn" data-su-close aria-label="Fermer"><svg class="su-ico" viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg></button></header><div class="su-drawer-body">${body}</div>${foot ? `<footer>${foot}</footer>` : ""}`;
    d.querySelector("h3").textContent = title;
    return { el: d, close: layer(d) };
  }
  /* Bouton en chargement : StepUp.busy(btn, true, "Envoi…") puis StepUp.busy(btn, false) */
  function busy(btn, on, label = "") {
    if (on) { btn.dataset.suHtml = btn.innerHTML; btn.disabled = true; btn.innerHTML = `<span class="su-spin"></span>${label}`; }
    else { btn.disabled = false; if (btn.dataset.suHtml) btn.innerHTML = btn.dataset.suHtml; }
  }
  /* Score de mot de passe 0–4 (pour .su-meter[data-score]) */
  function passwordScore(pw) { let s = 0; if (pw.length >= 8) s++; if (pw.length >= 12) s++; if (/[A-Z]/.test(pw) && /[a-z]/.test(pw)) s++; if (/\d/.test(pw)) s++; if (/[^\w]/.test(pw)) s++; return Math.min(4, s); }

  window.StepUp = { init, toast, modal, confirm, drawer, busy, passwordScore, split, reducedMotion: RM };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", () => init()); else init();
})();
