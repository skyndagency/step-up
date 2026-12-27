import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/memoire.dart';
import 'package:stepup_mobile/core/memoire_fichiers.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/reseau.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/bandeau_reseau.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/messages/file_envoi.dart';
import 'package:stepup_mobile/features/messages/messages.dart';

import 'vie_etudiante_test.dart' hide main;

/// Serveur que l'on débranche. [refus] : la session n'est plus valable. [lent] : attente avant chaque réponse.
class ServeurCoupe extends Serveur {
  bool coupe = false, refus = false;
  final pannes = <String>{};
  Duration? lent;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async {
    if (lent != null) await Future<void>.delayed(lent!);
    if (coupe) {
      journal.add('coupé ${o.method} ${o.path}');
      throw DioException.connectionError(requestOptions: o, reason: 'coupure');
    }
    if (pannes.contains(o.path)) return ResponseBody.fromString('', 502);
    if (refus && o.path == '/auth/refresh/') return ResponseBody.fromString('{"detail":"Session expirée."}', 401, headers: {'content-type': ['application/json']});
    return super.fetch(o, a, b);
  }

  int fois(String cle) => journal.where((x) => x == cle).length;
}

late MemoireVive memoire;
late Reference _ref;
Api client(Serveur s, {Duration patience = const Duration(seconds: 5)}) => Api(base: 'https://exemple.test/api', coffre: coffre, memoire: memoire, adaptateur: s, patience: patience);

/// Ouvre l'application comme au lancement, bandeau compris.
Future<ProviderContainer> lancer(WidgetTester t, Serveur s, [String? lieu]) async {
  t.view
    ..physicalSize = const Size(360, 720)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(client(s)), coffreProvider.overrideWithValue(coffre), referenceProvider.overrideWith((_) => _ref)]);
  addTearDown(k.dispose);
  final routeur = k.read(routeurProvider);
  await t.pumpWidget(UncontrolledProviderScope(
      key: UniqueKey(), container: k, child: MaterialApp.router(theme: theme(Brightness.light), routerConfig: routeur, scaffoldMessengerKey: messager, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: BandeauReseau(enfant: w!)))));
  await attendre(t);
  if (lieu != null) {
    routeur.push<void>(lieu);
    await attendre(t);
  }
  return k;
}

Future<void> ecrire(WidgetTester t, String corps) async {
  await toucher(t, 'Écrire un message');
  await toucher(t, 'Choisir ou saisir une adresse e-mail');
  await toucher(t, 'Aline Mukendi');
  await saisir(t, 'Objet', 'Horaire');
  await saisir(t, 'Message', corps);
  await toucher(t, 'Envoyer');
}

/// Le serveur range le message envoyé, comme le vrai.
void recevoir(ServeurCoupe s) => s.envois['POST /messages/'] = (c) {
      final l = (s.reponses['/messages/sync/'] as Json)['messages'] as List;
      s.reponses['/messages/sync/'] = {'messages': [...l, {...message(50 + l.length, de: 'grace@exemple.test', a: 'aline@exemple.test', corps: '${c['body']}'), 'subject': c['subject']}]};
      return null;
    };

