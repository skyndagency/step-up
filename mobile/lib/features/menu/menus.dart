import '../../app/routes.dart';
import '../../core/langue.dart';

/// Un menu de l'étudiant. [libre] : ouvert avant la validation de l'inscription.
typedef Menu = ({String lieu, String icone, String nom, bool libre});

/// Une rubrique du tiroir. La première, l'accueil, s'affiche sans titre.
typedef Rubrique = ({String nom, List<Menu> menus});

List<Rubrique> rubriquesMenu() => [
      (nom: tr('Accueil'), menus: [
        (lieu: R.accueil, icone: 'home', nom: tr('Accueil'), libre: true),
        (lieu: R.points, icone: 'star', nom: tr('Mes points'), libre: false),
      ]),
      (nom: tr('Mon dossier'), menus: [
        (lieu: R.cv, icone: 'cv', nom: tr('Mon CV'), libre: true),
        (lieu: R.cohorte, icone: 'inbox', nom: tr('Dossier Cohorte'), libre: false),
        (lieu: R.carte, icone: 'id', nom: tr('Carte de membre'), libre: false),
      ]),
      (nom: tr('Stage et emploi'), menus: [
        (lieu: R.emplois, icone: 'bag', nom: tr('Offres et candidatures'), libre: false),
        (lieu: R.stage, icone: 'key', nom: tr('Stage académique'), libre: false),
        (lieu: R.rendezVous, icone: 'clock', nom: tr('Mes entretiens'), libre: false),
      ]),
      (nom: tr('Vie étudiante'), menus: [
        (lieu: R.actualites, icone: 'news', nom: tr('Actualités'), libre: true),
        (lieu: R.valve, icone: 'board', nom: tr('e-Valve'), libre: true),
        (lieu: R.auditoire, icone: 'users', nom: tr('Mon auditoire'), libre: false),
        (lieu: R.audiences, icone: 'user', nom: tr('Prendre rendez-vous'), libre: false),
        (lieu: R.activites, icone: 'ticket', nom: tr('Activités et billets'), libre: false),
        (lieu: R.elections, icone: 'vote', nom: tr('Élections'), libre: false),
        (lieu: R.sondages, icone: 'chart', nom: tr('Sondages'), libre: false),
        (lieu: R.scanner, icone: 'scan', nom: tr('Scanner les entrées'), libre: true),
      ]),
      (nom: tr('Échanges'), menus: [
        (lieu: R.messages, icone: 'mail', nom: tr('Messages'), libre: false),
        (lieu: R.campagneVide, icone: 'scan', nom: tr('Rejoindre une campagne'), libre: true),
      ]),
    ];

/// Menu de cette adresse.
Menu situer(List<Rubrique> l, String lieu) => l.expand((r) => r.menus).firstWhere((m) => m.lieu == lieu, orElse: () => l.first.menus.first);
