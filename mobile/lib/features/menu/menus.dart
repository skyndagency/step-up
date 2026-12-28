import '../../app/routes.dart';
import '../../core/langue.dart';

/// Un menu de l'étudiant. [libre] : ouvert avant la validation de l'inscription.
typedef Menu = ({String lieu, String icone, String nom, bool libre});

/// Une rubrique du rail. [court] : nom sous l'icône. La première n'a qu'un menu : elle s'ouvre sans panneau.
typedef Rubrique = ({String icone, String court, String nom, List<Menu> menus});

List<Rubrique> rubriquesMenu() => [
      (icone: 'home', court: tr('Accueil'), nom: tr('Accueil'), menus: [(lieu: R.accueil, icone: 'home', nom: tr('Accueil'), libre: true)]),
      (icone: 'inbox', court: tr('Dossier'), nom: tr('Mon dossier'), menus: [
        (lieu: R.cv, icone: 'cv', nom: tr('Mon CV'), libre: true),
        (lieu: R.cohorte, icone: 'inbox', nom: tr('Dossier Cohorte'), libre: false),
        (lieu: R.carte, icone: 'id', nom: tr('Carte de membre'), libre: false),
      ]),
      (icone: 'bag', court: tr('Emploi'), nom: tr('Stage et emploi'), menus: [
        (lieu: R.emplois, icone: 'bag', nom: tr('Offres et candidatures'), libre: false),
        (lieu: R.stage, icone: 'key', nom: tr('Stage académique'), libre: false),
        (lieu: R.rendezVous, icone: 'clock', nom: tr('Mes rendez-vous'), libre: false),
      ]),
      (icone: 'users', court: tr('Campus'), nom: tr('Vie étudiante'), menus: [
        (lieu: R.actualites, icone: 'news', nom: tr('Actualités'), libre: true),
        (lieu: R.valve, icone: 'board', nom: tr('e-Valve'), libre: true),
        (lieu: R.auditoire, icone: 'users', nom: tr('Mon auditoire'), libre: false),
        (lieu: R.activites, icone: 'ticket', nom: tr('Activités et billets'), libre: false),
        (lieu: R.elections, icone: 'vote', nom: tr('Élections'), libre: false),
        (lieu: R.scanner, icone: 'scan', nom: tr('Scanner les entrées'), libre: true),
      ]),
      (icone: 'mail', court: tr('Échanges'), nom: tr('Échanges'), menus: [
        (lieu: R.messages, icone: 'mail', nom: tr('Messages'), libre: false),
        (lieu: R.campagneVide, icone: 'scan', nom: tr('Rejoindre une campagne'), libre: true),
      ]),
    ];

/// Rang de la rubrique et menu de cette adresse.
(int, Menu) situer(List<Rubrique> l, String lieu) {
  for (final (i, r) in l.indexed) {
    for (final m in r.menus) {
      if (m.lieu == lieu) return (i, m);
    }
  }
  return (0, l.first.menus.first);
}
