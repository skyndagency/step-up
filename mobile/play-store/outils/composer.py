"""Compose les images de la fiche Google Play à partir des écrans réels (images/bruts). Edge dessine, Pillow retire la transparence.
python play-store/outils/composer.py"""
import pathlib, subprocess, tempfile
from PIL import Image

ICI = pathlib.Path(__file__).resolve().parent.parent
IMG, POLICES = ICI / "images", ICI.parent / "assets/fonts"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
ECRANS = [("accueil", "Votre parcours étudiant,<br>dans une seule application"), ("emplois", "Trouvez un stage<br>ou un premier emploi"),
          ("stage", "Votre stage académique,<br>suivi étape par étape"), ("activite", "Ateliers et formations,<br>place réservée en ligne"),
          ("actualites", "Les opportunités,<br>au même endroit"), ("bulletin", "Élections étudiantes :<br>un vote secret"),
          ("carte", "Votre carte de membre,<br>toujours sur vous")]
STYLE = "<meta charset=utf-8><style>" + "".join(f"@font-face{{font-family:T;font-weight:{p};src:url('{(POLICES / f).as_uri()}')}}" for p, f in ((300, "InterTight_300Light.ttf"), (400, "InterTight_400Regular.ttf"), (500, "InterTight_500Medium.ttf"))) + "*{margin:0;box-sizing:border-box}body{font-family:T;overflow:hidden;color:#fff;background:#533afd}</style>"
BARRES = '<svg viewBox="0 0 100 84" style="{s}"><rect y="54" width="19" height="30" rx="3" fill="#e8e9ff"/><rect x="27" y="36" width="19" height="48" rx="3" fill="#e8e9ff"/><rect x="54" y="18" width="19" height="66" rx="3" fill="#b9b9f9"/><rect x="81" width="19" height="84" rx="3" fill="#f7c948"/></svg>'


def dessiner(html, l, h, sortie):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as d:
        page, brut = pathlib.Path(d, "p.html"), pathlib.Path(d, "p.png")
        page.write_text("<!doctype html>" + STYLE + html, encoding="utf8")
        subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run", "--allow-file-access-from-files", "--force-device-scale-factor=1",
                        f"--user-data-dir={d}/profil", f"--window-size={l},{h}", "--virtual-time-budget=2000", f"--screenshot={brut}", page.as_uri()], check=True, capture_output=True, timeout=40)
        im = Image.open(brut).convert("RGB")
        assert im.size == (l, h), im.size
        im.save(sortie, optimize=True)


for i, (nom, titre) in enumerate(ECRANS, 1):
    dessiner(f'<div style="height:372px;display:grid;place-items:center;text-align:center;font-size:74px;line-height:1.14;letter-spacing:-.02em;font-weight:400"><p>{titre}</p></div>'
             f'<img src="{(IMG / "bruts" / (nom + ".png")).as_uri()}" style="display:block;width:862px;margin:0 auto;border-radius:36px 36px 0 0;box-shadow:0 0 0 2px #7f71e6">', 1080, 1920, IMG / f"capture-{i}-{nom}.png")
dessiner(f'<div style="position:absolute;width:560px;height:560px;border-radius:50%;border:2px solid #7f71e6;right:-90px;top:-30px"></div><div style="position:absolute;left:96px;top:128px"><p style="font-size:40px;font-weight:500;letter-spacing:.04em">STEP-UP</p>'
         f'<p style="font-size:78px;line-height:1.06;font-weight:300;letter-spacing:-.03em;margin-top:26px">De l’amphi<br>à l’emploi.</p></div>' + BARRES.format(s="position:absolute;right:120px;top:148px;width:244px"), 1024, 500, IMG / "banniere-1024x500.png")
Image.open(ICI.parent.parent / "frontend/public/icons/icon-maskable-512.png").convert("RGBA").save(IMG / "icone-512.png", optimize=True)
for f in sorted(IMG.glob("*.png")):
    im = Image.open(f)
    print(f.name, im.size, im.mode, f.stat().st_size // 1024, "Ko")
