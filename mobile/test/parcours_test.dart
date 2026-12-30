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
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/carte/carte_face.dart';
import 'package:stepup_mobile/features/carte/ecran_carte.dart';
import 'package:stepup_mobile/features/parcours/ecran_accueil.dart';
import 'package:stepup_mobile/features/parcours/parcours.dart';

const _mat = 'ETU-26-3635634-X';

class FauxServeur implements HttpClientAdapter {
  Json moi = {'id': 1, 'role': 'etudiant', 'first_name': 'Grâce', 'last_name': 'Mbuyi', 'email': 'grace.mbuyi@exemple.cd', 'inscription': 'validee', 'matricule': _mat};
  Json carte = {'step': 'cohorte', 'message': '', 'card': null};
  int nonLues = 0;
  bool panneCarte = false;
  final chemins = <String>[];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    chemins.add(o.path);
    ResponseBody rep(Object? d) => ResponseBody.fromString(jsonEncode(d), 200, headers: {'content-type': ['application/json']});
    if (o.path == '/cohorte/carte/' && panneCarte) throw DioException.connectionError(requestOptions: o, reason: 'panne');
    return rep(switch (o.path) {
      '/auth/refresh/' => {'access': 'a', 'user': moi},
      '/auth/me/' => moi,
      '/cohorte/carte/' => carte,
      '/notifications/' => {'unread': nonLues, 'results': []},
      _ => {},
    });
  }

  void avecCarte({required bool payee, String nom = 'Mbuyi', String? photo}) => carte = {
        'step': payee ? 'payee' : 'paiement',
        'card': {'nom': nom, 'postnom': 'Kalala', 'prenom': 'Grâce', 'university': 'Université de Kinshasa', 'matricule': _mat, 'cohort': 'C1', 'issued_at': '2026-12-28T10:00:00Z', 'paid': payee, 'photo': photo, 'pay_code': 'PAY-CARTE', 'price': '5000', 'currency': 'CDF'}
      };
}

