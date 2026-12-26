from django.urls import path

from . import budgets as B
from . import conseil as K
from . import echanges as E
from . import views as V

urlpatterns = [
    path("moi/", V.MoiView.as_view()),
    # Espace du membre
    path("espace/points/", V.PointsView.as_view()),
    path("espace/invitations/", V.InvitationsView.as_view()),
    path("espace/parrain/", V.RattacherView.as_view()),
    path("invitation/<slug:code>/", V.InvitationPubliqueView.as_view()),
    path("espace/missions/", V.MissionsMembreView.as_view()),
    path("espace/missions/<int:pk>/participer/", V.ParticiperView.as_view()),
    path("espace/evenements-payants/", V.EvenementsPayantsView.as_view()),
    path("espace/opportunites/", E.OpportunitesMembreView.as_view()),
    path("espace/opportunites/<int:pk>/postuler/", E.PostulerView.as_view()),
    path("espace/paiements-points/", E.EchangesMembreView.as_view()),
    path("espace/paiements-points/<slug:ref>/", E.AnnulerEchangeView.as_view()),
    # Conseil : STEP-Up et la coordination de l'université
    path("gestion/conseil/", K.ConseilView.as_view()),
    path("gestion/conseil/<slug:type>/<int:pk>/", K.ActionConseilView.as_view()),
    path("gestion/focaux/", K.FocauxView.as_view()),
    # Administration
    path("gestion/missions/", V.MissionsView.as_view()),
    path("gestion/missions/<int:pk>/", V.MissionView.as_view()),
    path("gestion/missions/<int:pk>/participants/", V.ParticipantsView.as_view()),
    path("gestion/missions/<int:pk>/decision/", V.DecisionMissionView.as_view()),
    path("gestion/missions/<int:pk>/notes/", V.NotesMissionView.as_view()),
    path("gestion/informations/", V.InformationsView.as_view()),
    path("gestion/evenements/", V.EvenementsView.as_view()),
    path("gestion/evenements/<int:pk>/", V.EvenementView.as_view()),
    path("gestion/activites/", V.ActivitesView.as_view()),
    path("gestion/points/membre/", V.CompteMembreView.as_view()),
    path("gestion/points/ajustements/", V.AjustementsView.as_view()),
    path("gestion/points/ajustements/<int:pk>/decision/", V.DecisionAjustementView.as_view()),
    path("gestion/points/parametres/", V.ParametresView.as_view()),
    path("gestion/regles/", V.ReglesView.as_view()),
    path("gestion/regles/<int:pk>/apercu/", V.ApercuRegleView.as_view()),
    path("gestion/regles/<int:pk>/activer/", V.ActionRegleView.as_view(), {"action": "activer"}),
    path("gestion/regles/<int:pk>/arreter/", V.ActionRegleView.as_view(), {"action": "arreter"}),
    path("gestion/paliers/", V.PaliersView.as_view()),
    path("gestion/opportunites/", E.OpportunitesView.as_view()),
    path("gestion/opportunites/<int:pk>/", E.OpportuniteView.as_view()),
    path("gestion/opportunites/<int:pk>/candidats/", E.CandidatsView.as_view()),
    path("gestion/opportunites/<int:pk>/decision/", E.DecisionOpportuniteView.as_view()),
    path("gestion/seances/", E.SeancesView.as_view()),
    path("gestion/seances/<int:pk>/", E.SeanceView.as_view()),
    path("gestion/seances/<int:pk>/beneficiaires/", E.BeneficiairesView.as_view()),
    path("gestion/seances/<int:pk>/beneficiaires/<int:uid>/", E.BeneficiaireView.as_view()),
    path("gestion/conversions/", E.ConversionsView.as_view()),
    path("gestion/conversions/<slug:ref>/decision/", E.DecisionConversionView.as_view()),
    path("gestion/guichet/", E.GuichetView.as_view()),
    # Budgets et barème
    path("gestion/budgets/", B.BudgetsView.as_view()),
    path("gestion/budgets/actions/", B.ActionsView.as_view()),
    path("gestion/budgets/lignes/<int:pk>/", B.LigneView.as_view()),
    path("gestion/budgets/regles/<int:pk>/", B.RegleBaremeView.as_view()),
    path("gestion/budgets/<int:pk>/", B.BudgetView.as_view()),
    path("gestion/budgets/<int:pk>/recharges/", B.RechargesView.as_view()),
    path("gestion/budgets/recharges/<int:pk>/decision/", B.DecisionRechargeView.as_view()),
    *[path(f"gestion/budgets/<int:pk>/{a}/", B.CycleView.as_view(), {"action": a}) for a in ("envoyer", "valider", "refuser", "clore")],
    path("gestion/budgets/<int:pk>/lignes/", B.LignesView.as_view()),
    path("gestion/budgets/<int:pk>/deplacer/", B.DeplacerView.as_view()),
    path("gestion/budgets/<int:pk>/regles/", B.ReglesBaremeView.as_view()),
    path("gestion/budgets/<int:pk>/attente/", B.AttenteView.as_view()),
    path("gestion/budgets/<int:pk>/journal/", B.JournalView.as_view()),
    # Contrôle d'entrée
    path("controle/evenements/", V.ControleEvenementsView.as_view()),
    path("controle/chercher/", V.ChercherView.as_view()),
    path("controle/pointer/", V.PointerView.as_view()),
]
