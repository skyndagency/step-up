import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/avis.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/services.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/entree/google.dart';

import 'vie_etudiante_test.dart' hide main;

class FaussePousse implements Pousse {
  bool accord = false, reponse = true, panne = false;
  String? ouverture;
  int oublis = 0;
  final arrivees = StreamController<(String, String)>.broadcast(), touches = StreamController<String>.broadcast(), nouveaux = StreamController<String>.broadcast();
  @override
  Future<void> demarrer(Json config) async {}
  @override
  Future<bool> permis() async => accord;
  @override
  Future<bool> autoriser() async => accord = reponse;
  @override
  Future<String?> jeton() async => 'jeton-tel';
  @override
  Future<void> oublier() async {
    if (panne) throw Exception('réseau');
    oublis++;
  }
  @override
  Stream<String> get jetons => nouveaux.stream;
  @override
  Stream<(String, String)> get recues => arrivees.stream;
  @override
  Stream<String> get touchees => touches.stream;
  @override
  Future<String?> premiere() async => ouverture;
}

const config = {
  'google_client_id': 'web.apps', 'firebase': null,
  'android': {'google': true, 'firebase': {'apiKey': 'k', 'appId': '1:1:android:a', 'messagingSenderId': '1', 'projectId': 'p'}},
};
const envoi = 'POST /notifications/devices/';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  late FaussePousse p;
  setUp(() {
    coffre = CoffreMemoire('jeton');
    p = FaussePousse();
    SharedPreferences.setMockInitialValues({});
  });

  Future<ProviderContainer> lancer(WidgetTester t, Serveur s, {DemandeGoogle? google}) async {
    t.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s)), coffreProvider.overrideWithValue(coffre), pousseProvider.overrideWithValue(p), if (google != null) googleProvider.overrideWithValue(google)]);
    addTearDown(k.dispose);
    k.listen(avisProvider, (_, _) {});
    await t.pumpWidget(UncontrolledProviderScope(
        container: k,
        child: MaterialApp.router(theme: theme(Brightness.light), routerConfig: k.read(routeurProvider), scaffoldMessengerKey: messager, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3), disableAnimations: true), child: w!))));
    await attendre(t);
    return k;
  }

  String lieu(ProviderContainer k) => k.read(routeurProvider).routerDelegate.currentConfiguration.last.matchedLocation;

  group('notifications du téléphone', () {
    testWidgets('serveur non réglé : rien ne s’affiche', (t) async {
      final k = await lancer(t, Serveur()..reponses['/auth/config/'] = {'google_client_id': 'web', 'firebase': null});
      k.read(routeurProvider).push<void>(R.notifications);
      await attendre(t);
      expect(k.read(avisProvider), EtatAvis.absent);
      expect(contient('application est fermée'), findsNothing);
    });

    testWidgets('activer, puis se déconnecter : le téléphone ne reçoit plus rien', (t) async {
      final s = Serveur()..reponses['/auth/config/'] = config, k = await lancer(t, s);
      expect(s.journal, isNot(contains(envoi))); // rien sans l'accord de la personne
      k.read(routeurProvider).push<void>(R.notifications);
      await attendre(t);
      await toucher(t, 'Activer les notifications');
      expect(s.corps[envoi], {'token': 'jeton-tel', 'platform': 'android'});
      expect(k.read(avisProvider), EtatAvis.actif);
      expect(contient('même application fermée'), findsOneWidget);
      k.read(sessionProvider.notifier).deconnecter().ignore();
      await attendre(t);
      expect(p.oublis, 1);
      expect((await SharedPreferences.getInstance()).getBool('avis.abonne'), isFalse);
      await passer(t);
    });

    testWidgets('refus du téléphone, puis désactivation', (t) async {
      p.reponse = false;
      final s = Serveur()..reponses['/auth/config/'] = config, k = await lancer(t, s);
      k.read(routeurProvider).push<void>(R.notifications);
      await attendre(t);
      await toucher(t, 'Activer les notifications');
      expect(contient('réglages du téléphone'), findsOneWidget);
      expect(s.journal, isNot(contains(envoi)));
      p.reponse = true;
      await toucher(t, 'Réessayer');
      expect(k.read(avisProvider), EtatAvis.actif);
      await toucher(t, 'Désactiver');
      expect((k.read(avisProvider), p.oublis), (EtatAvis.eteint, 1));
    });

    testWidgets('déjà activées : l’abonnement est refait au démarrage', (t) async {
      SharedPreferences.setMockInitialValues({'avis': true});
      p.accord = true;
      final s = Serveur()..reponses['/auth/config/'] = config, k = await lancer(t, s);
      expect(s.journal.where((x) => x == envoi), hasLength(1));
      expect(k.read(avisProvider), EtatAvis.actif);
    });

    testWidgets('déconnexion sans réseau : le jeton est effacé au démarrage suivant', (t) async {
      coffre = CoffreMemoire(null);
      SharedPreferences.setMockInitialValues({'avis': true, 'avis.abonne': true});
      final s = Serveur()..reponses['/auth/config/'] = config;
      await lancer(t, s);
      expect(p.oublis, 1);
    });

    testWidgets('notification qui ouvre l’application : la bonne page', (t) async {
      p.ouverture = '#/e-valve';
      final k = await lancer(t, Serveur()..reponses['/auth/config/'] = config);
      expect(lieu(k), R.valve);
    });

    testWidgets('touchée ou reçue pendant l’usage ; une page interdite mène à la liste', (t) async {
      final k = await lancer(t, Serveur()..reponses['/auth/config/'] = config);
      p.touches.add('#/coord/inscriptions');
      await attendre(t);
      expect(lieu(k), R.notifications);
      p.arrivees.add(('Place réservée', '#/actualites'));
      await attendre(t);
      expect(find.text('Place réservée'), findsWidgets);
      await t.tap(find.text('Voir'));
      await attendre(t);
      expect(lieu(k), R.actualites);
      await passer(t);
    });
  });

  group('connexion Google', () {
    setUp(() => coffre = CoffreMemoire(null));

    testWidgets('absente tant que le serveur ne la propose pas', (t) async {
      final k = await lancer(t, Serveur()..reponses['/auth/config/'] = {'google_client_id': 'web.apps', 'firebase': null, 'android': {'google': false, 'firebase': null}});
      k.read(routeurProvider).push<void>(R.connexion);
      await attendre(t);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(BoutonGoogle), findsOneWidget);
    });

    testWidgets('renoncer, refus du serveur, puis nouveau compte à compléter', (t) async {
      final s = Serveur()..reponses['/auth/config/'] = config;
      String? jeton, serveur;
      final k = await lancer(t, s, google: (x) async {
        serveur = x;
        return jeton;
      });
      k.read(routeurProvider).push<void>(R.connexion);
      await attendre(t);
      await toucher(t, 'Continuer avec Google');
      expect(serveur, 'web.apps');
      expect(s.journal, isNot(contains('POST /auth/google/')));
      jeton = 'identite';
      s.envois['POST /auth/google/'] = (_) => (403, 'Ce compte est suspendu.');
      await toucher(t, 'Continuer avec Google');
      expect(vu('Ce compte est suspendu.'), findsOneWidget);
      s.moi = {...s.moi, 'profile_completed': false};
      s.envois['POST /auth/google/'] = (_) => {'access': 'a', 'user': s.moi};
      await toucher(t, 'Continuer avec Google');
      expect(s.corps['POST /auth/google/'], {'credential': 'identite', 'remember': true});
      expect(lieu(k), R.completer);
      await passer(t);
    });

    testWidgets('panne de Google : on propose l’e-mail', (t) async {
      final k = await lancer(t, Serveur()..reponses['/auth/config/'] = config, google: (_) async => throw Exception('services absents'));
      k.read(routeurProvider).push<void>(R.inscription);
      await attendre(t);
      await toucher(t, 'Continuer avec Google');
      expect(contient('Google ne répond pas'), findsOneWidget);
    });
  });
}
