"""Rendez-vous avec la coordination : places, demande, accord, jeton, copie au CP, entrée, rappels, droits."""
import shutil
import tempfile
from datetime import timedelta
from unittest.mock import patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import Role, User
from accounts.tests import NO_THROTTLE, Base, make
from auditoires.models import AcademicYear, Auditoire, Membership
from messaging.models import Message
from notifications.models import Notification
from . import services as S
from .models import RendezVous, Responsable

UNI = "Université de Kinshasa"
JPEG = b"\xff\xd8\xff\xe0" + b"0" * 40


MEDIA = tempfile.mkdtemp(prefix="stepup-rdv-")


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class RendezVousTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.coord, self.uni, self.autre_uni = make("coord@x.cd", Role.COORDINATION), make("uni@x.cd", Role.UNIVERSITE), make("upn@x.cd", Role.UNIVERSITE)
        User.objects.filter(pk=self.uni.pk).update(universite=UNI)
        User.objects.filter(pk=self.autre_uni.pk).update(universite="UPN")
        self.a, self.b, self.cp, self.ext = (make(f"{x}@x.cd") for x in ("a", "b", "cp", "ext"))
        User.objects.filter(pk__in=[self.a.pk, self.b.pk, self.cp.pk]).update(universite=UNI.upper(), telephone="+243811111111")
        User.objects.filter(pk=self.ext.pk).update(universite="UPN")
        for u in (self.uni, self.autre_uni, self.a, self.b, self.cp, self.ext):
            u.refresh_from_db()
        aud = Auditoire.objects.create(year=AcademicYear.current(), key="k", university=UNI, filiere="Droit", promotion="l1", chef=self.cp)
        for u, r in ((self.cp, "chef"), (self.a, "membre"), (self.b, "membre")):
            Membership.objects.create(auditoire=aud, student=u, role=r)
        self.r = self.appel(self.uni, "post", "responsables/", {"nom": "Prof. Mbuyi", "fonction": "Président", "recoit": True, "jours": [1, 2, 3, 4, 5, 6, 7], "debut": "09:00", "fin": "10:00",
                                                               "pause_debut": "", "pause_fin": "", "duree": 30, "lieu": "Bâtiment A"}, 201)["id"]

    def appel(self, u, m, chemin="", body=None, code=200):
        self.client.force_authenticate(u)
        with self.captureOnCommitCallbacks(execute=True):
            r = self.client.get(f"/api/rendez-vous/{chemin}") if m == "get" else getattr(self.client, m)(f"/api/rendez-vous/{chemin}", body or {}, format="json")
        self.assertEqual(r.status_code, code, (m, chemin, getattr(r, "data", "")))
        return getattr(r, "data", None)

    def place(self, u=None, i=0):
        d = self.appel(u or self.a, "get", f"responsables/{self.r}/places/")
        j = [(x["jour"], h["heure"]) for x in d["jours"] for h in x["heures"]]
        return j[i]

    def demander(self, u=None, i=0, code=201, **k):
        j, h = self.place(u or self.a, i)
        return self.appel(u or self.a, "post", "", {"responsable": self.r, "motif": "Retrait de mon relevé", "jour": j, "heure": h, **k}, code)

    def test_demande_accord_jeton_et_copie_au_cp(self):
        d = self.demander()
        self.assertEqual(d["etat"], "attente")
        self.assertTrue(Notification.objects.filter(user=self.uni, title__startswith="Demande de rendez-vous").exists())
        copie = Notification.objects.get(user=self.cp)
        self.assertIn("Copie", copie.title)
        self.assertNotIn("relevé", copie.body, "le motif ne s'affiche pas sur un téléphone verrouillé")
        self.assertEqual(self.appel(self.cp, "get", "copie/")["results"][0]["etudiant"]["matricule"], self.a.matricule)
        self.appel(self.b, "get", "copie/", code=403)
        self.appel(self.a, "get", f"{d['id']}/jeton/", code=404)
        v = self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True})
        self.assertEqual((v["etat"], v["numero"]), ("valide", 1))
        j = self.appel(self.a, "get", f"{d['id']}/jeton/")
        self.assertTrue(j["code"].startswith("STEPUP-RDV/"))
        self.appel(self.b, "get", f"{d['id']}/jeton/", code=404)
        self.assertIn("001", Message.objects.get(recipients=self.a).body)

    def test_une_place_une_demande_et_numeros_du_jour(self):
        d = self.demander()
        self.assertNotEqual(self.place(self.b), (str(d["jour"]), d["heure"]), "la place est gardée dès la demande")
        self.appel(self.b, "post", "", {"responsable": self.r, "motif": "Même heure", "jour": str(d["jour"]), "heure": d["heure"]}, 400)
        self.assertIn("déjà une demande", self.demander(code=400)["detail"])
        e = self.demander(self.b)
        self.assertEqual(self.appel(self.uni, "post", f"{e['id']}/decision/", {"accepter": True})["numero"], 1)
        self.assertEqual(self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True})["numero"], 2)
        self.appel(self.a, "post", f"{d['id']}/annuler/")
        self.assertEqual(self.place(self.b), (str(d["jour"]), d["heure"]), "une place annulée se libère")
        self.demander()

    def test_deplacer_refuser_et_heure_deja_prise(self):
        d, e = self.demander(), self.demander(self.b)
        self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True, "jour": str(e["jour"]), "heure": e["heure"]}, 400)
        self.assertIn("raison", self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": False}, 400)["detail"])
        j, h = self.place(self.uni, 2)
        self.assertEqual(self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True, "jour": j, "heure": h})["heure"], h)
        self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": False, "raison": "Mission"})
        self.appel(self.a, "get", f"{d['id']}/jeton/", code=404)
        self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True}, 400)

    def test_mois_complet_pause_et_jours_fermes(self):
        r = Responsable.objects.get(pk=self.r)
        r.pause_debut, r.pause_fin, r.fin = "09:30", "10:15", "11:00"
        self.assertEqual(S.heures(r), ["09:00", "10:15"])
        demain = timezone.localdate() + timedelta(days=1)
        r.jours, r.fermetures = [1, 2, 3, 4, 5, 6, 7], [demain.isoformat()]
        self.assertNotEqual(S.disponibilites(r)["premier"]["jour"], demain.isoformat())
        fin_mois = (demain.replace(day=1) + timedelta(days=32)).replace(day=1)
        r.fermetures = []
        r.save()
        n = demain
        while n < fin_mois:
            for h in S.heures(r):
                RendezVous.objects.create(student=self.b, responsable=r, university=UNI, motif="x", jour=n, heure=h)
            n += timedelta(days=1)
        d = S.disponibilites(r)
        self.assertEqual((d["complets"], d["mois"][0], len(d["mois"])), ([f"{demain:%Y-%m}"], f"{fin_mois:%Y-%m}", 2))

    def test_droits(self):
        self.appel(self.ext, "get", f"responsables/{self.r}/places/", code=404)
        self.assertEqual(self.appel(self.ext, "get")["responsables"], [])
        d = self.demander()
        self.appel(self.autre_uni, "post", f"{d['id']}/decision/", {"accepter": True}, 400)
        self.assertEqual(self.appel(self.autre_uni, "get", "gestion/")["demandes"], [])
        self.appel(self.a, "get", "gestion/", code=403)
        self.appel(self.autre_uni, "post", f"responsables/{self.r}/", {"nom": "Pirate"}, 400)
        self.appel(self.uni, "delete", f"responsables/{self.r}/", code=400)
        self.assertEqual(len(self.appel(self.coord, "get", "gestion/")["demandes"]), 1)
        self.assertEqual(self.appel(self.coord, "post", f"{d['id']}/decision/", {"accepter": True})["etat"], "valide")
        User.objects.filter(pk=self.b.pk).update(inscription="attente")
        self.b.refresh_from_db()
        self.appel(self.b, "post", "", {}, 403)

    def test_direction_et_photo(self):
        s = self.appel(self.coord, "post", "responsables/", {"nom": "Coordination", "fonction": "Coordonnateur"}, 201)["id"]
        d = self.appel(self.a, "get", "direction/")
        self.assertEqual(([x["id"] for x in d["etablissement"]], [x["id"] for x in d["stepup"]], d["gere"]), ([self.r], [s], False))
        self.assertEqual(self.appel(self.ext, "get", "direction/")["etablissement"], [])
        self.client.force_authenticate(self.uni)
        u = f"/api/rendez-vous/responsables/{self.r}/photo/"
        self.assertEqual(self.client.post(u, {"photo": SimpleUploadedFile("p.jpg", b"non", "image/jpeg")}, format="multipart").status_code, 400)
        self.assertEqual(self.client.post(u, {"photo": SimpleUploadedFile("p.jpg", JPEG, "image/jpeg")}, format="multipart").status_code, 200)
        self.assertEqual(self.client.post(f"/api/rendez-vous/responsables/{s}/photo/", {"photo": SimpleUploadedFile("p.jpg", JPEG, "image/jpeg")}, format="multipart").status_code, 404)
        self.client.force_authenticate(self.a)
        x = self.client.get(u)
        self.assertEqual(x.status_code, 200)
        x.close()
        self.client.force_authenticate(self.ext)
        self.assertEqual(self.client.get(u).status_code, 404)
        self.appel(self.uni, "delete", f"responsables/{self.r}/photo/")
        self.assertEqual(Responsable.objects.get(pk=self.r).photo.name, "")

    def a_l_heure(self, v, minutes=0):
        return patch("django.utils.timezone.now", return_value=S.instant(v.jour, v.heure) + timedelta(minutes=minutes))

    def test_entree_retard_et_jeton_unique(self):
        d = self.demander()
        self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True})
        v = RendezVous.objects.select_related("responsable").get(pk=d["id"])
        self.assertIn("Pas aujourd’hui", self.appel(self.uni, "post", "controle/", {"code": f"STEPUP-RDV/{v.code}"})["refus"])
        self.appel(self.autre_uni, "post", "controle/", {"code": v.code}, 400)
        # au matricule aussi : la vraie date, pas « aucun rendez-vous »
        self.assertIn("Pas aujourd’hui", self.appel(self.uni, "post", "controle/", {"code": v.student.matricule})["refus"])
        with self.a_l_heure(v, 5):
            x = self.appel(self.uni, "post", "controle/", {"code": "001"})
            self.assertEqual(x["refus"], "")
            self.assertIn("Retard", x["remarque"])
        with self.a_l_heure(v, 40):
            self.assertIn("En retard", self.appel(self.uni, "post", "controle/", {"code": v.code})["refus"])
            self.appel(self.uni, "post", "controle/", {"entrer": v.pk}, 400)
        with self.a_l_heure(v):
            self.assertEqual(self.appel(self.uni, "post", "controle/", {"entrer": v.pk})["etat"], "venu")
            self.appel(self.uni, "post", "controle/", {"entrer": v.pk}, 400)

    def test_rappels_une_seule_fois(self):
        d = self.demander()
        self.appel(self.uni, "post", f"{d['id']}/decision/", {"accepter": True})
        v = RendezVous.objects.get(pk=d["id"])
        t = S.instant(v.jour, v.heure)
        self.assertEqual([S.tick(t - timedelta(hours=h)) for h in (30, 20, 19, 2, 1)], [0, 1, 0, 1, 0])
        S.annuler(self.a, v.pk)
        e = RendezVous.objects.get(pk=self.demander()["id"])
        self.assertEqual([S.tick(S.instant(e.jour, e.heure) - timedelta(hours=h)) for h in (40, 39)], [1, 0], "le bureau est relancé une fois")
