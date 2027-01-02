import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/apparence.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/qr_image.dart';
import 'package:stepup_mobile/features/activites/ecran_activites.dart';
import 'package:stepup_mobile/features/activites/recu.dart';
import 'package:stepup_mobile/features/carte/carte_pdf.dart';
import 'package:stepup_mobile/features/coordination/activites_gestion.dart';
import 'package:stepup_mobile/features/coordination/affiche_activite.dart';
import 'package:stepup_mobile/features/coordination/equipe.dart';
import 'package:stepup_mobile/features/inscription/parrain.dart';
import 'package:stepup_mobile/features/organisation/ecran_cotations.dart';

import 'activites_gestion_test.dart' show geree;
import 'organisations_test.dart' show serveurOrg;
import 'vie_etudiante_test.dart' hide main;

const _code = '/campagnes/c/CAMP1';
Json _campagne(String public) => {'name': 'Rentrée 2027', 'description': '', 'code': 'CAMP1', 'open': true, 'audience': public, 'state': 'open', 'message': '', 'ends_at': iso(2)};
final _recu = {'reference': 'STP-1', 'amount': '12500', 'currency': 'CDF', 'method_label': 'Mobile Money', 'operator_label': 'M-Pesa', 'status': 'confirmed', 'method': 'mobile_money', 'confirmed_at': '2026-12-20T10:05:00Z', 'created_at': '2026-12-20T10:00:00Z', 'provider': 'test', 'activity': {'code': 'PAY-K7M2Q', 'title': 'Formation Excel'}};

Finder _liste(String l) => find.byWidgetPredicate((w) => w is ChampListe && w.libelle == l);
Future<void> _choisir(WidgetTester t, String liste, String v) async {
  await approcher(t, _liste(liste));
  await t.ensureVisible(_liste(liste));
  await attendre(t);
  await t.tap(find.descendant(of: _liste(liste), matching: find.byType(InkWell)));
  await attendre(t);
  await t.enterText(find.descendant(of: find.byType(EcranListe), matching: find.byType(TextField)), v);
  await attendre(t);
  await t.tap(find.descendant(of: find.byType(ListView), matching: find.text(v)).last);
  await attendre(t);
}

Future<void> _conditions(WidgetTester t) async {
  await approcher(t, find.byType(Coche));
  await t.ensureVisible(find.byType(Coche).last);
  await attendre(t);
  await t.tap(find.byType(Checkbox).last);
  await attendre(t);
}

