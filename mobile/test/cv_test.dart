import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/fichiers.dart';
import 'package:stepup_mobile/core/sauvegarde.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/cv/cadrage.dart';
import 'package:stepup_mobile/features/cv/cv.dart';
import 'package:stepup_mobile/features/cv/ecran_cv.dart';
import 'package:stepup_mobile/features/cv/ecran_partage.dart';
import 'package:stepup_mobile/features/cv/editeur.dart';
import 'package:stepup_mobile/features/cv/pdf.dart';

Json exemple({String modele = 'moderne', String fin = '', int lignes = 3}) => {
      'template': modele, 'color': '#0e2a47', 'photo_frame': 'rounded', 'passport_photo_url': '/api/cv/photo/?t=1:x', 'show_passport_photo': true,
      'passport_crop_data': {'w': 600, 'h': 800, 'zoom': 1.5, 'cx': .5, 'cy': .4},
      'personal': {'full_name': 'Grâce Mbuyi Kalala', 'title': 'Comptable junior · Économie', 'summary': 'Rigoureuse, à l’aise avec les chiffres$fin. ' * 4, 'phone': '+243820111222', 'email': 'une.adresse.vraiment.tres.longue.pour.la.colonne@exemple.cd', 'city': 'Kinshasa', 'country': 'RDC', 'linkedin': 'linkedin.com/in/grace', 'github': '', 'portfolio': ''},
      'sections': [
        {'key': 'experience', 'visible': true, 'items': [
          {'id': 'a', 'visible': true, 'role': 'Stagiaire comptable', 'company': 'Horizon Finance', 'city': 'Kinshasa', 'start': '2025-03', 'end': '', 'current': true, 'description': List.generate(lignes, (i) => 'Ligne $i : ${'suivi des factures et des pièces ' * 5}').join('\n')},
          {'id': 'b', 'visible': false, 'role': 'ENTREE MASQUEE'},
          {'id': 'c', 'visible': true, 'role': '', 'level': 3},
          {'id': 'd', 'visible': true, 'role': 'Bénévole', 'company': 'Clinique', 'start': '2023-01', 'end': '2023-06', 'description': 'texte sans fin ' * 500},
        ]},
        {'key': 'education', 'visible': true, 'items': [{'id': 'e', 'diploma': 'Licence', 'school': 'Université de Kinshasa', 'start': '2022', 'end': '2025-07'}]},
        {'key': 'skills', 'visible': true, 'items': [for (final n in ['Excel', 'Comptabilité générale', 'Audit']) {'id': n, 'name': n, 'level': 4}]},
        {'key': 'languages', 'visible': true, 'items': [{'id': 'l', 'name': 'Français', 'level': 'C2 · Bilingue'}, {'id': 'm', 'name': 'Lingala', 'level': 'Langue maternelle'}]},
        {'key': 'projects', 'visible': true, 'items': [{'id': 'p', 'title': 'Outil de caisse', 'link': 'exemple.cd/projet', 'date': '2025-02', 'description': 'Suivi'}]},
        {'key': 'references', 'visible': true, 'items': [{'id': 'r', 'name': 'M. Kabongo', 'role': 'Directeur', 'company': 'Horizon', 'contact': '+243 999'}]},
      ],
      'badge': {'label': 'Candidat · Cohorte 1', 'matricule': 'ETU-26-3635634-X', 'mention': 'C1'},
      'version': 0, 'versions': [], 'slug': 'grace', 'is_public': false, 'updated_at': null,
    };

Uint8List photo(int l, int h) => img.encodeJpg(img.Image(width: l, height: h)..clear(img.ColorRgb8(180, 120, 90)));

