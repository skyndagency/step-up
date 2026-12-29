import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/format.dart';
import 'package:stepup_mobile/core/modeles.dart';

/// Faux serveur : jetons d'accès et de renouvellement numérotés, l'ancien jeton est annulé comme sur le vrai.
class FauxServeur implements HttpClientAdapter {
  int acces = 1, renouvellement = 1, renouvellements = 0;
  bool panne = false, revoquee = false;

  /// Le serveur renouvelle, mais sa réponse n'arrive jamais. Tant que le nouveau jeton n'a pas servi, l'ancien le redonne.
  bool perdre = false;
  String? precedent;

  /// Retient la réponse d'une route jusqu'au signal.
  final retenues = <String, Completer<void>>{};
  final requetes = <RequestOptions>[];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    requetes.add(o);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (o.path != '/auth/refresh/') await retenues[o.path]?.future;
    if (panne) throw DioException.connectionError(requestOptions: o, reason: 'panne');
    ResponseBody rep(int code, Object? d, [Map<String, List<String>> h = const {}]) => ResponseBody.fromString(jsonEncode(d), code, headers: {'content-type': ['application/json'], ...h});
    ResponseBody session() => rep(200, {'access': 'a$acces', 'user': {'id': 1, 'role': 'etudiant'}}, {'set-cookie': ['autre=1; Path=/', 'su_refresh=r$renouvellement; HttpOnly; Path=/api/auth/; Secure']});
    if (o.path == '/auth/login/') return (o.data as Map)['password'] == 'bon' ? session() : rep(401, {'detail': 'E-mail ou mot de passe incorrect.'});
    if (o.path == '/auth/refresh/') {
      renouvellements++;
      if (precedent != null && o.headers['Cookie'] == precedent && o.headers['X-Stepup-Appli'] == '1') return session();
      if (revoquee || o.headers['Cookie'] != 'su_refresh=r$renouvellement') return rep(401, {'detail': 'Session expirée.'});
      acces++;
      renouvellement++;
      final reponse = session();
      if (perdre) {
        perdre = false;
        precedent = o.headers['Cookie'] as String;
        throw DioException.receiveTimeout(timeout: Duration.zero, requestOptions: o);
      }
      await retenues[o.path]?.future;
      return reponse;
    }
    if (o.path == '/auth/logout/') return rep(204, null);
    if (o.path == '/champ/') return rep(400, {'email': ['Un compte existe déjà avec cette adresse e-mail.']});
    if (o.path == '/groupe/') return rep(422, {'detail': 'Trop court', 'champs': {'titre': 'Trop court', 'places': 'Nombre invalide'}});
    if (o.path == '/casse/') return ResponseBody.fromString('<h1>502</h1>', 502, headers: {'content-type': ['text/html']});
    if (o.headers['Authorization'] == 'Bearer a$acces') precedent = null;
    return o.headers['Authorization'] == 'Bearer a$acces' ? rep(200, {'ok': true}) : rep(401, {'detail': 'Jeton invalide.'});
  }
}

class _CoffreEnPanne extends CoffreMemoire {
  @override
  Future<void> ecrire(String? j) async => throw PlatformException(code: 'keystore');
}

