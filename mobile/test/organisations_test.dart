import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/design/composants.dart' show EcranListe;
import 'package:stepup_mobile/features/coordination/equipe.dart';
import 'package:stepup_mobile/features/entree/ecran_invitation.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';
import 'package:stepup_mobile/features/organisation/ecran_planifier.dart';
import 'package:stepup_mobile/features/organisation/organisation.dart';

import 'gestion_points_test.dart' show premier;
import 'vie_etudiante_test.dart' hide main;

/// Réponses du vrai serveur (backend/jobs, stages, accounts), relevées sur une base d'essai.
final Json _donnees = jsonDecode(File('test/donnees/organisations.json').readAsStringSync()) as Json;

Serveur serveurOrg(String role, {List<String>? taches}) {
  final s = Serveur();
  for (final e in (jsonDecode(jsonEncode(_donnees[role])) as Json).entries) {
    e.key == 'moi' ? s.moi = {...e.value as Json, if (taches != null) ...{'team_of': 99, 'tasks': taches}} : s.reponses[e.key] = e.value;
  }
  return s;
}

Future<void> derouler(WidgetTester t, String ou) async {
  expect(t.takeException(), isNull, reason: ou);
  // Seulement l'écran ouvert : l'accueil resté derrière peut manquer de réponses.
  expect(find.text('Réessayer'), findsNothing, reason: ou);
  for (var i = 0; i < 8; i++) {
    final l = find.byType(ListView);
    if (l.evaluate().isEmpty) break;
    await t.drag(l.last, const Offset(0, -500), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 40));
    expect(t.takeException(), isNull, reason: ou);
  }
}

