@Tags(['apparence'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/langue.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/theme.dart';

import 'sondages_test.dart' show sondage;
import 'vie_etudiante_test.dart' hide main;

/// Captures de référence (`test/captures/`). Un écran qui change d'apparence fait échouer l'essai.
/// Changement voulu : `flutter test test/apparence_test.dart --update-goldens`, puis regarder les images avant de les enregistrer.
/// Le dessin du texte dépend du système : elles sont faites et comparées sous Windows seulement.

/// Les dates des données d'essai suivent le jour courant : on les fixe pour que l'image ne change pas.
Object? figer(Object? x) => switch (x) {
      final Map m => {for (final e in m.entries) e.key: figer(e.value)},
      final List l => [for (final e in l) figer(e)],
      final String s when RegExp(r'^\d{4}-\d\d-\d\dT').hasMatch(s) => DateTime(2026, 3, 2, 12).toUtc().toIso8601String(),
      _ => x,
    };

Future<void> monter(WidgetTester t, Serveur s, String lieu, {Brightness mode = Brightness.light, String langue = 'fr'}) async {
  t.view
    ..physicalSize = const Size(360, 780)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  s.reponses.updateAll((_, v) => figer(v));
  await t.runAsync(() => LangueNotifier.charger(langue));
  addTearDown(() => LangueNotifier.charger('fr'));
  final ref = (await t.runAsync(() async {
    final k = ProviderContainer();
    final r = await k.read(referenceProvider.future);
    k.dispose();
    return r;
  }))!;
  final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s)), coffreProvider.overrideWithValue(coffre), referenceProvider.overrideWith((_) => ref)]);
  addTearDown(k.dispose);
  k.listen(sessionProvider, (_, _) {});
  await t.pump(const Duration(milliseconds: 50));
  final routeur = k.read(routeurProvider);
  await t.pumpWidget(UncontrolledProviderScope(
      container: k,
      child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: theme(mode),
          locale: Locale(langue),
          supportedLocales: const [Locale('fr'), Locale('ar')],
          localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
          routerConfig: routeur,
          scaffoldMessengerKey: messager,
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: w!))));
  await attendre(t);
  if (lieu != R.accueil) {
    routeur.push<void>(lieu);
    await attendre(t);
  }
}

Future<void> comparer(WidgetTester t, String nom) async {
  // Les icônes sont lues dans des fichiers : elles arrivent hors du temps simulé.
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await t.pump(const Duration(milliseconds: 100));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('captures/$nom.png'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await preparer();
    // Sans cela, chaque lettre est dessinée comme un carré.
    for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List) {
      final l = FontLoader('${f['family']}');
      for (final x in f['fonts'] as List) {
        l.addFont(rootBundle.load('${x['asset']}'));
      }
      await l.load();
    }
  });
  setUp(() => coffre = CoffreMemoire('jeton'));

  Serveur serveur() => Serveur()
    ..reponses['/sondages/4/'] = sondage()
    ..reponses['/cohorte/carte/'] = {
      'step': 'ok', 'message': '',
      'card': {'nom': 'Mbuyi', 'postnom': 'Kalala', 'prenom': 'Grâce', 'university': 'Université de Kinshasa', 'matricule': 'ETU-26-3635634-X', 'cohort': 'C1', 'issued_at': '2026-03-02T10:00:00Z', 'paid': true, 'photo': null, 'pay_code': 'PAY-CARTE', 'price': '5000', 'currency': 'CDF'},
    };
  final ecrans = {
    'carte': (R.carte, null),
    'messages': (R.messages, null),
    'actualites': (R.actualites, null),
    'activite': (R.activite('ACT-1'), null),
    'e-valve': (R.valve, null),
    'menu': (R.valve, null),
    'bulletin': (R.election('3'), 'Voter'),
    'sondage': (R.sondage('4'), null),
  };
  for (final MapEntry(key: nom, value: (lieu, bouton)) in ecrans.entries) {
    for (final (suffixe, mode) in [('clair', Brightness.light), ('nuit', Brightness.dark)]) {
      if (nom == 'carte' && mode == Brightness.dark) continue; // même image de jour et de nuit
      testWidgets('$nom, $suffixe', (t) async {
        await monter(t, serveur(), lieu, mode: mode);
        if (nom == 'menu') {
          await t.tap(find.bySemanticsLabel('Ouvrir le menu'));
          await attendre(t);
        }
        if (bouton != null) await toucher(t, bouton);
        await comparer(t, '$nom-$suffixe');
      }, skip: !Platform.isWindows);
    }
  }
  // De droite à gauche. La police de l'essai n'a pas l'arabe : des carrés remplacent les lettres, la disposition est vérifiée.
  testWidgets('messages, arabe', (t) async {
    await monter(t, serveur(), R.messages, langue: 'ar');
    await comparer(t, 'messages-arabe');
  }, skip: !Platform.isWindows);
}
