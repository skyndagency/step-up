import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/features/coordination/equipe.dart';
import 'package:stepup_mobile/features/coordination/sondages_gestion.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';
import 'package:stepup_mobile/features/points/points.dart';
import 'package:stepup_mobile/features/sondages/sondages.dart';

import 'coordination_test.dart' hide main;
import 'vie_etudiante_test.dart' hide main;

/// Deux questions : une réponse (avec « Autre »), puis plusieurs. [voix] : avec les résultats.
List<Json> questions({bool voix = false, bool autre = true, List<String>? textes}) {
  Json c(int id, String t, int v, int p) => {'id': id, 'texte': t, if (voix) ...{'voix': v, 'part': p}};
  return [
    {'id': 1, 'texte': 'Votre stage vous a-t-il aidé ?', 'multiple': false, 'autre': autre, 'choix': [c(11, 'Oui', 6, 60), c(12, 'Non', 3, 30)], if (voix && autre) 'autre_resultat': {'voix': 1, 'part': 10}, 'textes': ?textes},
    {'id': 2, 'texte': 'Que faut-il améliorer ?', 'multiple': true, 'autre': false, 'choix': [c(21, 'Accueil', 7, 70), c(22, 'Suivi', 5, 50), c(23, 'Durée', 0, 0)]},
  ];
}

Json sondage({String etat = 'ouvert', bool repondu = false, bool direct = false, int points = 5, int? fin = 3}) {
  final voir = etat == 'clos' || direct && repondu;
  return {
    'id': 4, 'titre': 'Votre avis sur les stages', 'description': 'Deux minutes suffisent.', 'debut': etat == 'a_venir' ? iso(1) : null, 'fin': fin == null ? null : iso(etat == 'clos' ? -1 : fin), 'points': points, 'resultats_direct': direct, 'etat': etat, 'etat_label': etat, 'scope_label': 'Tous les étudiants STEP-Up',
    'questions_count': 2, 'repondu': repondu, 'resultats_visibles': voir, 'questions': questions(voix: voir), if (voir) 'participants': 10,
  };
}

Json conseil(String etat, {bool proposer = false, bool signer = false, String motif = ''}) => {'universite': '', 'conseil': etat, 'refus_motif': motif, 'peut_gerer': true, 'accords': {'stepup': etat == 'PROPOSE' ? {'nom': 'Admin', 'le': iso(0)} : null, 'coordination': null}, 'a_proposer': proposer, 'a_signer': signer};

Json gere({int id = 4, String titre = 'Votre avis sur les stages', String statut = 'BROUILLON', int points = 0, Json? etatConseil, bool budget = true, List<Json>? q}) {
  final etat = const {'BROUILLON': 'brouillon', 'PUBLIE': 'ouvert', 'CLOS': 'clos', 'ANNULEE': 'annule'}[statut]!;
  return {
    'id': id, 'titre': titre, 'description': '', 'debut': null, 'fin': null, 'points': points, 'resultats_direct': false, 'etat': etat, 'etat_label': etat, 'scope_label': 'Tous les étudiants STEP-Up', 'scope': 'tous', 'scope_value': '', 'statut': statut, 'statut_label': statut,
    'participants': statut == 'BROUILLON' ? 0 : 10, 'questions_count': 2, 'conseil': points == 0 ? null : etatConseil ?? conseil('BROUILLON', proposer: true), 'questions': q ?? questions(voix: statut != 'BROUILLON', textes: statut == 'BROUILLON' ? null : ['Le trajet']), 'concernes': 40, 'budget_pret': budget,
  };
}