/// Serveur du CV en mémoire : garde le contenu reçu, décide la date, le lien et la visibilité.
class ServeurCv implements HttpClientAdapter {
  ServeurCv([Json? cv]) : cv = cv ?? exemple();
  Json cv;
  List<Json> propositions = [];
  final appels = <(String, Object?)>[];
  Completer<void>? attente;
  bool perdre = false;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    appels.add(('${o.method} ${o.path}', o.data is FormData ? 'fichier:${(o.data as FormData).files.single.key}' : jsonDecode(jsonEncode(o.data))));
    if (o.path == '/cv/me/photo/') await attente?.future;
    if (o.method == 'PUT') cv = {...cv, ...(o.data as Map)['cv'] as Json, 'updated_at': '2026-12-28T10:00:00Z'};
    if (o.path == '/cv/me/visibilite/') cv['is_public'] = (o.data as Map)['is_public'];
    if (o.path.startsWith('/cv/propositions/') && perdre) {
      perdre = false;
      ((cv['sections'] as List)[0]['items'] as List).insert(0, {'id': 'act-7'});
      throw DioException.connectionError(requestOptions: o, reason: 'coupure');
    }
    final d = switch (o.path) {
      '/cv/me/' || '/cv/me/visibilite/' => {'cv': cv},
      '/cv/me/photo/' => {'url': '/api/cv/photo/?t=9:neuf'},
      '/cv/propositions/' => {'proposals': propositions},
      final p when p.startsWith('/cv/propositions/') => {'ok': true, 'cv': cv},
      _ => {},
    };
    return ResponseBody.fromString(jsonEncode(d), 200, headers: {'content-type': ['application/json']});
  }

  Iterable<Json> get envois => appels.where((a) => a.$1 == 'PUT /cv/me/').map((a) => a.$2 as Json);
}

EditeurCv editeur(ServeurCv s) {
  final e = EditeurCv(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire(), adaptateur: s), s.cv, delai: const Duration(milliseconds: 5));
  addTearDown(e.dispose);
  return e;
}

