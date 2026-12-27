"""Les lignes « Invitation : <prénom> est un membre actif » perdent le prénom : une ligne figée ne pourrait plus être nettoyée
quand le camarade supprime son compte. Seul le texte change, jamais les points."""
import importlib

from django.db import migrations

fige = importlib.import_module("points.migrations.0002_grand_livre_fige")


def nettoyer(apps, schema_editor):
    fige.retirer(apps, schema_editor)
    for m in ("Mouvement", "Attente"):
        apps.get_model("points", m).objects.filter(type="RECOMMANDATION", motif__startswith="Invitation : ").update(motif="Invitation : votre camarade est un membre actif")
    fige.poser(apps, schema_editor)


class Migration(migrations.Migration):
    dependencies = [("points", "0002_grand_livre_fige")]
    operations = [migrations.RunPython(nettoyer, migrations.RunPython.noop)]
