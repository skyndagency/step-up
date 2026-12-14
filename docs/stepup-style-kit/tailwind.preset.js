/* STEP-Up Style Kit · preset Tailwind CSS (v3)
   tailwind.config.js :  module.exports = { presets: [require('./tailwind.preset.js')], content: [...] }
   Exemple : <button class="bg-indigo hover:bg-indigo-hover text-white font-normal text-sm rounded px-6 py-4 transition duration-300 ease-step">… */
module.exports = {
  theme: {
    extend: {
      colors: {
        indigo: { DEFAULT: "#533afd", hover: "#7389ff" },
        ink: "#061b31", steel: "#50617a", slate: "#64748d", smoke: "#839bc8",
        mist: "#f8fafd", frost: "#e5edf5", lavender: "#b9b9f9", lilac: "#d6d9fc", wash: "#e8e9ff",
        deep: "#182659", amethyst: "#7f71e6",
        ok: { DEFAULT: "#0f7b4f", bg: "#e3f4ec" }, warn: { DEFAULT: "#8a5a00", bg: "#fff4d6" }, err: { DEFAULT: "#c0273b", bg: "#fde8eb" },
      },
      fontFamily: { sans: ['"Inter Tight"', "sohne-var", "ui-sans-serif", "system-ui", "-apple-system", '"Segoe UI"', "Roboto", "sans-serif"] },
      fontWeight: { light: "300", normal: "400", medium: "500" },
      fontSize: {
        display: ["clamp(52px,8vw,112px)", { lineHeight: ".96", letterSpacing: "-.04em" }],
        h1: ["clamp(30px,3.2vw,44px)", { lineHeight: "1.05", letterSpacing: "-.03em" }],
        h2: ["clamp(34px,4.4vw,56px)", { lineHeight: "1.03", letterSpacing: "-.025em" }],
        h3: ["clamp(22px,2vw,28px)", { lineHeight: "1.12", letterSpacing: "-.02em" }],
        lead: ["clamp(18px,1.7vw,22px)", { lineHeight: "1.4", letterSpacing: "-.01em" }],
        label: ["12px", { letterSpacing: ".08em" }],
      },
      borderRadius: { DEFAULT: "4px", modal: "6px", pill: "9999px" },
      boxShadow: { none: "none" },
      transitionTimingFunction: { step: "cubic-bezier(.2,.75,.1,1)" },
      maxWidth: { page: "1320px" },
      backdropBlur: { glass: "18px" },
      keyframes: {
        "su-enter": { from: { opacity: "0", transform: "translateY(16px)" }, to: { opacity: "1", transform: "none" } },
        "su-pop": { from: { opacity: "0", transform: "translateY(-6px)" } },
        "su-shake": { "25%": { transform: "translateX(-4px)" }, "75%": { transform: "translateX(4px)" } },
        "su-gradmove": { to: { backgroundPosition: "300% 0" } },
      },
      animation: {
        enter: "su-enter .7s cubic-bezier(.2,.75,.1,1) forwards",
        pop: "su-pop .4s cubic-bezier(.2,.75,.1,1)",
        shake: "su-shake .4s",
        grad: "su-gradmove 8s linear infinite",
      },
    },
  },
  plugins: [
    function ({ addBase }) {
      addBase({ body: { fontWeight: "300", color: "#061b31", fontFeatureSettings: '"ss01" on, "tnum" on', WebkitFontSmoothing: "antialiased" } });
    },
  ],
};
