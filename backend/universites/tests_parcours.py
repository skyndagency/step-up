"""Parcours du coordonnateur : inscription, saisie, validation par le numéro 1 ou STEP-Up, équipe et chefs de promotion."""
import shutil
import tempfile
from datetime import timedelta

from django.core import mail
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone

from accounts.models import Inscription, Role, Statut, TeamInvite, User
from accounts.tests import NO_THROTTLE, Base, make
from auditoires.models import AcademicYear, ChefCandidature, Membership
from . import parcours as P
from .models import ChefNomme, Coordination, InvitationCoordination, Universite

MEDIA = tempfile.mkdtemp(prefix="stepup-media-")
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 60
INS = "/api/universites/inscription/"
M, V = "/api/universites/mienne/", "/api/universites/coordonnateurs/"
PW = "Motdepasse2026"


@override_settings(REST_FRAMEWORK=NO_THROTTLE, MEDIA_ROOT=MEDIA)
class ParcoursTests(Base):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.admin = make("admin@example.com", role=Role.SUPERADMIN)

    # ── Aides ──
    def moi(self, u):
        self.client.force_authenticate(User.objects.get(pk=u.pk) if u else None)

    def post(self, url, attendu=200, /, **d):
        r = self.client.post(url, d, format="json")
        self.assertEqual(r.status_code, attendu, getattr(r, "data", r))
        return r.data

    def inscrire(self, email="coord@example.com", **kw):
        i = P.creer_invitation({"nom": "Jean Kasa", "telephone": f"+24381{User.objects.count():07d}", **kw.pop("inv", {})}, self.admin)
        self.moi(None)
        self.post(INS, 201, **{"prenom": "Jean", "nom": "Kasa", "email": email, "code": i.code,
                  "mot_de_passe": PW, "conditions": True, "titre": "president", **kw})
        u = User.objects.filter(email=email).first()
        self.moi(u)
        return u

    def staff(self, poste="stages", code=201, **kw):
        return self.post(M + "membres/", code, **{"poste": poste, "prenom": "Aline", "nom": "Mbo", "email": f"{poste}@example.com", **kw})

    def cp(self, code=201, uni="Université de Kinshasa", email="cp@example.com", **kw):
        """Nomme un étudiant déjà inscrit, par son matricule."""
        st = User.objects.filter(email=email).first() or self.etudiant(email, uni)
        return self.post(M + "cp/", code, matricule=st.matricule, **kw)

    def pret(self, email="coord@example.com", nom="Université de Kinshasa", p=""):
        u = self.inscrire(email)
        self.client.patch(M, {"nom": nom, "sigle": "UNIKIN", "adresse": "Lemba", "ville": "Kinshasa", "latitude": "-4.4194", "longitude": "15.3100"}, format="json")
        self.staff(email=f"{p}stages@example.com")
        self.cp(uni=nom, email=f"{p}cp@example.com")
        self.post(M + "envoyer/")
        return u, Coordination.objects.get(compte=u)

    def valider(self, c, par=None, code=200, **d):
        self.moi(par or self.admin)
        with self.captureOnCommitCallbacks(execute=False):
            return self.post(f"{V}{c.pk}/decision/", code, **{"valider": True, **d})

    def etudiant(self, email, uni="Université de Kinshasa", **kw):
        u = make(email)
        for k, v in {"universite": uni, "filiere": "Droit", "promotion": "l2", "vacation": "jour", "promotion_year": AcademicYear.current().label, **kw}.items():
            setattr(u, k, v)
        u.save()
        return u

    # ── Inscription et saisie ──
    def test_inscription_taches_fermees(self):
        u = self.inscrire()
        self.assertEqual((u.role, u.universite, u.statut), (Role.UNIVERSITE, "", Statut.ACTIF))
        self.assertEqual(set(u.disabled_tasks), set(P.FERMEES))
        self.assertEqual(self.client.get("/api/auth/team/").status_code, 403)
        self.assertEqual(self.client.post("/api/auth/team/", {}, format="json").status_code, 403)
        d = self.client.get(M).data
        self.assertEqual((d["coordination"]["statut"], d["valideur"], d["coordination"]["titre"]), ("brouillon", False, "president"))
        self.assertEqual(self.client.get(V).status_code, 403)
        self.moi(None)
        i = P.creer_invitation({"nom": "Autre", "telephone": "+243999999999"}, self.admin)
        r = self.post(INS, 400, prenom="", nom="K", email="coord@example.com", mot_de_passe="123", conditions=True, code=i.code)
        self.assertEqual(set(r["champs"]), {"prenom", "email", "mot_de_passe"})
        self.post(INS, 400, conditions=True, mot_de_passe=["x"], code=i.code)
        self.assertEqual(self.client.get(INS, {"code": i.code}).status_code, 200)  # un essai raté ne consomme pas l'invitation

    def test_sans_invitation_on_n_entre_pas(self):
        corps = {"prenom": "Jean", "nom": "Kasa", "email": "x@example.com", "mot_de_passe": PW, "conditions": True}
        for code in (None, "", "AAAA-BBBB-CCCC", ["x"], "x" * 500):
            self.post(INS, 400, **corps, code=code)
        self.assertEqual(self.client.get(INS).status_code, 400)
        self.assertFalse(User.objects.filter(role=Role.UNIVERSITE).exists())

    def test_invitation_une_personne_une_fois(self):
        self.moi(self.admin)
        I = V + "invitations/"
        self.assertEqual(set(self.post(I, 400, nom="", telephone="0810000000")["champs"]), {"nom", "telephone"})
        a = self.post(I, 201, nom="Jean Kasa", telephone="+243 812 345 678")["invitation"]
        self.assertTrue(a["whatsapp"].startswith("https://wa.me/243812345678?text="))
        self.assertIn(a["code"], a["whatsapp"])
        # nouvelle invitation au même numéro : l'ancien lien tombe
        b = self.post(I, 201, nom="Jean Kasa", telephone="+243812345678")["invitation"]
        corps = {"prenom": "Jean", "nom": "Kasa", "mot_de_passe": PW, "conditions": True}
        self.moi(None)
        self.post(INS, 400, **corps, email="a@example.com", code=a["code"])
        self.assertEqual(self.client.get(INS, {"code": b["code"].lower().replace("-", " ")}).data["telephone"], "+243812345678")
        self.post(INS, 201, **corps, email="a@example.com", code=b["code"], telephone="+33600000000")
        self.assertEqual(User.objects.get(email="a@example.com").telephone, "+243812345678")
        self.assertIn("déjà servi", self.post(INS, 400, **corps, email="b@example.com", code=b["code"])["detail"])
        # expirée, annulée
        c, d = (P.creer_invitation({"nom": "Nom", "telephone": f"+24399000000{n}"}, self.admin) for n in (1, 2))
        InvitationCoordination.objects.filter(pk=c.pk).update(expire_le=timezone.now() - timedelta(minutes=1))
        self.moi(self.admin)
        self.assertEqual(self.client.delete(f"{I}{d.pk}/").status_code, 200)
        self.assertEqual(self.client.delete(f"{I}{d.pk}/").status_code, 400)
        for x in (c, d):
            self.assertEqual(self.client.get(INS, {"code": x.code}).status_code, 400)

    def test_qui_invite(self):
        n1 = self.inscrire("n1@example.com", inv={"numero1": True, "sans_universite": True})
        simple = self.inscrire("s@example.com")
        I = V + "invitations/"
        d = {"nom": "Nom Prénom", "telephone": "+243990000001"}
        self.post(I, 403, **d)
        self.moi(n1)
        self.post(I, 400, **d, numero1=True)
        i = self.post(I, 201, **d)["invitation"]
        P.creer_invitation({"nom": "De STEP-Up", "telephone": "+243990000002"}, self.admin)
        self.assertEqual([x["id"] for x in self.client.get(V).data["invitations"]], [i["id"]])
        # il n'est plus numéro 1 : ses invitations en attente tombent
        Coordination.objects.filter(compte=n1).update(numero1=False)
        self.moi(None)
        self.assertEqual(self.client.get(INS, {"code": i["code"]}).status_code, 400)
        self.moi(simple)
        self.assertEqual(self.client.delete(f"{I}{i['id']}/").status_code, 403)

    def test_remplir_en_plusieurs_fois(self):
        self.inscrire()
        d = self.client.patch(M, {"adresse": "Lemba"}, format="json").data
        self.assertEqual((d["coordination"]["adresse"], d["coordination"]["nom"]), ("Lemba", ""))
        r = self.post(M + "envoyer/", 400)
        for mot in ("université", "responsable des stages", "chef de promotion"):
            self.assertIn(mot, r["detail"])
        self.client.patch(M, {"nom": "Université de Kinshasa"}, format="json")
        self.staff()
        self.assertIn("un chef de promotion", self.post(M + "envoyer/", 400)["detail"])
        self.cp()
        self.assertFalse(Universite.objects.exists())  # rien n'est créé avant la validation
        self.assertFalse(TeamInvite.objects.exists())
        self.assertEqual(self.post(M + "envoyer/")["coordination"]["statut"], "envoyee")
        self.assertEqual(self.client.patch(M, {"nom": "Université de Kisangani"}, format="json").status_code, 400)
        for bad in ({"latitude": "nan", "longitude": "1"}, {"latitude": "91", "longitude": "1"}, {"latitude": "1"}):
            self.assertIn("latitude", self.client.patch(M, bad, format="json").data["champs"])

    def test_staff_dix_au_plus(self):
        self.inscrire()
        self.staff("adjoint")
        self.staff("stages")
        self.assertIn("poste", self.staff("stages", 400, email="autre@example.com")["champs"])
        self.assertIn("email", self.staff("communication", 400, email="stages@example.com")["champs"])
        for i in range(9):
            self.staff("communication", email=f"c{i}@example.com")
        self.assertIn("poste", self.staff("communication", 400, email="c10@example.com")["champs"])
        self.assertIn("poste", self.staff("pirate", 400, email="z@example.com")["champs"])

    # ── Validation ──
    def test_validation_ouvre_l_universite(self):
        u, c = self.pret()
        self.client.post(M + "logo/", {"fichier": SimpleUploadedFile("x.png", PNG)}, format="multipart")
        self.valider(c)
        u.refresh_from_db(); c.refresh_from_db()
        f = c.fiche
        self.assertEqual((c.statut, u.disabled_tasks, u.universite, f.nom, f.sigle, f.latitude, bool(f.logo)), ("validee", [], f.nom, "Université de Kinshasa", "UNIKIN", -4.4194, True))
        inv = TeamInvite.objects.get()
        self.assertEqual((inv.owner, inv.fonction, inv.tasks), (u, "Responsable des stages", P.STAGES))
        self.assertFalse(ChefNomme.objects.exists())
        self.assertEqual(Membership.objects.get(student__email="cp@example.com").role, "chef")
        self.moi(u)
        d = self.client.get(M).data
        self.assertEqual((d["coordination"]["membres"][0]["etat"], d["auditoires"][0]["chef"], d["fiche"]["nom"]), ("invite", User.objects.get(email="cp@example.com").get_full_name(), f.nom))
        self.valider(c, code=400)  # déjà traitée
        # le responsable des stages accepte : il a ses tâches, pas celles du coordonnateur
        self.moi(None)
        self.assertEqual(self.client.post(f"/api/auth/invitation/{inv.token}/", {"password": PW, "password_confirm": PW}, format="json").status_code, 201)
        m = User.objects.get(email="stages@example.com")
        self.assertEqual((m.team_of, m.universite), (u, f.nom))
        self.moi(m)
        self.assertEqual(self.client.get(M).status_code, 403)
        # une fois validé, le nom de la fiche reste à STEP-Up
        self.moi(u)
        r = self.client.patch(M, {"nom": "Autre université", "couleur_principale": "#103B68"}, format="json").data
        self.assertEqual((r["fiche"]["nom"], r["fiche"]["couleur_principale"]), (f.nom, "#103B68"))
        self.assertEqual(self.client.get("/api/universites/").status_code, 403)

    def test_fiche_existante_pas_ecrasee(self):
        f = Universite.objects.create(nom="Université de Kinshasa", sigle="UK", code="uk", adresse="Mont-Amba")
        P.S.relier(f, f.nom)
        _, c = self.pret()
        self.valider(c)
        f.refresh_from_db()
        self.assertEqual((f.sigle, f.adresse, f.ville, Universite.objects.count()), ("UK", "Mont-Amba", "Kinshasa", 1))

    def test_un_seul_coordonnateur_par_universite(self):
        a, ca = self.pret()
        b, cb = self.pret("autre@example.com", "UNIVERSITE DE KINSHASA", "b-")
        self.moi(self.admin)
        vu = {x["id"]: x for x in self.client.get(V).data["coordonnateurs"]}
        self.assertEqual(vu[cb.pk]["autres"], [])
        self.valider(ca)
        self.assertEqual(next(x for x in self.client.get(V).data["coordonnateurs"] if x["id"] == cb.pk)["autres"], ["Jean Kasa"])
        self.assertIn("déjà un coordonnateur", self.valider(cb, code=400)["detail"])
        User.objects.filter(pk=a.pk).update(statut=Statut.SUSPENDU)
        self.valider(cb)

    def test_refus_motif_puis_correction(self):
        u, c = self.pret()
        self.valider(c, code=400, valider=False)
        self.valider(c, valider=False, motif="Procès-verbal à vérifier")
        u.refresh_from_db()
        self.assertEqual(set(u.disabled_tasks), set(P.FERMEES))
        self.moi(u)
        self.assertEqual(self.client.get(M).data["coordination"]["motif"], "Procès-verbal à vérifier")
        self.assertEqual(self.post(M + "envoyer/")["coordination"]["statut"], "envoyee")

    # ── Numéro 1 ──
    def test_numero1_valide_les_autres_jamais_lui_meme(self):
        u, c = self.pret()
        self.moi(self.admin)
        self.post(f"{V}{c.pk}/numero1/", 400)  # pas encore validé
        self.valider(c)
        self.post(f"{V}{c.pk}/numero1/")
        b, cb = self.pret("b@example.com", "Université de Kisangani", "b-")
        brouillon = self.inscrire("c@example.com")
        self.moi(u)
        self.assertEqual([x["id"] for x in self.client.get(V).data["coordonnateurs"]], [cb.pk])
        self.assertNotIn("lien", str(self.client.get(V).data["coordonnateurs"][0]["membres"]))
        self.assertTrue(self.client.get(M).data["valideur"])
        for url in (f"{V}{cb.pk}/numero1/", f"{V}postes/1/", f"{V}formation/"):
            self.assertEqual(self.client.post(url, {}, format="json").status_code, 403)
        self.valider(cb, par=u)
        cb.refresh_from_db()
        self.assertEqual((cb.statut, cb.decidee_par), ("validee", u))
        # un simple coordonnateur ne valide personne
        self.moi(b)
        self.assertEqual(self.client.get(V).status_code, 403)
        self.assertEqual(self.client.post(f"{V}{Coordination.objects.get(compte=brouillon).pk}/decision/", {"valider": True}, format="json").status_code, 403)
        # le rôle passe au suivant ; l'ancien ne valide plus
        self.moi(self.admin)
        self.post(f"{V}{cb.pk}/numero1/")
        self.assertEqual(list(Coordination.objects.filter(numero1=True)), [cb])
        self.moi(u)
        self.assertEqual(self.client.get(V).status_code, 403)

    def test_numero1_invite_avec_ou_sans_universite(self):
        a = self.inscrire("n1@example.com", inv={"numero1": True, "sans_universite": True})
        d = self.client.get(M).data
        self.assertEqual((d["valideur"], d["coordination"]["sans_universite"]), (True, True))
        self.post(M + "envoyer/", 400)
        b = Coordination.objects.get(compte=self.inscrire("n2@example.com", inv={"numero1": True}))
        self.assertEqual(Coordination.objects.get(numero1=True), b)
        self.moi(a)
        self.assertEqual(self.client.get(V).status_code, 403)
        # sa propre demande ne dépend pas de lui
        self.moi(b.compte)
        self.client.patch(M, {"nom": "Université de Lubumbashi"}, format="json")
        self.staff(); self.cp(uni="Université de Lubumbashi"); self.post(M + "envoyer/")
        self.valider(b, par=b.compte, code=400)
        self.valider(b)

    # ── Chefs de promotion ──
    def test_cp_doit_etre_etudiant_inscrit(self):
        self.inscrire()
        st = self.etudiant("cp@example.com")
        self.assertIn("université", self.post(M + "cp/", 400, matricule=st.matricule)["detail"])  # université pas encore choisie
        self.client.patch(M, {"nom": "Université de Kinshasa"}, format="json")
        ailleurs, attente, vide = self.etudiant("k@example.com", "Université de Kisangani"), self.etudiant("a@example.com"), self.etudiant("v@example.com", filiere="")
        User.objects.filter(pk=attente.pk).update(inscription=Inscription.ATTENTE)
        for m in ("", None, "faux", ["x"], ailleurs.matricule, attente.matricule, vide.matricule):
            self.assertIn("matricule", self.post(M + "cp/", 400, matricule=m)["champs"], m)
        d = self.post(M + "cp/", 201, matricule=f" {st.matricule.lower()} · C1")
        self.assertEqual((d["coordination"]["chefs"][0]["matricule"], d["coordination"]["chefs"][0]["etat"]), (st.matricule, "prevu"))
        self.assertNotIn(st.last_name + '"', str(d["coordination"]["chefs"]))
        self.post(M + "cp/", 400, matricule=st.matricule)
        self.post(M + "cp/", 400, matricule=self.etudiant("meme@example.com").matricule)  # même promotion
        self.assertFalse(Membership.objects.exists())
        self.assertEqual(self.client.get(M + "cp/").data["etudiants"], [])  # liste ouverte après validation
        # l'université change : ce chef ne compte plus
        self.client.patch(M, {"nom": "Université de Kisangani"}, format="json")
        self.assertIn("un chef de promotion", self.client.get(M).data["coordination"]["manque"])

    def test_liste_et_nomination_apres_validation(self):
        u, c = self.pret()
        self.valider(c)
        a, b = self.etudiant("g@example.com", "universite de KINSHASA", filiere="Gestion"), self.etudiant("d@example.com")
        self.etudiant("k@example.com", "Université de Kisangani", filiere="Gestion")
        self.moi(u)
        vus = lambda q="": {x["matricule"] for x in self.client.get(f"{M}cp/{q}").data["etudiants"]}  # noqa: E731
        self.assertEqual(len(vus()), 3)
        self.assertEqual(vus("?q=gestion"), {a.matricule})
        self.assertEqual(vus("?q=" + b.matricule), {b.matricule})
        self.assertEqual(vus("?promotion=m2"), set())
        self.post(M + "cp/", 201, matricule=a.matricule)
        self.assertEqual(Membership.objects.get(student=a).role, "chef")
        # promotion déjà pourvue : à confirmer
        r = self.post(M + "cp/", 409, matricule=b.matricule)
        self.assertTrue(r["conflit"])
        self.post(M + "cp/", 201, matricule=b.matricule, remplacer=True)
        self.assertEqual(Membership.objects.get(student=b).role, "chef")
        self.assertEqual(Membership.objects.get(student__email="cp@example.com").role, "membre")

    def test_cp_impossible_a_la_validation_est_signale(self):
        u, c = self.pret()
        autre = self.etudiant("deja@example.com")
        P._chef(autre, self.admin)
        self.valider(c)
        self.moi(u)
        x = self.client.get(M).data["coordination"]["chefs"][0]
        self.assertEqual(x["etat"], "probleme")
        self.assertIn("déjà un chef", x["probleme"])
        self.assertEqual(self.client.delete(f"{M}cp/{x['id']}/").status_code, 200)

    def test_candidatures_de_son_universite_seulement(self):
        u, c = self.pret()
        mien, autre = self.etudiant("e1@example.com", "universite de KINSHASA", filiere="Gestion"), self.etudiant("e2@example.com", "Université de Kisangani")
        annee = AcademicYear.current()
        from auditoires.services import student_key
        a, b = (ChefCandidature.objects.create(year=annee, student=s, key=student_key(s)) for s in (mien, autre))
        self.moi(u)
        self.assertEqual(self.client.get(M).data["candidatures"], [])
        self.assertEqual(self.client.post(f"{M}candidatures/{a.pk}/", {"valider": True}, format="json").status_code, 403)
        self.valider(c)
        self.moi(u)
        self.assertEqual([x["id"] for x in self.client.get(M).data["candidatures"]], [a.pk])
        self.post(f"{M}candidatures/{b.pk}/", 400, valider=True)
        self.post(f"{M}candidatures/{a.pk}/", 400, valider=False)
        self.post(f"{M}candidatures/{a.pk}/", valider=True)
        self.assertEqual(Membership.objects.get(student=mien).role, "chef")

    # ── Équipe après validation ──
    def test_poste_propose_et_retrait(self):
        u, c = self.pret()
        self.valider(c)
        self.moi(u)
        self.staff("autre", 400, email="x@example.com", titre="ab")
        d = self.staff("autre", email="x@example.com", titre="Chargé du sport")
        m = next(x for x in d["coordination"]["membres"] if x["poste"] == "autre")
        self.assertEqual(m["etat"], "poste_attente")
        self.assertFalse(TeamInvite.objects.filter(email="x@example.com").exists())
        self.moi(self.admin)
        self.post(f"{V}postes/{m['id']}/", accepter=True)
        inv = TeamInvite.objects.get(email="x@example.com", status="pending")
        self.post(f"{V}formation/", genre="membre", id=m["id"], fait=True)
        self.post(f"{V}formation/", 400, genre="membre", id="abc", fait=True)
        self.moi(u)
        self.assertEqual(self.client.delete(f"{M}membres/{m['id']}/").status_code, 200)
        inv.refresh_from_db()
        self.assertEqual(inv.status, "revoked")

    def test_adjoint_tient_la_fiche_mais_ne_nomme_pas(self):
        u, c = self.pret()
        self.moi(u)
        self.staff("adjoint")
        self.valider(c)
        a = User.objects.create_user(email="adjoint@example.com", password=PW, role=Role.UNIVERSITE, team_of=u, tasks=P.POSTES["adjoint"]["taches"])
        self.moi(a)
        self.assertEqual(self.client.patch(M, {"slogan": "Savoir"}, format="json").data["fiche"]["slogan"], "Savoir")
        self.staff("communication", 400)
        self.assertNotIn("/i/", str(self.client.get(M).data))

    def test_compte_universite_deja_ouvert(self):
        u = make("dept@example.com", role=Role.UNIVERSITE)
        u.organisation = u.universite = "Université de Kinshasa"
        u.save()
        self.moi(u)
        self.assertIsNone(self.client.get(M).data["coordination"])
        d = self.client.patch(M, {"ville": "Kinshasa"}, format="json").data
        self.assertEqual(d["coordination"]["nom"], "Université de Kinshasa")
        u.refresh_from_db()
        self.assertEqual(u.disabled_tasks, [])

    @override_settings(EMAIL_ACTIF=True)
    def test_liens_envoyes_par_mail(self):
        from unittest.mock import patch
        u, c = self.pret()
        self.assertEqual(len(mail.outbox), 0)
        self.moi(self.admin)
        with patch("accounts.mot_de_passe.en_fond", lambda f, *a: f(*a)), self.captureOnCommitCallbacks(execute=True):
            self.post(f"{V}{c.pk}/decision/", valider=True)
        self.assertEqual([m.to[0] for m in mail.outbox], ["stages@example.com"])
