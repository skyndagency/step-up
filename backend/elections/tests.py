"""Module Élections : accès par code, enrôlement, candidatures, vote unique et secret, urne chaînée, résultats."""
import shutil
import tempfile
from datetime import timedelta

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import AuditLog, Role
from accounts.tests import NO_THROTTLE, Base, make
from notifications.models import Notification
from paiements.models import Payment
from paiements.services import confirm
from . import services as S
from .models import Ballot, Candidate, Election, Voter

MEDIA = tempfile.mkdtemp()
JPEG = b"\xff\xd8\xff\xe0" + b"0" * 200
NOW = timezone.now


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class ElectionTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.coord = make("coord@example.com", role=Role.COORDINATION)
        self.etus = [make(f"e{i}@example.com") for i in range(4)]
        for u in self.etus:
            u.universite = "Université de Kinshasa"
            u.save()
        self.ext = make("ext@example.com")
        self.ext.universite = "UPN"
        self.ext.save()

    def as_(self, u):
        self.client.force_authenticate(u)

    def create(self, price="0", **kw):
        self.as_(self.coord)
        n = NOW()
        body = {"title": "Bureau des étudiants 2027", "scope": "universite", "scope_value": "Université de Kinshasa",
                "cand_start": (n - timedelta(hours=1)).isoformat(), "cand_end": (n + timedelta(days=2)).isoformat(),
                "vote_start": (n + timedelta(days=3)).isoformat(), "vote_end": (n + timedelta(days=4)).isoformat(),
                "enrol_price": price, "posts": [{"title": "Président", "seats": 1}, {"title": "Délégués", "seats": 2}], **kw}
        r = self.client.post("/api/elections/admin/", body, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        return Election.objects.get(pk=r.data["id"])

    def open_(self, u, e):
        self.as_(u)
        return self.client.post("/api/elections/acces/", {"code": e.access_code}, format="json")

    def enrol(self, u, e, **kw):
        self.open_(u, e)
        return self.client.post(f"/api/elections/{e.id}/enrolement/", kw, format="json")

    def candidate(self, u, e, post):
        self.enrol(u, e)
        r = self.client.post(f"/api/elections/{e.id}/candidature/", {"post": post.id, "slogan": "Ensemble", "programme": "Un programme sérieux pour tous les étudiants.",
                                                                       "youtube": "https://youtu.be/dQw4w9WgXcQ", "photo": SimpleUploadedFile("p.jpg", JPEG)}, format="multipart")
        self.assertEqual(r.status_code, 201, r.data)
        c = Candidate.objects.get(pk=r.data["id"])
        self.as_(self.coord)
        self.client.post(f"/api/elections/admin/{e.id}/candidats/{c.id}/", {"action": "approve"}, format="json")
        return c

    def to_vote(self, e):
        e.vote_start, e.vote_end = NOW() - timedelta(minutes=5), NOW() + timedelta(hours=5)
        e.cand_end = e.vote_start
        e.cand_start = e.cand_end - timedelta(days=1)
        e.save()

    def test_acces_par_code_et_portee(self):
        e = self.create()
        self.as_(self.etus[0])
        self.assertEqual(self.client.get(f"/api/elections/{e.id}/").status_code, 403)  # sans code
        self.assertEqual(self.client.get("/api/elections/").data["elections"][0]["open"], False)
        self.assertEqual(self.client.post("/api/elections/acces/", {"code": "ELX-AAAAA"}, format="json").status_code, 404)
        self.assertEqual(self.open_(self.etus[0], e).status_code, 200)
        self.assertEqual(self.client.get(f"/api/elections/{e.id}/").status_code, 200)
        self.assertEqual(self.open_(self.ext, e).status_code, 403)  # autre université

    def test_enrolement_code_achete_puis_usage_unique(self):
        e = self.create(price="2000")
        self.assertTrue(e.enrol_activity)  # paiement en ligne possible
        self.as_(self.coord)
        codes = self.client.post(f"/api/elections/admin/{e.id}/codes/", {"count": 2}, format="json").data["made"]
        self.assertEqual(self.enrol(self.etus[0], e).status_code, 400)  # payant : code ou paiement requis
        r = self.enrol(self.etus[0], e, code=codes[0])
        self.assertEqual(r.status_code, 201)
        self.assertRegex(r.data["token"], r"^VOTE-[A-Z0-9]{4}-[A-Z0-9]{4}$")
        self.assertEqual(self.enrol(self.etus[1], e, code=codes[0]).status_code, 409)  # code déjà utilisé
        # Paiement en ligne confirmé : enrôlement automatique
        p = Payment.objects.create(activity=e.enrol_activity, user=self.etus[2], amount=2000, currency="CDF", method="mobile_money")
        confirm(p.id)
        self.assertTrue(Voter.objects.filter(election=e, user=self.etus[2], via="paiement").exists())

    def test_candidature_validation_et_youtube(self):
        e = self.create()
        pres = e.posts.get(title="Président")
        self.as_(self.etus[0])
        self.open_(self.etus[0], e)
        r = self.client.post(f"/api/elections/{e.id}/candidature/", {"post": pres.id, "programme": "x" * 40}, format="multipart")
        self.assertEqual(r.status_code, 403)  # pas encore enrôlé
        self.client.post(f"/api/elections/{e.id}/enrolement/")
        bad = self.client.post(f"/api/elections/{e.id}/candidature/", {"post": pres.id, "programme": "x" * 40, "youtube": "https://vimeo.com/1"}, format="multipart")
        self.assertEqual(bad.status_code, 400)
        c = self.candidate(self.etus[0], e, pres)
        self.assertEqual(c.youtube_id, "dQw4w9WgXcQ")
        self.as_(self.etus[1])
        self.open_(self.etus[1], e)
        d = self.client.get(f"/api/elections/{e.id}/").data
        self.assertEqual(d["posts"][0]["candidates"][0]["youtube_id"], "dQw4w9WgXcQ")
        self.assertEqual(self.client.get(f"/api/elections/{e.id}/candidats/{c.id}/photo/").status_code, 200)
        for raw, want in (("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3", "dQw4w9WgXcQ"), ("youtube.com/shorts/dQw4w9WgXcQ", "dQw4w9WgXcQ"), ("", "")):
            self.assertEqual(S.youtube_id(raw), want)

    def send(self, u, e, post, **kw):
        self.as_(u)
        body = {"post": post.id, "programme": "Un programme sérieux pour tous les étudiants.", "photo": SimpleUploadedFile("p.jpg", JPEG), **kw}
        return self.client.post(f"/api/elections/{e.id}/candidature/", body, format="multipart")

    def decide(self, e, cid, action, note=""):
        self.as_(self.coord)
        return self.client.post(f"/api/elections/admin/{e.id}/candidats/{cid}/", {"action": action, "note": note}, format="json")

    def test_une_seule_candidature_par_election(self):
        e, u = self.create(), self.etus[0]
        pres, dele = e.posts.get(title="Président"), e.posts.get(title="Délégués")
        self.enrol(u, e)
        a = self.send(u, e, pres)
        self.assertEqual(a.status_code, 201)
        b = self.send(u, e, dele)  # changer de poste : même candidature
        self.assertEqual((b.status_code, b.data["id"], b.data["post"]), (201, a.data["id"], dele.id))
        self.assertEqual(Candidate.objects.filter(user=u).count(), 1)
        # Ancienne donnée en double : jamais deux candidatures validées
        old = Candidate.objects.create(post=pres, user=u, programme="x" * 40)
        self.assertEqual(self.decide(e, a.data["id"], "approve").status_code, 200)
        self.assertEqual(self.decide(e, old.id, "approve").status_code, 409)
        self.assertEqual(self.send(u, e, pres).status_code, 409)  # déjà validée
        self.as_(u)
        self.assertEqual([c["id"] for c in self.client.get(f"/api/elections/{e.id}/").data["me"]["candidatures"]], [a.data["id"]])

    def test_conditions_par_poste(self):
        e = self.create(posts=[{"title": "Président", "conditions": "Être en L2 ou plus."}])
        p = e.posts.get()
        self.open_(self.etus[0], e)  # visibles avant l'enrôlement
        self.assertEqual(self.client.get(f"/api/elections/{e.id}/").data["posts"][0]["conditions"], "Être en L2 ou plus.")
        url = f"/api/elections/admin/{e.id}/postes/{p.id}/"
        self.assertEqual(self.client.patch(url, {"conditions": "x"}, format="json").status_code, 403)
        self.as_(self.coord)
        self.assertEqual(self.client.patch(url, {"conditions": "Être en L3."}, format="json").data["posts"][0]["conditions"], "Être en L3.")
        self.to_vote(e)
        self.assertEqual(self.client.patch(url, {"conditions": "x"}, format="json").status_code, 409)

    def test_retrait_de_candidature(self):
        e, u = self.create(), self.etus[0]
        pres, url = e.posts.get(title="Président"), f"/api/elections/{e.id}/candidature/"
        self.enrol(u, e)
        self.assertEqual(self.client.delete(url).status_code, 404)
        cid = self.send(u, e, pres).data["id"]
        self.decide(e, cid, "approve")
        self.as_(u)
        r = self.client.delete(url)
        self.assertEqual((r.status_code, r.data["status"], r.data["can_edit"]), (200, "withdrawn", True))
        self.assertTrue(Notification.objects.filter(user=self.coord, title__startswith="Candidature retirée").exists())
        self.assertEqual(self.client.get(f"/api/elections/{e.id}/").data["posts"][0]["candidates"], [])
        self.assertEqual(self.decide(e, cid, "approve").status_code, 409)
        self.assertEqual(self.send(u, e, pres).status_code, 201)  # dépôt ouvert : il peut se représenter
        self.decide(e, cid, "approve")
        self.to_vote(e)
        self.as_(u)
        self.assertEqual(self.client.delete(url).status_code, 409)  # vote commencé

    def test_delai_de_correction_de_48_h(self):
        e, u = self.create(), self.etus[0]
        pres, dele = e.posts.get(title="Président"), e.posts.get(title="Délégués")
        self.enrol(u, e)
        cid = self.send(u, e, pres).data["id"]
        e.cand_end, e.vote_start, e.vote_end = NOW() - timedelta(minutes=1), NOW() + timedelta(days=5), NOW() + timedelta(days=6)
        e.save()
        self.assertEqual(self.send(u, e, pres).status_code, 409)  # en attente, dépôt clos
        self.assertEqual(self.decide(e, cid, "reject", "Photo floue").status_code, 200)
        self.assertTrue(Notification.objects.filter(user=u, title__startswith="Candidature refusée").exists())
        self.as_(u)
        c = self.client.get(f"/api/elections/{e.id}/").data["me"]["candidatures"][0]
        self.assertTrue(c["can_edit"])
        self.assertAlmostEqual((c["correct_until"] - NOW()).total_seconds(), 48 * 3600, delta=60)
        self.assertEqual(self.send(u, e, dele).status_code, 409)  # pas de changement de poste après la clôture
        self.assertEqual(self.send(u, e, pres).status_code, 201)
        self.assertEqual(self.send(self.etus[1], e, pres).status_code, 403)
        # Délai dépassé
        self.decide(e, cid, "reject", "Photo floue")
        Candidate.objects.filter(pk=cid).update(rejected_at=NOW() - timedelta(hours=49))
        self.assertEqual(self.send(u, e, pres).status_code, 409)
        # Jamais au-delà de l'ouverture du vote
        Candidate.objects.filter(pk=cid).update(rejected_at=NOW())
        Election.objects.filter(pk=e.pk).update(vote_start=NOW() + timedelta(hours=3))
        got = S.correct_until(Candidate.objects.get(pk=cid))
        self.assertLess(got, NOW() + timedelta(hours=4))

    def test_vote_unique_secret_et_urne_scellee(self):
        e = self.create()
        pres, dele = e.posts.get(title="Président"), e.posts.get(title="Délégués")
        a = self.candidate(self.etus[0], e, pres)
        b = self.candidate(self.etus[1], e, pres)
        d1 = self.candidate(self.etus[2], e, dele)
        voter = self.etus[3]
        tok = self.enrol(voter, e).data["token"]
        self.as_(voter)
        self.assertEqual(self.client.post(f"/api/elections/{e.id}/vote/", {"token": tok, "choices": {}}, format="json").status_code, 409)  # pas encore ouvert
        self.to_vote(e)
        url = f"/api/elections/{e.id}/vote/"
        self.assertEqual(self.client.post(url, {"token": "VOTE-AAAA-AAAA", "choices": {}}, format="json").status_code, 409)  # mauvais jeton
        self.assertEqual(self.client.post(url, {"token": tok, "choices": {str(pres.id): [a.id, b.id]}}, format="json").status_code, 409)  # trop de choix
        r = self.client.post(url, {"token": tok, "choices": {str(pres.id): [a.id], str(dele.id): [d1.id]}}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertTrue(r.data["receipt"].startswith("R-"))
        self.assertEqual(self.client.post(url, {"token": tok, "choices": {}}, format="json").status_code, 409)  # vote unique
        # Secret : le bulletin ne porte aucune référence au compte, aucune trace horodatée liée au votant
        b0 = Ballot.objects.get()
        self.assertNotIn("user", [f.name for f in Ballot._meta.get_fields()])
        self.assertFalse(any(f.name in ("created_at", "cast_at") for f in Ballot._meta.get_fields()))
        self.assertFalse(AuditLog.objects.filter(actor=voter, action__icontains="vote").exists())
        # Les autres votent (dont un blanc), le reçu se retrouve dans l'urne
        for u in self.etus[:3]:
            v = Voter.objects.get(election=e, user=u)
            t = S.set_token(v); v.save()
            self.as_(u)
            self.client.post(url, {"token": t, "choices": {str(pres.id): [b.id] if u != self.etus[2] else []}}, format="json")
        self.as_(voter)
        urne = self.client.get(f"/api/elections/{e.id}/urne/?recu={r.data['receipt']}").data
        self.assertTrue(urne["valid"])
        self.assertTrue(urne["search"]["found"])
        self.assertNotIn("choices", urne["ballots"][0])  # contenu caché tant que le vote est ouvert
        # Falsification détectée
        b0.choices = {str(pres.id): [b.id], str(dele.id): []}
        b0.save()
        self.assertFalse(S.verify_chain(e)[0])
        b0.choices = {str(pres.id): [a.id], str(dele.id): [d1.id]}
        b0.save()
        # Clôture : résultats publiés, contenu des bulletins visible
        self.as_(self.coord)
        self.client.patch(f"/api/elections/admin/{e.id}/", {"action": "cloturer"}, format="json")
        self.as_(voter)
        d = self.client.get(f"/api/elections/{e.id}/").data
        pr = next(x for x in d["results"] if x["post"] == pres.id)
        self.assertEqual([(c["name"], c["votes"], c["elected"]) for c in pr["candidates"]][0][1:], (2, True))
        self.assertEqual(pr["blank"], 1)
        self.assertTrue(d["chain"]["valid"])
        self.assertIn("choices", self.client.get(f"/api/elections/{e.id}/urne/").data["ballots"][0])

    def test_annonces_de_phase_et_rappel_de_vote(self):
        e = self.create()
        tok = self.enrol(self.etus[0], e).data["token"]
        Notification.objects.all().delete()
        S.tick()
        self.assertTrue(Notification.objects.filter(user=self.etus[1], title__contains="Dépôt des candidatures").exists())
        self.assertFalse(Notification.objects.filter(user=self.ext).exists())
        self.to_vote(e)
        S.tick()
        self.assertTrue(Notification.objects.filter(title__contains="Le vote est ouvert").exists())
        e.refresh_from_db()
        e.last_vote_reminder = NOW() - timedelta(hours=25)
        e.save()
        S.tick()
        self.assertTrue(Notification.objects.filter(user=self.etus[0], title__startswith="Rappel : votez").exists())
        self.assertTrue(tok)

    def test_observateur_suit_sans_modifier(self):
        e = self.create()
        self.as_(self.coord)
        self.client.post(f"/api/elections/admin/{e.id}/observateurs/", {"email": self.ext.email}, format="json")
        self.as_(self.ext)
        o = self.client.get(f"/api/elections/{e.id}/observation/")
        self.assertEqual(o.status_code, 200)
        self.assertTrue(o.data["chain"]["valid"])
        self.assertEqual(self.client.patch(f"/api/elections/admin/{e.id}/", {"title": "X"}, format="json").status_code, 403)
        self.as_(self.etus[0])
        self.assertEqual(self.client.get(f"/api/elections/{e.id}/observation/").status_code, 403)

    def test_vote_clos_ne_se_rouvre_pas_et_decision_envoyee_deux_fois(self):
        e = self.create()
        c = self.candidate(self.etus[0], e, e.posts.first())
        url, n = f"/api/elections/admin/{e.id}/candidats/{c.id}/", lambda: Notification.objects.filter(user=self.etus[0], title__startswith="Candidature").count()
        avant = n()
        self.assertEqual(self.client.post(url, {"action": "approve"}, format="json").status_code, 200)
        self.assertEqual(n(), avant)  # déjà validée : pas de second message
        for _ in range(2):
            self.assertEqual(self.client.post(url, {"action": "reject", "note": "Photo illisible"}, format="json").status_code, 200)
        self.assertEqual(n(), avant + 1)
        self.to_vote(e)
        e.refresh_from_db()
        adm, iso = f"/api/elections/admin/{e.id}/", lambda d: d.replace(second=0, microsecond=0).isoformat()
        same = {"title": "Bureau 2027", "cand_start": iso(e.cand_start), "cand_end": iso(e.cand_end), "currency": e.currency}
        self.assertEqual(self.client.patch(adm, {**same, "vote_end": (NOW() + timedelta(hours=8)).isoformat()}, format="json").status_code, 200)  # prolonger un vote ouvert
        self.assertEqual(self.client.patch(adm, {"currency": "USD"}, format="json").status_code, 409)
        self.assertEqual(self.client.patch(adm, {"action": "cloturer"}, format="json").status_code, 200)
        e.refresh_from_db()
        clos = e.vote_end
        self.assertEqual(self.client.patch(adm, {"vote_end": (NOW() + timedelta(days=1)).isoformat()}, format="json").status_code, 409)
        r = self.client.patch(adm, {**same, "title": "Bureau élu", "vote_end": iso(clos)}, format="json")  # formulaire du site : dates renvoyées à la minute
        self.assertEqual((r.status_code, r.data["phase"], r.data["title"]), (200, "resultats", "Bureau élu"))
        e.refresh_from_db()
        self.assertEqual(e.vote_end, clos)
