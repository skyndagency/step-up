"""Quartiers de Kinshasa → public/js/ref-quartiers-kin.js (window.SUQuartiers).
Source : scripts/cascade-adresse/quartiers-kinshasa.tsv (COMMUNE, SECTION, QUARTIER, en majuscules).
Les communes sont rattachées aux noms de la cascade adresse (V Kinshasa: … dans source.txt) ;
les noms sont remis en casse lisible (« Nzuzi wa Mbombo », « Quartier IX », « 17 Mai »).
Usage : python scripts/cascade-adresse/quartiers.py"""
import json
import pathlib
import re
import unicodedata

HERE = pathlib.Path(__file__).parent
ROMAN = re.compile(r"^(?=[IVXLC]+$)C{0,3}(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$")
SMALL = {"wa", "ya", "na", "de", "du", "des", "la", "le", "les", "et", "d", "l"}


def fold(s):
    return re.sub(r"[^a-z0-9]", "", unicodedata.normalize("NFD", s).encode("ascii", "ignore").decode().lower())


def nice(s):
    s = " ".join(s.split())
    out = []
    for i, w in enumerate(s.split(" ")):
        parts = re.split(r"([-'’])", w)
        res = []
        for p in parts:
            if p in "-'’" or not p:
                res.append(p)
            elif ROMAN.match(p):
                res.append(p)
            elif i and p.lower() in SMALL and len(parts) == 1:
                res.append(p.lower())
            else:
                res.append(p[:1].upper() + p[1:].lower())
        out.append("".join(res))
    return " ".join(out)


def communes_cascade():
    for line in (HERE / "source.txt").read_text(encoding="utf-8").splitlines():
        if line.startswith("V Kinshasa:"):
            return [c.strip() for c in line.split(":", 1)[1].split(";") if c.strip()]
    raise SystemExit("Ville de Kinshasa introuvable dans source.txt")


def main():
    known = {fold(c): c for c in communes_cascade()}
    data, unknown, n = {}, set(), 0
    for line in (HERE / "quartiers-kinshasa.tsv").read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        commune, section, quartier = (line.split("\t") + ["", "", ""])[:3]
        if not quartier.strip():
            continue
        c = known.get(fold(commune))
        if not c:
            unknown.add(commune)
            continue
        q, sec = nice(quartier), nice(section)
        lst = data.setdefault(c, [])
        if not any(fold(x[0]) == fold(q) for x in lst):
            lst.append([q, sec])
            n += 1
    if unknown:
        raise SystemExit(f"Communes absentes de la cascade : {sorted(unknown)}")
    # ordre du fichier source (sections, puis quartiers) : « Quartier I, II, III… » restent dans l'ordre
    out = {"Kinshasa": data}
    js = ("/* Quartiers de la ville de Kinshasa par commune (généré par scripts/cascade-adresse/quartiers.py, ne pas modifier à la main).\n"
          f"   {len(data)} communes, {n} quartiers ; chaque quartier : [nom, section]. */\n"
          "window.SUQuartiers = " + json.dumps(out, ensure_ascii=False, separators=(",", ":")) + ";\n")
    (HERE.parent.parent / "public" / "js" / "ref-quartiers-kin.js").write_text(js, encoding="utf-8")
    print(f"{len(data)} communes, {n} quartiers")


if __name__ == "__main__":
    main()
