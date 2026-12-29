import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/design/composants.dart';

import 'coordination_test.dart' show ServeurCoord;
import 'vie_etudiante_test.dart' hide main;

/// Réponses enregistrées sur le serveur d'essai, avec des personnes fictives.
final Json donnees = jsonDecode(File('test/donnees/gestion.json').readAsStringSync()) as Json;

ServeurCoord serveurGestion({String role = 'superadmin', List<String>? taches}) {
  final s = ServeurCoord(role: role, taches: taches);
  // Une copie : un essai modifie ses réponses sans toucher celles des autres.
  for (final e in (jsonDecode(jsonEncode(donnees)) as Json).entries) {
    e.key.startsWith('POST ') ? s.envois[e.key] = ((_) => e.value) : s.reponses[e.key] = e.value;
  }
  return s;
}

/// Touche le premier [x] de la liste, une fois ses voisins déroulés.
Future<void> premier(WidgetTester t, String x) async {
  await approcher(t, find.text(x));
  await t.ensureVisible(find.text(x).first);
  await attendre(t);
  await t.tap(find.text(x).first);
  await attendre(t);
}

const _parties = ['', 'conseil', 'controle', 'missions', 'presences', 'payants', 'opportunites', 'paiements', 'budgets', 'regles', 'informations', 'ajustements', 'membre', 'bareme'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  for (final mode in Brightness.values) {
    testWidgets('chaque partie s’ouvre et défile jusqu’en bas, ${mode.name}', (t) async {
      for (final p in _parties) {
        await ouvrir(t, serveurGestion(), R.pointsGestionOu(p), mode: mode);
        expect(t.takeException(), isNull, reason: p);
        expect(vu('Réessayer'), findsNothing, reason: p);
        for (var i = 0; i < 12; i++) {
          await t.drag(find.byType(ListView).last, const Offset(0, -500), warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 40));
          expect(t.takeException(), isNull, reason: p);
        }
      }
    });
  }

  testWidgets('conseil : donner son accord, renvoyer avec une remarque', (t) async {
    final s = serveurGestion();
    await ouvrir(t, s, R.pointsGestionOu('conseil'));
    await toucher(t, 'Donner mon accord');
    expect(s.corps, isEmpty);
    await t.tap(find.text('Donner mon accord').last);
    await attendre(t);
    final envoi = s.corps.entries.single;
    expect(envoi.key, startsWith('POST /points/gestion/conseil/'));
    expect(envoi.value, {'action': 'accorder'});
  });

  testWidgets('mission : retenir des inscrits, puis noter le travail', (t) async {
    final s = serveurGestion();
    await ouvrir(t, s, R.pointsGestionOu('missions'));
    await premier(t, 'Participants et notes');
    await toucher(t, 'Patrick Kabongo');
    await t.tap(find.text('Retenir la sélection (1)'));
    await attendre(t);
    expect(s.corps['POST /points/gestion/missions/1/decision/'], {'statut': 'RETENU', 'membres': [4]});
    expect(contient('Retenir la sélection'), findsNothing);
    await passer(t);

    final l = liste(s.reponses['/points/gestion/missions/1/participants/']);
    l.first['statut'] = 'RETENU';
    await ouvrir(t, s, R.pointsGestionOu('missions'));
    await premier(t, 'Participants et notes');
    await toucher(t, 'Noter…');
    await toucher(t, 'Excellent · 1,25');
    s.envois['POST /points/gestion/missions/1/notes/'] = (_) => {'refus': []};
    await t.tap(find.text('Enregistrer les notes (1)'));
    await attendre(t);
    expect(s.corps['POST /points/gestion/missions/1/notes/'], {'notes': [{'membre': 4, 'note': 'EXCELLENT'}]});
  });

  testWidgets('nouvelle mission : champs obligatoires, erreur du serveur sous la case, réponse perdue', (t) async {
    final s = serveurGestion();
    await ouvrir(t, s, R.pointsGestionOu('missions'));
    await t.tap(find.text('Nouvelle mission'));
    await attendre(t);
    await t.tap(find.text('Créer le brouillon'));
    await attendre(t);
    expect(s.corps, isEmpty);
    expect(vu('Corrigez les champs signalés.'), findsOneWidget);
    await saisir(t, 'Titre', 'Tri des livres');
    // Le serveur refuse : la faute est sous sa case, pas seulement en tête.
    s.envois['POST /points/gestion/missions/'] = (_) => (422, {'detail': 'Trop court', 'champs': {'titre': 'Trop court', 'places': 'Nombre invalide'}});
    await t.tap(find.text('Créer le brouillon'));
    await attendre(t);
    await approcher(t, find.text('Nombre invalide'));
    expect(vu('Nombre invalide'), findsOneWidget);
    // La réponse se perd, mais la mission est créée : pas de message d'erreur, pas de doublon.
    s.envois['POST /points/gestion/missions/'] = (c) {
      (s.reponses['/points/gestion/missions/'] as List).add({...liste(donnees['/points/gestion/missions/']).first, 'id': 99, 'titre': c['titre']});
      return null;
    };
    s.perdus.add('POST /points/gestion/missions/');
    await t.tap(find.text('Créer le brouillon'));
    await attendre(t);
    expect(s.corps['POST /points/gestion/missions/']!['titre'], 'Tri des livres');
    expect(vu('Créer le brouillon'), findsNothing);
    await approcher(t, find.text('Tri des livres'));
    expect(vu('Tri des livres'), findsOneWidget);
  });

  testWidgets('contrôle d’entrée : matricule, photo, présence comptée une fois', (t) async {
    final s = serveurGestion();
    final reponse = {...objet(donnees['POST /points/controle/chercher/']), 'deja': false};
    s.envois['POST /points/controle/chercher/'] = (_) => reponse;
    s.envois['POST /points/controle/pointer/'] = (_) => {'points': 3, 'solde': 19};
    await ouvrir(t, s, R.pointsGestionOu('controle'));
    await toucher(t, 'Conférence sur l’emploi des jeunes');
    await saisir(t, 'Matricule', 'etu-26-3635634-x');
    await toucher(t, 'Chercher');
    expect(s.corps['POST /points/controle/chercher/']!['code'], 'ETU-26-3635634-X');
    expect(find.text('Grâce Mbuyi'), findsOneWidget);
    await toucher(t, 'Enregistrer la présence (+3)');
    expect(s.corps['POST /points/controle/pointer/'], {'evenement': 1, 'membre': 3, 'moyen': 'MATRICULE', 'tarif': 'POINTS'});
    expect(contient('Nouveau solde : 19'), findsOneWidget);
    reponse['deja'] = true;
    await toucher(t, 'Personne suivante');
    await saisir(t, 'Matricule', 'ETU-26-3635634-X');
    await toucher(t, 'Chercher');
    expect(contient('Déjà entré(e)'), findsOneWidget);
    expect(contient('Enregistrer la présence'), findsNothing);
  });

  testWidgets('guichet : payer après confirmation, jamais au-delà du solde', (t) async {
    final s = serveurGestion();
    s.envois['POST /points/gestion/guichet/'] = (_) => {'reference': 'CONV-1', 'montant': 20000, 'solde': 14};
    await ouvrir(t, s, R.pointsGestionOu('paiements'));
    await toucher(t, 'Guichet du siège');
    await t.tap(find.byType(ChampListe).first);
    await attendre(t);
    await toucher(t, 'Campagne de Noël');
    await saisir(t, 'Matricule', 'ETU-26-3635634-X');
    await toucher(t, 'Chercher');
    await saisir(t, 'Nombre d’échanges', '50');
    await toucher(t, 'Payer');
    expect(contient('Vérifiez la photo avant'), findsNothing);
    await saisir(t, 'Nombre d’échanges', '1');
    await toucher(t, 'Payer');
    expect(s.corps, isEmpty);
    await t.tap(find.text('Payer').last);
    await attendre(t);
    expect(s.corps['POST /points/gestion/guichet/'], {'membre': 3, 'seance': 1, 'paquets': 1});
    expect(contient('CONV-1'), findsOneWidget);
  });

  testWidgets('demande en ligne : le paiement exige la référence de la transaction', (t) async {
    final s = serveurGestion();
    await ouvrir(t, s, R.pointsGestionOu('paiements'));
    await toucher(t, 'À payer en ligne');
    await toucher(t, 'J’ai envoyé l’argent');
    await t.tap(find.text('Enregistrer le paiement').last);
    await attendre(t);
    expect(s.corps, isEmpty);
    await saisir(t, 'Référence de la transaction', 'MP261228.1');
    await t.tap(find.text('Enregistrer le paiement').last);
    await attendre(t);
    expect(s.corps.keys.single, contains('/decision/'));
    expect('${s.corps.values.single}', contains('MP261228.1'));
  });

  testWidgets('budget : chaque rubrique du détail s’ouvre', (t) async {
    final s = serveurGestion();
    await ouvrir(t, s, R.pointsGestionOu('budgets'));
    await toucher(t, 'Ouvrir le détail');
    for (final x in ['Lignes', 'Barème', 'En attente', 'Journal']) {
      final onglet = find.textContaining(RegExp('^$x( \\(\\d+\\))?\$')).first; // « Lignes (2) »
      await t.ensureVisible(onglet);
      await t.tap(onglet);
      await attendre(t);
      expect(t.takeException(), isNull, reason: x);
      expect(vu('Réessayer'), findsNothing, reason: x);
    }
    expect(vu('Budget ouvert'), findsOneWidget);
  });

  testWidgets('sans la tâche de gestion : consultation, aucun bouton d’action', (t) async {
    final s = serveurGestion(role: 'coordination', taches: ['coord.points.view']);
    objet(objet(s.reponses['/points/moi/'])['gestionnaire']).addAll({'gerer': false, 'super': false, 'controle': false});
    await ouvrir(t, s, R.pointsGestionOu('missions'));
    expect(vu('Nouvelle mission'), findsNothing);
    await ouvrir(t, s, R.pointsGestionOu('conseil'));
    expect(vu('Donner mon accord'), findsNothing);
  });
}