Future<void> ouvrir(WidgetTester t, ServeurCv s, Widget ecran, {Size taille = const Size(360, 640), double texte = 1.3}) async {
  t.view
    ..physicalSize = taille
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire(), adaptateur: s)), moiProvider.overrideWithValue(null)],
      child: MaterialApp(theme: theme(Brightness.light), builder: (_, e) => MediaQuery(data: MediaQueryData(size: taille, textScaler: TextScaler.linear(texte), disableAnimations: true), child: e!), home: ecran)));
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sortie = Platform.environment['CV_SORTIE'];
  for (final m in ['moderne', 'classique', 'minimal']) {
    test('PDF $m : plusieurs pages, accents, entrées masquées ou vides', () async {
      for (final (fin, n) in [('', 3), (' œuvre 10 € 中', 60)]) {
        final o = await construireCvPdf(exemple(modele: m, fin: fin, lignes: n), photo: photo(600, 800));
        expect(String.fromCharCodes(o.take(5)), '%PDF-');
        if (sortie != null) File('$sortie/$m-$n.pdf').writeAsBytesSync(o);
      }
      await construireCvPdf({'template': m, 'personal': {}, 'sections': []});
    });
  }

  test('enregistrement : corps exact, versions et champs inconnus renvoyés tels quels', () async {
    final v = {'version': 4, 'saved_at': '2026-12-01T08:00:00Z', 'template': 'minimal', 'personal': {'full_name': 'Avant'}, 'sections': []};
    final s = ServeurCv(exemple()..['version'] = 4..['versions'] = [v]..['futur'] = {'a': 1});
    ((((s.cv['sections'] as List)[0] as Map)['items'] as List)[0] as Map)['cle_du_site'] = 'x';
    final e = editeur(s), avant = copie(e.cv);
    e.modifier((_) => e.perso['title'] = 'Auditrice');
    expect(await e.sauvegarde.vider(), isTrue);
    (avant['personal'] as Map)['title'] = 'Auditrice';
    expect(s.envois.single, {'cv': avant, 'manual': false});
    expect(e.versions, [v]);
    expect((e.cv['updated_at'], cvPret(e.cv)), ('2026-12-28T10:00:00Z', true));
  });

  test('cvPret : enregistré et titre rempli', () {
    expect(cvPret({'updated_at': null, 'personal': {'title': 'x'}}), isFalse);
    expect(cvPret({'updated_at': '2026', 'personal': {'title': ' '}}), isFalse);
    expect(cvPret({}), isFalse);
  });

  test('versions : dix au plus, restauration sans perdre l’état actuel', () async {
    final s = ServeurCv(), e = editeur(s);
    for (var i = 0; i < 11; i++) {
      await e.creerVersion();
    }
    expect((e.versions.length, e.versions.first['version'], s.envois.last['manual']), (10, 11, true));
    expect(e.versions.first.containsKey('versions'), isFalse);
    e.modifier((_) => e.perso['title'] = 'Autre');
    await e.creerVersion();
    await e.restaurer(e.versions[1]);
    expect((e.perso['title'], e.numero, (e.versions[1]['personal'] as Map)['title']), ('Comptable junior · Économie', 13, 'Autre'));
  });

  test('restauration : un état jamais enregistré comme version est gardé d’abord', () async {
    final e = editeur(ServeurCv());
    await e.creerVersion();
    e.modifier((_) => e.perso['title'] = 'Jamais gardé');
    await e.restaurer(e.versions.first);
    expect(e.perso['title'], 'Comptable junior · Économie');
    expect(e.versions.map((v) => (v['personal'] as Map)['title']), contains('Jamais gardé'));
  });

  test('proposition acceptée mais réponse perdue : l’expérience n’est pas effacée', () async {
    final s = ServeurCv(jsonDecode(jsonEncode(exemple())) as Json)..perdre = true, e = editeur(s);
    await expectLater(e.repondre({'id': 7, 'item': {'id': 'act-7', 'role': 'Atelier'}}, oui: true), throwsA(isA<ErreurApi>()));
    expect(await e.sauvegarde.vider(), isTrue);
    expect((((s.envois.last['cv'] as Map)['sections'] as List)[0]['items'] as List)[0]['id'], 'act-7');
  });

  test('saisie gardée sur le téléphone et reprise', () async {
    final s = ServeurCv(), c = CoffreMemoire(), api = Api(base: 'https://exemple.test/api', coffre: c, adaptateur: s);
    final e = EditeurCv(api, s.cv, compte: 1)..modifier((x) => (x['personal'] as Map)['city'] = 'Goma');
    await e.garderSecours();
    e
      ..sauvegarde.oublier()
      ..dispose();
    final n = EditeurCv(api, s.cv, compte: 1), autre = EditeurCv(api, s.cv, compte: 2);
    expect((await n.reprendreSecours(), n.perso['city'], await autre.reprendreSecours()), (true, 'Goma', false));
    expect((await n.sauvegarde.vider(), c.secours.length), (true, 0));
    n.dispose();
    autre.dispose();
  });

  test('entrées et rubriques : ajouter, remplacer, déplacer, retirer', () {
    final e = editeur(ServeurCv());
    e.poserEntree('education', {'id': 'n', 'diploma': 'Master'});
    e.poserEntree('education', {'id': 'n', 'diploma': 'Master 2'});
    e.deplacerEntree('education', 'n', -1);
    e.deplacerEntree('education', 'n', -1);
    expect(e.entrees('education').map((x) => x['diploma']), ['Master 2', 'Licence']);
    e.retirerEntree('education', 'n');
    expect(e.entrees('education').length, 1);
    e.deplacerSection('education', -1);
    expect(e.sections.first['key'], 'education');
  });

  test('CV ancien ou incomplet : complété sans erreur', () {
    final e = editeur(ServeurCv({'sections': [{'key': 'inconnue', 'items': null}, {'key': 'skills', 'items': [{'name': 'Excel'}]}]}));
    expect(e.sections.length, 7);
    expect(e.entrees('skills').single['id'], isNotEmpty);
  });

  test('proposition acceptée : en tête des expériences, une seule fois, puis renvoyée', () async {
    final s = ServeurCv(), e = editeur(s), p = {'id': 7, 'item': {'id': 'act-7', 'role': 'Atelier · Excel'}};
    await e.repondre(p, oui: true);
    await e.repondre(p, oui: true);
    await e.sauvegarde.vider();
    expect(s.appels.first.$1, 'POST /cv/propositions/7/');
    expect(s.appels.first.$2, {'accept': true});
    expect(e.entrees('experience').map((x) => x['id']), ['act-7', 'a', 'b', 'c', 'd']);
    expect((((s.envois.last['cv'] as Map)['sections'] as List)[0]['items'] as List)[0]['id'], 'act-7');
    final n = e.entrees('experience').length;
    await e.repondre({'id': 8, 'item': {'id': 'non'}}, oui: false);
    expect(e.entrees('experience').length, n);
  });

  test('photo : aucun enregistrement entre l’envoi du fichier et son ajout au CV', () async {
    final s = ServeurCv()..attente = Completer(), e = editeur(s);
    final envoi = e.poserPhoto(ImagePrete(photo(600, 800), 600, 800), Cadrage(600, 800, zoom: 2));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    e.modifier((_) => e.perso['city'] = 'Goma');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(s.appels.map((a) => a.$1), ['POST /cv/me/photo/']);
    expect(s.appels.single.$2, 'fichier:photo');
    s.attente!.complete();
    await envoi;
    final cv = s.envois.last['cv'] as Map;
    expect((cv['passport_photo_url'], (cv['passport_crop_data'] as Map)['zoom'], (cv['personal'] as Map)['city'], e.sauvegarde.etat), ('/api/cv/photo/?t=9:neuf', 2, 'Goma', EtatSauvegarde.ok));
  });

  test('photo trop petite refusée', () {
    ImagePrete i(int l, int h) => ImagePrete(Uint8List(0), l, h);
    expect(refusPhoto(i(299, 800)), contains('299 × 800'));
    expect(refusPhoto(i(600, 399)), isNotNull);
    expect(refusPhoto(i(300, 400)), isNull);
  });

  test('cadrage : l’image couvre toujours le cadre', () {
    for (final (l, h) in [(600, 800), (1400, 700), (500, 1400)]) {
      for (final (z, x, y) in [(1.0, .5, .5), (.2, 0.0, 1.0), (9.0, 1.0, 0.0), (double.nan, double.nan, .5)]) {
        final c = Cadrage(l, h, zoom: z, cx: x, cy: y), p = c.placer(300);
        expect(c.zoom, inInclusiveRange(1, 4));
        expect(p.x, lessThanOrEqualTo(1e-6));
        expect(p.y, lessThanOrEqualTo(1e-6));
        expect(p.x + p.l, greaterThanOrEqualTo(300 - 1e-6));
        expect(p.y + p.h, greaterThanOrEqualTo(400 - 1e-6));
        expect(p.l / p.h, closeTo(l / h, 1e-6));
      }
    }
    // Même résultat que cropStyle du site : image 1200 × 800, zoom 2, centre (0,6 ; 0,5).
    final p = Cadrage(1200, 800, zoom: 2, cx: .6).placer(100);
    expect([p.l, p.h, p.x], [closeTo(400, 1e-6), closeTo(800 / 3, 1e-6), closeTo(-190, 1e-6)]);
    expect(Cadrage.lire({'w': 0, 'h': 5}), isNull);
    expect(Cadrage.lire(Cadrage(600, 800, zoom: 1.5, cy: .4).json())!.json(), Cadrage(600, 800, zoom: 1.5, cy: .4).json());
  });

  group('écrans à 360 × 640, texte à 1,3', () {
    setUp(() => initializeDateFormatting('fr'));
    ServeurCv serveur() => ServeurCv(exemple()..['passport_photo_url'] = null)..propositions = [{'id': 7, 'item': {'id': 'act-7', 'role': 'Atelier · Excel avancé pour la gestion', 'company': 'STEP-Up', 'city': 'Kinshasa', 'start': '2026-11', 'end': '2026-12'}, 'activity': {'title': 'Excel'}}];
    Future<void> aller(WidgetTester t, String texte) async {
      await t.pump(const Duration(seconds: 5)); // un message bref peut couvrir le bas de l'écran
      await t.pumpAndSettle();
      expect(find.text(texte), findsWidgets);
      await t.ensureVisible(find.text(texte).last);
      await t.pumpAndSettle();
      await t.tap(find.text(texte).last);
      await t.pumpAndSettle();
    }

    testWidgets('proposition, saisie d’une expérience, couleur, retour', (t) async {
      final s = serveur();
      await ouvrir(t, s, const EcranCv());
      await aller(t, 'Oui, l’ajouter');
      expect(find.text('Ajouter cette activité à votre CV ?'), findsNothing);
      await aller(t, 'Expériences professionnelles et stages');
      expect(find.textContaining('Atelier · Excel'), findsOneWidget);
      await aller(t, 'Stagiaire comptable');
      expect(find.text('Fin : mois'), findsNothing, reason: 'poste actuel : pas de date de fin');
      await t.enterText(find.byType(TextField).first, 'Comptable');
      await aller(t, 'Poste actuel');
      expect(find.text('Fin : mois'), findsOneWidget);
      await aller(t, 'Terminé');
      expect(find.text('Comptable'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(jsonEncode(s.envois.last), allOf(contains('"role":"Comptable"'), contains('act-7')));
    });

    testWidgets('versions, partage, informations et cadrage sans débordement', (t) async {
      final s = serveur();
      await ouvrir(t, s, const EcranCv());
      await aller(t, 'Informations générales');
      await t.drag(find.byType(ListView).last, const Offset(0, -2000));
      await t.pumpAndSettle();
      await aller(t, 'Terminé');
      await aller(t, 'Versions du CV');
      await aller(t, 'Garder une version maintenant');
      expect(find.text('Version 1'), findsOneWidget);
      final e = editeur(s);
      await ouvrir(t, s, EcranPartageCv(e));
      await aller(t, 'Rendre public');
      expect(find.text('Rendre votre CV public ?'), findsOneWidget);
      expect(s.cv['is_public'], isFalse, reason: 'rien avant la confirmation');
      await t.tap(find.text('Rendre public').last);
      await t.pumpAndSettle();
      expect((s.cv['is_public'], find.text('CV public').evaluate().length), (true, 1));
      await t.drag(find.byType(ListView), const Offset(0, -2000));
      await t.pumpAndSettle();
      await ouvrir(t, s, EcranCadrage(image: MemoryImage(photo(600, 800)), depart: Cadrage(600, 800)), taille: const Size(640, 360));
      await t.drag(find.byType(ListView), const Offset(0, -2000));
      await t.pumpAndSettle();
    });

    testWidgets('retour : la saisie part avant de quitter, et le CV est relu', (t) async {
      final s = serveur();
      final routeur = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => Consumer(builder: (c, ref, _) => TextButton(onPressed: () => c.push('/cv'), child: Text('titre : ${(ref.watch(cvProvider).value?['personal'] as Map?)?['title']}')))),
        GoRoute(path: '/cv', builder: (_, _) => const EcranCv()),
      ]);
      addTearDown(routeur.dispose);
      await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire(), adaptateur: s)), moiProvider.overrideWithValue(null)], child: MaterialApp.router(theme: theme(Brightness.dark), routerConfig: routeur)));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('titre : Comptable'));
      await t.pumpAndSettle();
      await aller(t, 'Informations générales');
      await t.enterText(find.byType(TextField).at(1), 'Auditrice');
      await t.tap(find.text('Terminé'));
      await t.pumpAndSettle();
      expect(s.envois, isEmpty);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('titre : Auditrice'), findsOneWidget);
    });

    testWidgets('cadrage au doigt : la photo suit, la page ne défile pas', (t) async {
      Cadrage? r;
      await ouvrir(t, serveur(), Builder(builder: (c) => TextButton(onPressed: () async => r = await Navigator.push(c, MaterialPageRoute<Cadrage>(builder: (_) => EcranCadrage(image: MemoryImage(photo(600, 800)), depart: Cadrage(600, 800, zoom: 2)))), child: const Text('go'))));
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      final avant = t.getTopLeft(find.byType(PhotoCadree));
      await t.dragFrom(t.getCenter(find.byType(PhotoCadree)), const Offset(0, -60));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byType(PhotoCadree)), avant);
      await t.tap(find.text('Valider le cadrage'));
      await t.pumpAndSettle();
      expect(r!.cy, greaterThan(.5));
      expect((r!.zoom, r!.cx), (2, .5));
    });
  });
}
