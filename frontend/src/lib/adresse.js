/* Cascade adresse · RDC (public/js/ref-adresse-cd.js, généré depuis scripts/cascade-adresse/source.txt).
   Urbain : province → ville → commune → quartier · Rural : province → territoire → secteur / chefferie / cité → localité.
   Valeurs enregistrées en clair (lisibles partout) : « Kinshasa », « Territoire d'Aketi », « Gombe », « Secteur de Yoko »… */
const D = () => (window.SUAdresse && window.SUAdresse.provinces) || [];
const fold = (s) => String(s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[’']/g, "'").trim();
const de = (nom) => (/^[aeiouyéèêâîôûh]/i.test(nom) ? "d'" : "de ") + nom; // « Territoire d'Aketi », « Secteur de Yoko »

export const hasCascade = (country) => country === "CD" && D().length > 0;
export const territoireLabel = (nom) => "Territoire " + de(nom);
const SUBTYPE = { c: "Chefferie", s: "Secteur" };

/** Provinces : [{ value: code, label: nom, hint: « Chef-lieu : … » }] */
export const provinces = () => D().map(([code, nom, chef]) => ({ value: code, label: nom, hint: `Chef-lieu : ${chef}`, keys: code }));
export const province = (code) => { const p = D().find((x) => x[0] === code); return p ? { code: p[0], nom: p[1], chef_lieu: p[2] } : null; };
export const provinceByName = (nom) => { const p = D().find((x) => fold(x[1]) === fold(nom)); return p ? p[0] : null; };

/** Villes et territoires d'une province (valeur : nom de la ville, ou « Territoire de … »). */
export function localites(code) {
  const p = D().find((x) => x[0] === code); if (!p) return [];
  const villes = p[3].map(([nom, comm]) => ({ value: nom, label: nom, hint: `Ville${nom === p[2] ? " · chef-lieu" : ""} · ${comm.length} commune${comm.length > 1 ? "s" : ""}`, kind: "ville" }));
  const terr = p[4].map(([nom, variante, sc, cites]) => ({ value: territoireLabel(nom), label: territoireLabel(nom), keys: [nom, variante].join(" "),
    hint: `Territoire · ${sc.length} secteur${sc.length > 1 ? "s" : ""} et chefferie${sc.length > 1 ? "s" : ""}${cites.length ? ` · ${cites.length} cité${cites.length > 1 ? "s" : ""}` : ""}`, kind: "territoire" }));
  return [...villes, ...terr];
}

/** Province d'une ville ou d'un territoire déjà saisi (préremplissage). */
export function provinceOf(localite) {
  const k = fold(localite); if (!k) return null;
  for (const p of D()) {
    if (p[3].some(([nom]) => fold(nom) === k) || p[4].some(([nom]) => fold(territoireLabel(nom)) === k || fold(nom) === k)) return p[0];
  }
  return null;
}

/** Communes (ville) ou secteurs, chefferies et cités (territoire) d'une localité. */
export function subdivisions(code, localite) {
  const p = D().find((x) => x[0] === code); if (!p) return { kind: null, items: [] };
  const k = fold(localite);
  const v = p[3].find(([nom]) => fold(nom) === k);
  if (v) return { kind: "ville", items: v[1].map((c) => ({ value: c, label: c, hint: "Commune" })) };
  const t = p[4].find(([nom]) => fold(territoireLabel(nom)) === k || fold(nom) === k);
  if (!t) return { kind: null, items: [] };
  const sc = t[2].map(([nom, ty, check, variante]) => { const label = `${SUBTYPE[ty]} ${de(nom)}`; return { value: label, label, keys: variante, hint: SUBTYPE[ty], badge: check ? "à vérifier" : "" }; });
  const cites = t[3].map((c) => { const label = `Cité ${de(c)}`; return { value: label, label, hint: "Cité ou commune rurale" }; });
  return { kind: "territoire", items: [...sc, ...cites] };
}

/** Quartiers d'une commune (public/js/ref-quartiers-kin.js, aujourd'hui la ville de Kinshasa) : [{ value, label, hint: « Section … » }]. */
export function quartiers(localite, commune) {
  const Q = (window.SUQuartiers || {})[Object.keys(window.SUQuartiers || {}).find((v) => fold(v) === fold(localite)) || ""];
  if (!Q || !commune) return [];
  const k = fold(commune).replace(/[^a-z0-9]/g, "");
  const c = Object.keys(Q).find((x) => fold(x).replace(/[^a-z0-9]/g, "") === k);
  return c ? Q[c].map(([nom, section]) => ({ value: nom, label: nom, hint: section ? `Section ${section}` : "", keys: section })) : [];
}

/** Ligne d'adresse lisible : « 12, avenue du Commerce, quartier Golf, commune de Gombe, Kinshasa (Kinshasa) ». */
export function formatAdresse({ numero, avenue, quartier, subdivision, kind, localite, provinceNom }) {
  const rue = [String(numero || "").trim(), String(avenue || "").trim()].filter(Boolean).join(", ");
  const q = String(quartier || "").trim();
  const sub = String(subdivision || "").trim();
  const parts = [rue, q && (kind === "territoire" ? `localité ${q}` : /^quartier\b/i.test(q) ? q : `quartier ${q}`), sub && (kind === "ville" ? `commune ${de(sub)}` : sub),
    localite && (provinceNom && fold(provinceNom) !== fold(localite) ? `${localite} (${provinceNom})` : localite)];
  return parts.filter(Boolean).join(", ");
}
