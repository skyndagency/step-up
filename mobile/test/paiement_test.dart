import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/paiement/ecran_paiement.dart';
import 'package:stepup_mobile/features/paiement/paiement.dart';

const _code = 'PAY-CARTE';

/// Faux serveur de paiement : un seul paiement en attente à la fois, comme PayView.
class FauxServeur implements HttpClientAdapter {
  bool test = false, ouvert = true, panne = false, reponsePerdue = false, paye = false;
  int envois = 0, verifications = 0, enCours = 0, enCoursMax = 0;
  Duration lenteur = const Duration(milliseconds: 5);
  Json? dernier;
  Object? corps;

  Json creer(Json c) => dernier = {'reference': 'PAY-REF$envois', 'amount': '5000.00', 'currency': 'CDF', 'method': c['method'], 'operator_label': c['operator'] == null ? '' : 'Orange Money', 'phone': c['phone'] ?? '', 'status': 'pending', 'note': ''};
  void repondre(String statut, [String note = '']) {
    dernier!.addAll({'status': statut, 'note': note, if (statut == 'confirmed') 'confirmed_at': '2026-12-28T10:00:00Z'});
    paye = statut == 'confirmed';
  }

  Json _detail() => {
        ...dernier!,
        if (dernier!['status'] == 'pending') ...{
          'test_mode': test,
          'instructions': dernier!['method'] == 'virement' ? {'kind': 'virement', 'lines': [['Bénéficiaire', 'STEP-Up · Coordination des étudiants'], ['Banque', 'Banque exemple'], ['Compte', '0001'], ['Montant', '5 000.00 CDF'], ['Motif à indiquer', dernier!['reference']]]} : {'kind': 'push', 'text': 'x'},
        }
      };

  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    ResponseBody rep(Object? d, [int code = 200]) => ResponseBody.fromString(jsonEncode(d), code, headers: {'content-type': ['application/json']});
    Never coupe() => throw DioException.connectionError(requestOptions: o, reason: 'panne');
    if (o.path == '/auth/refresh/') return rep({'access': 'a', 'user': {'id': 1, 'role': 'etudiant', 'first_name': 'Grâce', 'last_name': 'Mbuyi', 'telephone': '0820111222', 'matricule': 'ETU-26-3635634-X'}});
    if (o.path == '/cohorte/carte/') return rep({'step': 'paiement', 'card': {'cohort': 'C1', 'paid': paye}});
    if (o.path.startsWith('/paiements/p/') && o.method == 'GET') {
      verifications++;
      if (++enCours > enCoursMax) enCoursMax = enCours;
    }
    await Future<void>.delayed(lenteur);
    if (o.path.startsWith('/paiements/p/') && o.method == 'GET') enCours--;
    if (panne) coupe();
    if (o.path.endsWith('/pay/')) {
      envois++;
      corps = o.data;
      if (paye) return rep({'detail': 'Votre carte de membre est déjà réglée.'}, 409);
      creer((o.data as Map).cast());
      if (reponsePerdue) {
        reponsePerdue = false;
        coupe();
      }
      return rep(_detail(), 201);
    }
    if (o.path.endsWith('/test/')) {
      (o.data as Map)['outcome'] == 'fail' ? repondre('failed', 'Mode test : paiement refusé par l\'opérateur (simulation).') : repondre('confirmed');
      return rep(_detail());
    }
    if (o.path.startsWith('/paiements/p/')) return rep(_detail());
    return rep({
      'code': _code, 'title': 'Carte de membre STEP-Up', 'kind': 'carte', 'price': '5000.00', 'currency': 'CDF', 'state': ouvert ? 'open' : 'closed', 'remaining': null, 'free': false, 'test_mode': test,
      'methods': {'mobile_money': 'Mobile Money', 'virement': 'Virement bancaire'},
      'operators': {'mpesa': 'M-Pesa (Vodacom)', 'orange': 'Orange Money', 'airtel': 'Airtel Money', 'afrimoney': 'Afrimoney (Africell)'},
      'mine': {'ticket': paye ? {'code': 'X'} : null, 'last_payment': dernier},
    });
  }
}

late ProviderContainer _boite;
EtatPaiement get etat => _boite.read(paiementProvider(_code));
PaiementNotifier get agent => _boite.read(paiementProvider(_code).notifier);