void main() {
  late FauxServeur s;
  late CoffreMemoire coffre;
  late Api api;
  var fins = 0;
  setUp(() {
    s = FauxServeur();
    coffre = CoffreMemoire();
    fins = 0;
    api = Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s, onFin: () => fins++);
  });
  Future<void> entrer({bool garder = true}) => api.ouvrir('/auth/login/', {'email': 'a@b.cd', 'password': 'bon'}, garder: garder);

  test('connexion : jeton de renouvellement dans le coffre, jamais envoyé hors des routes d’authentification', () async {
    await entrer();
    expect(coffre.jeton, 'r1');
    await api.get('/x/');
    expect(s.requetes.last.headers.containsKey('Cookie'), isFalse);
    expect(s.requetes.first.headers.containsKey('Authorization'), isFalse);
  });

  test('sans « Rester connecté », rien n’est écrit sur le téléphone, même après un renouvellement', () async {
    await entrer(garder: false);
    s.acces++;
    await api.get('/x/');
    expect(s.renouvellements, 1);
    expect(coffre.jeton, isNull);
  });

  test('dix appels avec un jeton expiré : un seul renouvellement', () async {
    await entrer();
    s.acces++;
    final r = await Future.wait([for (var i = 0; i < 10; i++) api.get('/x/')]);
    expect(r.every((x) => x['ok'] == true), isTrue);
    expect(s.renouvellements, 1);
    expect(coffre.jeton, 'r2');
    expect(fins, 0);
  });

  test('session révoquée : oubliée et signalée une seule fois', () async {
    await entrer();
    s.acces++;
    s.revoquee = true;
    final r = await Future.wait([for (var i = 0; i < 4; i++) api.get('/x/').then((_) => 0, onError: (Object e) => (e as ErreurApi).code)]);
    expect(r, everyElement(401));
    expect(coffre.jeton, isNull);
    expect(fins, 1);
  });

  test('panne de réseau : la session est gardée', () async {
    await entrer();
    s.panne = true;
    await expectLater(api.get('/x/'), throwsA(isA<ErreurApi>().having((e) => e.reseau, 'reseau', isTrue)));
    await expectLater(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s).reprendre(), throwsA(isA<ErreurApi>()));
    expect(coffre.jeton, 'r1');
    s.panne = false;
    expect(await Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s).reprendre(), isNotNull);
    expect(coffre.jeton, 'r2');
  });

  test('déconnexion sans réseau : la session est quand même oubliée', () async {
    await entrer();
    s.panne = true;
    await api.fermer();
    expect(coffre.jeton, isNull);
  });

  test('application fermée pendant la déconnexion : le jeton a déjà quitté le téléphone', () async {
    await entrer();
    final lente = s.retenues['/auth/logout/'] = Completer();
    final fin = api.fermer();
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(coffre.jeton, isNull);
    lente.complete();
    await fin;
    expect(s.requetes.last.headers['Cookie'], 'su_refresh=r1');
  });

  test('réponse d’un renouvellement perdue : la session continue à l’appel suivant, même après un redémarrage', () async {
    await entrer();
    s.acces++; // jeton d'accès expiré
    s.perdre = true;
    await expectLater(api.get('/x/'), throwsA(isA<ErreurApi>()));
    expect(coffre.jeton, 'r1');
    expect(fins, 0);
    final relancee = Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s, onFin: () => fins++);
    expect((await relancee.reprendre())?['id'], 1);
    expect(coffre.jeton, 'r2');
    expect((await relancee.get('/x/'))['ok'], isTrue);
    expect(s.precedent, isNull);
    expect(fins, 0);
  });

  test('coffre du téléphone en panne : la session continue en mémoire', () async {
    api = Api(base: 'https://exemple.test/api', coffre: _CoffreEnPanne(), adaptateur: s);
    await entrer();
    s.acces++;
    expect((await api.get('/x/'))['ok'], isTrue);
  });

  test('un second compte connecté pendant la déconnexion du premier garde sa session', () async {
    await entrer();
    final lente = s.retenues['/auth/logout/'] = Completer();
    final fin = api.fermer();
    s.acces = 5;
    s.renouvellement = 5;
    await entrer();
    lente.complete();
    await fin;
    expect(coffre.jeton, 'r5');
    expect((await api.get('/x/'))['ok'], isTrue);
  });

  test('renouvellement en vol pendant une déconnexion : jeton jamais rangé, session fermée sur le serveur', () async {
    await entrer();
    s.acces++;
    final lente = s.retenues['/auth/refresh/'] = Completer();
    final appel = api.post('/x/').then<Object?>((v) => v, onError: (Object e) => e);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await api.fermer();
    lente.complete();
    expect(await appel, isA<ErreurApi>());
    expect(coffre.jeton, isNull);
    expect(s.requetes.last.path, '/auth/logout/');
    expect(s.requetes.last.headers['Cookie'], 'su_refresh=r2');
    expect(fins, 0);
  });

  test('appel du premier compte resté en route : jamais rejoué avec le jeton du second', () async {
    await entrer();
    final lente = s.retenues['/x/'] = Completer();
    final appel = api.post('/x/').then<Object?>((v) => v, onError: (Object e) => e);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await api.fermer();
    s.acces = 9;
    await entrer();
    lente.complete();
    expect(await appel, isA<ErreurApi>());
    expect(s.requetes.where((r) => r.path == '/x/').length, 1);
  });

  test('messages d’erreur : mot de passe, champ, panne du serveur', () async {
    await expectLater(api.ouvrir('/auth/login/', {'email': 'a@b.cd', 'password': 'non'}), throwsA(isA<ErreurApi>().having((e) => e.message, 'message', 'E-mail ou mot de passe incorrect.')));
    expect(s.renouvellements, 0);
    await expectLater(api.post('/champ/'), throwsA(isA<ErreurApi>().having((e) => e.champs['email'], 'email', startsWith('Un compte existe'))));
    await expectLater(api.post('/groupe/'), throwsA(isA<ErreurApi>().having((e) => e.message, 'message', 'Trop court').having((e) => e.champs, 'champs', {'titre': 'Trop court', 'places': 'Nombre invalide'})));
    await expectLater(api.get('/casse/'), throwsA(isA<ErreurApi>().having((e) => e.message, 'message', isNot(contains('<h1>')))));
  });

  group('aiguillage', () {
    AsyncValue<Utilisateur?> u({String role = 'etudiant', bool complet = true, String ins = 'validee'}) => AsyncData(Utilisateur(id: 1, role: role, profilComplet: complet, inscription: ins));
    test('chacun arrive au bon endroit', () {
      expect(aiguiller(const AsyncLoading(), R.accueil), R.demarrage);
      expect(aiguiller(const AsyncData(null), R.carte), R.bienvenue);
      expect(aiguiller(const AsyncData(null), R.inscription), isNull);
      expect(aiguiller(u(), R.connexion), R.accueil);
      expect(aiguiller(u(), R.payer('PAY-ABCDE')), isNull);
      expect(aiguiller(u(complet: false), R.accueil), R.completer);
      for (final role in ['coordination', 'superadmin']) {
        expect(aiguiller(u(role: role), R.accueil), R.coord);
        expect(aiguiller(u(role: role), R.demarrage), R.coord);
        expect(aiguiller(u(role: role), R.emplois), R.coord);
        for (final l in [R.coord, R.inscriptions, R.activations, R.pilotage, R.messages, R.notifications, R.actualite('7'), R.valve]) {
          expect(aiguiller(u(role: role), l), isNull, reason: l);
        }
        expect(aiguiller(u(role: role, complet: false), R.coord), R.web);
      }
      expect(aiguiller(u(), R.coord), R.accueil);
      expect(aiguiller(u(), R.inscriptions), R.accueil);
      expect(aiguiller(u(role: 'entreprise'), R.coord), R.pro);
      expect(aiguiller(u(), R.corriger), R.accueil);
      expect(aiguiller(u(ins: 'refusee'), R.corriger), isNull);
      expect(aiguiller(AsyncError(const ErreurApi('x'), StackTrace.empty), R.accueil), R.demarrage);
    });
  });

  test('formats : téléphone et montant', () {
    for (final x in ['+243820111222', '0820111222', '820 111 222', '00243820111222']) {
      expect(telephone(x), '+243 820 111 222');
    }
    expect(montant('5000', 'CDF'), '5\u00a0000\u00a0FC');
    expect(normaliser('Université Évangélique'), 'universite evangelique');
  });
}
