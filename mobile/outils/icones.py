"""Icônes de l'application (Android, iOS, web), dessinées depuis le logo STEP-Up. python outils/icones.py (Pillow)."""
import json
from pathlib import Path
from PIL import Image, ImageDraw
M = Path(__file__).resolve().parent.parent
BARRES = [((8, 82, 30, 112), "#b9b9f9"), ((36, 62, 58, 112), "#d6d9fc"), ((64, 42, 86, 112), "#ffffff"), ((92, 34, 114, 112), "#F7C918")]
def icone(t, echelle=.56, fond="#533afd", rayon=0):
    n = t * 4; im = Image.new("RGBA", (n, n), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    if fond: d.rounded_rectangle((0, 0, n - 1, n - 1), rayon * n, fill=fond)
    k = n * echelle / 106; ox, oy = n / 2 - 61 * k, n / 2 - 73 * k
    for (a, b, c, e), col in BARRES: d.rounded_rectangle((ox + a * k, oy + b * k, ox + c * k, oy + e * k), 3 * k, fill=col)
    return im.resize((t, t), Image.LANCZOS)
R = M / "android/app/src/main/res"
for nom, t in dict(mdpi=48, hdpi=72, xhdpi=96, xxhdpi=144, xxxhdpi=192).items():
    icone(t, rayon=.2).save(R / f"mipmap-{nom}/ic_launcher.png")
vec = "".join(f'<path android:fillColor="{c}" android:pathData="M{a},{b}h22v{e-b}h-22z"/>' for (a, b, x, e), c in BARRES)
(R / "drawable/ic_avant.xml").write_text(f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="290" android:viewportHeight="290"><group android:translateX="84" android:translateY="72">{vec}</group></vector>\n', encoding="utf8")
(R / "drawable/ic_mono.xml").write_text((R / "drawable/ic_avant.xml").read_text(encoding="utf8").replace("#b9b9f9", "#ffffff").replace("#d6d9fc", "#ffffff").replace("#F7C918", "#ffffff"), encoding="utf8")
(R / "mipmap-anydpi-v26").mkdir(exist_ok=True)
(R / "mipmap-anydpi-v26/ic_launcher.xml").write_text('<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/marque"/><foreground android:drawable="@drawable/ic_avant"/><monochrome android:drawable="@drawable/ic_mono"/></adaptive-icon>\n', encoding="utf8")
(R / "values/colors.xml").write_text('<resources><color name="marque">#533afd</color><color name="fond">#ffffff</color></resources>\n', encoding="utf8")
(R / "values-night/colors.xml").write_text('<resources><color name="fond">#061b31</color></resources>\n', encoding="utf8")
for d in ("drawable", "drawable-v21"):
    (R / d / "launch_background.xml").write_text('<?xml version="1.0" encoding="utf-8"?>\n<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@color/fond"/></layer-list>\n', encoding="utf8")
A = M / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for i in json.loads((A / "Contents.json").read_text())["images"]:
    if i.get("filename"): icone(round(float(i["size"].split("x")[0]) * int(i.get("scale", "1x")[0]))).convert("RGB").save(A / i["filename"])
W = M / "web"
icone(32, rayon=.2).save(W / "favicon.png")
for t in (192, 512): icone(t, rayon=.2).save(W / f"icons/Icon-{t}.png"); icone(t, .46).save(W / f"icons/Icon-maskable-{t}.png")
