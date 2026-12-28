import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/menu/cadre.dart';
import 'package:stepup_mobile/features/menu/menus.dart';

import 'vie_etudiante_test.dart' hide main;

/// Le menu à gauche de l'étudiant : rubriques, panneau, cadenas, retour.
void main() {
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  Future<void> toucher(WidgetTester t, Finder f) async {
    await t.tap(f.last);
    await attendre(t);
  }

  Finder rubrique(String nom) => find.bySemanticsLabel(nom);
  String lieu(WidgetTester t) => GoRouter.of(t.element(find.byType(Cadre).last)).state.matchedLocation;
  Serveur enAttente() => Serveur()
    ..moi.addAll({'inscription': 'attente', 'matricule': null, 'cp_validated_at': null});

  test('une seule validation suffit pour ouvrir les menus', () {
    Utilisateur u(String i, {String? m, DateTime? cp}) => Utilisateur(id: 1, inscription: i, matricule: m, confirmeParCp: cp);
    expect(u('attente').inscrit, isFalse);
    expect(u('attente', m: '').inscrit, isFalse);
    expect(u('refusee', m: 'ETU').inscrit, isFalse);
    expect(u('validee').inscrit, isTrue);
    expect(u('attente', cp: DateTime(2026)).inscrit, isTrue);
  });

  testWidgets('en attente : cadenas, explication, et rien ne s’ouvre', (t) async {
    final s = enAttente();
    await ouvrir(t, s, R.accueil);
    expect(find.textContaining('Les menus avec un cadenas'), findsOneWidget);
    await toucher(t, rubrique('Stage et emploi'));
    expect(find.bySemanticsLabel(RegExp('pas encore ouvert')), findsNWidgets(3));
    await toucher(t, find.text('Offres et candidatures'));
    expect(find.textContaining('dès que votre inscription sera validée'), findsOneWidget);
    await toucher(t, find.text('Compris'));
    expect(lieu(t), R.accueil);
    expect(s.journal.where((x) => x.contains('/jobs/')), isEmpty);
  });

  testWidgets('en attente : une adresse directe montre le menu fermé, sans rien demander au serveur', (t) async {
    final s = enAttente();
    await ouvrir(t, s, R.elections);
    expect(find.text('Menu pas encore ouvert'), findsOneWidget);
    expect(s.journal, isNot(contains('GET /elections/')));
  });

  testWidgets('en attente : les menus libres s’ouvrent', (t) async {
    await ouvrir(t, enAttente(), R.accueil);
    await toucher(t, rubrique('Vie étudiante'));
    await toucher(t, find.text('Actualités'));
    expect(lieu(t), R.actualites);
    expect(find.text('Menu pas encore ouvert'), findsNothing);
  });

  testWidgets('la validation ouvre les menus sans nouvelle connexion', (t) async {
    final s = enAttente();
    await ouvrir(t, s, R.accueil);
    s.moi.addAll({'inscription': 'validee', 'matricule': 'ETU-26-3635634-X'});
    for (final e in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(e);
    }
    await attendre(t);
    expect(find.textContaining('Les menus avec un cadenas'), findsNothing);
    await toucher(t, rubrique('Vie étudiante'));
    expect(find.bySemanticsLabel(RegExp('pas encore ouvert')), findsNothing);
    await toucher(t, find.text('Élections'));
    expect(lieu(t), R.elections);
  });

  testWidgets('d’un menu à l’autre, puis retour du téléphone : accueil', (t) async {
    await ouvrir(t, Serveur(), R.accueil);
    for (final (r, m, l) in [('Vie étudiante', 'e-Valve', R.valve), ('Échanges', 'Messages', R.messages), ('Vie étudiante', 'Mon auditoire', R.auditoire)]) {
      await toucher(t, rubrique(r));
      await toucher(t, find.text(m));
      expect(lieu(t), l);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
    }
    await t.binding.handlePopRoute();
    await attendre(t);
    expect(lieu(t), R.accueil);
  });

  testWidgets('panneau : changer de rubrique, refermer par la croix ou par le retour', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    await toucher(t, rubrique('Mon dossier'));
    expect(find.text('Mon CV'), findsOneWidget);
    await toucher(t, rubrique('Échanges'));
    expect(find.text('Mon CV'), findsNothing);
    expect(find.text('Rejoindre une campagne'), findsOneWidget);
    await toucher(t, find.bySemanticsLabel('Fermer le menu'));
    expect(find.text('Rejoindre une campagne'), findsNothing);
    await toucher(t, rubrique('Mon dossier'));
    await t.binding.handlePopRoute();
    await attendre(t);
    expect(find.text('Mon CV'), findsNothing);
    expect(lieu(t), R.valve);
  });

  testWidgets('carte pas encore créée : accueil et explication', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    await toucher(t, rubrique('Mon dossier'));
    await toucher(t, find.text('Carte de membre'));
    expect(lieu(t), R.accueil);
    expect(find.textContaining('dès le dépôt de votre dossier'), findsOneWidget);
  });

  for (final sortir in [true, false]) {
    testWidgets('page qui demande confirmation : ${sortir ? 'le menu demandé s’ouvre après' : 'rester annule le menu demandé'}', (t) async {
      t.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final r = GoRouter(initialLocation: R.accueil, routes: [
        routeMenu(R.accueil, const Text('page accueil')),
        routeMenu(R.cv, const _Gardee()),
        routeMenu(R.valve, const Text('page valve')),
      ]);
      final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: Serveur())), coffreProvider.overrideWithValue(coffre)]);
      addTearDown(() {
        r.dispose();
        k.dispose();
      });
      k.listen(sessionProvider, (_, _) {});
      await t.pump(const Duration(milliseconds: 50));
      await t.pumpWidget(UncontrolledProviderScope(container: k, child: MaterialApp.router(theme: theme(Brightness.light), routerConfig: r)));
      await attendre(t);
      await toucher(t, rubrique('Mon dossier'));
      await toucher(t, find.text('Mon CV'));
      expect(find.text('page gardée'), findsOneWidget);
      await toucher(t, rubrique('Vie étudiante'));
      await toucher(t, find.text('e-Valve'));
      expect(find.text('Quitter ?'), findsOneWidget);
      await toucher(t, find.text(sortir ? 'Oui' : 'Annuler'));
      if (!sortir) {
        expect(find.text('page gardée'), findsOneWidget);
        await toucher(t, find.text('page gardée')); // elle reprend son travail…
        await t.binding.handlePopRoute(); // … puis sort plus tard, par le retour
        await attendre(t);
        await toucher(t, find.text('Oui'));
      }
      expect(r.state.matchedLocation, sortir ? R.valve : R.accueil);
    });
  }

  testWidgets('la Coordination garde sa navigation', (t) async {
    final s = Serveur()
      ..moi = {'id': 2, 'role': 'coordination', 'email': 'c@exemple.test', 'first_name': 'Aline', 'last_name': 'M'};
    await ouvrir(t, s, R.accueil);
    expect(find.bySemanticsLabel('Mon dossier'), findsNothing);
    expect(find.byType(DansCadre), findsNothing);
  });

  testWidgets('petit téléphone couché : tout reste accessible', (t) async {
    await ouvrir(t, Serveur(), R.accueil);
    t.view.physicalSize = const Size(568, 320);
    await attendre(t);
    await t.ensureVisible(rubrique('Échanges').last);
    await attendre(t);
    await toucher(t, rubrique('Échanges'));
    expect(find.text('Rejoindre une campagne'), findsOneWidget);
    t.view.physicalSize = const Size(320, 568);
    await attendre(t);
    expect(find.text('Rejoindre une campagne'), findsOneWidget);
  });

  test('chaque menu a une adresse différente', () {
    final l = [for (final r in rubriquesMenu()) for (final m in r.menus) m.lieu];
    expect(l.toSet(), hasLength(l.length));
  });
}

/// Page qui, comme le CV ou le dossier Cohorte, demande avant de se fermer.
class _Gardee extends StatelessWidget {
  const _Gardee();
  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (fait, _) async {
        if (!fait && await confirmer(context, titre: 'Quitter ?', texte: '', oui: 'Oui') && context.mounted) context.pop();
      },
      child: const Scaffold(body: Center(child: Text('page gardée'))));
}
