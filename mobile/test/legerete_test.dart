import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/economie.dart';
import 'package:stepup_mobile/core/fichiers.dart';
import 'package:stepup_mobile/core/memoire.dart';
import 'package:stepup_mobile/core/memoire_fichiers.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/fichier_serveur.dart';
import 'package:stepup_mobile/design/theme.dart';

import 'vie_etudiante_test.dart' hide main;

/// Serveur qui répond « inchangée » comme le vrai, et qui sert des images.
class ServeurLeger extends Serveur {
  String marque = 'aaa';
  bool coupe = false, mobile = true;
  int entieres = 0, inchangees = 0, images = 0, confirmees = 0;
  String marqueImage = 'i1';
  bool retiree = false;
  Uint8List image = img.encodePng(img.Image(width: 4, height: 4));
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async {
    if (coupe) throw DioException.connectionError(requestOptions: o, reason: 'coupure');
    if (o.path.endsWith('/cover/')) {
      if (retiree) return ResponseBody.fromString('{"detail":"Introuvable."}', 404, headers: {'content-type': ['application/json']});
      final e = {if (marqueImage.isNotEmpty) 'etag': ['"$marqueImage"']};
      if (marqueImage.isNotEmpty && o.headers['If-None-Match'] == '"$marqueImage"') {
        confirmees++;
        return ResponseBody.fromString('', 304, headers: e);
      }
      images++;
      return ResponseBody.fromBytes(image, 200, headers: {'content-type': ['image/png'], ...e});
    }
    if (o.path == '/messages/sync/' && o.headers['X-Stepup-Memoire'] == '1' && mobile) {
      if (o.headers['If-None-Match'] == '"$marque"') {
        inchangees++;
        return ResponseBody.fromString('', 304, headers: {'etag': ['"$marque"']});
      }
      entieres++;
      final r = await super.fetch(o, a, b);
      r.headers['etag'] = ['W/"$marque"'];
      return r;
    }
    return super.fetch(o, a, b);
  }
}

