import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/actualites/actualites.dart';
import 'package:stepup_mobile/features/actualites/ecran_actualite.dart';
import 'package:stepup_mobile/features/agenda/vue_mois.dart';
import 'package:stepup_mobile/features/coordination/coordination.dart';
import 'package:stepup_mobile/features/coordination/ecran_pilotage.dart';
import 'package:stepup_mobile/features/cv/ecran_couleur.dart';
import 'package:stepup_mobile/features/cv/editeur.dart' show couleursCv;
import 'package:stepup_mobile/features/elections/ecran_election.dart';

import 'coordination_test.dart' show ServeurCoord;
import 'equipe_test.dart' show rdv;
import 'gestion_points_test.dart' show serveurGestion;
import 'organisations_test.dart' show serveurOrg;
import 'publication_test.dart' show ServeurPublication, geree;
import 'vie_etudiante_test.dart' hide main;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  group('règles', () {
    test('temps restant', () {
      final n = DateTime(2027, 1, 1, 8);
      expect(reste(DateTime(2027, 1, 3, 13), n), '2 j 5 h');
      expect(reste(DateTime(2027, 1, 1, 10, 20), n), '2 h 20 min');
      expect(reste(DateTime(2027, 1, 1, 8, 7), n), '7 min');
      expect(reste(DateTime(2027, 1, 1, 8, 0, 20), n), 'moins d’une minute');
      expect(reste(DateTime(2026), n), '');
    });
    test('couleur : code lu, trop claire refusée', () {
      expect(codeCouleur(lireCouleur(' 1F7AE0 ')!), '#1f7ae0');
      expect(lireCouleur('#12345'), isNull);
      expect(tropClaire(lireCouleur('#ffee00')!), isTrue);
      expect(couleursCv.where((x) => tropClaire(lireCouleur(x)!)), isEmpty);
    });
    test('à lire aussi : le même thème d’abord, sans brouillon ni l’actualité ouverte', () {
      Actualite a(int id, String c, {bool brouillon = false}) => Actualite({'srv': id, 'category': c, 'status': brouillon ? 'brouillon' : 'publie', 'body': ''});
      final n = a(1, 'success');
      expect(aLireAussi(n, [n, a(2, 'sondage'), a(3, 'success', brouillon: true), a(4, 'success'), a(5, 'sondage'), a(6, 'sondage')]).map((x) => x.id), [4, 2, 5]);
      expect(Actualite({'body': List.filled(500, 'mot').join(' ')}).minutes, 3);
      expect(n.minutes, 1);
    });
    test('inscriptions : par jour, puis par semaine, sans rien perdre', () {
      final s = [for (var i = 0; i < 90; i++) (DateTime(2026, 10, 1 + i), DateTime(2026, 10, 1 + i), 1)];
      expect(regrouper(s, 7), hasLength(7));
      final l = regrouper(s, 90);
      expect(l, hasLength(13));
      expect(l.fold(0, (n, x) => n + x.$3), 90);
      expect(l.last.$2, s.last.$2);
      expect(regrouper(const [], 30), isEmpty);
    });
  });

  testWidgets('calendrier : le prochain jour occupé est ouvert, on change de mois et de jour', (t) async {
    final s = serveurGestion(role: 'coordination');
    s.reponses['/jobs/sync/'] = {'offers': [], 'applications': [], 'appointments': [rdv(1), rdv(2, jours: 3), rdv(3, jours: -4)]};
    await ouvrir(t, s, R.agendaCoord);
    await t.tap(find.text('Calendrier'));
    await attendre(t);
    expect(find.byType(VueMois), findsOneWidget);
    await approcher(t, find.text('Grâce Mbuyi'));
    expect(find.text('Grâce Mbuyi'), findsOneWidget);
    await remonter(t);
    await t.tap(find.bySemanticsLabel('Mois suivant'));
    await t.tap(find.bySemanticsLabel('Mois suivant'));
    await attendre(t);
    await t.tap(find.descendant(of: find.byType(VueMois), matching: find.text('15')));
    await attendre(t);
    expect(vu('Aucun rendez-vous ce jour-là.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('élection : compte à rebours, étapes, puis photos des résultats', (t) async {
    final s = Serveur();
    await ouvrir(t, s, R.election('3'));
    expect(vu('Clôture du vote dans'), findsOneWidget);
    expect(contient('23 h'), findsOneWidget);
    expect(find.byType(LigneEtape, skipOffstage: false), findsNWidgets(4));
    s.reponses['/elections/3/'] = election(phase: 'resultats', resultats: [{'title': 'Président(e)', 'seats': 1, 'blank': 0, 'tie': false, 'candidates': [{'id': 100, 'name': 'Aline Mukendi', 'votes': 3, 'share': 60.0, 'elected': true}, {'id': 101, 'name': 'Jonas Kabeya', 'votes': 2, 'share': 40.0, 'elected': false}]}]);
    await ouvrir(t, s, R.election('3'));
    expect(find.byType(CompteARebours, skipOffstage: false), findsNothing);
    await approcher(t, find.byType(PhotoCandidat));
    expect(find.byType(PhotoCandidat, skipOffstage: false), findsNWidgets(2));
  });

  testWidgets('créer une élection : les conditions partent avec le poste', (t) async {
    final s = ServeurPublication()..elire(geree(), liste: false);
    s.envois['POST /elections/admin/'] = (_) => {'id': 3};
    await ouvrir(t, s, R.electionsGestion);
    await toucher(t, 'Nouvelle élection');
    await saisir(t, 'Titre', 'Délégués 2027');
    final f = find.byWidgetPredicate((w) => w is Champ && w.libelle == 'Conditions pour être candidat');
    await approcher(t, f);
    await t.enterText(find.descendant(of: f.first, matching: find.byType(EditableText)), 'Être en L2');
    await toucher(t, 'Créer l’élection');
    final l = s.corps['POST /elections/admin/']!['posts'] as List;
    expect(l.first['conditions'], 'Être en L2');
    expect(l.last.containsKey('conditions'), isFalse);
    await passer(t);
  });

  testWidgets('actualité : auteur, temps de lecture, à lire aussi', (t) async {
    final s = Serveur();
    s.reponses['/news/sync/'] = {'news': [actualite()..['author'] = 'Coordination STEP-Up', {...actualite(), 'id': 'sn-8', 'srv': 8, 'title': 'Concours national'}], 'can_publish': false};
    s.envois['POST /news/7/'] = (_) => {'news': liste(objet(s.reponses['/news/sync/'])['news']).first};
    await ouvrir(t, s, R.actualite('7'));
    expect(contient('Coordination STEP-Up'), findsOneWidget);
    expect(contient('1 min de lecture'), findsOneWidget);
    await toucher(t, 'Concours national');
    expect(s.journal, contains('GET /news/8/comments/'));
  });

  testWidgets('couleur libre : choisie au code, une couleur trop claire est refusée', (t) async {
    String? rendu;
    await t.pumpWidget(MaterialApp(theme: theme(Brightness.light), home: Builder(builder: (c) => TextButton(onPressed: () async => rendu = await Navigator.of(c).push<String>(MaterialPageRoute(builder: (_) => const EcranCouleur(Color(0xff533afd)))), child: const Text('ouvrir')))));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    await saisir(t, 'Code de la couleur', '#ffee00');
    expect(contient('Trop claire'), findsOneWidget);
    await t.tap(find.text('Utiliser cette couleur'));
    await t.pumpAndSettle();
    expect(rendu, isNull);
    await saisir(t, 'Code de la couleur', '0f7b4f');
    await t.tap(find.text('Utiliser cette couleur'));
    await t.pumpAndSettle();
    expect(rendu, '#0f7b4f');
  });

  testWidgets('entreprise : graphiques, calendrier et recherche dans les échanges', (t) async {
    final s = serveurOrg('entreprise');
    await ouvrir(t, s, R.pro);
    await approcher(t, find.byType(Colonnes));
    expect(find.byType(Colonnes), findsOneWidget);
    await ouvrir(t, s, R.proAgenda);
    await t.tap(find.text('Calendrier'));
    await attendre(t);
    expect(find.byType(VueMois), findsOneWidget);
    await ouvrir(t, s, R.proFils);
    await saisir(t, 'Rechercher', 'zzz');
    expect(vu('Aucun résultat'), findsOneWidget);
    final n = liste(objet(s.reponses['/stages/sync/'])['threads']).length;
    expect(vu('Tous ($n)'), findsOneWidget);
  });

  testWidgets('équipe : tout cocher un domaine', (t) async {
    final s = serveurGestion(role: 'coordination');
    await ouvrir(t, s, R.equipe);
    await t.tap(find.text('Inviter un membre'));
    await attendre(t);
    await approcher(t, find.text('Tout cocher'));
    await toucher(t, 'Tout cocher');
    await approcher(t, find.text('Tout décocher'));
    expect(find.text('Tout décocher'), findsOneWidget);
  });

  testWidgets('demandes d’activation : une seule université', (t) async {
    final s = ServeurCoord();
    Json d(String u) => {'kind': 'stage', 'key': u, 'label': 'Stages $u', 'university': u, 'since': iso(-2), 'students': [{'name': 'Grâce', 'email': '', 'telephone': '', 'matricule': ''}]};
    s.reponses['/campagnes/activation/admin/'] = {'open': [d('UPC'), d('ISP Gombe')], 'done': []};
    await ouvrir(t, s, R.activations);
    await toucher(t, 'Toutes les universités');
    await toucher(t, 'UPC');
    expect(find.text('Stages UPC'), findsOneWidget);
    expect(find.text('Stages ISP Gombe'), findsNothing);
  });
}