Future<void> attendre(WidgetTester t, [int ms = 400]) async {
  for (var i = 0; i < ms; i += 50) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> ouvrir(WidgetTester t, FauxServeur s, {Brightness mode = Brightness.light}) async {
  t.view
    ..physicalSize = const Size(360, 640)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final routeur = GoRouter(initialLocation: R.payer(_code), routes: [
    GoRoute(path: '/payer/:code', builder: (_, e) => EcranPaiement(code: e.pathParameters['code']!)),
    GoRoute(path: R.accueil, builder: (_, _) => const Text('accueil')),
    GoRoute(path: R.carte, builder: (_, _) => const Text('ma carte')),
  ]);
  _boite = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire('r'), adaptateur: s))]);
  final b = _boite;
  addTearDown(() {
    routeur.dispose();
    b.dispose();
  });
  b.listen(sessionProvider, (_, _) {});
  await t.pump(const Duration(milliseconds: 50));
  await t.pumpWidget(UncontrolledProviderScope(
      container: b,
      child: MaterialApp.router(theme: theme(mode), routerConfig: routeur, builder: (c, e) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3), disableAnimations: true), child: e!))));
  await attendre(t);
}

Future<void> toucher(WidgetTester t, String texte) async {
  await t.ensureVisible(find.text(texte));
  await t.pump();
  await t.tap(find.text(texte));
  await t.pump();
}

/// Ferme l'écran : les minuteurs doivent s'arrêter avec lui (le test échoue s'il en reste un).
Future<void> fermer(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await attendre(t);
}