const adresse = '/news/1/cover/';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoireVive memoire;
  late ServeurLeger s;
  Api client() => Api(base: 'https://exemple.test/api', coffre: coffre, memoire: memoire, adaptateur: s);
  setUpAll(preparer);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await EconomieNotifier.demarrer();
    coffre = CoffreMemoire('jeton');
    memoire = MemoireVive();
    s = ServeurLeger();
  });

  group('réponse inchangée', () {
    test('la liste gardée sert, sa date avance, puis une nouvelle version la remplace', () async {
      var api = client();
      await api.reprendre();
      await api.lire('/messages/sync/');
      final cle = api.cleMemoire('/messages/sync/');
      memoire.contenu[cle] = memoire.contenu[cle]!.replaceFirst(RegExp('"le":"[^"]*"'), '"le":"2020-01-01T00:00:00"');
      expect(((await api.lire('/messages/sync/')) as Json)['messages'], hasLength(2));
      expect((s.entieres, s.inchangees), (1, 1));
      expect(memoire.contenu[cle], isNot(contains('2020-01-01')));
      s
        ..marque = 'bbb'
        ..reponses['/messages/sync/'] = {'messages': [message(3)]};
      expect(((await api.lire('/messages/sync/')) as Json)['messages'], hasLength(1));
      await api.lire('/messages/sync/');
      expect((s.entieres, s.inchangees), (2, 2));
    });
    test('une copie abîmée est redemandée en entier ; une vérification n’utilise jamais la copie', () async {
      final api = client();
      await api.reprendre();
      await api.lire('/messages/sync/');
      memoire.contenu[api.cleMemoire('/messages/sync/')] = '{"e":"aaa","le":"x","d":{';
      expect(await api.lire('/messages/sync/'), isA<Map>());
      s.inchangees = 0;
      await api.get('/messages/sync/');
      expect(s.inchangees, 0);
    });
    test('serveur d’avant la mise à jour : tout marche comme avant', () async {
      s.mobile = false;
      final api = client();
      await api.reprendre();
      await api.lire('/messages/sync/');
      expect(await api.lire('/messages/sync/'), isA<Map>());
    });
  });

  group('images gardées', () {
    Future<List<Uint8List>> voir(Api a, {bool telecharger = true}) => a.image(adresse, telecharger: telecharger).toList();
    void vieillir(Api a, Duration d) {
      final cle = a.cleMemoire('image $adresse'), g = memoire.images[cle]!;
      memoire.images[cle] = (octets: g.octets, le: DateTime.now().subtract(d), marque: g.marque);
    }

    Future<Api> relancer() async {
      final a = client();
      await a.reprendre();
      return a;
    }

    test('téléchargée une fois, puis confirmée sans être renvoyée ; remplacée ailleurs : la nouvelle suit aussitôt', () async {
      var api = await relancer();
      expect(await voir(api), [s.image]);
      expect(await voir(api), [s.image]);
      expect((s.images, s.confirmees), (1, 0), reason: 'vue à l’instant');
      vieillir(api, const Duration(minutes: 5));
      api = await relancer();
      expect(await voir(api), [s.image]);
      expect((s.images, s.confirmees), (1, 1));
      vieillir(api, const Duration(minutes: 5));
      api = await relancer();
      final ancienne = s.image;
      s
        ..image = Uint8List.fromList([...s.image, 0])
        ..marqueImage = 'i2';
      expect(await voir(api), [ancienne, s.image]);
      s.coupe = true;
      vieillir(api, const Duration(days: 9));
      api = client();
      api.garderCompte({'id': 1});
      expect(await voir(api), [s.image], reason: 'sans réseau, celle du téléphone');
    });
    test('serveur sans empreinte : pas de second téléchargement avant 12 heures', () async {
      s.marqueImage = '';
      var api = await relancer();
      await voir(api);
      vieillir(api, const Duration(hours: 3));
      api = await relancer();
      await voir(api);
      expect(s.images, 1);
    });
    test('deux cartes : un seul téléchargement ; remplacée pendant ce temps : jamais regardée comme à jour', () async {
      final api = await relancer();
      final a = voir(api), b = voir(api);
      await Future.wait([a, b]);
      expect(s.images, 1);
      await api.oublierImage(adresse);
      final c = voir(api);
      await Future<void>.delayed(Duration.zero);
      await api.oublierImage(adresse);
      await c;
      expect(memoire.images, isEmpty);
      await voir(api);
      expect(s.images, 3);
    });
    test('après l’envoi d’une photo, tout est confirmé ; retirée du serveur : elle disparaît', () async {
      final api = await relancer();
      await voir(api);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      api.confirmerImages();
      await voir(api);
      expect(s.confirmees, 1);
      api.confirmerImages();
      s.retiree = true;
      await expectLater(voir(api), throwsA(isA<ErreurApi>()));
    });
    test('déconnexion : effacée ; économie : jamais téléchargée', () async {
      final api = await relancer();
      expect(await voir(api, telecharger: false), isEmpty);
      expect(s.images, 0);
      await voir(api);
      expect(await voir(api, telecharger: false), hasLength(1));
      await api.fermer();
      expect(memoire.images, isEmpty);
    });
    test('fichiers : place limitée, les plus anciennes partent, les réponses restent', () async {
      final d = await Directory.systemTemp.createTemp('stepup-images');
      addTearDown(() => d.delete(recursive: true));
      final m = MemoireFichiers(() async => Directory('${d.path}/x'), placeImages: 400);
      await m.ecrire('liste', 'x' * 500);
      for (final n in ['a', 'b', 'c']) {
        await m.ecrireImage(n, Uint8List(100), 'm$n');
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(await m.lireImage('a'), isNull);
      final c = (await m.lireImage('c'))!;
      expect((c.octets.length, c.marque), (100, 'mc'));
      expect(await m.lire('liste'), hasLength(500));
      await m.effacerImage('c');
      expect(await m.lireImage('c'), isNull);
      m.ecrireImage('z', Uint8List(10), '').ignore();
      await m.vider();
      expect(await m.lireImage('b'), isNull);
      expect(await m.lireImage('z'), isNull);
    });
    testWidgets('économie de données : la liste attend, la fiche télécharge', (t) async {
      final api = client();
      await t.runAsync(api.reprendre);
      final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(api), coffreProvider.overrideWithValue(coffre)]);
      addTearDown(k.dispose);
      await k.read(economieProvider.notifier).choisir(true);
      expect((await SharedPreferences.getInstance()).getBool('economie'), isTrue);
      Future<void> montrer(bool liste) async {
        await t.pumpWidget(UncontrolledProviderScope(container: k, child: MaterialApp(theme: theme(Brightness.light), home: liste ? const ImageListe(adresse) : const ImageServeur(adresse, defaut: Text('vide')))));
        await attendre(t);
      }

      await montrer(true);
      expect((find.byType(Image).evaluate().length, s.images), (0, 0));
      await montrer(false);
      expect((find.byType(Image).evaluate().length, s.images), (1, 1));
      await montrer(true);
      expect((find.byType(Image).evaluate().length, s.images), (1, 1), reason: 'déjà sur le téléphone');
      s.retiree = true;
      api.confirmerImages();
      await k.read(economieProvider.notifier).choisir(false);
      k.invalidate(imageProvider);
      await montrer(false);
      expect(find.text('vide'), findsOneWidget, reason: 'retirée du serveur');
      expect(t.takeException(), isNull);
    });
  });

  group('photos envoyées', () {
    test('très grande photo : réduite sans déformation ni rotation perdue', () async {
      // Bruit : une image unie serait trop légère pour passer par la réduction du système.
      final i = img.Image(width: 3000, height: 2000);
      var x = 7;
      for (final p in i) {
        x = (x * 1103515245 + 12345) & 0x7fffffff;
        p.setRgb(p.x < 1500 ? 200 + x % 50 : x % 50, x >> 8 & 63, x >> 16 & 63);
      }
      i.exif.imageIfd.orientation = 6; // photo prise debout
      final o = img.encodeJpg(i, quality: 95);
      expect(o.length, greaterThan(2 * 1024 * 1024));
      final r = await preparerImage(o, cote: 1200);
      expect((r.largeur, r.hauteur), (800, 1200));
      final f = img.decodeJpg(r.octets)!;
      expect(f.getPixel(400, 100).r, greaterThan(150), reason: 'la gauche passe en haut');
      expect(f.getPixel(400, 1100).r, lessThan(100));
    });
  });

  testWidgets('longue liste : seuls les éléments proches de l’écran sont construits, avec les mêmes marges', (t) async {
    t.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final vus = <int>{};
    Future<Rect> montrer(bool longue) async {
      vus.clear();
      await t.pumpWidget(MaterialApp(theme: theme(Brightness.light), home: Ecran(key: ValueKey(longue), longue: longue, ecart: 16, enfants: [for (var i = 0; i < 200; i++) Builder(builder: (_) {
            vus.add(i);
            return SizedBox(height: 80, child: Text('n$i'));
          })])));
      return t.getRect(find.ancestor(of: find.text('n3'), matching: find.byType(SizedBox)).first);
    }

    final avant = await montrer(false);
    expect(vus, hasLength(200));
    final apres = await montrer(true);
    expect(vus.length, lessThan(20));
    expect(apres, avant);
    await t.scrollUntilVisible(find.text('n150'), 600, scrollable: find.byType(Scrollable).first);
    expect(find.text('n0'), findsNothing);
  });

  testWidgets('longue liste : un élément ajouté en tête ne ferme pas le clavier de la recherche', (t) async {
    final q = TextEditingController(), f = FocusNode();
    Future<void> montrer(bool alerte) => t.pumpWidget(MaterialApp(theme: theme(Brightness.light), home: Ecran(longue: true, enfants: [if (alerte) const Text('alerte'), TextField(controller: q, focusNode: f), for (var i = 0; i < 50; i++) SizedBox(key: ValueKey(i), height: 80)])));
    await montrer(false);
    await t.tap(find.byType(TextField));
    await t.pump();
    final avant = t.state(find.byType(TextField));
    await montrer(true);
    await t.pump();
    expect(t.state(find.byType(TextField)), same(avant));
    expect(f.hasFocus, isTrue);
  });
}
