"""Cascade adresse (RDC) : source.txt → référentiel de l'application + JSON complet.

    python frontend/scripts/cascade-adresse/build.py

Produit :
  frontend/public/js/ref-adresse-cd.js   window.SUAdresse (chargé par app.html)
  docs/referentiels/cascade-adresse-cd.json  structure complète « Cascade adresse » v2.0 (codes recalculés)
Vérifie les totaux annoncés par la source (26 provinces, 96 villes, 335 communes, 145 territoires,
496 secteurs, 263 chefferies, 241 cités et communes rurales, 58 entrées à vérifier) : refuse sinon.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
EXPECTED = {"provinces": 26, "villes": 96, "communes": 335, "territoires": 145, "secteurs": 496, "chefferies": 263,
            "cites_et_communes_rurales": 241, "a_verifier": 58}


def split(s, sep=";"):
    return [x.strip() for x in s.split(sep) if x.strip()]


def entry(raw):
    """« Nom~variante? » → (nom, variante, à vérifier)."""
    check = raw.endswith("?")
    raw = raw.rstrip("?")
    nom, _, var = raw.partition("~")
    return nom.strip(), var.strip(), check


def parse():
    provinces = []
    p = t = None
    for n, line in enumerate((HERE / "source.txt").read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        tag, _, rest = line.partition(" ")
        if tag == "P":
            code, nom, chef = rest.split("|")
            p = {"code": code, "nom": nom, "chef_lieu": chef, "villes": [], "territoires": []}
            provinces.append(p)
            t = None
        elif tag == "V":
            nom, _, comms = rest.partition(":")
            v = {"code": f"{p['code']}-V{len(p['villes']) + 1:02d}", "nom": nom.strip(), "communes": []}
            v["communes"] = [{"code": f"{v['code']}-C{i:02d}", "nom": c} for i, c in enumerate(split(comms), 1)]
            if v["nom"] == p["chef_lieu"]:
                v["chef_lieu"] = True
            p["villes"].append(v)
        elif tag == "T":
            nom, var, _ = entry(rest)
            t = {"code": f"{p['code']}-T{len(p['territoires']) + 1:02d}", "nom": nom, "secteurs_chefferies": [], "cites": []}
            if var:
                t["variante"] = var
            p["territoires"].append(t)
        elif tag == "S":
            for i, item in enumerate(split(rest), 1):
                kind, _, raw = item.partition(":")
                nom, var, check = entry(raw)
                if kind not in ("c", "s"):
                    sys.exit(f"Ligne {n} : type inconnu « {kind} »")
                e = {"nom": nom, "type": "chefferie" if kind == "c" else "secteur", "code": f"{t['code']}-{kind.upper()}{i:02d}"}
                if var:
                    e["variante"] = var
                if check:
                    e["a_verifier"] = True
                t["secteurs_chefferies"].append(e)
        elif tag == "C":
            t["cites"] = [{"nom": c, "code": f"{t['code']}-CT{i:02d}"} for i, c in enumerate(split(rest), 1)]
        else:
            sys.exit(f"Ligne {n} : balise inconnue « {tag} »")
    return provinces


def main():
    provinces = parse()
    sc = [e for p in provinces for t in p["territoires"] for e in t["secteurs_chefferies"]]
    got = {"provinces": len(provinces), "villes": sum(len(p["villes"]) for p in provinces),
           "communes": sum(len(v["communes"]) for p in provinces for v in p["villes"]),
           "territoires": sum(len(p["territoires"]) for p in provinces),
           "secteurs": sum(e["type"] == "secteur" for e in sc), "chefferies": sum(e["type"] == "chefferie" for e in sc),
           "cites_et_communes_rurales": sum(len(t["cites"]) for p in provinces for t in p["territoires"]),
           "a_verifier": sum(bool(e.get("a_verifier")) for e in sc)}
    bad = {k: (got[k], v) for k, v in EXPECTED.items() if got[k] != v}
    if bad:
        sys.exit("Totaux différents de la source (obtenu, attendu) : " + json.dumps(bad, ensure_ascii=False))
    full = {"nom": "Cascade adresse", "version": "2.0", "date": "2026-12-17", "pays": {"code": "CD", "nom": "République démocratique du Congo"},
            "statut": "Non vérifié par l'autorité compétente. Les entrées marquées a_verifier ne figurent que dans une des deux sources.",
            "niveaux": {"urbain": ["province", "ville", "commune", "quartier"], "rural": ["province", "territoire", "secteur_ou_chefferie", "localite"],
                        "cites": "Cités et communes rurales rattachées au territoire (sans secteur précis)"},
            "contenu": got, "provinces": provinces}
    out = ROOT / "docs" / "referentiels" / "cascade-adresse-cd.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(full, ensure_ascii=False, indent=1), encoding="utf-8")
    # Version compacte pour le navigateur : [code, nom, chef-lieu, villes[[nom, communes[]]], territoires[[nom, variante, [[nom, type, à vérifier, variante]], cités[]]]]
    compact = [[p["code"], p["nom"], p["chef_lieu"], [[v["nom"], [c["nom"] for c in v["communes"]]] for v in p["villes"]],
                [[t["nom"], t.get("variante", ""), [[e["nom"], "c" if e["type"] == "chefferie" else "s", 1 if e.get("a_verifier") else 0, e.get("variante", "")]
                                                    for e in t["secteurs_chefferies"]], [c["nom"] for c in t["cites"]]] for t in p["territoires"]]]
               for p in provinces]
    js = ("/* Cascade adresse · RDC · v2.0 du 17/12/2026 — généré par frontend/scripts/cascade-adresse/build.py, ne pas modifier à la main.\n"
          "   Sources : Localisation.xls ; Wikipédia (CENI 2018, CC BY-SA 4.0). Non vérifié par l'autorité compétente. */\n"
          "window.SUAdresse = " + json.dumps({"version": "2.0", "contenu": got, "provinces": compact}, ensure_ascii=False, separators=(",", ":")) + ";\n")
    (ROOT / "frontend" / "public" / "js" / "ref-adresse-cd.js").write_text(js, encoding="utf-8")
    print("Cascade adresse vérifiée :", json.dumps(got, ensure_ascii=False))


if __name__ == "__main__":
    main()
