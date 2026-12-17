"""Assemble les traductions des écrans ajoutés depuis la phase 2 (fichiers lots/*.json :
{"texte français": ["English", "العربية", "中文"]}) en public/js/i18n-plus.js, chargé avant i18n.js.
Une entrée existante des dictionnaires principaux reste prioritaire. Usage : python scripts/i18n/build.py"""
import html
import json
import pathlib

HERE = pathlib.Path(__file__).parent
table = {}
for f in sorted((HERE / "lots").glob("*.json")):
    for fr, tr in json.loads(f.read_text(encoding="utf-8")).items():
        if isinstance(tr, list) and len(tr) == 3 and all(isinstance(x, str) and x.strip() for x in tr) and fr.strip():
            # entités JSX (&amp; …) : le navigateur affiche le caractère, c'est lui que voit i18n.js
            table.setdefault(" ".join(html.unescape(fr).split()), [html.unescape(x) for x in tr])
lines = ["/* STEP-Up · traductions des écrans ajoutés (activités, élections, campagnes, équipe, stages, Cohorte, CV, e-Valve…).",
         "   Fichier généré par scripts/i18n/build.py depuis scripts/i18n/lots/*.json : ne pas modifier à la main.",
         "   Clé = texte source français ; chargé avant i18n.js, sans écraser les entrées existantes. */",
         "(function () {",
         "  const D = (window.SUi18nDicts = window.SUi18nDicts || {}), L = [\"en\", \"ar\", \"zh\"];",
         "  L.forEach((l) => (D[l] = D[l] || {}));",
         "  const T = " + json.dumps(table, ensure_ascii=False, indent=0, sort_keys=True) + ";",
         "  for (const fr in T) L.forEach((l, i) => { if (!(fr in D[l])) D[l][fr] = T[fr][i]; });",
         "})();", ""]
(HERE.parent.parent / "public" / "js" / "i18n-plus.js").write_text("\n".join(lines), encoding="utf-8")
print(len(table), "entrées")