Future<GoRouter> ouvrir(WidgetTester t, FauxServeur s, {String lieu = R.accueil, double texte = 1.3, Brightness mode = Brightness.light}) async {
  t.view
    ..physicalSize = const Size(360, 640)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final routeur = GoRouter(initialLocation: lieu, routes: [
    GoRoute(path: R.accueil, builder: (_, _) => const EcranAccueil()),
    GoRoute(path: R.carte, builder: (_, _) => const EcranCarte()),
    GoRoute(path: '/payer/:code', builder: (_, e) => Text('payer ${e.pathParameters['code']}')),
    GoRoute(path: R.corriger, builder: (_, _) => const Text('corriger')),
  ]);
  final boite = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire('r'), adaptateur: s))]);
  addTearDown(() {
    routeur.dispose();
    boite.dispose();
  });
  boite.listen(sessionProvider, (_, _) {});
  await t.pump(const Duration(milliseconds: 50));
  await t.pumpWidget(UncontrolledProviderScope(
      container: boite,
      child: MaterialApp.router(theme: theme(mode), routerConfig: routeur, builder: (c, e) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(texte), disableAnimations: true), child: e!))));
  await attendre(t);
  return routeur;
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Fait défiler tout l'écran : un débordement hors de la vue ferait aussi échouer le test.
Future<void> parcourir(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await t.pump(const Duration(milliseconds: 50));
  }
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

  group('calculerParcours', () {
    Utilisateur u({String ins = 'validee', String? mat = _mat, bool cp = false}) => Utilisateur(id: 1, inscription: ins, matricule: mat, confirmeParCp: cp ? DateTime(2026) : null);
    EtatCarte carte(bool payee) => EtatCarte(etape: payee ? 'payee' : 'paiement', carte: CarteMembre(matricule: _mat, payee: payee));
    const f = Avancee.fait, i = Avancee.ici, v = Avancee.avenir, x = Avancee.erreur, sans = EtatCarte(etape: 'cohorte');
    final cas = <(String, Utilisateur, EtatCarte?, Situation, List<Avancee>)>[
      ('demande envoyée', u(ins: 'attente', mat: null), null, Situation.demande, [f, i, v, v, v]),
      ('matricule vide', u(ins: 'attente', mat: ''), sans, Situation.demande, [f, i, v, v, v]),
      ('à corriger', u(ins: 'refusee', mat: null), null, Situation.corriger, [x, v, v, v, v]),
      ('matricule, ni CP ni dossier', u(), sans, Situation.matricule, [f, f, i, i, v]),
      ('CP confirmé, sans dossier', u(cp: true), sans, Situation.matricule, [f, f, f, i, v]),
      ('dossier déposé, CP pas encore confirmé', u(), carte(false), Situation.regler, [f, f, i, f, i]),
      ('dossier déposé, CP confirmé', u(cp: true), carte(false), Situation.regler, [f, f, f, f, i]),
      ('carte payée, CP pas encore confirmé', u(), carte(true), Situation.debloquee, [f, f, i, f, f]),
      ('tout est fait', u(cp: true), carte(true), Situation.debloquee, [f, f, f, f, f]),
    ];
    for (final (nom, moi, etat, situation, avancees) in cas) {
      test(nom, () {
        final p = calculerParcours(moi, etat);
        expect(p.situation, situation);
        expect([for (final e in p.etapes) e.avancee], avancees);
        expect(p.faites, avancees.where((a) => a == f).length);
        expect(p.confirme, moi.confirmeParCp != null);
      });
    }
  });

  test('photo : données valides seulement', () {
    expect(photoDonnees('data:image/png;base64,AAEC'), [0, 1, 2]);
    for (final p in [null, '', '/api/cv/photo/?t=x', 'https://exemple.test/a.png', 'data:text/html,x', 'data:image/png;base64,', 'data:image/png;base64,@@@', 'data:image/png']) {
      expect(photoDonnees(p), isNull, reason: '$p');
    }
  });

  group('accueil à 360 × 640, texte à 1,3', () {
    testWidgets('demande envoyée', (t) async {
      final s = FauxServeur()..nonLues = 3;
      s.moi.addAll({'inscription': 'attente', 'matricule': null});
      await ouvrir(t, s);
      expect(find.text('Bonjour Grâce.'), findsOneWidget);
      expect(find.text('Demande envoyée'), findsOneWidget);
      expect(find.descendant(of: find.byType(Compteur), matching: find.text('3')), findsOneWidget);
      await parcourir(t);
    });

    testWidgets('à corriger : motif et accès au formulaire', (t) async {
      final s = FauxServeur();
      s.moi.addAll({'inscription': 'refusee', 'matricule': null, 'inscription_note': 'Le nom ne correspond pas.'});
      await ouvrir(t, s);
      expect(find.textContaining('« Le nom ne correspond pas. »'), findsOneWidget);
      await t.ensureVisible(find.text('Corriger mon profil'));
      await t.pump();
      await t.tap(find.text('Corriger mon profil'));
      await attendre(t);
      expect(find.text('corriger'), findsOneWidget);
    });

    for (final cp in [false, true]) {
      testWidgets('matricule attribué, CP ${cp ? 'confirmé' : 'à contacter'}', (t) async {
        final s = FauxServeur();
        s.moi['cp_validated_at'] = cp ? '2026-12-28T10:00:00Z' : null;
        await ouvrir(t, s, mode: Brightness.dark);
        expect(find.text('À valider'), cp ? findsNothing : findsOneWidget);
        expect(find.text(cp ? 'Déposez votre dossier Cohorte' : 'Contactez votre CP', skipOffstage: false), findsOneWidget);
        await parcourir(t);
      });
    }

    testWidgets('carte à régler sans confirmation du CP : aperçu sans QR code, bouton de paiement', (t) async {
      final s = FauxServeur()..avecCarte(payee: false, nom: 'Mbuyi-Tshibangu wa Kalombo Ntumba-Mukendi-Lukusa-Kabongo', photo: 'data:image/png;base64,AAEC');
      await ouvrir(t, s);
      expect(find.byType(CarteFace), findsOneWidget);
      expect(find.byType(CodeQr), findsNothing);
      expect(find.text('Aperçu · à régler'), findsOneWidget);
      expect(find.textContaining('Prière de contacter votre CP', skipOffstage: false), findsOneWidget);
      await t.ensureVisible(find.textContaining('Payer ma carte'));
      await t.pump();
      expect(find.text('Payer ma carte · 5\u00a0000\u00a0FC'), findsOneWidget);
      await t.tap(find.textContaining('Payer ma carte'));
      await attendre(t);
      expect(find.text('payer PAY-CARTE'), findsOneWidget);
    });

    testWidgets('carte débloquée : QR code du matricule seul', (t) async {
      await ouvrir(t, FauxServeur()..avecCarte(payee: true));
      expect(t.widget<CodeQr>(find.byType(CodeQr)).texte, _mat);
      expect(find.text('Présenter ma carte'), findsOneWidget);
      await parcourir(t);
    });

    testWidgets('panne puis « Réessayer »', (t) async {
      final s = FauxServeur()
        ..avecCarte(payee: true)
        ..panneCarte = true;
      await ouvrir(t, s);
      expect(find.textContaining('Serveur injoignable'), findsOneWidget);
      expect(find.byType(CarteFace), findsNothing);
      s.panneCarte = false;
      await t.tap(find.text('Réessayer'));
      await attendre(t);
      expect(find.byType(CarteFace), findsOneWidget);
    });

    testWidgets('retour au premier plan : compte et carte relus', (t) async {
      final s = FauxServeur();
      await ouvrir(t, s);
      s
        ..avecCarte(payee: false)
        ..chemins.clear();
      for (final e in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(e);
      }
      await attendre(t);
      expect(s.chemins.toSet(), {'/auth/me/', '/cohorte/carte/', '/notifications/', '/paiements/scan/', '/auditoires/me/', '/profil/photo/'});
      expect(s.chemins, hasLength(6));
      expect(find.byType(CarteFace), findsOneWidget);
    });

    testWidgets('compte : identité et déconnexion après confirmation', (t) async {
      final s = FauxServeur();
      await ouvrir(t, s);
      await t.tap(find.bySemanticsLabel('Mon compte'));
      await attendre(t);
      expect(find.text('grace.mbuyi@exemple.cd'), findsOneWidget);
      await t.ensureVisible(find.text('Se déconnecter'));
      await t.pump();
      await t.tap(find.text('Se déconnecter'));
      await attendre(t);
      expect(s.chemins, isNot(contains('/auth/logout/')));
      await t.ensureVisible(find.text('Oui, me déconnecter'));
      await t.pump();
      await t.tap(find.text('Oui, me déconnecter'));
      await attendre(t);
      expect(s.chemins, contains('/auth/logout/'));
      expect(find.text('Bonjour Grâce.'), findsNothing);
    });
  });

  group('carte en plein écran', () {
    final reglages = <String>[];
    setUp(() {
      reglages.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('github.com/aaassseee/screen_brightness'), (m) async {
        reglages.add(m.method);
        return null;
      });
    });

    testWidgets('carte non payée : jamais de QR code, retour à l’accueil', (t) async {
      final r = await ouvrir(t, FauxServeur()..avecCarte(payee: false), lieu: R.carte);
      expect(r.state.matchedLocation, R.accueil);
      expect(find.byType(CodeQr), findsNothing);
      expect(reglages, isEmpty);
    });

    testWidgets('carte payée : QR code, luminosité au maximum puis rétablie', (t) async {
      final r = await ouvrir(t, FauxServeur()..avecCarte(payee: true, nom: 'Mbuyi-Tshibangu wa Kalombo Ntumba'), lieu: R.carte);
      expect(t.widget<CodeQr>(find.byType(CodeQr)).texte, _mat);
      expect(find.text('Cohorte 1'), findsOneWidget);
      expect(reglages, ['setApplicationScreenBrightness']);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(reglages.last, 'resetApplicationScreenBrightness');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(reglages.last, 'setApplicationScreenBrightness');
      r.go(R.accueil);
      await attendre(t);
      expect(reglages.last, 'resetApplicationScreenBrightness');
    });
  });
}
