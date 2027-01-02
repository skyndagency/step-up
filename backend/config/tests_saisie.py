from unittest import skipUnless

from django.db import DataError, connection
from django.test import RequestFactory, SimpleTestCase, TestCase

from accounts.models import AuditLog
from config.saisie import SaisieRefuseeMiddleware


class SaisieRefusee(SimpleTestCase):
    def test_reponse_claire(self):
        m, r = SaisieRefuseeMiddleware(lambda r: None), RequestFactory().post("/api/x/")
        rep = m.process_exception(r, DataError("value too long for type character varying(120)"))
        self.assertEqual(rep.status_code, 400)
        self.assertNotIn(b"character varying", rep.content)
        self.assertIsNone(m.process_exception(r, ValueError("autre")))


@skipUnless(connection.vendor == "postgresql", "propre à PostgreSQL")
class RefusDeLaBase(TestCase):
    def test_trop_long_ou_illisible(self):
        from django.db import transaction
        for texte in ("x" * 121, "a\x00b"):
            with self.assertRaises(DataError), transaction.atomic():
                AuditLog.objects.create(action=texte)
