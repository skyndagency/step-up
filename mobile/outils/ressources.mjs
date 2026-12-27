// Ressources de l'application tirées du site : listes de référence, traductions, icônes et jetons du système de design.
// Usage : node outils/ressources.mjs   (à relancer quand le site ou le système de design change)
import { readFileSync, writeFileSync, readdirSync, mkdirSync } from "node:fs"; import { fileURLToPath } from "node:url"; import { dirname, join } from "node:path"; import vm from "node:vm";
const M = join(dirname(fileURLToPath(import.meta.url)), ".."), R = join(M, ".."), JS = join(R, "frontend/public/js"), DS = join(R, "docs/mobile/design-system");
const doc = { documentElement: { setAttribute() {}, lang: "", dir: "" }, addEventListener() {}, querySelectorAll: () => [], body: null, readyState: "loading" };
const w = { document: doc, localStorage: { getItem: () => null, setItem() {} }, navigator: { language: "fr" }, addEventListener() {}, dispatchEvent() {}, MutationObserver: class { observe() {} disconnect() {} }, CustomEvent: class {}, setTimeout, clearTimeout, console };
w.window = w; w.self = w; vm.createContext(w);
for (const f of ["ref-universites-cd.js", "ref-data.js", "ref-adresse-cd.js", "ref-quartiers-kin.js", "i18n-ar.js", "i18n-zh.js", "i18n-plus.js"]) vm.runInContext(readFileSync(join(JS, f), "utf8"), w, { filename: f });
// Le dictionnaire anglais de base est une constante locale de i18n.js : on la relit telle quelle.
const src = readFileSync(join(JS, "i18n.js"), "utf8"), a = src.indexOf("const EN = {") + 11; let n = 0, i = a, q = "";
for (; i < src.length; i++) { const c = src[i]; if (q) { if (c === "\\") i++; else if (c === q) q = ""; } else if (c === '"' || c === "'" || c === "`") q = c; else if (c === "/" && src[i + 1] === "/") i = src.indexOf("\n", i); else if (c === "{") n++; else if (c === "}" && --n === 0) break; }
const EN = vm.runInContext("(" + src.slice(a, i + 1) + ")", w), D = w.SUi18nDicts || {};
const plus = JSON.parse(readFileSync(join(M, "assets/i18n/mobile.json"), "utf8")); // textes propres à l'application : { "texte FR": [en, ar, zh] }
const out = { en: { ...D.en, ...EN }, ar: { ...D.ar }, zh: { ...D.zh } };
for (const [fr, t] of Object.entries(plus)) ["en", "ar", "zh"].forEach((l, k) => { if (t[k]) out[l][fr] = t[k]; });
// Seuls les textes utilisés dans le code sont embarqués, pour garder un paquet léger.
const code = []; (function lire(d) { for (const e of readdirSync(d, { withFileTypes: true })) e.isDirectory() ? lire(join(d, e.name)) : e.name.endsWith(".dart") && code.push(readFileSync(join(d, e.name), "utf8")); })(join(M, "lib"));
const cles = new Set([...code.join("\n").matchAll(/\btr\(\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")/g)].map((m) => (m[1] ?? m[2]).replace(/\\(.)/g, "$1")));
for (const k of Object.keys(plus)) cles.add(k); // messages du serveur et de l'API, passés à tr par une variable
const bilan = {}, manque = {};
for (const l of ["en", "ar", "zh"]) { const o = {}; manque[l] = []; for (const k of cles) out[l][k] ? (o[k] = out[l][k]) : manque[l].push(k); writeFileSync(join(M, `assets/i18n/${l}.json`), JSON.stringify(o)); bilan[l] = `${Object.keys(o).length}/${cles.size}`; }
writeFileSync(join(M, "outils/traductions-manquantes.json"), JSON.stringify([...new Set(Object.values(manque).flat())], null, 1));
const S = w.SUData;
writeFileSync(join(M, "assets/ref/listes.json"), JSON.stringify({ countries: S.countries.map((c) => [c.iso, c.name, c.alias]), cities: S.cities, levels: S.levels.map((l) => [l.id, l.label, l.hint, l.keys]), fields: S.fields, promotions: S.promotions.map((p) => [p.id, p.label]) }));
writeFileSync(join(M, "assets/ref/adresses.json"), JSON.stringify({ provinces: w.SUAdresse.provinces, quartiers: w.SUQuartiers }));
writeFileSync(join(M, "assets/ref/universites.json"), JSON.stringify(S.universities.map((u) => [u.name, u.sigle || "", u.city || "", u.address.commune || "", u.keys || "", u.country, u.id])));
// L'extraction du site stocke les niveaux par identifiant ; les icônes gardent « currentColor », coloré par Flutter.
for (const f of readdirSync(join(DS, "assets/Icons"))) if (f.endsWith(".svg")) writeFileSync(join(M, "assets/icons", f), readFileSync(join(DS, "assets/Icons", f), "utf8"));
const J = JSON.parse(readFileSync(join(DS, "tokens.json"), "utf8")), camel = (s) => s.replace(/-(\w)/g, (_, c) => c.toUpperCase());
const coul = (v) => { const m = v.match(/^rgba\((\d+), ?(\d+), ?(\d+), ?([\d.]+)\)$/), h = (x) => (+x).toString(16).padStart(2, "0"); return "0x" + (m ? h(Math.round(m[4] * 255)) + h(m[1]) + h(m[2]) + h(m[3]) : "ff" + v.slice(1)).toUpperCase().replace("0X", ""); };
const T = J.color.tokens, noms = T.map((t) => camel(t.name)), pal = (m) => T.map((t) => `    ${camel(t.name)}: Color(${coul(t.value[m])}),`).join("\n");
const st = J.type.groups.flatMap((g) => g.styles.map((s) => `  static const ${camel(s.name)} = TextStyle(fontFamily: '${g.family === "mono" ? "RobotoMono" : "InterTight"}', fontSize: ${parseFloat(s.fontSize)}, height: ${parseFloat(s.lineHeight)} / ${parseFloat(s.fontSize)}, fontWeight: FontWeight.w${s.fontWeight}${s.letterSpacing ? `, letterSpacing: ${parseFloat(s.letterSpacing)}` : ""}, leadingDistribution: TextLeadingDistribution.even);`));
mkdirSync(join(M, "lib/design"), { recursive: true });
writeFileSync(join(M, "lib/design/jetons.dart"), `// Fichier généré par outils/ressources.mjs depuis docs/mobile/design-system/tokens.json : ne pas modifier à la main.
import 'package:flutter/widgets.dart';

/// Couleurs du système de design, pour un mode (clair ou nuit).
class Couleurs {
  const Couleurs({${noms.map((x) => "required this." + x).join(", ")}});
${noms.map((x) => `  final Color ${x};`).join("\n")}

  static const clair = Couleurs(
${pal("light")}
  );
  static const nuit = Couleurs(
${pal("dark")}
  );
}

/// Styles de texte (sans couleur).
abstract final class Textes {
${st.join("\n")}
}
`);
console.log("universités", S.universities.length, "| pays", S.countries.length, "| traductions", bilan);