bool _pdf(Uint8List o) => o.length > 1000 && String.fromCharCodes(o.take(4)) == '%PDF';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() {
    coffre = CoffreMemoire('jeton');
    SharedPreferences.setMockInitialValues({});
  });

  group('règles', () {
    test('code de paiement', () {
      for (final x in ['pay-k7m2q', 'K7M2Q', 'PAY K7M2Q', 'https://stepup.oyobiso.org/p/PAY-K7M2Q']) {
        expect(codePaiement(x), 'PAY-K7M2Q', reason: x);
      }
      expect(codePaiement('PAY-12'), '');
      expect(codePaiement(''), '');
    });
    test('code d’invitation, seul ou dans son lien', () {
      expect(codeParrain('https://stepup.oyobiso.org/app.html#/inscription?invite=ab12cd'), 'AB12CD');
      expect(codeParrain(' ab-12 cd '), 'AB12CD');
      expect(codeParrain(''), '');
    });
    test('tableau : guillemets doublés, formule neutralisée', () => expect(tableauCsv([['a"b', '=1+1'], ['', '-3']]), '"a""b";"\'=1+1"\r\n"";"\'-3"'));
    test('tâches d’un rôle : l’administrateur a aussi celles de la Coordination, sauf la publication', () {
      Set<String> t(String r) => {for (final (_, l) in tachesDuRole(r)) for (final (id, _) in l) id};
      expect(t('etudiant'), tachesEtudiant().keys.toSet());
      expect(t('entreprise').every((x) => x.startsWith('ent.') || x == 'team.manage'), isTrue);
      expect(t('superadmin'), containsAll(['admin.users.view', 'coord.pay.manage']));
      expect(t('superadmin').contains('coord.news.write'), isFalse);
      expect(t('coordination'), contains('coord.news.write'));
      expect([t('entreprise').length, t('universite').length, t('coordination').length, t('superadmin').length], [19, 19, 37, 42]);
    });
    test('apparence gardée sur le téléphone', () async {
      SharedPreferences.setMockInitialValues({'apparence': 'light'});
      await ApparenceNotifier.demarrer();
      expect(ApparenceNotifier().build(), ThemeMode.light);
      SharedPreferences.setMockInitialValues({});
      await ApparenceNotifier.demarrer();
      expect(ApparenceNotifier().build(), ThemeMode.dark, reason: 'sombre par défaut');
    });
  });

  group('documents', () {
    test('reçu : lignes et fichier', () async {
      expect(lignesRecu(_recu, 'Grâce Mbuyi').map((l) => l.$1), ['Reçu n°', 'Payé par', 'Activité', 'Montant', 'Moyen', 'Confirmé le', 'Mode']);
      expect(lignesRecu(_recu, '')[4].$2, 'Mobile Money · M-Pesa');
      expect(_pdf(await recuPdf(_recu, 'Grâce Mbuyi')), isTrue);
    });
    test('carte de membre : avec photo cadrée, sans photo, photo illisible', () async {
      const m = CarteMembre(nom: 'Mbuyi', prenom: 'Grâce', universite: 'Université de Kinshasa', matricule: 'ETU-26-3635634-X', cohorte: 'C1', payee: true, cadrage: {'w': 400, 'zoom': 1.4, 'cx': .5, 'cy': .4});
      final photo = img.encodeJpg(img.Image(width: 300, height: 400));
      expect(_pdf(await cartePdf(m, photo: photo)), isTrue);
      expect(_pdf(await cartePdf(m)), isTrue);
      expect(_pdf(await cartePdf(m, photo: Uint8List.fromList([1, 2, 3]))), isTrue);
    });
    test('affiche d’une activité', () async => expect(_pdf(await afficheActivitePdf(ActiviteGeree(geree()))), isTrue));
    testWidgets('image du QR code', (t) async {
      final o = await t.runAsync(() => qrPng('https://stepup.oyobiso.org/c/CAMP1', cote: 240));
      final i = img.decodePng(o!)!;
      expect((i.width, i.height), (240, 240));
      expect(i.getPixel(2, 2).r, 255);
      expect(i.any((p) => p.r < 30), isTrue);
    });
  });

  group('campagne sans compte', () {
    Future<void> etudiant(WidgetTester t, Serveur s) async {
      coffre = CoffreMemoire();
      s.reponses['$_code/'] = {..._campagne('etudiant'), 'auditoire': {'name': 'L1 Économie', 'university': 'Université de Kinshasa', 'filiere': 'Économie', 'promotion': 'l1', 'promotion_label': 'L1', 'vacation': 'jour', 'vacation_label': 'Vacation jour', 'chef': 'Aline Mukendi'}};
      await ouvrir(t, s, R.bienvenue);
      await toucher(t, 'J’ai un code de campagne');
      await saisir(t, 'Code ou lien', 'https://stepup.oyobiso.org/c/camp1');
      await toucher(t, 'Rechercher');
      expect(contient('L1 Économie'), findsOneWidget);
      await t.tap(find.text('Créer mon compte'));
      await attendre(t);
      await saisir(t, 'Nom', 'Mbuyi');
      await saisir(t, 'Prénom', 'Grâce');
      await t.tap(find.text('Continuer'));
      await attendre(t);
      expect(vu('Indiquez votre date de naissance.'), findsOneWidget);
      await toucher(t, 'Choisir une date');
      await t.tap(find.text('OK'));
      await attendre(t);
      await t.tap(find.text('Continuer'));
      await attendre(t);
      await saisir(t, 'E-mail', 'grace@exemple.test');
      await _choisir(t, 'Ville', 'Kinshasa');
      await t.tap(find.text('Continuer'));
      await attendre(t);
      expect(contient('Elles viennent de la campagne de votre CP.'), findsOneWidget);
      await t.tap(find.text('Continuer'));
      await attendre(t);
      await saisir(t, 'Mot de passe', 'essai-2036');
      await saisir(t, 'Confirmer le mot de passe', 'essai-2036');
      await _conditions(t);
      await t.tap(find.text('Créer mon compte'));
      await attendre(t);
    }

    testWidgets('étudiant nouveau : études du CP, compte créé, campagne rejointe aussitôt', (t) async {
      final s = Serveur();
      s.envois['POST $_code/match/'] = (_) => {'match': false};
      s.envois['POST /auth/register/'] = (_) => {'access': 'a', 'refresh': 'r', 'user': s.moi};
      s.envois['POST $_code/join/'] = (_) => {'joined': true, 'already': false, 'new_account': true};
      await etudiant(t, s);
      final c = s.corps['POST /auth/register/']!, j = s.corps['POST $_code/join/']!;
      expect((c['universite'], c['niveau'], c['filiere'], c['vacation']), ('Université de Kinshasa', 'bac2', 'Économie', 'jour'));
      expect(j['new_account'], isTrue);
      expect(DateTime.parse('${j['birth_date']}').year, DateTime.now().year - 20);
      expect(s.journal.where((x) => x == 'POST $_code/join/'), hasLength(1));
    });

    testWidgets('étudiant déjà membre : « Est-ce vous ? », puis le mot de passe de son compte', (t) async {
      final s = Serveur();
      s.envois['POST $_code/match/'] = (_) => {'match': true, 'by': 'name', 'first_name': 'Grâce', 'email_hint': 'g***@exemple.test', 'has_password': true, 'ref': 'REF'};
      s.envois['POST $_code/claim/'] = (c) => c['password'] == 'ancien-2020' ? {'email': 'grace@exemple.test'} : (401, 'Mot de passe incorrect.');
      s.envois['POST /auth/login/'] = (_) => {'access': 'a', 'refresh': 'r', 'user': s.moi};
      s.envois['POST $_code/join/'] = (_) => {'joined': true, 'already': false, 'new_account': false};
      await etudiant(t, s);
      expect(find.text('Est-ce vous ?'), findsOneWidget);
      expect(s.journal, isNot(contains('POST /auth/register/')));
      await t.tap(find.text('Oui, c’est moi'));
      await attendre(t);
      await saisir(t, 'Mot de passe de votre compte', 'ancien-2020');
      await t.tap(find.text('Ouvrir mon compte'));
      await attendre(t);
      expect(s.corps['POST /auth/login/']!['email'], 'grace@exemple.test');
      expect(s.corps['POST $_code/join/']!['new_account'], isFalse);
      expect(s.journal, isNot(contains('POST /auth/register/')));
    });

    Future<void> entreprise(WidgetTester t, Serveur s, {required bool connue}) async {
      coffre = CoffreMemoire();
      s.reponses['$_code/'] = _campagne('entreprise');
      s.reponses['$_code/orgs/?q=Congo%20B%C3%A2timent'] = s.reponses['$_code/orgs/?q=Congo+B%C3%A2timent'] = {'results': [if (connue) 'Congo Bâtiment']};
      s.envois['POST $_code/match/'] = (_) => {'match': false};
      await ouvrir(t, s, R.rejoindre('CAMP1'));
      await t.tap(find.text('Créer mon compte'));
      await attendre(t);
      await saisir(t, 'Nom de l’entreprise', 'Congo Bâtiment');
      await t.pump(const Duration(milliseconds: 500));
      await attendre(t);
      if (connue) {
        expect(contient('Cette entreprise est déjà sur STEP-Up'), findsOneWidget);
        expect(find.byWidgetPredicate((w) => w is Champ && w.libelle == 'Adresse du siège', skipOffstage: false), findsNothing);
      } else {
        await saisir(t, 'Adresse du siège', '14, avenue du Port');
      }
      await toucher(t, 'Maître de stage');
      await saisir(t, 'Nom', 'Mabiala');
      await saisir(t, 'Prénom', 'Luc');
      await saisir(t, 'E-mail', 'luc@example.test');
      await _choisir(t, 'Ville', 'Kinshasa');
      await approcher(t, find.byWidgetPredicate((w) => w is Champ && w.libelle == 'Confirmer le mot de passe'));
      await saisir(t, 'Mot de passe', 'essai-2036');
      await saisir(t, 'Confirmer le mot de passe', 'essai-2036');
      await _conditions(t);
      await t.tap(find.text('Créer le compte'));
      await attendre(t);
    }

    testWidgets('entreprise nouvelle : compte ouvert et campagne rejointe', (t) async {
      final s = serveurOrg('entreprise');
      s.envois['POST $_code/org-signup/'] = (_) => {'created': true, 'pending': false, 'organisation': 'Congo Bâtiment'};
      s.envois['POST /auth/login/'] = (_) => {'access': 'a', 'refresh': 'r', 'user': s.moi};
      s.envois['POST $_code/join/'] = (_) => {'joined': true, 'already': false, 'new_account': true};
      await entreprise(t, s, connue: false);
      final c = s.corps['POST $_code/org-signup/']!;
      expect((c['organisation'], c['fonction'], c['adresse'], c['pays']), ('Congo Bâtiment', 'Maître de stage', '14, avenue du Port', 'CD'));
      expect(s.corps['POST $_code/join/']!['new_account'], isTrue);
    });

    testWidgets('entreprise déjà inscrite : la personne attend la validation dans son équipe', (t) async {
      final s = serveurOrg('entreprise');
      s.envois['POST $_code/org-signup/'] = (_) => {'created': true, 'pending': true, 'organisation': 'Congo Bâtiment'};
      await entreprise(t, s, connue: true);
      expect(contient('Vous rejoindrez l’équipe de'), findsOneWidget);
      expect(s.journal, isNot(contains('POST /auth/login/')));
    });
  });

  testWidgets('entreprise connectée : elle rejoint sa campagne, pas celle des étudiants', (t) async {
    final s = serveurOrg('entreprise');
    s.reponses['$_code/'] = _campagne('entreprise');
    s.reponses['/campagnes/c/ETU/'] = {..._campagne('etudiant'), 'code': 'ETU'};
    await ouvrir(t, s, R.campagne('ETU'));
    expect(contient('s’adresse aux comptes'), findsOneWidget);
    await ouvrir(t, s, R.campagne('CAMP1'));
    expect(contient('s’adresse aux comptes'), findsNothing);
    expect(s.journal.where((x) => x.endsWith('/join/')), isEmpty, reason: 'rien sans confirmation');
  });

  testWidgets('entreprise au profil incomplet : elle termine dans l’application', (t) async {
    final s = serveurOrg('entreprise');
    s.moi = {...s.moi, 'profile_completed': false, 'adresse': ''};
    s.envois['POST /auth/complete-profile/'] = (c) => {'user': s.moi = {...s.moi, ...c, 'profile_completed': true}};
    s.envois['PATCH /auth/complete-profile/'] = s.envois['POST /auth/complete-profile/']!;
    await ouvrir(t, s, R.accueil);
    expect(find.text('Complétez votre inscription'), findsOneWidget);
    await saisir(t, 'Adresse du siège', '14, avenue du Port');
    await _conditions(t);
    await t.tap(find.text('Terminer mon inscription'));
    await attendre(t);
    final c = s.corps.entries.firstWhere((e) => e.key.endsWith('/auth/complete-profile/')).value;
    expect((c['adresse'], c['accept_terms'], c.containsKey('niveau')), ('14, avenue du Port', true, false));
  });

  testWidgets('invitation d’un camarade : reliée une seule fois', (t) async {
    SharedPreferences.setMockInitialValues({'invitation.points': 'AB12CD'});
    final s = Serveur();
    s.envois['POST /points/espace/parrain/'] = (_) => {'parrain': 'Aline M.'};
    await ouvrir(t, s, R.accueil);
    expect(s.corps['POST /points/espace/parrain/'], {'code': 'AB12CD'});
    expect(contient('Aline M.'), findsWidgets);
    expect((await SharedPreferences.getInstance()).getString('invitation.points'), isNull);
    await passer(t);
  });

  testWidgets('étudiant : dernier message, code de paiement, reçu', (t) async {
    final s = Serveur();
    s.reponses['/paiements/mine/'] = {'card': '', 'tickets': [], 'payments': [_recu]};
    await ouvrir(t, s, R.accueil);
    await approcher(t, find.text('Derniers messages'));
    expect(find.text('Derniers messages'), findsOneWidget);
    await ouvrir(t, s, R.activites);
    await toucher(t, 'J’ai un code de paiement');
    await saisir(t, 'Code de paiement', 'xx');
    await toucher(t, 'Ouvrir l’activité');
    expect(contient('Le code commence par PAY-'), findsOneWidget);
    await saisir(t, 'Code de paiement', 'k7m2q');
    await toucher(t, 'Ouvrir l’activité');
    expect(s.journal, contains('GET /paiements/a/PAY-K7M2Q/'));
    await ouvrir(t, s, R.activites);
    await toucher(t, 'Mes billets');
    expect(contient('Mobile Money M-Pesa'), findsOneWidget);
    expect(vu('Voir le reçu (PDF)'), findsOneWidget);
  });

  testWidgets('e-Valve : chercher un avis quand il y en a beaucoup', (t) async {
    final s = Serveur(), a = liste(objet(s.reponses['/valve/sync/'])['notices']).first;
    s.reponses['/valve/sync/'] = {'notices': [for (final (i, x) in ['Calendrier', 'Bourses', 'Examens', 'Assemblée'].indexed) {...a, 'id': 'v-$i', 'srv': i + 1, 'title': x}]};
    await ouvrir(t, s, R.valve);
    await approcher(t, find.byWidgetPredicate((w) => w is Champ && w.libelle == 'Rechercher un avis'));
    await saisir(t, 'Rechercher un avis', 'bours');
    await approcher(t, find.text('Bourses'));
    expect(vu('Bourses'), findsOneWidget);
    expect(vu('Examens'), findsNothing);
  });

  testWidgets('stage : l’université manque, la demande part à la Coordination', (t) async {
    final s = Serveur();
    s.reponses['/stages/sync/'] = {'codes': [], 'requests': [], 'internships': [], 'available': [], 'context': {'can_request': false, 'block': 'Le Département des stages de votre établissement n’est pas encore inscrit sur STEP-Up.', 'university': {'name': 'ISP du Lac'}}};
    s.envois['POST /campagnes/activation/'] = (_) => {'message': 'Je vous informe…', 'label': 'ISP du Lac'};
    await ouvrir(t, s, R.stage);
    await approcher(t, find.text('Pas de représentant des stages'));
    await toucher(t, 'Pas de représentant des stages');
    await approcher(t, find.text('Envoyer à la Coordination'));
    expect(s.corps['POST /campagnes/activation/'], {'kind': 'stage', 'detail': '', 'university': 'ISP du Lac', 'preview': true});
    await toucher(t, 'Envoyer à la Coordination');
    expect(s.corps['POST /campagnes/activation/'], {'kind': 'stage', 'detail': '', 'university': 'ISP du Lac'});
  });

  testWidgets('administrateur : suspendre une tâche d’un compte', (t) async {
    final s = serveurOrg('superadmin');
    await ouvrir(t, s, R.utilisateurs);
    await toucher(t, 'Marc Tshala');
    await toucher(t, 'Tâches autorisées');
    await approcher(t, find.byType(Coche));
    await t.ensureVisible(find.byType(Checkbox).first);
    await attendre(t);
    await t.tap(find.byType(Checkbox).first);
    await attendre(t);
    await t.tap(find.text('Enregistrer'));
    await attendre(t);
    final c = s.corps.entries.single;
    expect(c.key, startsWith('PATCH /auth/admin/users/'));
    expect(c.value['disabled_tasks'], hasLength(1));
  });

  testWidgets('sécurité : chercher et filtrer les refus', (t) async {
    final s = serveurOrg('superadmin');
    objet(s.reponses['/auth/admin/security/?hours=24'])['events'] = [{'id': 1, 'kind': 'login_failed', 'email': 'marc@example.test', 'reason': 'Mot de passe incorrect.', 'at': iso(0), 'ip': '10.0.0.1', 'browser': 'Chrome', 'os': 'Android'}, {'id': 2, 'kind': 'signup_failed', 'email': 'ruth@example.test', 'reason': '', 'at': iso(0), 'ip': '10.0.0.2', 'browser': 'Chrome', 'os': 'Android'}];
    await ouvrir(t, s, R.securite);
    await t.tap(find.text('Refus'));
    await attendre(t);
    await toucher(t, 'Inscriptions');
    expect(contient('ruth@example.test'), findsOneWidget);
    expect(contient('marc@example.test'), findsNothing);
    await saisir(t, 'Rechercher', 'introuvable-xyz');
    expect(vu('Aucun résultat'), findsOneWidget);
  });

  testWidgets('université : valider un lot', (t) async {
    final s = serveurOrg('universite');
    s.envois['POST /stages/valider/'] = (_) => {'ok': true, 'n': 1, 'skipped': 0};
    await ouvrir(t, s, R.proCotations);
    await t.ensureVisible(find.textContaining('Lots reçus'));
    await attendre(t);
    await t.tap(find.textContaining('Lots reçus'));
    await attendre(t);
    final b = find.textContaining('Valider le lot');
    await approcher(t, b);
    await t.ensureVisible(b.first);
    await attendre(t);
    await t.tap(b.first);
    await attendre(t);
    await t.tap(find.text('Tout valider'));
    await attendre(t);
    expect(s.corps['POST /stages/valider/']!['ids'], isNotEmpty);
  });

  testWidgets('entreprise : le prochain créneau libre évite celui qui est pris', (t) async {
    final s = serveurOrg('entreprise'), j = objet(s.reponses['/jobs/sync/']);
    var d = DateTime.now().add(const Duration(days: 1));
    if (d.weekday == DateTime.sunday) d = d.add(const Duration(days: 1));
    // Tout le premier jour est pris : la recherche passe au jour ouvré suivant.
    j['busy'] = [{...liste(j['busy']).first, 'date': d.toIso8601String().substring(0, 10), 'start': '07:00', 'end': '20:00'}];
    await ouvrir(t, s, R.proCandidatures);
    await toucher(t, 'Grâce Mbuyi');
    await t.tap(find.text('Convoquer à un entretien'));
    await attendre(t);
    await approcher(t, contient('Créneau déjà pris'));
    await toucher(t, 'Prochain créneau libre');
    expect(contient('Créneau déjà pris'), findsNothing);
    expect(vu('Créneau libre dans les deux agendas.'), findsOneWidget);
    expect(vu('08:00'), findsOneWidget);
    expect(jsonEncode(s.corps), '{}');
  });
}
