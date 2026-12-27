import '../../core/langue.dart';
import '../../core/modeles.dart';

/// Moment du parcours, qui choisit l'action mise en avant à l'accueil.
enum Situation { demande, corriger, matricule, regler, debloquee }

enum Avancee { fait, ici, avenir, erreur }

typedef EtapeParcours = ({String nom, String detail, Avancee avancee});

class Parcours {
  const Parcours(this.situation, this.etapes, {required this.confirme});
  final Situation situation;
  final List<EtapeParcours> etapes;

  /// Inscription confirmée par le CP. Indépendant du dossier Cohorte et de la carte.
  final bool confirme;
  int get faites => etapes.where((e) => e.avancee == Avancee.fait).length;
}

/// Vrai si la réponse de `GET /cohorte/carte/` est nécessaire pour situer l'étudiant.
bool attendCarte(Utilisateur u) => u.inscription != 'refusee' && (u.matricule ?? '').isNotEmpty;

/// Parcours en 5 étapes, d'après le compte et la carte. La carte existe dès le dépôt du dossier Cohorte.
Parcours calculerParcours(Utilisateur u, EtatCarte? etat) {
  final refus = u.inscription == 'refusee', matricule = attendCarte(u), confirme = u.confirmeParCp != null;
  final carte = matricule ? etat?.carte : null, payee = carte?.payee ?? false;
  EtapeParcours e(Avancee a, String nom, [String detail = '']) => (nom: nom, detail: detail, avancee: a);
  return Parcours(
    refus
        ? Situation.corriger
        : !matricule
            ? Situation.demande
            : carte == null
                ? Situation.matricule
                : payee
                    ? Situation.debloquee
                    : Situation.regler,
    confirme: confirme,
    [
      refus ? e(Avancee.erreur, tr('Inscription'), tr('Correction demandée')) : e(Avancee.fait, tr('Inscription envoyée')),
      matricule
          ? e(Avancee.fait, tr('Matricule attribué'))
          : refus
              ? e(Avancee.avenir, tr('Matricule'))
              : e(Avancee.ici, tr('Matricule'), tr('Vérification par la Coordination')),
      confirme
          ? e(Avancee.fait, tr('Confirmée par le CP'))
          : matricule
              ? e(Avancee.ici, tr('Confirmation par le CP'), tr('En attente de votre chef de promotion'))
              : e(Avancee.avenir, tr('Confirmation par le CP')),
      carte != null
          ? e(Avancee.fait, tr('Dossier Cohorte déposé'))
          : matricule
              ? e(Avancee.ici, tr('Dossier Cohorte'), confirme ? tr('À déposer sur stepup.oyobiso.org') : tr('Vous pouvez déjà le préparer sur stepup.oyobiso.org'))
              : e(Avancee.avenir, tr('Dossier Cohorte')),
      payee
          ? e(Avancee.fait, tr('Carte de membre débloquée'))
          : carte != null
              ? e(Avancee.ici, tr('Carte de membre'), tr('Prête, à régler'))
              : e(Avancee.avenir, tr('Carte de membre'), matricule ? tr('Générée au dépôt du dossier') : ''),
    ],
  );
}
