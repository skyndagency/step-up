"""La base refuse la modification du grand livre et du journal, même hors de Django.
Les colonnes « par » et « valide_par » restent libres : elles se vident quand un compte administrateur est supprimé.
(SQLite : si une migration future recrée ces tables, relancer `poser`.)"""
from django.db import migrations

TABLES = {"points_mouvement": "membre_id, type, points, motif, cle, budget_id, ligne_id, bareme_id, cree_le",
          "points_journal": "budget_id, action, detail, le"}
MESSAGE = "Cette ligne ne se modifie pas : enregistrez une correction"


def poser(apps, schema_editor):
    if schema_editor.connection.vendor == "postgresql":
        schema_editor.execute(f"CREATE OR REPLACE FUNCTION points_ligne_figee() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION '{MESSAGE}'; END $$")
    for table, colonnes in TABLES.items():
        schema_editor.execute(f"CREATE TRIGGER {table}_fige BEFORE UPDATE OF {colonnes} ON {table} FOR EACH ROW " + (
            "EXECUTE FUNCTION points_ligne_figee()" if schema_editor.connection.vendor == "postgresql" else f"BEGIN SELECT RAISE(ABORT, '{MESSAGE}'); END"))


def retirer(apps, schema_editor):
    for table in TABLES:
        schema_editor.execute(f"DROP TRIGGER IF EXISTS {table}_fige" + (f" ON {table}" if schema_editor.connection.vendor == "postgresql" else ""))


class Migration(migrations.Migration):
    dependencies = [("points", "0001_initial")]
    operations = [migrations.RunPython(poser, retirer)]
