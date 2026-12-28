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

/// Le menu de l'étudiant : barre d'icônes, tiroir, cadenas, fermeture, retour.
void main() {
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  Future<void> toucher(WidgetTester t, Finder f) async {
    await t.tap(f.last);
    await attendre(t);
  }

  Finder bouton() => find.bySemanticsLabel('Ouvrir le menu');

  /// Ouvre le tiroir et y choisit un menu.
  Future<void> menu(WidgetTester t, String nom) async {
    await toucher(t, bouton());
    await t.ensureVisible(find.text(nom).last);
    await attendre(t);
    await toucher(t, find.text(nom));
  }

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
    expect(find.bySemanticsLabel(RegExp('pas encore ouvert')), findsNWidgets(10), reason: 'cadenas sur la barre d’icônes');
    await toucher(t, bouton());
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
    await menu(t, 'Actualités');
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
    await toucher(t, bouton());
    expect(find.bySemanticsLabel(RegExp('pas encore ouvert')), findsNothing);
    await toucher(t, find.bySemanticsLabel('Fermer le menu'));
    await menu(t, 'Élections');
    expect(lieu(t), R.elections);
  });

  testWidgets('d’un menu à l’autre, puis retour du téléphone : accueil', (t) async {
    await ouvrir(t, Serveur(), R.accueil);
    for (final (m, l) in [('e-Valve', R.valve), ('Messages', R.messages), ('Mon auditoire', R.auditoire)]) {
      await menu(t, m);
      expect(lieu(t), l);
      expect(find.text('Mon dossier'), findsNothing, reason: 'le tiroir s’est refermé');
      expect(find.bySemanticsLabel('Retour'), findsNothing);
    }
    await t.binding.handlePopRoute();
    await attendre(t);
    expect(lieu(t), R.accueil);
  });

  testWidgets('tiroir : fermé par la croix, le retour, le fond ou en le poussant', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    for (final fermer in [
      () => toucher(t, find.bySemanticsLabel('Fermer le menu')),
      () => t.binding.handlePopRoute(),
      () => t.tapAt(const Offset(350, 400)),
      () => t.fling(find.text('Mon dossier'), const Offset(-200, 0), 900),
    ]) {
      expect(find.text('Mon CV'), findsNothing);
      await toucher(t, bouton());
      expect(find.text('Mon CV'), findsOneWidget);
      await fermer();
      await attendre(t);
      expect(find.text('Mon CV'), findsNothing);
      expect(lieu(t), R.valve);
    }
    // Le menu déjà ouvert : le tiroir se referme seulement.
    await menu(t, 'e-Valve');
    expect(lieu(t), R.valve);
  });

  testWidgets('barre d’icônes : un menu en un seul geste, sans ouvrir le tiroir', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    for (final (m, l) in [(RegExp('^Messages'), R.messages), ('Mon auditoire', R.auditoire), ('Accueil', R.accueil)]) {
      await t.ensureVisible(find.bySemanticsLabel(m).first);
      await attendre(t);
      await toucher(t, find.bySemanticsLabel(m));
      expect(lieu(t), l);
    }
    await ouvrir(t, enAttente(), R.valve);
    await t.ensureVisible(find.bySemanticsLabel('Mon auditoire, pas encore ouvert'));
    await attendre(t);
    await toucher(t, find.bySemanticsLabel('Mon auditoire, pas encore ouvert'));
    expect(find.textContaining('s’ouvrira dès que votre inscription'), findsOneWidget);
    expect(lieu(t), R.valve);
  });

  testWidgets('barre d’icônes : elle se range après une minute, le tiroir la ramène', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    Finder icone() => find.bySemanticsLabel(RegExp('^Messages'));
    expect(icone(), findsOneWidget);
    await t.pump(const Duration(seconds: 40));
    await toucher(t, find.bySemanticsLabel('Actualités')); // elle sert : une minute de plus
    await t.pump(const Duration(seconds: 40));
    await attendre(t);
    expect(icone(), findsOneWidget);
    await t.pump(const Duration(seconds: 25));
    await attendre(t);
    expect(icone(), findsNothing);
    expect(bouton(), findsOneWidget, reason: 'il reste le bouton du menu');
    expect(t.getTopLeft(find.byType(Barre).last).dx, 0, reason: 'la page prend toute la largeur');
    await menu(t, 'Messages');
    expect(lieu(t), R.messages);
    expect(find.bySemanticsLabel('e-Valve'), findsOneWidget, reason: 'la barre est revenue');
    await t.pump(const Duration(seconds: 65));
    await attendre(t);
    expect(find.bySemanticsLabel('e-Valve'), findsNothing);
  });

  testWidgets('tiroir : le compte en bas', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    await toucher(t, bouton());
    await toucher(t, find.bySemanticsLabel('Mon compte'));
    expect(find.textContaining('Se déconnecter'), findsOneWidget);
  });

  testWidgets('carte pas encore créée : accueil et explication', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    await menu(t, 'Carte de membre');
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
        routeMenu(R.accueil, const Scaffold(appBar: Barre('Accueil'), body: Text('page accueil'))),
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
      await menu(t, 'Mon CV');
      expect(find.text('page gardée'), findsOneWidget);
      await menu(t, 'e-Valve');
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
    expect(bouton(), findsNothing);
    expect(find.byType(DansCadre), findsNothing);
  });

  testWidgets('petit téléphone couché : tout reste accessible', (t) async {
    await ouvrir(t, Serveur(), R.accueil);
    t.view.physicalSize = const Size(568, 320);
    await attendre(t);
    await menu(t, 'Rejoindre une campagne');
    expect(lieu(t), R.campagneVide);
    t.view.physicalSize = const Size(320, 568);
    await attendre(t);
    await menu(t, 'Messages');
    expect(lieu(t), R.messages);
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
      child: const Scaffold(appBar: Barre('Page'), body: Center(child: Text('page gardée'))));
}
