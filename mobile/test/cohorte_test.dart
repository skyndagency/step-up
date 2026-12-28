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
import 'package:stepup_mobile/core/fichiers.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/cohorte/candidature.dart';
import 'package:stepup_mobile/features/cohorte/cohorte.dart';
import 'package:stepup_mobile/features/cohorte/ecran_cohorte.dart';

const _cohorte = {'number': 1, 'name': 'Cohorte 1', 'year': '2026-2027', 'apply_close': '2027-01-31'};

Json formulaire({bool complet = false}) => jsonDecode(jsonEncode({
      'A': {'nom': 'MBUYI', 'postnom': '', 'prenom': 'Grâce', 'sexe': complet ? 'F' : '', 'naissance_date': complet ? '2003-05-17' : '', 'naissance_pays': 'CD', 'naissance_ville': complet ? 'Kinshasa' : '', 'nationalites': ['CD'], 'adresse': {'commune': complet ? 'Gombe' : '', 'quartier': '', 'avenue': complet ? 'Du Commerce' : '', 'numero': ''}, 'pays': 'CD', 'ville': 'Kinshasa', 'tel': '+243820111222', 'email': 'grace.mbuyi@exemple.cd', 'liens': ''},
      'B': {'statut': complet ? 'en_cours' : '', 'university_id': complet ? 'un10' : null, 'faculte': '', 'filiere': 'Économie', 'niveau': 'bac3', 'promotion': complet ? 'm1' : '', 'annee_acad': '2026-2027', 'resultat': complet ? '72 %' : '', 'dispo_heures': complet ? '20' : '', 'dispo_jours': []},
      'C': {'volet1': complet ? '2A' : '', 'volet2': ''},
      'D': {for (final k in ['bureautique', 'digital', 'francais', 'anglais']) k: complet ? 'intermediaire' : '', 'autres_langues': [], 'experiences': ''},
      'E': {'zones': [], 'passeport': '', 'passeport_num': '', 'passeport_exp': '', 'cofinancement': '', 'justification': ''},
      'F': {'motivation': complet ? 'm' * 300 : '', 'honneur': complet, 'fait_a': 'Kinshasa', 'signature': complet ? 'grace  mbuyi' : ''},
    })) as Json;
Json piecesOk() => {'identite': {'name': 'id.jpg', 'size': 2000, 'type': 'image/jpeg', 'srv': 1}, 'statut_acad': {'name': 'carte.pdf', 'size': 3000, 'type': 'application/pdf', 'srv': 2}, 'cv': {'name': 'CV STEP-Up en ligne', 'online': true, 'size': 0}};

class Serveur implements HttpClientAdapter {
  Json? dossier;
  bool ouverte = true, perdreDepot = false, panne = false;
  int version = 0;
  Duration lenteurPiece = Duration.zero;
  final journal = <String>[];
  final brouillons = <Json>[];
  Json? depot;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    Json lu() => jsonDecode(jsonEncode(o.data)) as Json;
    journal.add('${o.method} ${o.path}');
    ResponseBody rep(Object? d, [int code = 200]) => ResponseBody.fromString(jsonEncode(d), code, headers: {'content-type': ['application/json']});
    if (panne && o.path.startsWith('/cohorte/')) throw DioException.connectionError(requestOptions: o, reason: 'coupure');
    switch (o.path) {
      case '/auth/refresh/':
        return rep({'access': 'a', 'user': {'id': 1, 'role': 'etudiant', 'first_name': 'Grâce', 'last_name': 'Mbuyi', 'postnom': 'Kalala', 'universite': 'Académie des Beaux-Arts de Kinshasa', 'inscription': 'validee', 'matricule': 'ETU-26-3635634-X'}});
      case '/cohorte/sync/':
        return rep({'mine': dossier, 'open': ouverte ? _cohorte : null});
      case '/cohorte/brouillon/':
        final j = lu();
        brouillons.add(j);
        dossier = {...?dossier, ...{'form': j['form'], 'pieces': j['pieces'], 'updated_at': 'v${++version}'}};
        return rep({'dossier': dossier});
      case '/cohorte/piece/':
        if (lenteurPiece > Duration.zero) await Future<void>.delayed(lenteurPiece);
        journal.add('piece reçue');
        return rep({'piece': {'name': 'x.pdf', 'size': 10, 'type': 'application/pdf', 'srv': 9}});
      case '/cohorte/deposer/':
        depot = lu();
        dossier = {...?dossier, 'status': 'deposee', 'ref': 'C1-027-0001', 'submitted_at': '2026-12-27T10:00:00Z', 'history': [{'at': '2026-12-27T10:00:00Z', 'action': 'Dossier déposé', 'detail': ''}]};
        if (perdreDepot) throw DioException.connectionError(requestOptions: o, reason: 'coupure');
        return rep({'dossier': dossier});
      case '/cv/me/':
        return rep({'cv': {'updated_at': '2026-12-20T10:00:00Z', 'personal': {'title': 'Économiste'}}});
    }
    return rep({});
  }
}

