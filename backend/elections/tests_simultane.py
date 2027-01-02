"""Plusieurs personnes au même instant, avec de vraies connexions séparées : SQLite en mémoire ne sait pas le faire."""
from concurrent.futures import ThreadPoolExecutor
from datetime import timedelta
from threading import Barrier
from unittest import skipUnless

from django.db import connection
from django.test import TransactionTestCase
from django.utils import timezone

from accounts.models import Role
from accounts.tests import make
from auditoires import services as A
from auditoires.models import AcademicYear, Auditoire, JoinRequest, Membership
from paiements.models import Activity, Payment, Ticket
from paiements.services import confirm
from . import services as S
from .models import Ballot, Election, Post, Voter


def ensemble(*actions):
    """Lance les actions en même temps ; renvoie les résultats ou les erreurs."""
    depart = Barrier(len(actions))

    def un(f):
        try:
            depart.wait(20)
            return f()
        except Exception as e:
            return e
        finally:
            connection.close()
    with ThreadPoolExecutor(len(actions)) as p:
        return list(p.map(un, actions))


@skipUnless(connection.vendor == "postgresql", "demande PostgreSQL")
class Simultane(TransactionTestCase):
    def test_votes_au_meme_instant(self):
        n = timezone.now()
        e = Election.objects.create(title="Bureau", scope="tous", cand_start=n - timedelta(days=2), cand_end=n - timedelta(days=1),
                                    vote_start=n - timedelta(hours=1), vote_end=n + timedelta(hours=1))
        poste, votants = Post.objects.create(election=e, title="Président", seats=1), []
        for i in range(8):
            v = Voter(election=e, user=make(f"v{i}@example.com"), via="code")
            jeton = S.set_token(v)
            v.save()
            votants.append((v.user, jeton or v.token_reveal))
        # chacun envoie son vote deux fois, tous ensemble
        r = ensemble(*[lambda u=u, j=j: S.cast(e, u, j, {str(poste.id): []}) for u, j in votants * 2])
        inattendues = [x for x in r if isinstance(x, Exception) and not isinstance(x, S.Refus)]
        self.assertEqual(inattendues, [])
        self.assertEqual(sum(isinstance(x, Ballot) for x in r), 8)
        self.assertEqual(list(e.ballots.order_by("seq").values_list("seq", flat=True)), list(range(1, 9)))
        self.assertEqual(S.verify_chain(e), (True, None))

    def test_paiement_confirme_huit_fois(self):
        u = make("p@example.com")
        a = Activity.objects.create(title="Atelier", price=5)
        p = Payment.objects.create(activity=a, user=u, amount=5, currency=a.currency, method="virement")
        r = ensemble(*[lambda: confirm(p.pk)[1]] * 8)
        self.assertEqual(sorted(map(str, r)), ["False"] * 7 + ["True"])
        self.assertEqual(Ticket.objects.filter(activity=a, user=u).count(), 1)

    def test_demande_d_auditoire_et_decision(self):
        an, coord = AcademicYear.current(), make("c@example.com", role=Role.COORDINATION)
        chef, etu = make("chef@example.com"), make("etu@example.com")
        for u in (chef, etu):
            u.universite, u.filiere, u.promotion, u.vacation, u.promotion_year = "Université de Kinshasa", "Droit", "l3", "jour", an.label
            u.save()
        aud = Auditoire.objects.create(year=an, key=A.student_key(chef), university=chef.universite, filiere="Droit", promotion="l3", vacation="jour")
        A.set_chef(aud, chef, coord)
        r = ensemble(*[lambda: A.request_access(etu, chef.matricule)] * 6)
        self.assertEqual(sum(isinstance(x, tuple) for x in r), 1, r)
        d = JoinRequest.objects.get()
        r = ensemble(*[lambda: A.decide_request(chef, d.pk, True)] * 6)
        self.assertEqual(sum(isinstance(x, JoinRequest) for x in r), 1, r)
        self.assertTrue(all(isinstance(x, (JoinRequest, A.Refus)) for x in r), r)
        self.assertEqual(Membership.objects.filter(student=etu).count(), 1)