/// Vraies polices de l'application : les largeurs de texte sont celles du téléphone.
Future<void> preparer() async {
  await initializeDateFormatting();
  for (final (famille, fichiers) in [('InterTight', ['InterTight_300Light', 'InterTight_400Regular', 'InterTight_500Medium']), ('RobotoMono', ['RobotoMono_400Regular'])]) {
    final l = FontLoader(famille);
    for (final f in fichiers) {
      l.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    await l.load();
  }
}

void main() {
  setUpAll(preparer);

  testWidgets('Mobile Money : du choix à la confirmation du serveur', (t) async {
    final s = FauxServeur();
    await ouvrir(t, s);
    expect(find.text('5\u00a0000\u00a0FC'), findsOneWidget);
    expect(find.text('Cohorte 1 · Grâce Mbuyi'), findsOneWidget);
    await toucher(t, 'Continuer');
    await attendre(t);
    expect(find.text('820 111 222'), findsOneWidget);
    await toucher(t, 'Payer 5\u00a0000\u00a0FC');
    expect(find.text('Choisissez votre opérateur Mobile Money.', skipOffstage: false), findsOneWidget);
    expect(s.envois, 0);
    await toucher(t, 'Orange Money');
    await toucher(t, 'Payer 5\u00a0000\u00a0FC');
    await attendre(t);
    expect(s.corps, {'method': 'mobile_money', 'operator': 'orange', 'phone': '+243820111222'});
    expect(find.textContaining('au +243 820 111 222'), findsOneWidget);
    expect(find.text('Simulation (mode test)'.toUpperCase(), skipOffstage: false), findsNothing);
    expect(find.textContaining('Mode test', skipOffstage: false), findsNothing);
    await attendre(t, 3200);
    expect(etat.etape, EtapePaiement.attente);
    s.repondre('confirmed');
    await attendre(t, 3200);
    expect(find.text('Paiement confirmé'), findsOneWidget);
    await toucher(t, 'Ouvrir ma carte');
    await attendre(t);
    expect(find.text('ma carte'), findsOneWidget);
    await fermer(t);
  });

  testWidgets('numéro incomplet : rien n’est envoyé', (t) async {
    final s = FauxServeur();
    await ouvrir(t, s);
    await agent.continuer();
    agent.choisirOperateur('mpesa');
    await agent.payer('820 11');
    await t.pump();
    expect(find.text('Numéro Mobile Money incomplet.', skipOffstage: false), findsOneWidget);
    expect(s.envois, 0);
    await fermer(t);
  });

  testWidgets('pas de double envoi', (t) async {
    final s = FauxServeur()..lenteur = const Duration(milliseconds: 300);
    await ouvrir(t, s);
    await agent.continuer();
    agent.choisirOperateur('orange');
    await attendre(t);
    await t.tap(find.text('Payer 5\u00a0000\u00a0FC'));
    agent.payer('820111222').ignore();
    await t.pump();
    await t.tap(find.text('Payer 5\u00a0000\u00a0FC'));
    await attendre(t, 800);
    expect(s.envois, 1);
    expect(etat.etape, EtapePaiement.attente);
    await fermer(t);
  });

  testWidgets('réponse perdue : le paiement déjà créé est repris, pas doublé', (t) async {
    final s = FauxServeur()..reponsePerdue = true;
    await ouvrir(t, s);
    await agent.continuer();
    agent.choisirOperateur('orange');
    agent.payer('820111222').ignore();
    await attendre(t);
    expect(etat.etape, EtapePaiement.mobile);
    expect(find.textContaining('Serveur injoignable', skipOffstage: false), findsOneWidget);
    agent.payer('820111222').ignore();
    await attendre(t);
    expect(s.envois, 1);
    expect(etat.etape, EtapePaiement.attente);
    await fermer(t);
  });

  testWidgets('reprise d’un paiement en attente, puis refus et nouvel essai', (t) async {
    final s = FauxServeur()..creer({'method': 'mobile_money', 'operator': 'orange', 'phone': '+243820111222'});
    await ouvrir(t, s, mode: Brightness.dark);
    expect(find.text('Validez sur votre téléphone'), findsOneWidget);
    s.repondre('failed', 'Solde insuffisant.');
    await attendre(t, 3200);
    expect(find.text('Le paiement n’a pas abouti'), findsOneWidget);
    expect(find.text('Solde insuffisant.', skipOffstage: false), findsOneWidget);
    final n = s.verifications;
    await attendre(t, 7000);
    expect(s.verifications, n);
    await toucher(t, 'Réessayer');
    await attendre(t);
    expect(etat.etape, EtapePaiement.mobile);
    expect(etat.remplace, isFalse);
    await fermer(t);
  });

  testWidgets('déjà réglée : confirmé dès l’ouverture, ou après un refus du serveur (409)', (t) async {
    final s = FauxServeur();
    await ouvrir(t, s);
    s
      ..creer({'method': 'mobile_money'})
      ..repondre('confirmed');
    await agent.continuer();
    agent.choisirOperateur('orange');
    agent.payer('820111222').ignore();
    await attendre(t);
    expect(etat.etape, EtapePaiement.confirme);
    await fermer(t);
    await ouvrir(t, s);
    expect(find.text('Paiement confirmé'), findsOneWidget);
    await fermer(t);
  });

  testWidgets('mode test : bandeau et simulation, seulement si le serveur le dit', (t) async {
    final s = FauxServeur()
      ..test = true
      ..creer({'method': 'mobile_money', 'operator': 'orange', 'phone': '+243820111222'});
    await ouvrir(t, s);
    expect(find.text('Mode test : aucun argent ne circule.'), findsOneWidget);
    await toucher(t, 'Paiement refusé');
    await attendre(t);
    expect(etat.etape, EtapePaiement.refuse);
    s.creer({'method': 'mobile_money', 'operator': 'orange', 'phone': '+243820111222'});
    agent.charger().ignore();
    await attendre(t);
    await toucher(t, 'Paiement réussi');
    await attendre(t);
    expect(etat.etape, EtapePaiement.confirme);
    await fermer(t);
  });

  testWidgets('virement : lignes du serveur et motif copié', (t) async {
    String? copie;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (m) async {
      if (m.method == 'Clipboard.setData') copie = (m.arguments as Map)['text'] as String;
      return null;
    });
    final s = FauxServeur();
    await ouvrir(t, s);
    await toucher(t, 'Virement bancaire');
    await toucher(t, 'Continuer');
    await attendre(t);
    expect(s.corps, {'method': 'virement'});
    expect(find.text('Banque exemple', skipOffstage: false), findsOneWidget);
    await toucher(t, 'Copier le motif');
    await attendre(t);
    expect(copie, 'PAY-REF1');
    await fermer(t);
    await attendre(t, 5000);
  });

  testWidgets('vérification : une à la fois, ralentie en panne, arrêtée en arrière-plan', (t) async {
    final s = FauxServeur()..creer({'method': 'mobile_money', 'operator': 'orange', 'phone': '+243820111222'});
    await ouvrir(t, s);
    s
      ..lenteur = const Duration(seconds: 5)
      ..verifications = 0;
    await attendre(t, 16000);
    expect(s.enCoursMax, 1);
    expect(s.verifications, inInclusiveRange(2, 3));
    s
      ..lenteur = const Duration(milliseconds: 5)
      ..panne = true;
    await attendre(t, 9000);
    expect(etat.horsLigne, isTrue);
    s.verifications = 0;
    await attendre(t, 30000);
    expect(s.verifications, lessThan(4));
    for (final e in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(e);
    }
    s
      ..panne = false
      ..verifications = 0;
    await attendre(t, 40000);
    expect(s.verifications, 0);
    s.repondre('confirmed');
    for (final e in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(e);
    }
    await attendre(t);
    expect(etat.etape, EtapePaiement.confirme);
    await fermer(t);
  });

  testWidgets('paiements fermés : aucun moyen proposé', (t) async {
    await ouvrir(t, FauxServeur()..ouvert = false);
    expect(etat.etape, EtapePaiement.ferme);
    expect(find.text('Continuer'), findsNothing);
    await fermer(t);
  });
}
