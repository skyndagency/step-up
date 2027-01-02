"""Copie une base SQLite de STEP-Up dans la base PostgreSQL configurée, puis compare les deux ligne par ligne.

    python manage.py copier_vers_postgres /data/db.sqlite3

La base SQLite est ouverte en lecture seule : elle reste intacte pour un retour arrière. Tout se fait dans une seule
transaction : à la moindre différence, rien n'est gardé côté PostgreSQL. Identifiants, dates et mots de passe (hachés)
sont recopiés tels quels."""
import hashlib
from pathlib import Path

from django.apps import apps
from django.core.management.base import BaseCommand, CommandError
from django.core.management.color import no_style
from django.db import connection, connections, models, transaction

LOT = 500


def tables():
    """Un modèle par table, tables de liaison comprises."""
    vus = {}
    for m in apps.get_models(include_auto_created=True):
        if m._meta.managed and not m._meta.proxy:
            vus.setdefault(m._meta.db_table, m)
    return vus


def lignes(modele, base):
    champs = [f.attname for f in modele._meta.concrete_fields]
    return modele._base_manager.using(base).order_by("pk").values_list(*champs).iterator(chunk_size=LOT)


def empreinte(modele, base):
    """Nombre de lignes et somme de contrôle, sans tenir compte de l'ordre (les deux bases ne trient pas le texte pareil)."""
    n, total = 0, 0
    for ligne in lignes(modele, base):
        n += 1
        total ^= int.from_bytes(hashlib.sha256(repr([normal(v) for v in ligne]).encode()).digest(), "big")
    return n, total


def normal(v):
    if isinstance(v, dict):  # PostgreSQL range les clés du JSON dans un autre ordre
        return sorted((k, normal(x)) for k, x in v.items())
    if isinstance(v, (list, tuple)):
        return [normal(x) for x in v]
    if isinstance(v, memoryview):
        return bytes(v)
    return v


class Command(BaseCommand):
    help = "Copie la base SQLite indiquée dans PostgreSQL et vérifie la copie."

    def add_arguments(self, parser):
        parser.add_argument("source", help="fichier .sqlite3 à copier (ouvert en lecture seule)")
        parser.add_argument("--remplacer", action="store_true", help="vide d'abord une base PostgreSQL qui contient déjà des comptes")

    def handle(self, *args, source, remplacer, **options):
        if connection.vendor != "postgresql":
            raise CommandError("La base configurée n'est pas PostgreSQL : renseignez DJANGO_DB_HOST.")
        fichier = Path(source).resolve()
        if not fichier.is_file():
            raise CommandError(f"Fichier introuvable : {fichier}")
        connections.settings["source"] = {**connections.settings["default"], "ENGINE": "django.db.backends.sqlite3",
                                          "NAME": f"{fichier.as_uri()}?mode=ro", "CONN_HEALTH_CHECKS": False,
                                          "OPTIONS": {"uri": True, "timeout": 20}}
        try:
            self.copier(remplacer)
        finally:
            connections["source"].close()

    def copier(self, remplacer):
        faites = {}
        for base in ("source", "default"):
            with connections[base].cursor() as c:
                c.execute("SELECT app, name FROM django_migrations")
                faites[base] = set(c.fetchall())
        if faites["source"] != faites["default"]:
            raise CommandError(f"Les deux bases n'ont pas la même version : {sorted(faites['source'] ^ faites['default'])[:5]}")
        modeles = tables()
        connues = set(connections["source"].introspection.table_names())
        oubliees = connues - set(modeles) - {"django_migrations"}
        if oubliees:
            raise CommandError(f"Tables sans modèle, à examiner avant de copier : {sorted(oubliees)}")
        if modeles["accounts_user"]._base_manager.exists() and not remplacer:
            raise CommandError("La base PostgreSQL contient déjà des comptes : ajoutez --remplacer pour la vider d'abord.")
        self.controler(modeles)

        with transaction.atomic(), connection.cursor() as c:
            q = connection.ops.quote_name
            c.execute("TRUNCATE " + ", ".join(q(t) for t in modeles))
            for table, m in modeles.items():
                champs = m._meta.concrete_fields
                sql = f"INSERT INTO {q(table)} ({', '.join(q(f.column) for f in champs)}) VALUES ({', '.join(['%s'] * len(champs))})"
                lot = []
                for ligne in lignes(m, "source"):
                    lot.append([f.get_db_prep_save(v, connection) for f, v in zip(champs, ligne)])
                    if len(lot) == LOT:
                        c.executemany(sql, lot)
                        lot = []
                if lot:
                    c.executemany(sql, lot)
            c.execute("SET CONSTRAINTS ALL IMMEDIATE")  # liens entre tables vérifiés maintenant
            for sql in connection.ops.sequence_reset_sql(no_style(), list(modeles.values())):
                c.execute(sql)
            total = 0
            for table, m in modeles.items():
                avant, apres = empreinte(m, "source"), empreinte(m, "default")
                if avant != apres:
                    raise CommandError(f"{table} : copie différente de l'original ({avant[0]} lignes, {apres[0]} copiées). Rien n'a été gardé.")
                total += avant[0]
                if avant[0]:
                    self.stdout.write(f"  {table} : {avant[0]}")
        self.stdout.write(self.style.SUCCESS(f"Copie vérifiée : {len(modeles)} tables, {total} lignes identiques."))

    def controler(self, modeles):
        """SQLite ne vérifie ni les longueurs ni les liens : tout signaler avant de commencer."""
        soucis = []
        with connections["source"].cursor() as c:
            c.execute("PRAGMA foreign_key_check")
            soucis += [f"{t} ligne {r} : lien vers {p} absent" for t, r, p, _ in c.fetchall()]
        for table, m in modeles.items():
            textes = [(i, f) for i, f in enumerate(m._meta.concrete_fields) if isinstance(f, (models.CharField, models.TextField))]
            for ligne in lignes(m, "source") if textes else ():
                for i, f in textes:
                    v = ligne[i]
                    if isinstance(v, str) and ("\x00" in v or (f.max_length and isinstance(f, models.CharField) and len(v) > f.max_length)):
                        soucis.append(f"{table} {ligne[0]} : {f.name} trop long ou illisible ({len(v)} caractères)")
        if soucis:
            raise CommandError("À corriger avant la copie :\n" + "\n".join(soucis[:30]))
