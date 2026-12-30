"""Photo de profil : demandée à l'étudiant dès la validation de son inscription."""
import shutil
import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings

from auditoires.models import AcademicYear, Auditoire, Membership
from cohorte.flow import card_view
from cohorte.models import MemberCard
from cv.models import CV, CVPhoto
from points.views import photo as photo_controle

from .inscriptions import validate
from .models import Inscription, PhotoProfil, Role
from .tests import NO_THROTTLE, Base, make

URL = "/api/profil/photo/"
PNG = b"\x89PNG\r\n\x1a\n" + b"\0" * 32


@override_settings(REST_FRAMEWORK=NO_THROTTLE)
class PhotoProfilTests(Base):
    def setUp(self):
        super().setUp()
        self.media = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.media, ignore_errors=True)
        o = override_settings(MEDIA_ROOT=self.media)
        o.enable()
        self.addCleanup(o.disable)
        self.coord = make("coord@stepup.example", Role.COORDINATION)
        self.u = make("etu@example.com")
        self.u.inscription, self.u.matricule = Inscription.ATTENTE, None
        self.u.save()
        self.client.force_authenticate(self.u)

    def envoyer(self, octets=PNG):
        with self.captureOnCommitCallbacks(execute=True):
            return self.client.post(URL, {"photo": SimpleUploadedFile("moi.png", octets)}, format="multipart")

    def test_demandee_des_la_validation_jusqu_a_l_envoi(self):
        self.assertEqual(self.client.get(URL).data, {"photo": "", "demander": False})
        validate(self.u, by=self.coord)
        self.assertEqual(self.client.get(URL).data, {"photo": "", "demander": True})
        r = self.envoyer()
        self.assertEqual((r.status_code, r.data["demander"]), (200, False), r.data)
        self.client.force_authenticate(None)  # adresse signée : lue sans jeton, mais jamais devinée
        self.assertEqual(b"".join(self.client.get("/api" + r.data["photo"]).streaming_content), PNG)
        self.assertEqual(self.client.get("/api/profil/photo/voir/?t=1.abcdefgh").status_code, 404)

    def test_remplacer_puis_retirer(self):
        validate(self.u)
        un, deux = self.envoyer().data["photo"], self.envoyer().data["photo"]
        self.assertNotEqual(un, deux)
        self.assertEqual(self.client.get("/api" + un).status_code, 404)
        p = PhotoProfil.objects.get()
        self.assertEqual(len(p.fichier.storage.listdir(f"profils/{self.u.pk}")[1]), 1)
        with self.captureOnCommitCallbacks(execute=True):
            r = self.client.post(URL, {"retirer": True}, format="json")
        self.assertEqual(r.data, {"photo": "", "demander": True})
        self.assertEqual(p.fichier.storage.listdir(f"profils/{self.u.pk}")[1], [])
        self.assertEqual(self.client.get("/api" + deux).status_code, 404)

    def test_refus(self):
        self.assertEqual(self.envoyer(b"<svg/>").status_code, 400)
        self.assertEqual(self.client.post(URL, {}, format="json").status_code, 400)
        self.client.force_authenticate(self.coord)
        self.assertEqual(self.client.get(URL).data, {"photo": "", "demander": False})
        self.assertEqual(self.envoyer().status_code, 403)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(URL).status_code, 401)

    def test_vue_par_la_coordination_le_cp_la_carte_et_le_controle(self):
        validate(self.u)
        photo = self.envoyer().data["photo"]
        self.u = type(self.u).objects.get(pk=self.u.pk)
        cp = make("cp@example.com")
        aud = Auditoire.objects.create(year=AcademicYear.objects.create(label="2030-2031"), key="k", university="UNIKIN", filiere="Droit", promotion="L1", chef=cp)
        Membership.objects.create(auditoire=aud, student=cp, role="chef")
        Membership.objects.create(auditoire=aud, student=self.u)
        self.client.force_authenticate(self.coord)
        self.assertEqual({x["id"]: x["photo"] for x in self.client.get("/api/auth/inscriptions/?statut=validee").data["results"]}, {self.u.pk: photo, cp.pk: ""})
        self.client.force_authenticate(cp)
        self.assertEqual({x["id"]: x["photo"] for x in self.client.get("/api/auditoires/manage/").data["members"]}, {self.u.pk: photo, cp.pk: ""})
        MemberCard.objects.create(user=self.u, cohort="C1")
        self.assertEqual((card_view(self.u)["card"]["photo"], photo_controle(self.u)), ("/api" + photo, "/api" + photo))
        # La photo passeport du CV reste celle de la carte.
        from django.utils import timezone
        p = CVPhoto.objects.create(user=self.u, file=SimpleUploadedFile("p.jpg", b"x"))
        CV.objects.create(user=self.u, slug="etu", updated_at=timezone.now(), data={"passport_photo_url": f"srvphoto:{p.pk}"})
        self.assertIn("/api/cv/photo/", card_view(self.u)["card"]["photo"])
        self.assertIn("/api/cv/photo/", photo_controle(self.u))