Future<void> prelude() async {
  await preparer();
  final k = ProviderContainer();
  _ref = await k.read(referenceProvider.future);
  k.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prelude);
  setUp(() {
    coffre = CoffreMemoire('jeton');
    memoire = MemoireVive();
  });

  group('lecture gardée', () {
    test('sans réseau, la dernière réponse ; jamais pour une vérification', () async {
      final s = ServeurCoupe(), api = client(s);
      await api.reprendre();
      expect(await api.lire('/messages/sync/'), isA<Map>());
      s.coupe = true;
      DateTime? date;
      var retours = 0;
      api
        ..onCoupure = ((d) => date = d)
        ..onRetour = () => retours++;
      expect(((await api.lire('/messages/sync/')) as Json)['messages'], hasLength(2));
      expect(date, isNotNull);
      expect(api.coupe, isTrue);
      await expectLater(api.get('/messages/sync/'), throwsA(isA<ErreurApi>()));
      await expectLater(api.lire('/notifications/'), throwsA(isA<ErreurApi>()), reason: 'jamais lue');
      s.coupe = false;
      await api.get('/auth/me/');
      expect((api.coupe, retours), (false, 1));
    });
    test('un refus du serveur n’est jamais remplacé par une donnée gardée', () async {
      final s = ServeurCoupe(), api = client(s);
      await api.reprendre();
      await api.lire('/elections/3/');
      s.interdits.add('/elections/3/');
      await expectLater(api.lire('/elections/3/'), throwsA(isA<ErreurApi>().having((e) => e.code, 'code', 403)));
    });
    test('effacée à la déconnexion et à une autre connexion ; rien sans « Rester connecté »', () async {
      final s = ServeurCoupe(), api = client(s);
      await api.reprendre();
      await api.lire('/messages/sync/');
      expect(memoire.contenu, isNotEmpty);
      await api.fermer();
      expect(memoire.contenu, isEmpty);
      memoire.contenu['/messages/sync/'] = '{}';
      s.reponses['/x/'] = {};
      final r = _Connexion(s);
      final autre = Api(base: 'https://exemple.test/api', coffre: coffre, memoire: memoire, adaptateur: r);
      await autre.ouvrir('/auth/login/', {}, garder: false);
      expect(memoire.contenu, isEmpty);
      await autre.lire('/messages/sync/');
      autre.garderCompte({'id': 1});
      expect(memoire.contenu, isEmpty);
    });
    test('fichiers : relus, remplacés, effacés, et une panne du stockage ne gêne pas', () async {
      final d = await Directory.systemTemp.createTemp('stepup-memoire');
      addTearDown(() => d.delete(recursive: true));
      final m = MemoireFichiers(() async => Directory('${d.path}/x'));
      expect(await m.lire('/a/?b=1'), isNull);
      await m.ecrire('/a/?b=1', 'é1');
      await m.ecrire('/a/?b=1', 'é2');
      expect(await m.lire('/a/?b=1'), 'é2');
      m.ecrire('/c/', 'tardif').ignore();
      await m.vider();
      expect(await m.lire('/c/'), isNull);
      final panne = MemoireFichiers(() async => throw const FileSystemException('plein'));
      await panne.ecrire('a', 'b');
      expect(await panne.lire('a'), isNull);
    });
  });

  group('coupure et retour', () {
    test('une seule adresse en panne : donnée gardée, sans déclarer tout hors ligne ni boucler', () async {
      final s = ServeurCoupe(), api = client(s);
      await api.reprendre();
      await api.lire('/elections/');
      s.pannes.add('/elections/');
      var coupures = 0, retours = 0, doutes = 0;
      api
        ..onCoupure = ((_) => coupures++)
        ..onRetour = (() => retours++)
        ..onDoute = () => doutes++;
      expect(await api.lire('/elections/'), isA<Map>());
      await api.lire('/notifications/');
      expect((coupures, retours, doutes, api.coupe), (0, 0, 1, false));
      s.pannes.add('/auth/me/');
      await expectLater(api.get('/auth/me/'), throwsA(isA<ErreurApi>()));
      expect(api.coupe, isTrue, reason: 'le témoin confirme');
    });
    test('un envoi impossible met hors ligne : le retour sera surveillé', () async {
      final s = ServeurCoupe(), api = client(s);
      await api.reprendre();
      s.coupe = true;
      await expectLater(api.post('/messages/'), throwsA(isA<ErreurApi>()));
      expect(api.coupe, isTrue);
    });
    test('un brouillon gardé n’est jamais montré', () async {
      final s = ServeurCoupe(), api = client(s);
      s.reponses['/cohorte/sync/'] = {'mine': {'status': 'brouillon'}};
      await api.reprendre();
      bool ok(Json j) => (j['mine'] as Map)['status'] != 'brouillon';
      expect(await api.lire('/cohorte/sync/', accepte: ok), isNotNull);
      s.coupe = true;
      await expectLater(api.lire('/cohorte/sync/', accepte: ok), throwsA(isA<ErreurApi>()));
    });
    test('un autre compte ne trouve rien, même après un effacement manqué', () async {
      final s = ServeurCoupe(), api = client(s);
      await api.reprendre();
      await api.lire('/messages/sync/');
      api.garderCompte({'id': 2});
      s.coupe = true;
      await expectLater(api.lire('/messages/sync/'), throwsA(isA<ErreurApi>()));
    });
  });

  group('session sans réseau', () {
    test('ouverte avec le compte gardé, puis confirmée une seule fois par des appels simultanés', () async {
      final s = ServeurCoupe();
      var api = client(s);
      api.garderCompte((await api.reprendre())!);
      s.coupe = true;
      api = client(s);
      Json? repris;
      api.onReprise = (u) => repris = u;
      expect((await api.reprendre())!['id'], 1);
      s
        ..coupe = false
        ..journal.clear();
      await Future.wait([api.get('/notifications/'), api.get('/messages/sync/'), api.get('/elections/')]);
      expect(s.fois('POST /auth/refresh/'), 1);
      expect(repris, isNotNull);
    });
    test('serveur lent : le compte gardé s’affiche, le renouvellement en cours n’est pas doublé', () async {
      final s = ServeurCoupe(), a = client(s);
      a.garderCompte((await a.reprendre())!);
      s
        ..journal.clear()
        ..lent = const Duration(milliseconds: 80);
      final api = client(s, patience: const Duration(milliseconds: 10));
      expect(await api.reprendre(), isNotNull);
      await api.get('/notifications/');
      expect(s.fois('POST /auth/refresh/'), 1);
    });
    test('session révoquée pendant la coupure : tout se ferme et s’efface', () async {
      final s = ServeurCoupe();
      var api = client(s);
      api.garderCompte((await api.reprendre())!);
      s.coupe = true;
      var fins = 0;
      api = client(s)..onFin = () => fins++;
      await api.reprendre();
      s
        ..coupe = false
        ..refus = true;
      await expectLater(api.get('/notifications/'), throwsA(isA<ErreurApi>()));
      expect((fins, memoire.contenu.isEmpty, coffre.jeton), (1, true, null));
    });
    test('sans compte gardé : panne annoncée, session conservée', () async {
      final s = ServeurCoupe()..coupe = true;
      await expectLater(client(s).reprendre(), throwsA(isA<ErreurApi>()));
      expect(coffre.jeton, 'jeton');
    });
  });

  testWidgets('relancée sans réseau : l’accueil et les messages s’affichent, puis tout se rafraîchit au retour', (t) async {
    final s = ServeurCoupe();
    await lancer(t, s, R.messages);
    expect(find.textContaining('Hors ligne'), findsNothing);
    s.coupe = true;
    final k = await lancer(t, s, R.messages);
    expect(find.text('Horaire 1'), findsOneWidget);
    expect(find.textContaining('Hors ligne · données de '), findsOneWidget);
    s
      ..coupe = false
      ..reponses['/messages/sync/'] = {'messages': [message(3)]};
    await toucher(t, 'Réessayer');
    await attendre(t);
    expect(find.textContaining('Hors ligne'), findsNothing);
    expect(find.text('Horaire 3'), findsOneWidget);
    expect(k.read(reseauProvider).coupe, isFalse);
    await passer(t);
  });

  testWidgets('l’application redemande seule au serveur', (t) async {
    final s = ServeurCoupe();
    await lancer(t, s, R.messages);
    s.coupe = true;
    await lancer(t, s, R.messages);
    s.coupe = false;
    await t.pump(const Duration(seconds: 21));
    await attendre(t);
    expect(find.textContaining('Hors ligne'), findsNothing);
    await passer(t);
  });

  testWidgets('démarrée sans réseau ni compte gardé : s’ouvre seule au retour', (t) async {
    final s = ServeurCoupe()..coupe = true;
    final k = await lancer(t, s);
    expect(find.text('Pas de connexion'), findsOneWidget);
    s.coupe = false;
    await t.pump(const Duration(seconds: 21));
    await attendre(t);
    expect(find.text('Pas de connexion'), findsNothing);
    expect(k.read(sessionProvider).value?.id, 1);
    expect(s.fois('POST /auth/refresh/'), 1);
    await passer(t);
  });

  group('messages en attente', () {
    testWidgets('écrit hors ligne : gardé, montré, puis envoyé une seule fois au retour', (t) async {
      final s = ServeurCoupe();
      recevoir(s);
      await lancer(t, s, R.messages);
      s.coupe = true;
      await lancer(t, s, R.messages);
      await ecrire(t, 'Je serai en retard.');
      expect(find.text('En attente du réseau'), findsOneWidget);
      expect(find.textContaining('1 message(s) en attente'), findsOneWidget);
      expect(coffre.secours.keys, contains('messages-1'));
      s.coupe = false;
      await t.pump(const Duration(seconds: 21));
      await attendre(t);
      expect(s.fois('POST /messages/'), 1);
      expect(s.corps['POST /messages/'], {'to': ['aline@exemple.test'], 'subject': 'Horaire', 'body': 'Je serai en retard.'});
      expect(find.text('En attente du réseau'), findsNothing);
      expect(coffre.secours, isEmpty);
      await passer(t);
    });
    testWidgets('parti juste avant la coupure : retrouvé, jamais renvoyé', (t) async {
      final s = ServeurCoupe();
      recevoir(s);
      final vrai = s.envois['POST /messages/']!;
      s.envois['POST /messages/'] = (c) {
        vrai(c);
        s.coupe = true;
        return null;
      };
      s.perdus.add('POST /messages/');
      final k = await lancer(t, s, R.messages);
      await ecrire(t, 'Bonjour');
      expect(k.read(fileMessagesProvider).value, hasLength(1));
      s
        ..coupe = false
        ..perdus.clear();
      await toucher(t, 'Envoyer maintenant');
      expect(s.fois('POST /messages/'), 1);
      expect(k.read(fileMessagesProvider).value, isEmpty);
      await passer(t);
    });
    testWidgets('refusé par le serveur : la raison est montrée, il n’est pas renvoyé en boucle', (t) async {
      final s = ServeurCoupe();
      await lancer(t, s, R.messages);
      s.coupe = true;
      final k = await lancer(t, s, R.messages);
      await ecrire(t, 'Bonjour');
      s.envois['POST /messages/'] = (_) => (400, 'Destinataire inconnu.');
      s.coupe = false;
      await t.pump(const Duration(seconds: 21));
      await attendre(t);
      expect(find.text('Non envoyé'), findsOneWidget);
      expect(find.text('Destinataire inconnu.'), findsOneWidget);
      await k.read(fileMessagesProvider.notifier).partir();
      expect(s.fois('POST /messages/'), 1);
      await passer(t);
    });
    test('un même texte déjà envoyé avant n’est pas pris pour celui-ci', () {
      final b = Messagerie({'messages': [{...message(4, de: 'grace@exemple.test', a: 'x@exemple.test', corps: 'Bonjour'), 'subject': 'A'}]}, 'grace@exemple.test');
      expect(dejaParti(b, {4}, ['x@exemple.test'], 'A', 'Bonjour'), isFalse);
      expect(dejaParti(b, {}, ['X@exemple.test'], 'A', 'Bonjour'), isTrue);
      expect(dejaParti(b, {}, ['y@exemple.test'], 'A', 'Bonjour'), isFalse, reason: 'autre destinataire');
    });
  });
}

/// Ajoute la connexion au serveur d'essai.
class _Connexion implements HttpClientAdapter {
  _Connexion(this.s);
  final Serveur s;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async =>
      o.path == '/auth/login/' ? ResponseBody.fromString('{"access":"b","user":{"id":2}}', 200, headers: {'content-type': ['application/json']}) : s.fetch(o, a, b);
}