Future<void> toucherPremier(WidgetTester t, String x) => premier(t, x);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  group('règles', () {
    AsyncValue<Utilisateur?> u(String role, {bool complet = true}) => AsyncData(Utilisateur(id: 1, role: role, profilComplet: complet));
    test('chaque espace reste chez lui', () {
      for (final role in ['entreprise', 'universite']) {
        expect(aiguiller(u(role), R.accueil), R.pro);
        expect(aiguiller(u(role), R.proOffres), isNull);
        expect(aiguiller(u(role), R.messages), isNull);
        expect(aiguiller(u(role), R.profil), isNull);
        expect(aiguiller(u(role), R.scanner), R.pro);
        expect(aiguiller(u(role, complet: false), R.pro), R.web);
      }
      expect(aiguiller(u('etudiant'), R.pro), R.accueil);
      expect(aiguiller(u('coordination'), R.pro), R.coord);
    });
    test('une notification ouvre la page de l’espace', () {
      const e = Utilisateur(id: 1, role: 'entreprise'), g = Utilisateur(id: 1, role: 'etudiant');
      expect(adresseDe('#/candidatures?id=3', e), R.proCandidatures);
      expect(adresseDe('#/candidatures?id=3', g), R.emplois);
      expect(adresseDe('#/stages/messages', e), R.proFils);
      expect(adresseDe('#/universite/cotations?tab=rect', const Utilisateur(id: 1, role: 'universite')), R.proCotations);
      expect(adresseDe('#/profil', e), R.profil);
    });
    test('un lien ouvert avant la connexion attend la personne', () {
      final l = Liens();
      expect(l.diriger(const AsyncLoading(), Uri.parse('https://stepup.oyobiso.org/c/CAMP1'), '/c/CAMP1'), R.demarrage);
      expect(l.diriger(const AsyncData(null), Uri.parse('/'), '/'), R.rejoindre('CAMP1'));
      expect(l.diriger(const AsyncData(null), Uri.parse(R.rejoindre('CAMP1')), R.rejoindre('CAMP1')), isNull);
      expect(l.diriger(const AsyncData(null), Uri.parse(R.connexion), R.connexion), isNull);
      expect(l.diriger(u('etudiant', complet: false), Uri.parse(R.bienvenue), R.bienvenue), R.completer);
      expect(l.diriger(u('etudiant'), Uri.parse(R.completer), R.completer), R.campagne('CAMP1'));
      expect(l.diriger(u('etudiant'), Uri.parse(R.accueil), R.accueil), isNull);
      // Une organisation déjà inscrite rejoint aussi la campagne qui la concerne, et le lien n'y revient pas.
      expect(l.diriger(u('entreprise'), Uri.parse('/c/CAMP1'), '/c/CAMP1'), R.campagne('CAMP1'));
      expect(l.diriger(u('entreprise'), Uri.parse(R.pro), R.pro), isNull);
      expect(l.diriger(const AsyncData(null), Uri.parse('/i/abc'), '/i/abc'), '${R.invitation}?t=abc');
      expect(l.diriger(u('entreprise'), Uri.parse('/i/abc'), '/i/abc'), R.pro);
    });
    test('jeton d’invitation', () {
      final j = 'a1' * 24;
      expect(jetonDe('https://stepup.oyobiso.org/app.html#/invitation?t=$j'), j);
      expect(jetonDe(' https://stepup.oyobiso.org/i/$j '), j);
      expect(jetonDe(j), j);
      expect(jetonDe('bonjour'), '');
    });
    test('mention, heures', () {
      expect([for (final n in [18.0, 16.0, 14.0, 10.0, 9.5]) mentionDe(n)], ['La plus grande distinction', 'Grande distinction', 'Distinction', 'Satisfaction', 'Ajourné']);
      expect(enHeure(enMinutes('07:15') + 45), '08:00');
    });
    test('équipe : chaque tâche a un nom, chaque fonction reste dans le catalogue', () {
      for (final role in ['entreprise', 'universite']) {
        final d = Equipe(objet(objet(_donnees[role])['/auth/team/']));
        expect(d.catalogue, isNotEmpty);
        for (final x in d.catalogue) {
          expect(nomTache(x), isNot(x), reason: x);
        }
        for (final f in fonctions(role, d.catalogue)) {
          expect(f.taches, isNotEmpty, reason: f.id);
          expect(d.catalogue.toSet().containsAll(f.taches), isTrue, reason: f.id);
        }
      }
    });
  });

  for (final mode in Brightness.values) {
    testWidgets('chaque écran s’ouvre et défile, ${mode.name}', (t) async {
      for (final (role, lieux) in [
        ('entreprise', [R.pro, R.proOffres, R.proCandidatures, R.proAgenda, R.proStagiaires, R.proFils, R.proEquipe, R.profil, R.valve]),
        ('universite', [R.pro, R.proCodes, R.proCotations, R.proFils, R.proEquipe, R.profil, R.valve]),
        ('superadmin', [R.utilisateurs, R.securite, R.journal, R.profil]),
      ]) {
        for (final l in lieux) {
          await ouvrir(t, serveurOrg(role), l, mode: mode);
          await derouler(t, '$role $l');
        }
      }
    });
  }

  testWidgets('entreprise : examiner, convoquer sans chevaucher, ne pas retenir', (t) async {
    final s = serveurOrg('entreprise');
    final a = liste(objet(s.reponses['/jobs/sync/'])['applications']).firstWhere((x) => objet(x['_student'])['prenom'] == 'Grâce'), chemin = 'POST /jobs/candidatures/${a['srv']}/';
    await ouvrir(t, s, R.proCandidatures);
    await toucher(t, 'Grâce Mbuyi');
    expect(contient('Bon dossier.'), findsWidgets);
    expect(contient('interne'), findsNothing);
    await derouler(t, 'dossier');
    await t.tap(find.text('Mettre en examen'));
    await attendre(t);
    expect(s.corps[chemin], {'action': 'ent', 'status': 'examen', 'message': ''});
    await passer(t);
    await t.tap(find.text('Convoquer à un entretien'));
    await attendre(t);
    await t.tap(find.text('Envoyer l’invitation'));
    await attendre(t);
    expect(find.text('Indiquez l’adresse précise du rendez-vous.'), findsOneWidget);
    await saisir(t, 'Adresse précise', '12, avenue de la Paix');
    await toucher(t, 'Utiliser le texte proposé');
    s.corps.clear();
    await t.tap(find.text('Envoyer l’invitation'));
    await attendre(t);
    final c = objet(s.corps[chemin]), r = objet(c['appointment']);
    expect(c['status'], 'entretien');
    expect((r['start'], r['end'], r['mode'], r['contact']), ('10:00', '10:45', 'site', 'Béatrice Lukusa'));
    await passer(t);
    await t.tap(find.text('Ne pas retenir'));
    await attendre(t);
    await t.tap(find.text('Confirmer et prévenir'));
    await attendre(t);
    expect(objet(s.corps[chemin])['status'], 'non_retenue');
  });

  testWidgets('entreprise : un créneau pris bloque l’envoi', (t) async {
    final s = serveurOrg('entreprise'), j = objet(s.reponses['/jobs/sync/']);
    final a = liste(j['applications']).firstWhere((x) => objet(x['_student'])['prenom'] == 'Grâce');
    final d = DateTime.now(), n = DateTime(d.year, d.month, d.day + 1), jour = n.weekday == DateTime.sunday ? DateTime(n.year, n.month, n.day + 1) : n;
    j['busy'] = [{...liste(j['busy']).first, 'date': jour.toIso8601String().substring(0, 10)}];
    await ouvrir(t, s, R.proCandidatures);
    await toucher(t, 'Grâce Mbuyi');
    await t.tap(find.text('Convoquer à un entretien'));
    await attendre(t);
    await approcher(t, contient('Créneau déjà pris'));
    expect(contient('Créneau déjà pris de 10:00 à 10:45'), findsOneWidget);
    await t.tap(find.text('Envoyer l’invitation'));
    await attendre(t);
    expect(s.corps.containsKey('POST /jobs/candidatures/${a['srv']}/'), isFalse);
  });

  testWidgets('entreprise : publier demande une offre complète, un brouillon non', (t) async {
    final s = serveurOrg('entreprise');
    await ouvrir(t, s, R.proOffres);
    expect(find.text('Assistant comptable'), findsOneWidget);
    await t.tap(find.text('Nouvelle offre'));
    await attendre(t);
    await saisir(t, 'Titre du poste', 'Magasinier');
    await t.tap(find.text('Publier l’offre'));
    await attendre(t);
    expect(contient('description (50 caractères minimum)'), findsOneWidget);
    expect(s.corps, isEmpty);
    await t.tap(find.text('Enregistrer le brouillon'));
    await attendre(t);
    final c = objet(s.corps['POST /jobs/offres/']);
    expect((c['titre'], c['publish'], c['ville'], c.containsKey('srv')), ('Magasinier', false, 'Kinshasa', false));
  });

  testWidgets('entreprise : noter, envoyer le lot, demander une rectification', (t) async {
    final s = serveurOrg('entreprise');
    await ouvrir(t, s, R.proStagiaires);
    expect(find.text('Accueillir ce stagiaire'), findsOneWidget);
    await toucher(t, 'Envoyer les cotations prêtes (1)');
    await t.tap(find.text('Envoyer').last);
    await attendre(t);
    expect((s.corps['POST /stages/lot/']!['ids'] as List).length, 1);
    await passer(t);
    final st = liste(objet(s.reponses['/stages/sync/'])['internships']);
    final fait = st.firstWhere((x) => x['intitule'] == 'Comptabilité générale'), libre = st.firstWhere((x) => x['intitule'] == 'Contrôle interne');
    await saisir(t, 'Rechercher un stagiaire', 'controle');
    await toucher(t, 'Grâce Mbuyi');
    await t.tap(find.text('Noter ce stage'));
    await attendre(t);
    await t.tap(find.text('Enregistrer'));
    await attendre(t);
    expect(find.text('Donnez une note à chaque critère.'), findsOneWidget);
    for (final (rang, note) in [(0, '7.5'), (1, '6'), (2, '3')]) {
      expect(rang, lessThan(3));
      await toucherPremier(t, 'Choisir');
      await approcher(t, contient('$note/'));
      await t.tap(contient('$note/').last);
      await attendre(t);
    }
    expect(contient('16.5/20'), findsOneWidget);
    expect(find.text('Grande distinction'), findsOneWidget);
    await t.tap(find.text('Enregistrer'));
    await attendre(t);
    final n = objet(s.corps['POST /stages/cotation/']);
    expect(n['id'], libre['id']);
    expect(n['scores'], {'savoir_etre': 7.5, 'competences': 6.0, 'initiative': 3.0});
    expect(fait['cotation']['status'], 'transmitted_locked');
  });

  testWidgets('entreprise : un membre ne voit que ses tâches', (t) async {
    final s = serveurOrg('entreprise', taches: ['ent.stag.view', 'ent.stag.cotation']);
    await ouvrir(t, s, R.pro);
    expect(vu('Candidatures'), findsNothing);
    expect(vu('Stagiaires'), findsWidgets);
    expect(s.journal, isNot(contains('GET /jobs/sync/')));
    await t.tap(find.text('Plus'));
    await attendre(t);
    expect(vu('Équipe'), findsNothing);
    expect(vu('Mes offres'), findsNothing);
  });

  testWidgets('échanges : lire puis répondre', (t) async {
    final s = serveurOrg('entreprise');
    await ouvrir(t, s, R.proFils);
    await premier(t, 'Université de Kinshasa');
    expect(s.corps.keys, contains('POST /stages/fil-lu/'));
    expect(contient('comment se passe le stage'), findsWidgets);
    await saisir(t, 'Votre message', 'Très bien, merci.');
    await t.tap(find.text('Envoyer'));
    await attendre(t);
    expect(s.corps['POST /stages/fil-envoyer/']!['body'], 'Très bien, merci.');
  });

  testWidgets('université : valider une demande, refuser avec motif', (t) async {
    final s = serveurOrg('universite');
    await ouvrir(t, s, R.proCodes);
    await toucher(t, 'Valider et créer le code');
    await t.tap(find.text('Créer le code'));
    await attendre(t);
    expect(find.text('Indiquez l’encadreur académique.'), findsOneWidget);
    await saisir(t, 'Encadreur académique', 'Pr Kabasele');
    await t.tap(find.text('Créer le code'));
    await attendre(t);
    await t.tap(find.text('Créer et envoyer'));
    await attendre(t);
    final c = objet(s.corps['POST /stages/demande-valider/']);
    expect(c['id'], startsWith('rq-'));
    expect((objet(c['letter'])['encadreur'], objet(c['letter'])['duree']), ('Pr Kabasele', '2 mois'));
    await passer(t);
    await remonter(t);
    await toucher(t, 'Refuser');
    await saisir(t, 'Motif envoyé à l’étudiant', 'Période fermée.');
    await t.tap(find.text('Refuser').last);
    await attendre(t);
    expect(s.corps['POST /stages/demande-refuser/']!['reason'], 'Période fermée.');
  });

  testWidgets('université : créer un code pour un étudiant avec deux entreprises', (t) async {
    final s = serveurOrg('universite');
    await ouvrir(t, s, R.proCodes);
    await t.tap(find.text('Étudiants'));
    await attendre(t);
    await saisir(t, 'Rechercher un étudiant', 'ruth');
    await toucher(t, 'Créer un code');
    await toucher(t, 'Choisir');
    await premier(t, 'Horizon Finance');
    await saisir(t, 'Encadreur académique', 'Pr Kabasele');
    await t.tap(find.text('Créer le code'));
    await attendre(t);
    expect(find.text('Choisissez les 2 entreprises autorisées.'), findsOneWidget);
    expect(s.corps, isEmpty);
  });

  testWidgets('université : valider les cotations, accepter une rectification pour 48 heures', (t) async {
    final s = serveurOrg('universite');
    s.envois['POST /stages/valider/'] = (_) => {'ok': true, 'n': 1, 'skipped': 0};
    await ouvrir(t, s, R.proCotations);
    await premier(t, 'Jonas Kabeya');
    await t.tap(find.text('Valider la cotation'));
    await attendre(t);
    await t.tap(find.text('Valider').last);
    await attendre(t);
    expect((s.corps['POST /stages/valider/']!['ids'] as List).single, startsWith('st-'));
    await passer(t);
    await ouvrir(t, s, R.proCotations);
    await t.ensureVisible(find.textContaining('Rectifications'));
    await attendre(t);
    await t.tap(find.textContaining('Rectifications'));
    await attendre(t);
    await toucher(t, 'Accepter');
    await toucher(t, '48 heures');
    final c = objet(s.corps['POST /stages/rectification-decider/']);
    expect((c['approve'], c['hours']), (true, 48));
  });

  testWidgets('administrateur : suspendre, supprimer après confirmation, créer un compte', (t) async {
    final s = serveurOrg('superadmin');
    await ouvrir(t, s, R.utilisateurs);
    await toucher(t, 'Marc Tshala');
    await toucher(t, 'Suspendre');
    expect(s.corps, isEmpty);
    await t.tap(find.text('Suspendre').last);
    await attendre(t);
    expect(s.corps.values.single, {'statut': 'suspendu'});
    await passer(t);
    await toucher(t, 'Supprimer définitivement');
    await t.tap(find.text('Supprimer définitivement').last);
    await attendre(t);
    expect(s.journal.last == 'GET /auth/admin/users/?page=1' || s.journal.any((x) => x.startsWith('DELETE /auth/admin/users/')), isTrue);
    await passer(t);
    s.envois['POST /auth/admin/users/'] = (c) => {...c, 'id': 40, 'temporary_password': 'Su-essai2345'};
    await t.tap(find.text('Créer un compte'));
    await attendre(t);
    await toucher(t, 'Choisir');
    await toucher(t, 'Université');
    await saisir(t, 'E-mail', 'isp@example.test');
    await saisir(t, 'Prénom', 'Ève');
    await saisir(t, 'Nom', 'Kanku');
    await t.tap(find.text('Créer le compte'));
    await attendre(t);
    expect(s.corps.containsKey('POST /auth/admin/users/'), isFalse);
    await t.ensureVisible(find.text('Rechercher').last);
    await t.tap(find.text('Rechercher').last);
    await attendre(t);
    await t.enterText(find.descendant(of: find.byType(EcranListe), matching: find.byType(EditableText)), 'ISP du Lac Vert');
    await attendre(t);
    await t.tap(find.text('Utiliser « ISP du Lac Vert »'));
    await attendre(t);
    await t.tap(find.text('Créer le compte'));
    await attendre(t);
    expect(contient('Su-essai2345'), findsOneWidget);
  });

  testWidgets('invitation : lire, choisir un mot de passe, entrer', (t) async {
    coffre = CoffreMemoire();
    final s = serveurOrg('entreprise'), j = 'a1' * 24;
    s.reponses['/auth/invitation/$j/'] = _donnees['invitation'];
    s.envois['POST /auth/invitation/$j/'] = (_) => {'access': 'a', 'refresh': 'r', 'user': s.moi};
    await ouvrir(t, s, R.bienvenue);
    await toucher(t, 'J’ai une invitation');
    await saisir(t, 'Lien d’invitation', 'https://stepup.oyobiso.org/i/$j');
    await t.tap(find.text('Continuer'));
    await attendre(t);
    expect(contient('Consulter les stagiaires en cours'), findsOneWidget);
    await saisir(t, 'Choisissez un mot de passe', 'court');
    await t.tap(find.text('Rejoindre l’équipe'));
    await attendre(t);
    expect(s.corps, isEmpty);
    await saisir(t, 'Choisissez un mot de passe', 'essai-2036');
    await saisir(t, 'Confirmer le mot de passe', 'essai-2036');
    await t.tap(find.text('Rejoindre l’équipe'));
    await attendre(t);
    expect(contient('Bonjour Béatrice'), findsOneWidget);
  });

  testWidgets('inscription d’une entreprise : elle attend la validation', (t) async {
    coffre = CoffreMemoire();
    final s = serveurOrg('entreprise');
    s.envois['POST /auth/register/'] = (_) => {'pending': true, 'user': s.moi};
    await ouvrir(t, s, R.bienvenue);
    await toucher(t, 'Entreprise ou université');
    await t.tap(find.text('Créer le compte'));
    await attendre(t);
    expect(s.corps, isEmpty);
    await saisir(t, 'Nom de l’entreprise', 'Congo Bâtiment');
    await saisir(t, 'Nom', 'Mabiala');
    await saisir(t, 'Prénom', 'Luc');
    await saisir(t, 'E-mail', 'luc@example.test');
    await saisir(t, 'Mot de passe', 'essai-2036');
    await saisir(t, 'Confirmer le mot de passe', 'essai-2036');
    await approcher(t, find.byWidgetPredicate((w) => w.runtimeType.toString() == 'SectionConditions'));
    await t.tap(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'Coche').last);
    await attendre(t);
    await t.tap(find.text('Créer le compte'));
    await attendre(t);
    expect(find.text('Demande envoyée'), findsOneWidget);
    final c = objet(s.corps['POST /auth/register/']);
    expect((c['role'], c['organisation']), ('entreprise', 'Congo Bâtiment'));
  });

  testWidgets('profil d’entreprise : nom et adresse', (t) async {
    final s = serveurOrg('entreprise');
    s.envois['PATCH /auth/me/'] = (c) => {...s.moi, ...c};
    await ouvrir(t, s, R.profil);
    await saisir(t, 'Adresse', '14, avenue du Port');
    await t.tap(find.text('Enregistrer'));
    await attendre(t);
    final c = objet(s.corps['PATCH /auth/me/']);
    expect((c['adresse'], c['organisation'], c.containsKey('niveau')), ('14, avenue du Port', 'Société Minière du Haut-Katanga Oriental', false));
  });
}