class ServeurSondages extends ServeurCoord {
  ServeurSondages(List<Json> l, {super.taches}) {
    poser(l);
    reponses['/points/moi/'] = {'gestionnaire': {'admin': true, 'gerer': true, 'super': false, 'cote': 'COORD', 'universite': ''}};
  }
  void poser(List<Json> l) {
    reponses.removeWhere((k, _) => k.startsWith('/sondages/admin/'));
    reponses['/sondages/admin/'] = {'sondages': l, 'scopes': {}, 'auditoires': [{'id': 7, 'name': 'L1 Économie · jour', 'university': 'UPC'}]};
    for (final s in l) {
      reponses['/sondages/admin/${s['id']}/'] = s;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  Serveur etudiant(Json s) => Serveur()
    ..reponses['/sondages/'] = {'sondages': [s]}
    ..reponses['/sondages/4/'] = s;
  const envoi = 'POST /sondages/4/repondre/';

  group('données', () {
    test('liens, droits, tâches et type de point', () {
      expect(adresseDe('#/sondages'), R.sondages);
      expect(adresseDe('#/sondages?id=4'), '/sondages/4');
      expect(adresseDe('#/sondages?id=../x'), R.sondages);
      expect(adresseDe('#/coord/sondages'), R.sondagesGestion);
      expect(adresseDe('#/coord/sondages?id=4'), '/coord/sondages/4');
      expect(accessible(const Utilisateur(id: 1, role: 'etudiant'), R.sondageGere('4')), isFalse);
      expect(accessible(const Utilisateur(id: 1, role: 'coordination'), R.sondageGere('4')), isTrue);
      for (final x in ['coord.sond.view', 'coord.sond.manage']) {
        expect(nomTache(x), isNot(x));
      }
      expect(nomMouvement('SONDAGE'), 'Sondage');
    });

    test('réponses : une seule remplace, « Autre » exclut les choix, plusieurs s’ajoutent', () {
      final s = Sondage(sondage()), r = Reponses();
      final [une, plusieurs] = s.questions;
      expect(r.vide, isTrue);
      r
        ..basculer(une, 11)
        ..basculer(une, 12);
      expect((r.choisi(une, 11), r.choisi(une, 12)), (false, true));
      r.basculerAutre(une);
      expect(r.choisi(une, 12), isFalse);
      expect(r.faute(une), isNotNull, reason: '« Autre » sans texte');
      r
        ..ecrire(une, '  Un peu ')
        ..basculer(plusieurs, 21)
        ..basculer(plusieurs, 23);
      expect(r.corps(s), {'reponses': [{'question': 1, 'choix': [], 'autre': 'Un peu'}, {'question': 2, 'choix': [21, 23], 'autre': ''}]});
      r.basculer(une, 11);
      expect(r.autreChoisi(une), isFalse);
      r.effacer();
      expect(r.vide, isTrue);
    });

    test('clos avant l’heure : la fin prévue n’est pas annoncée', () {
      expect(Sondage({'etat': 'clos', 'fin': iso(4)}).periode, '');
      expect(Sondage({'etat': 'clos', 'fin': iso(-1)}).periode, startsWith('Terminé le'));
      expect(Sondage({'etat': 'a_venir', 'debut': iso(1), 'fin': iso(4)}).periode, startsWith('Ouvre le'));
    });

    test('question : mêmes règles que le serveur', () {
      String? f(List<String> c, {bool autre = false}) => QuestionSaisie(enonce: 'Quoi ?', choix: c, autre: autre).fauteChoix;
      expect(f(['a']), isNotNull);
      expect(f(['a'], autre: true), isNull);
      expect(f([], autre: true), isNotNull);
      expect(f(['Oui', 'oui']), isNotNull);
      expect(f(['a', 'b']), isNull);
      expect(serrer('  a \n b '), 'a b');
    });
  });

  group('étudiant', () {
    testWidgets('menu, liste, puis réponse : corps exact, points gagnés, rien de gardé', (t) async {
      final s = etudiant(sondage());
      s.envois[envoi] = (_) {
        s.reponses['/sondages/4/'] = sondage(repondu: true);
        return {'points': 5, 'points_en_attente': 0};
      };
      await ouvrir(t, s, R.accueil);
      await t.tap(find.bySemanticsLabel('Ouvrir le menu'));
      await attendre(t);
      await toucher(t, 'Sondages');
      expect(vu('+5 point(s)'), findsOneWidget);
      await toucher(t, 'Répondre');
      await toucher(t, 'Envoyer mes réponses');
      expect(vu('Répondez à toutes les questions.'), findsOneWidget);
      expect(vu('Réponse obligatoire'), findsNWidgets(2));
      await toucher(t, 'Autre');
      await saisir(t, 'Votre réponse', 'Un secret');
      await toucher(t, 'Accueil');
      await toucher(t, 'Suivi');
      expect(contient('2 sur 2'), findsOneWidget);
      await toucher(t, 'Envoyer mes réponses');
      expect(s.corps[envoi], {'reponses': [{'question': 1, 'choix': [], 'autre': 'Un secret'}, {'question': 2, 'choix': [21, 22], 'autre': ''}]});
      expect(contient('Merci ! 5 point(s) de plus'), findsOneWidget);
      expect(contient('Un secret'), findsNothing);
      expect(vu('Envoyer mes réponses'), findsNothing);
      expect(coffre.secours, isEmpty, reason: 'aucune réponse ne reste sur le téléphone');
    });

    testWidgets('réponse perdue : la participation est reconnue, sans second envoi', (t) async {
      final s = etudiant(sondage(points: 0));
      s.envois[envoi] = (_) {
        s.reponses['/sondages/4/'] = sondage(points: 0, repondu: true);
        return null;
      };
      s.perdus.add(envoi);
      await ouvrir(t, s, R.sondage('4'));
      await toucher(t, 'Oui');
      await toucher(t, 'Accueil');
      await toucher(t, 'Envoyer mes réponses');
      expect(contient('Merci pour vos réponses.'), findsOneWidget);
      expect(s.journal.where((x) => x == envoi), hasLength(1));
    });

    testWidgets('panne sans enregistrement : les réponses restent à l’écran pour réessayer', (t) async {
      final s = etudiant(sondage())..envois[envoi] = (_) => (500, 'Panne');
      await ouvrir(t, s, R.sondage('4'));
      await toucher(t, 'Oui');
      await toucher(t, 'Accueil');
      await toucher(t, 'Envoyer mes réponses');
      expect(contient('Le serveur ne répond pas correctement'), findsOneWidget);
      s.envois[envoi] = (_) => {'points': 0, 'points_en_attente': 5};
      await toucher(t, 'Envoyer mes réponses');
      expect(contient('5 point(s) en attente du budget'), findsOneWidget);
    });

    testWidgets('déjà rempli ailleurs : ce second envoi n’est pas présenté comme compté', (t) async {
      final s = etudiant(sondage());
      s.envois[envoi] = (_) {
        s.reponses['/sondages/4/'] = sondage(repondu: true);
        return (409, 'Vous avez déjà répondu à ce sondage');
      };
      await ouvrir(t, s, R.sondage('4'));
      await toucher(t, 'Non');
      await toucher(t, 'Durée');
      await toucher(t, 'Envoyer mes réponses');
      expect(contient('Merci'), findsNothing);
      expect(vu('Vous avez déjà répondu à ce sondage'), findsOneWidget);
      expect(vu('Envoyer mes réponses'), findsNothing);
    });

    testWidgets('quitter avec des réponses en cours : confirmation', (t) async {
      final s = etudiant(sondage());
      await ouvrir(t, s, R.sondages);
      await toucher(t, 'Répondre');
      await toucher(t, 'Oui');
      await t.binding.handlePopRoute();
      await attendre(t);
      expect(vu('Quitter sans envoyer ?'), findsOneWidget);
      await toucher(t, 'Annuler');
      expect(vu('Envoyer mes réponses'), findsOneWidget);
      await t.binding.handlePopRoute();
      await attendre(t);
      await toucher(t, 'Quitter');
      expect(vu('Envoyer mes réponses'), findsNothing);
      expect(s.journal, isNot(contains(envoi)));
    });

    testWidgets('résultats à la clôture, sans les textes « Autre »', (t) async {
      await ouvrir(t, etudiant(sondage(etat: 'clos')), R.sondage('4'), mode: Brightness.dark);
      expect(vu('10 participant(s)'), findsOneWidget);
      expect(vu('6 voix · 60 %'), findsOneWidget);
      expect(vu('Autre'), findsOneWidget);
      expect(contient('Lire les réponses'), findsNothing);
      expect(vu('Envoyer mes réponses'), findsNothing);
    });

    testWidgets('à venir : pas de formulaire ; liste vide expliquée', (t) async {
      await ouvrir(t, etudiant(sondage(etat: 'a_venir')), R.sondage('4'));
      expect(vu('Ce sondage n’est pas encore ouvert.'), findsOneWidget);
      expect(vu('Envoyer mes réponses'), findsNothing);
      await ouvrir(t, Serveur()..reponses['/sondages/'] = {'sondages': []}, R.sondages);
      expect(vu('Aucun sondage pour le moment'), findsOneWidget);
    });
  });

  group('coordination', () {
    testWidgets('créer : contrôles, question rédigée, réponse perdue retrouvée', (t) async {
      final s = ServeurSondages([]);
      const creer = 'POST /sondages/admin/';
      s.envois[creer] = (c) {
        s.poser([gere(id: 9, titre: texte(c['titre']))]);
        return null;
      };
      s.perdus.add(creer);
      await ouvrir(t, s, R.accueil);
      await toucher(t, 'Plus');
      await toucher(t, 'Sondages');
      await toucher(t, 'Nouveau sondage');
      await toucher(t, 'Créer le brouillon');
      expect(vu('Donnez un titre au sondage.'), findsOneWidget);
      expect(vu('Ajoutez au moins une question.'), findsOneWidget);
      await saisir(t, 'Titre', ' Avis  cantine ');
      await toucher(t, 'Ajouter une question');
      await saisir(t, 'Votre question', 'Le repas est-il bon ?');
      await saisir(t, 'Réponse 1', 'Oui');
      await toucher(t, 'Ajouter la question');
      expect(vu('Écrivez au moins deux réponses.'), findsOneWidget);
      await saisir(t, 'Réponse 2', 'Non');
      await toucher(t, 'Plusieurs réponses');
      await toucher(t, 'Ajouter « Autre » à écrire');
      await toucher(t, 'Ajouter la question');
      expect(vu('1. Le repas est-il bon ?'), findsOneWidget);
      await toucher(t, 'Créer le brouillon');
      expect(s.corps[creer], {
        'titre': 'Avis cantine', 'description': '', 'scope': 'tous', 'scope_value': '', 'debut': null, 'fin': null, 'points': 0, 'resultats_direct': false,
        'questions': [{'texte': 'Le repas est-il bon ?', 'multiple': true, 'autre': true, 'choix': ['Oui', 'Non']}],
      });
      expect(s.journal.where((x) => x == creer), hasLength(1));
      expect(vu('Avis cantine'), findsWidgets, reason: 'la fiche du nouveau sondage s’ouvre');
      await passer(t);
    });

    testWidgets('sans points : publier, clore, lire les textes « Autre »', (t) async {
      final s = ServeurSondages([gere()]);
      Object? passe(String statut) {
        s.poser([gere(statut: statut)]);
        return s.reponses['/sondages/admin/4/'];
      }

      s.envois['POST /sondages/admin/4/publier/'] = (_) => passe('PUBLIE');
      s.envois['POST /sondages/admin/4/clore/'] = (_) => passe('CLOS');
      await ouvrir(t, s, R.sondagesGestion);
      await toucher(t, 'Votre avis sur les stages');
      await toucher(t, 'Publier');
      expect(contient('40 étudiant(s) seront prévenus'), findsOneWidget);
      await toucher(t, 'Publier');
      await passer(t);
      expect(vu('Modifier'), findsNothing);
      expect(vu('25\u00a0%'), findsOneWidget);
      await toucher(t, 'Clore et publier les résultats');
      await toucher(t, 'Clore');
      await passer(t);
      expect(vu('Annuler le sondage'), findsNothing);
      await toucher(t, 'Lire les réponses « Autre » (1)');
      expect(vu('Le trajet'), findsOneWidget);
    });

    testWidgets('avec des points : proposer au conseil, budget à compléter', (t) async {
      final s = ServeurSondages([gere(points: 5, budget: false)]);
      s.envois['POST /sondages/admin/4/publier/'] = (_) {
        s.poser([gere(points: 5, etatConseil: conseil('PROPOSE'))]);
        return s.reponses['/sondages/admin/4/'];
      };
      await ouvrir(t, s, R.sondageGere('4'));
      expect(contient('Aucun budget ouvert'), findsOneWidget);
      expect(vu('Publier'), findsNothing);
      await toucher(t, 'Proposer au conseil');
      await toucher(t, 'Proposer');
      expect(s.journal, contains('POST /sondages/admin/4/publier/'));
      expect(vu('Au conseil'), findsOneWidget);
      expect(vu('Donner mon accord'), findsNothing, reason: 'notre côté a déjà signé');
      await passer(t);
    });

    testWidgets('conseil : lire les questions, puis signer depuis la fiche', (t) async {
      final s = ServeurSondages([gere(points: 5, etatConseil: conseil('PROPOSE', signer: true))]);
      s.reponses['/points/gestion/conseil/'] = [{'type': 'sondage', 'libelle': 'Sondage', 'id': 4, 'titre': 'Votre avis sur les stages', 'detail': '5 points par réponse', 'le': iso(0), ...conseil('PROPOSE', signer: true)}];
      s.reponses['/points/gestion/focaux/'] = {};
      s.envois['POST /points/gestion/conseil/sondage/4/'] = (_) {
        s.poser([gere(points: 5, statut: 'PUBLIE', etatConseil: conseil('APPROUVE'))]);
        return {};
      };
      await ouvrir(t, s, R.pointsGestionOu('conseil'));
      await toucher(t, 'Lire les questions');
      expect(vu('1. Votre stage vous a-t-il aidé ?'), findsOneWidget);
      await toucher(t, 'Donner mon accord');
      await toucher(t, 'Donner mon accord');
      expect(s.corps['POST /points/gestion/conseil/sondage/4/'], {'action': 'accorder'});
      expect(vu('Ouvert'), findsOneWidget);
      expect(vu('10 participant(s)'), findsOneWidget);
      await passer(t);
    });

    testWidgets('modifier un brouillon : les questions gardent leur ordre choisi', (t) async {
      final s = ServeurSondages([gere()]);
      await ouvrir(t, s, R.sondageGere('4'));
      await toucher(t, 'Modifier');
      await toucher(t, 'Descendre');
      await toucher(t, 'Enregistrer');
      final c = s.corps['PUT /sondages/admin/4/']!;
      expect([for (final q in c['questions'] as List) (q as Map)['texte']], ['Que faut-il améliorer ?', 'Votre stage vous a-t-il aidé ?']);
      expect(jsonEncode(c['questions']), isNot(contains('voix')));
      await passer(t);
    });

    testWidgets('supprimer un brouillon : retour à la liste', (t) async {
      final s = ServeurSondages([gere()]);
      s.envois['DELETE /sondages/admin/4/'] = (_) {
        s.poser([]);
        return null;
      };
      await ouvrir(t, s, R.sondagesGestion);
      await toucher(t, 'Votre avis sur les stages');
      await toucher(t, 'Supprimer');
      await toucher(t, 'Supprimer');
      expect(vu('Aucun sondage pour le moment'), findsOneWidget);
      await passer(t);
    });

    testWidgets('consultation seule : aucun bouton d’action', (t) async {
      final s = ServeurSondages([gere()], taches: ['coord.sond.view']);
      await ouvrir(t, s, R.sondagesGestion);
      expect(vu('Nouveau sondage'), findsNothing);
      await toucher(t, 'Votre avis sur les stages');
      for (final x in ['Publier', 'Modifier', 'Supprimer']) {
        expect(vu(x), findsNothing);
      }
      expect(vu('1. Votre stage vous a-t-il aidé ?'), findsOneWidget);
    });
  });
}
