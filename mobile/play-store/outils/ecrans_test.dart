
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/theme.dart';

import '../../test/emplois_test.dart' show code, offre;
import '../../test/vie_etudiante_test.dart' hide main;

/// Écrans réels de l'application pour la fiche Google Play, avec des personnes et des entreprises fictives.
/// flutter test play-store/outils/ecrans_test.dart --update-goldens, puis python play-store/outils/composer.py
/// Un jour prochain à une heure de réunion.
String _a(int jours, int heure) => DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day + jours, heure).toUtc().toIso8601String();

const _univ = 'Université partenaire';

Serveur _serveur() {
  Json o(int n, String titre, String contrat, String ent, String ville, int limite) => offre(n, titre: titre, contrat: contrat, limite: limite)
    ..['_entreprise'] = {'srv': 40 + n, 'name': ent}
    ..['ville'] = ville;
  Json news(int n, String titre, String cat, String label, String extrait, {bool une = false}) => actualite()
    ..addAll({'id': 'sn-$n', 'srv': n, 'title': titre, 'category': cat, 'category_label': label, 'excerpt': extrait, 'is_featured': une, 'published_at': iso(-n), 'social': {'likes': 30 - n * 4, 'liked': n == 1, 'comments': 0, 'shares': {'total': 0}}});
  final a = activite(restantes: 12)..addAll({'title': 'Réussir son entretien', 'starts_at': _a(12, 14), 'description': 'Entraînez-vous avec des professionnels et repartez avec des conseils concrets.', 'place': 'Salle 12, Gombe', 'modules': ['Se présenter en deux minutes', 'Répondre aux questions difficiles', 'Simulation et conseils']});
  final e = jsonDecode(jsonEncode(election())) as Json;
  for (final p in e['posts'] as List) {
    for (final c in (p as Map)['candidates'] as List) {
      (c as Map<String, dynamic>).addAll({'university': _univ, 'slogan': c['name'] == 'Aline Mukendi' ? 'Écouter, puis agir' : 'Une voix pour chacun'});
    }
  }
  final stage = code(entreprises: const [40, 42])
    ..addAll({'code': 'SA-UP-27ABCDEF-7', 'university': {'name': _univ, 'sigle': 'UP'}});
  for (final (i, c) in (stage['companies'] as List).indexed) {
    (c as Map)
      ..['name'] = const ['Kivu Conseil', 'Maison Lokole'][i]
      ..['response'] = 'en_attente';
  }
  (stage['letter'] as Map)['ref'] = 'LSA/UP/027/0001';
  final s = Serveur()
    ..moi = {'id': 1, 'role': 'etudiant', 'email': 'grace@exemple.test', 'first_name': 'Grâce', 'last_name': 'Mbuyi', 'universite': _univ, 'filiere': 'Économie', 'niveau': 'bac3', 'inscription': 'validee', 'matricule': 'ETU-26-3635634-X', 'cp_validated_at': iso(-20)};
  s.reponses.addAll({
    '/jobs/sync/': {'offers': [o(1, 'Assistant comptable', 'STAGE_PRO', 'Kivu Conseil', 'Kinshasa', 20), o(2, 'Stage en gestion', 'STAGE_ACA', 'Maison Lokole', 'Kinshasa', 15), o(3, 'Chargé de clientèle', 'CDI', 'Nzela Services', 'Matadi', 26), o(4, 'Développeur web', 'CDD', 'Atelier Numérique', 'Lubumbashi', 30)], 'applications': [], 'appointments': []},
    '/stages/sync/': {'codes': [stage], 'requests': [], 'internships': [], 'context': {'university': {'name': _univ}, 'filiere': 'Économie', 'niveau': 'bac3', 'can_request': true, 'block': ''}, 'available': []},
    '/news/sync/': {'news': [news(1, 'Forum des métiers : les inscriptions sont ouvertes', 'opportunites', 'Opportunités', 'Rencontrez des entreprises et préparez votre avenir.', une: true), news(2, 'Trois conseils pour un CV clair', 'conseils', 'Conseils', 'Une page, des mots simples, des exemples.'), news(3, 'Atelier informatique samedi', 'evenements', 'Événements', 'Les bases du tableur en trois heures.')], 'can_publish': false},
    '/paiements/diffusion/': {'activities': [a]},
    '/paiements/a/ACT-1/': a,
    '/paiements/mine/': {'card': '', 'tickets': [{...billet, 'activity': {'code': 'ACT-1', 'title': 'Réussir son entretien', 'starts_at': _a(12, 14), 'place': 'Salle 12, Gombe'}}], 'payments': []},
    '/elections/': {'elections': [e]},
    '/elections/3/': e,
    '/messages/sync/': {'messages': []},
    '/cv/me/': {'cv': {'updated_at': '2026-12-20T10:00:00Z', 'personal': {'title': 'Étudiante en économie'}}},
    '/cohorte/carte/': {'step': 'ok', 'message': '', 'card': {'nom': 'Mbuyi', 'postnom': 'Kalala', 'prenom': 'Grâce', 'university': _univ, 'matricule': 'ETU-26-3635634-X', 'cohort': 'C1', 'issued_at': iso(-9), 'paid': true, 'photo': null, 'pay_code': 'PAY-CARTE', 'price': '5000', 'currency': 'CDF'}},
  });
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await preparer();
    for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List) {
      final l = FontLoader('${f['family']}');
      for (final x in f['fonts'] as List) {
        l.addFont(rootBundle.load('${x['asset']}'));
      }
      await l.load();
    }
  });
  setUp(() => coffre = CoffreMemoire('jeton'));

  for (final MapEntry(key: nom, value: (lieu, bouton)) in {
    'accueil': (R.accueil, null),
    'emplois': (R.emplois, null),
    'stage': (R.stage, null),
    'activite': (R.activite('ACT-1'), null),
    'carte': (R.carte, null),
    'actualites': (R.actualites, null),
    'bulletin': (R.election('3'), 'Voter'),
  }.entries) {
    testWidgets(nom, (t) async {
      t.view
        ..physicalSize = const Size(1080, 1938)
        ..devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final ref = (await t.runAsync(() async {
        final k = ProviderContainer();
        final r = await k.read(referenceProvider.future);
        k.dispose();
        return r;
      }))!;
      final s = _serveur();
      final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s)), coffreProvider.overrideWithValue(coffre), referenceProvider.overrideWith((_) => ref)]);
      addTearDown(k.dispose);
      k.listen(sessionProvider, (_, _) {});
      await t.pump(const Duration(milliseconds: 50));
      final routeur = k.read(routeurProvider);
      await t.pumpWidget(UncontrolledProviderScope(
          container: k,
          child: MaterialApp.router(
              debugShowCheckedModeBanner: false,
              theme: theme(Brightness.light),
              locale: const Locale('fr'),
              supportedLocales: const [Locale('fr')],
              localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
              routerConfig: routeur,
              scaffoldMessengerKey: messager,
              builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: w!))));
      await attendre(t);
      if (lieu != R.accueil) {
        routeur.push<void>(lieu);
        await attendre(t);
      }
      if (bouton != null) {
        await toucher(t, bouton);
        await toucher(t, 'Aline Mukendi');
      }
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 100));
      }
      // ignore: avoid_print
      print('$nom : ${s.journal.toSet().where((x) => x.startsWith('GET') && !s.reponses.containsKey(x.substring(4))).toList()}');
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../images/bruts/$nom.png'));
    });
  }
}
