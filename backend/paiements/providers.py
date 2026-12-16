"""Prestataires de paiement.

Seul le mode test existe aujourd'hui : aucun argent ne circule, la confirmation est simulée depuis
l'écran de paiement. Pour l'argent réel, ajouter ici le prestataire de l'agrégateur choisi (compte
marchand de STEP-Up) : start() envoie la demande de paiement à l'opérateur, et sa notification
serveur à serveur (webhook, signature vérifiée avec la clé secrète) appelle services.confirm().
Les clés vont seulement dans deploy/.env sur le serveur (PAYMENTS_*), jamais dans le code.
"""
from django.conf import settings


class TestProvider:
    name = "test"
    test = True

    def start(self, payment):
        """Retourne les instructions affichées à l'étudiant."""
        if payment.method == "virement":
            return {"kind": "virement", "lines": bank_lines(payment)}
        return {"kind": "push", "text": f"Mode test : aucune demande n'est envoyée au {payment.phone}. "
                                        "Simulez la réponse de l'opérateur ci-dessous."}


def bank_lines(payment):
    b = getattr(settings, "PAYMENTS_BANK", {}) or {}
    return [
        ["Bénéficiaire", b.get("holder") or "STEP-Up · Coordination des étudiants"],
        ["Banque", b.get("bank") or "(à renseigner par la Coordination)"],
        ["Compte", b.get("account") or "(à renseigner par la Coordination)"],
        ["Montant", f"{payment.amount:,.2f} {payment.currency}".replace(",", " ")],
        ["Motif à indiquer", payment.reference],
    ]


def current():
    name = getattr(settings, "PAYMENTS_PROVIDER", "test")
    if name != "test":
        raise RuntimeError(f"Prestataire de paiement « {name} » non installé.")
    return TestProvider()