Json dossier({bool complet = false, String statut = 'brouillon'}) => {'srv': 5, 'status': statut, 'form': formulaire(complet: complet), 'pieces': complet ? piecesOk() : <String, dynamic>{}, 'history': <Object?>[], 'cohort': _cohorte};

late Reference _listes;
Future<Reference> listes() async => _listes;

Future<void> ouvrir(WidgetTester t, Serveur s, {double texte = 1.3, Size taille = const Size(360, 640), Brightness mode = Brightness.light}) async {
  t.view
    ..physicalSize = taille
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final routeur = GoRouter(initialLocation: R.cohorte, routes: [
    GoRoute(path: R.accueil, builder: (_, _) => const Text('accueil')),
    GoRoute(path: R.cohorte, builder: (_, _) => const EcranCohorte()),
  ]);
  final conteneur = ProviderContainer(overrides: [
    apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire('r'), adaptateur: s)),
    referenceProvider.overrideWith((_) => _listes),
  ]);
  addTearDown(conteneur.dispose);
  conteneur.listen(sessionProvider, (_, _) {});
  await t.pump(const Duration(milliseconds: 50));
  await t.pumpWidget(UncontrolledProviderScope(
      container: conteneur,
      child: MaterialApp.router(theme: theme(mode), routerConfig: routeur, scaffoldMessengerKey: messager, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(texte), disableAnimations: true), child: w!))));
  await attendre(t);
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> toucher(WidgetTester t, String x) async {
  final f = find.text(x).last;
  await t.ensureVisible(f);
  await attendre(t);
  await t.tap(f);
  await attendre(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting();
    final c = ProviderContainer();
    _listes = await c.read(referenceProvider.future);
    c.dispose();
  });

  test('règles : dossier vide, complet, étranger, signature', () {
    expect(manques(formulaire(), {}), [
      'A · sexe', 'A · date et lieu de naissance', 'A · adresse (commune, avenue)', 'B · statut actuel', 'B · université / institut', 'B · résultat de la dernière année', 'B · disponibilité hebdomadaire', 'C · volet principal',
      'D · niveaux (outils et langues)', 'F · motivation (300 caractères minimum)', 'F · déclaration sur l’honneur', 'F · signature (votre nom complet)', 'Pièce · pièce d’identité', 'Pièce · justificatif académique', 'Pièce · CV',
    ]);
    final f = formulaire(complet: true);
    expect(manques(f, piecesOk()), isEmpty);
    f['C']['volet2'] = '2C';
    expect(manques(f, piecesOk()).map(sectionDe).toSet(), {'E'});
    f['C']['volet2'] = '';
    f['F']['signature'] = 'Quelqu’un d’autre';
    expect(manques(f, piecesOk()), ['F · signature (votre nom complet)']);
    f['F']['signature'] = 'Grâce Mbuyi';
    f['A']['tel'] = '+24382';
    expect(manques(f, piecesOk()), ['A · téléphone']);
  });

  test('parcours académique : ce qui ne concorde plus est retiré', () async {
    final r = await listes();
    final b = <String, dynamic>{'statut': 'finaliste', 'promotion': 'm1', 'niveau': 'bac3'};
    expect((ajusterParcours(b, r).join(), b['promotion'], b['niveau']), ('promotion', '', 'bac3'));
    b['promotion'] = 'l2';
    expect(ajusterParcours(b, r), ['niveau']);
    expect(promotionsPossibles(b, r).map((p) => p.valeur), ['l2', 'l3', 'm2', 'doc']);
    b.addAll({'statut': 'jeune_diplome', 'niveau': 'bac'});
    expect((ajusterParcours(b, r).join(), b['promotion'], b['annee_acad']), ('niveau', 'dip', ''));
    b['statut'] = 'en_cours';
    ajusterParcours(b, r);
    expect((b['promotion'], b['annee_acad']), ('', anneeAcademique()));
    expect((anneeAcademique(DateTime(2027, 8)), anneeAcademique(DateTime(2027, 9))), ('2026-2027', '2027-2028'));
  });

  test('pièce : aucun enregistrement ne part pendant l’envoi, et la pièce est gardée', () async {
    final s = Serveur()
      ..dossier = dossier()
      ..lenteurPiece = const Duration(milliseconds: 300);
    final k = Candidature(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire(), adaptateur: s), Dossier(s.dossier!), await listes(), null);
    k.ecrire('A.sexe', 'F');
    final envoi = k.joindre('identite', Fichier('x.pdf', Uint8List.fromList(utf8.encode('%PDF-1')), 'application/pdf'));
    // Attendre le départ de la pièce, et non un délai fixe : la machine peut être chargée.
    for (var n = 0; n < 200 && !s.journal.contains('POST /cohorte/piece/'); n++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    k.ecrire('A.adresse.avenue', 'Kasaï');
    k.sauvegarde.vider().ignore();
    await envoi;
    expect(s.journal, ['POST /cohorte/brouillon/', 'POST /cohorte/piece/', 'piece reçue', 'POST /cohorte/brouillon/', ...s.journal.skip(4)]);
    expect((s.brouillons.last['pieces']['identite']['srv'], s.brouillons.last['form']['A']['adresse']['avenue']), (9, 'Kasaï'));
    k.dispose();
  });

  Candidature brouillon(Serveur s, [CoffreMemoire? c]) => Candidature(Api(base: 'https://exemple.test/api', coffre: c ?? CoffreMemoire(), adaptateur: s), Dossier(s.dossier!), _listes, null);
  Fichier pdf() => Fichier('x.pdf', Uint8List.fromList(utf8.encode('%PDF-1')), 'application/pdf');

  test('deux pièces demandées ensemble : une seule part, le dépôt attend la fin', () async {
    final s = Serveur()
      ..dossier = dossier(complet: true)
      ..lenteurPiece = const Duration(milliseconds: 150);
    final k = brouillon(s)..ecrire('A.ville', 'Matadi');
    final un = k.joindre('identite', pdf()), deux = k.joindre('statut_acad', pdf()), depot = k.deposer();
    expect((k.pieceEnCours, k.sauvegarde.enAttente), ('identite', true));
    await Future.wait([un, deux, depot]);
    expect(s.journal.where((x) => x == 'POST /cohorte/piece/').length, 1);
    expect(s.journal.last, 'POST /cohorte/deposer/');
    expect(s.brouillons.last['pieces']['identite']['srv'], 9);
    k.dispose();
  });

  test('sortie pendant un envoi : l’ancien écran n’écrit plus rien', () async {
    final s = Serveur()
      ..dossier = dossier()
      ..lenteurPiece = const Duration(milliseconds: 100);
    final k = brouillon(s), envoi = k.joindre('identite', pdf());
    await Future<void>.delayed(const Duration(milliseconds: 30));
    k
      ..sauvegarde.oublier()
      ..dispose();
    await envoi;
    expect(s.brouillons, isEmpty);
  });

  test('sans réseau : la saisie reste sur le téléphone, puis repart ; abandonnée si le dossier a changé ailleurs', () async {
    final s = Serveur()
          ..dossier = dossier()
          ..panne = true,
        c = CoffreMemoire();
    final k = brouillon(s, c)..ecrire('F.motivation', 'écrit sans réseau');
    expect(await k.sauvegarde.vider(), isFalse);
    k
      ..sauvegarde.oublier()
      ..dispose();
    expect(c.secours.length, 1);
    s.panne = false;
    final n = brouillon(s, c);
    expect((await n.reprendreSecours(), n.texte('F.motivation')), (true, 'écrit sans réseau'));
    expect(await n.sauvegarde.vider(), isTrue);
    expect((c.secours.length, s.brouillons.single['form']['F']['motivation']), (0, 'écrit sans réseau'));
    await n.garderSecours();
    n.dispose();
    s.dossier!['updated_at'] = 'ailleurs';
    final m = brouillon(s, c);
    expect((await m.reprendreSecours(), c.secours.length), (false, 0));
    m.dispose();
  });

  test('e-mail suivi d’une espace : enregistré sans elle', () {
    final k = brouillon(Serveur()..dossier = dossier())..ecrire('A.email', 'a@b.cd ');
    expect(k.texte('A.email'), 'a@b.cd');
    k
      ..sauvegarde.oublier()
      ..dispose();
  });

  testWidgets('retour dans l’application : le dossier modifié sur le site est relu', (t) async {
    final s = Serveur()..dossier = dossier();
    await ouvrir(t, s);
    s.dossier = {...dossier(complet: true), 'updated_at': 'site'};
    for (final e in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(e);
    }
    await attendre(t);
    expect(find.text('6 sections complètes sur 6'), findsOneWidget);
    expect(s.brouillons, isEmpty);
  });

  testWidgets('saisie, enregistrement automatique et reprise du compte', (t) async {
    final s = Serveur()..dossier = dossier();
    await ouvrir(t, s);
    expect(find.text('0 sections complètes sur 6'), findsOneWidget);
    await toucher(t, 'A · Identité et coordonnées');
    await toucher(t, 'Féminin');
    await t.pump(const Duration(seconds: 2));
    await attendre(t);
    final f = s.brouillons.last['form'] as Json;
    expect((f['A']['sexe'], f['A']['postnom'], f['B']['university_id'], f['A']['tel']), ('F', 'Kalala', 'un10', '+243820111222'));
    expect(find.textContaining('Enregistré à'), findsOneWidget);
  });

  testWidgets('volet à l’étranger : la section E apparaît, puis disparaît', (t) async {
    final s = Serveur()..dossier = dossier(complet: true);
    await ouvrir(t, s);
    expect(find.text('E · Stage à l’étranger'), findsNothing);
    await toucher(t, 'C · Volets visés');
    final puce = find.bySemanticsLabel('Choix 2 : Pilier 2C — Stage à l’étranger');
    await t.ensureVisible(puce);
    await attendre(t);
    await t.tap(puce);
    await attendre(t);
    await t.binding.handlePopRoute();
    await attendre(t);
    expect(find.text('E · Stage à l’étranger'), findsOneWidget);
  });

  for (final perdu in [false, true]) {
    testWidgets('dépôt${perdu ? ' dont la réponse se perd' : ''} : suivi affiché', (t) async {
      final s = Serveur()
        ..dossier = dossier(complet: true)
        ..perdreDepot = perdu;
      await ouvrir(t, s);
      await toucher(t, 'Vérifier et déposer');
      await toucher(t, 'Déposer mon dossier');
      await toucher(t, 'Déposer');
      expect(s.depot, {'university_name': 'Académie des Beaux-Arts de Kinshasa'});
      expect(find.text('Dossier C1-027-0001'), findsOneWidget);
      expect(s.journal.where((x) => x.endsWith('/deposer/')).length, 1);
    });
  }

  testWidgets('candidatures fermées, refus avec motif, dossier repris', (t) async {
    final s = Serveur()..ouverte = false;
    await ouvrir(t, s);
    expect(find.text('Candidatures fermées'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await ouvrir(t, Serveur()..dossier = {...dossier(complet: true, statut: 'non_retenu'), 'ref': 'C1-027-0002', 'decision': {'motif': 'Quota atteint'}});
    expect(find.textContaining('Motif : Quota atteint'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await ouvrir(t, Serveur()..dossier = {...dossier(), 'history': [{'at': null, 'action': 'x', 'detail': 'Formulaire repris de la Cohorte 1'}]});
    expect(find.textContaining('formulaire précédent a été repris'), findsOneWidget);
  });

  testWidgets('toutes les sections à 360 × 640, texte à 1,3 : aucun débordement', (t) async {
    final d = dossier(complet: true);
    d['form']['C']['volet2'] = '2C';
    d['form']['E'] = {'zones': ['Europe', 'FR'], 'passeport': 'oui', 'passeport_num': 'OP123', 'passeport_exp': '2099-01-01', 'cofinancement': 'non', 'justification': 'j' * 200};
    for (final mode in Brightness.values) {
      await ouvrir(t, Serveur()..dossier = jsonDecode(jsonEncode(d)) as Json, mode: mode);
      await toucher(t, 'A · Identité et coordonnées');
      for (var i = 0; i < 7; i++) {
        final l = find.byType(Bouton).last;
        await t.tap(l);
        await attendre(t);
      }
      expect(find.text('Dossier complet. Vérifiez le récapitulatif puis déposez-le.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });
}
