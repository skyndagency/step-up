import 'package:flutter_test/flutter_test.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';

import 'gestion_points_test.dart' show serveurGestion;
import 'vie_etudiante_test.dart' hide main;

Json signalement({bool suspendable = false}) => {
      'id': 5, 'type': 'message', 'type_label': 'Message', 'motif': 'arnaque', 'motif_label': 'Arnaque ou demande d’argent', 'detail': 'Il insiste.', 'extrait': 'Envoie-moi 20 dollars.', 'statut': 'ouvert', 'statut_label': 'À traiter', 'note': '', 'cree_le': iso(-1), 'traite_le': null, 'traite_par': '',
      'auteur': 'Grâce Mbuyi', 'cible': 'Paul Tshala', 'cible_role': 'Étudiant', 'cible_matricule': 'ETU-26-1111111-A', 'cible_statut': 'actif', 'recus': 2, 'traitable': true, 'suspendable': suspendable,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  testWidgets('signaler un message : une raison est demandée, puis tout part ensemble', (t) async {
    final s = Serveur();
    s.envois['POST /moderation/signaler/'] = (c) => {'ok': true, 'bloque': c['bloquer']};
    await ouvrir(t, s, R.messages);
    await toucher(t, 'Horaire 1');
    await toucher(t, 'Signaler');
    await t.tap(find.text('Envoyer le signalement'));
    await attendre(t);
    expect(find.text('Choisissez une raison.'), findsOneWidget);
    await toucher(t, 'Autre raison');
    await t.tap(find.text('Envoyer le signalement'));
    await attendre(t);
    expect(s.corps.containsKey('POST /moderation/signaler/'), isFalse);
    await remonter(t);
    await toucher(t, 'Arnaque ou demande d’argent');
    await approcher(t, find.textContaining('Bloquer aussi'));
    await t.ensureVisible(find.textContaining('Bloquer aussi'));
    await attendre(t);
    await t.tap(find.textContaining('Bloquer aussi'));
    await attendre(t);
    await t.tap(find.text('Envoyer le signalement'));
    await attendre(t);
    expect(s.corps['POST /moderation/signaler/'], {'type': 'message', 'id': 1, 'motif': 'arnaque', 'detail': '', 'bloquer': true});
    expect(find.text('Signalement envoyé. Cette personne est bloquée.'), findsOneWidget);
  });

  testWidgets('bloquer après confirmation, puis débloquer', (t) async {
    final s = Serveur();
    s.reponses['/moderation/blocages/'] = {'blocages': [{'id': 8, 'nom': 'Aline Mukendi', 'cree_le': iso(0)}]};
    await ouvrir(t, s, R.messages);
    await toucher(t, 'Horaire 1');
    await toucher(t, 'Bloquer');
    expect(s.corps, isNot(contains('POST /moderation/blocages/')));
    await t.tap(find.text('Bloquer').last);
    await attendre(t);
    expect(s.corps['POST /moderation/blocages/'], {'type': 'message', 'id': 1});
  });

  testWidgets('coordination : retirer avec une remarque, classer ; suspendre réservé à l’administrateur', (t) async {
    final s = serveurGestion(role: 'coordination');
    s.reponses['/moderation/signalements/'] = {'signalements': [signalement()], 'ouverts': 1};
    await ouvrir(t, s, R.signalements);
    expect(contient('Envoie-moi 20 dollars.'), findsOneWidget);
    expect(vu('Suspendre le compte'), findsNothing);
    await toucher(t, 'Retirer le contenu');
    await toucher(t, 'Demande d’argent interdite sur STEP-Up.');
    await t.tap(find.text('Retirer le contenu').last);
    await attendre(t);
    expect(s.corps['POST /moderation/signalements/5/'], {'action': 'retirer', 'note': 'Demande d’argent interdite sur STEP-Up.'});
    await passer(t);
    await toucher(t, 'Classer sans suite');
    await t.tap(find.text('Classer'));
    await attendre(t);
    expect(s.corps['POST /moderation/signalements/5/']!['action'], 'classer');
  });

  testWidgets('administrateur : suspendre le compte signalé', (t) async {
    final s = serveurGestion();
    s.reponses['/moderation/signalements/'] = {'signalements': [signalement(suspendable: true)], 'ouverts': 1};
    await ouvrir(t, s, R.signalements);
    await toucher(t, 'Suspendre le compte');
    expect(s.corps, isEmpty);
    await t.tap(find.text('Suspendre le compte').last);
    await attendre(t);
    expect(s.corps['POST /moderation/signalements/5/']!['action'], 'suspendre');
  });
}
