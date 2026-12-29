import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'coffre.dart';
import 'fichiers.dart' show Fichier;
import 'memoire.dart';
import 'navigateur.dart' if (dart.library.js_interop) 'navigateur_web.dart';

/// Échec d'un appel, avec un message prêt à afficher (en français, passé à `tr` par l'écran).
class ErreurApi implements Exception {
  const ErreurApi(this.message, {this.code = 0, this.champs = const {}, this.manques = const []});
  final String message;

  /// Code HTTP ; 0 si le serveur n'a pas répondu.
  final int code;

  /// Erreurs par champ, avec les noms du serveur (`email`, `telephone`…).
  final Map<String, String> champs;

  /// Points à compléter avant un dépôt (`issues`).
  final List<String> manques;
  bool get reseau => code == 0;

  /// Serveur hors d'atteinte : pas de réseau, ou site en cours de redémarrage.
  bool get injoignable => code == 0 || code >= 502 && code <= 504;
  @override
  String toString() => 'ErreurApi($code)';
}

typedef Json = Map<String, dynamic>;

/// Client de l'API STEP-Up.
/// · Jeton d'accès (15 min) gardé en mémoire ; jeton de renouvellement dans le coffre du téléphone, envoyé seulement à /auth/.
/// · Un seul renouvellement à la fois : le serveur annule l'ancien jeton, deux renouvellements parallèles fermeraient la session.
/// · Une panne de réseau ne déconnecte pas ; une réponse 401 du serveur, oui. Si la réponse d'un renouvellement se perd en route,
///   l'ancien jeton redonne le nouveau, tant que celui-ci n'a jamais servi (X-Stepup-Appli).
/// · Chaque ouverture ou oubli de session change [_numero] : une réponse tardive d'une session précédente est ignorée.
class Api {
  Api({required String base, required this.coffre, this.memoire, HttpClientAdapter? adaptateur, this.onFin, this.patience = const Duration(seconds: 5)})
      : _dio = Dio(BaseOptions(
          baseUrl: base,
          connectTimeout: const Duration(seconds: 15),
          sendTimeout: kIsWeb ? null : const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          followRedirects: false,
          validateStatus: (_) => true,
          headers: {'Accept': 'application/json'},
        )) {
    if (adaptateur != null) {
      _dio.httpClientAdapter = adaptateur;
    } else {
      preparerNavigateur(_dio);
    }
  }

  static const _cookie = 'su_refresh';
  final Dio _dio;
  final Coffre coffre;

  /// Dernières réponses, pour la lecture hors ligne. null : aucune n'est gardée.
  final Memoire? memoire;

  /// Attente du serveur à l'ouverture, avant d'afficher ce que le téléphone a gardé.
  final Duration patience;

  /// Appelé quand le serveur met fin à la session (révoquée, expirée, compte suspendu).
  void Function()? onFin;

  /// Appelé quand une session gardée n'est plus valable, pour l'expliquer à l'écran.
  void Function()? onExpiree;

  /// Une lecture vient d'être servie par le téléphone (date de la donnée), puis le serveur répond de nouveau.
  void Function(DateTime? date)? onCoupure;
  void Function()? onRetour;

  /// La session ouverte sans réseau vient d'être confirmée par le serveur : compte à jour.
  void Function(Json compte)? onReprise;

  /// Un appel a échoué sans que la coupure soit certaine : à confirmer par un autre.
  void Function()? onDoute;

  /// [_aConfirmer] : session ouverte sans réseau. [_servi] : une donnée gardée a été montrée en attendant sa confirmation.
  bool _coupe = false, _aConfirmer = false, _servi = false;

  /// Change à chaque coupure et à chaque retour : la réponse ou l'échec d'un appel parti avant ne compte plus.
  int _phase = 0;
  DateTime? _ancienne;
  bool get coupe => _coupe;

  String? _acces, _renouvellement;
  bool _garder = true;
  int _numero = 0;
  Future<bool>? _enCours;

  /// Change à chaque connexion et déconnexion : une saisie commencée dans une session ne part jamais dans une autre.
  int get session => _numero;

  Future<dynamic> get(String chemin, {Map<String, dynamic>? q}) => _appel('GET', chemin, q: q);

  /// Lecture d'un écran : la réponse est gardée ; si le serveur est hors d'atteinte, la dernière gardée la remplace.
  /// [accepte] : refuse une donnée gardée qui ne doit pas être montrée (un brouillon à modifier, par exemple).
  Future<dynamic> lire(String chemin, {Map<String, dynamic>? q, bool Function(Json)? accepte}) async {
    final no = _numero, cle = q == null ? chemin : '$chemin?${Uri(queryParameters: q).query}';
    if (_aConfirmer && !_coupe) {
      // Session pas encore confirmée : on n'attend pas plus longtemps que [patience]. La confirmation relancera la lecture.
      try {
        await _renouveler().timeout(patience);
      } on TimeoutException {
        final g = await _gardee(cle, no, accepte);
        if (g != null) {
          _servi = _aConfirmer;
          return g.$1;
        }
      } on ErreurApi {
        // L'appel qui suit dira la même chose.
      }
    }
    // Déjà hors ligne : pas d'attente inutile. Le retour du réseau relance toutes les lectures.
    if (_coupe) {
      final g = await _gardee(cle, no, accepte);
      if (g != null && _coupe) return _dater(g);
    }
    for (var essai = 0;; essai++) {
      final phase = _phase;
      try {
        final ancienne = garde && !kIsWeb && _id != null ? await memoire!.lire(cleMemoire(cle)) : null;
        if (no != _numero) throw const ErreurApi('Session terminée.', code: 401);
        // Déjà reçue : le serveur répond « inchangée » (304) au lieu de tout renvoyer.
        final marque = ancienne == null ? null : RegExp(r'^\{"e":"(\w+)"').firstMatch(ancienne)?.group(1);
        final r = await _reponse('GET', chemin, q: q, entetes: {if (garde && !kIsWeb) 'X-Stepup-Memoire': '1', 'If-None-Match': ?(marque == null ? null : '"$marque"')});
        final inchangee = r.statusCode == 304 && ancienne != null, d = inchangee ? _relire(ancienne) ?? await get(chemin, q: q) : _lire(r);
        if (garde && no == _numero && _id != null) {
          final le = DateTime.now().toIso8601String(), e = RegExp(r'"(\w+)"').firstMatch(r.headers.value('etag') ?? '')?.group(1);
          memoire!.ecrire(cleMemoire(cle), inchangee ? ancienne.replaceFirst(RegExp('"le":"[^"]*"'), '"le":"$le"') : jsonEncode({'e': ?e, 'le': le, 'd': d})).ignore();
        }
        return d;
      } on ErreurApi catch (e) {
        if (!e.injoignable || no != _numero) rethrow;
        // Le réseau est revenu pendant cet appel : il est refait, plutôt que de montrer une donnée ancienne.
        if (!_coupe && _phase != phase && essai == 0) continue;
        final g = await _gardee(cle, no, accepte);
        if (g == null) rethrow;
        return _dater(g);
      }
    }
  }

  /// Contenu d'une réponse gardée ; null si elle est abîmée.
  static dynamic _relire(String t) {
    try {
      return (jsonDecode(t) as Json)['d'];
    } on FormatException {
      return null;
    }
  }

  dynamic _dater((dynamic, DateTime?) g) {
    if (_coupe) {
      onCoupure?.call(g.$2);
    } else {
      _ancienne = g.$2;
    }
    return g.$1;
  }

  Future<(dynamic, DateTime?)?> _gardee(String cle, int no, bool Function(Json)? accepte) async {
    final t = _id == null ? null : await memoire?.lire(cleMemoire(cle));
    if (no != _numero) throw const ErreurApi('Session terminée.', code: 401);
    if (t == null) return null;
    try {
      final j = jsonDecode(t) as Json, d = j['d'];
      if (accepte != null && !(d is Json && accepte(d))) return null;
      return (d, DateTime.tryParse('${j['le']}'));
    } on FormatException {
      return null;
    }
  }

  /// Chaque donnée gardée porte le numéro du compte : un autre compte ne la trouverait pas, même après un effacement manqué.
  String cleMemoire(String cle) => '$_id|$cle';
  int? _id;

  void _couper() {
    if (_coupe) return;
    _coupe = true;
    _phase++;
    onCoupure?.call(_ancienne);
  }

  void _revenir() {
    _coupe = false;
    _phase++;
    _ancienne = null;
    onRetour?.call();
  }

  static const _compte = 'compte';

  /// Faux sans « Rester connecté » : rien n'est alors gardé sur ce téléphone.
  bool get garde => _garder && memoire != null;

  /// Garde le compte connecté, pour ouvrir l'application sans réseau.
  void garderCompte(Json u) {
    _id = (u['id'] as num?)?.toInt();
    if (_garder) memoire?.ecrire(_compte, jsonEncode(u)).ignore();
  }

  Future<dynamic> post(String chemin, [Object? corps]) => _appel('POST', chemin, corps: corps ?? const {});
  Future<dynamic> supprimer(String chemin) => _appel('DELETE', chemin);
  Future<dynamic> put(String chemin, Object corps) => _appel('PUT', chemin, corps: corps);

  /// Envoie un formulaire avec un fichier (null : aucun). Le formulaire est refait à chaque essai : il ne se relit pas après un renouvellement de session.
  Future<dynamic> televerser(String chemin, Fichier? f, {String champ = 'file', Map<String, String> champs = const {}}) => _appel('POST', chemin,
      forme: () => FormData.fromMap({...champs, if (f != null) champ: MultipartFile.fromBytes(f.octets, filename: f.nom, contentType: DioMediaType.parse(f.type))}));

  /// Télécharge un fichier protégé.
  Future<Uint8List> octets(String chemin) async => _octets(await _appel('GET', chemin, brut: true));
  static Uint8List _octets(dynamic o) => o is Uint8List ? o : Uint8List.fromList((o as List).cast<int>());

  static const _placeVive = 8 * 1024 * 1024;
  final _vives = <String, ImageGardee>{};
  final _telechargements = <String, Future<Uint8List>>{};

  /// Image d'un écran : celle du téléphone tout de suite, puis celle du serveur si elle a changé.
  /// Une image confirmée depuis moins d'une minute n'est pas redemandée ; ensuite, « inchangée » ne coûte que quelques octets.
  /// [telecharger] faux (économie de données) : rien si le téléphone ne l'a pas déjà.
  Stream<Uint8List> image(String chemin, {bool telecharger = true}) async* {
    final no = _numero, g = _vives[chemin] ?? await (garde && _id != null ? memoire : null)?.lireImage(cleMemoire('image $chemin'));
    if (no != _numero) return;
    if (g != null) {
      _poserVive(chemin, g);
      yield g.octets;
      // Serveur sans empreinte : redemander coûterait l'image entière.
      final revoir = _aRevoir != null && !g.le.isAfter(_aRevoir!);
      if (_coupe || !revoir && DateTime.now().difference(g.le).abs() < (g.marque.isEmpty ? const Duration(hours: 12) : const Duration(minutes: 1))) return;
    } else if (!telecharger) {
      return;
    }
    try {
      late final Future<Uint8List> f;
      f = _telechargements[chemin] ??= _telecharger(chemin, g).whenComplete(() {
        if (identical(_telechargements[chemin], f)) _telechargements.remove(chemin);
      });
      final o = await f;
      if (no == _numero && !identical(o, g?.octets)) yield o;
    } on ErreurApi catch (e) {
      // Sans réseau, l'ancienne reste ; retirée du serveur, elle disparaît.
      if (g != null && (e.injoignable || e.code >= 500)) return;
      if (g != null && no == _numero) await oublierImage(chemin);
      rethrow;
    }
  }

  Future<Uint8List> _telecharger(String chemin, ImageGardee? g) async {
    final no = _numero, version = _versionImages;
    final r = await _reponse('GET', chemin, brut: true, entetes: {if (!kIsWeb) 'X-Stepup-Memoire': '1', if (!kIsWeb && g != null && g.marque.isNotEmpty) 'If-None-Match': '"${g.marque}"'});
    final o = r.statusCode == 304 && g != null ? g.octets : _octets(_lire(r));
    if (no == _numero && version == _versionImages) {
      final marque = RegExp(r'"(\w+)"').firstMatch(r.headers.value('etag') ?? '')?.group(1) ?? '';
      _poserVive(chemin, (octets: o, le: DateTime.now(), marque: marque));
      if (garde && _id != null) memoire!.ecrireImage(cleMemoire('image $chemin'), o, marque).ignore();
    }
    return o;
  }

  void _poserVive(String chemin, ImageGardee v) {
    _vives.remove(chemin);
    _vives[chemin] = v;
    var total = _vives.values.fold(0, (n, x) => n + x.octets.length);
    while (total > _placeVive && _vives.length > 1) {
      total -= _vives.remove(_vives.keys.first)!.octets.length;
    }
  }

  /// Change à chaque remplacement : un téléchargement parti avant n'est plus gardé.
  int _versionImages = 0;

  /// Chaque image sera confirmée par le serveur à son prochain affichage, même vue à l'instant.
  void confirmerImages() {
    _versionImages++;
    _aRevoir = DateTime.now();
  }

  DateTime? _aRevoir;

  /// L'image vient d'être remplacée ou supprimée.
  Future<void> oublierImage(String chemin) async {
    _versionImages++;
    _vives.remove(chemin);
    _telechargements.remove(chemin);
    await memoire?.effacerImage(cleMemoire('image $chemin'));
  }
  Future<dynamic> patch(String chemin, Object corps) => _appel('PATCH', chemin, corps: corps);

  /// Ouvre une session (connexion ou inscription) et renvoie l'utilisateur. [garder] : rester connecté.
  Future<Json> ouvrir(String chemin, Json corps, {bool garder = true}) async {
    _changer();
    final r = await _envoi('POST', chemin, corps: {...corps, 'remember': garder}, jeton: false);
    final d = _lire(r) as Json;
    _changer();
    await memoire?.vider();
    _garder = garder;
    await _retenir(r, d);
    final u = d['user'] as Json;
    _id = (u['id'] as num?)?.toInt();
    return u;
  }

  void _changer() {
    _numero++;
    _enCours = null;
    _acces = _renouvellement = null;
    _aConfirmer = _servi = false;
    _vives.clear();
    _telechargements.clear();
    _id = null;
  }

  /// Reprend la session gardée sur le téléphone. Renvoie l'utilisateur, ou null si aucune session.
  /// Serveur lent ou injoignable : renvoie le compte gardé, et la session sera confirmée dès que possible.
  /// Lève [ErreurApi] (réseau) si rien n'est gardé.
  Future<Json?> reprendre() async {
    _renouvellement ??= await coffre.lire();
    if (_renouvellement == null && !kIsWeb) return null;
    final no = _numero, t = await memoire?.lire(_compte);
    if (no != _numero) return null;
    if (t == null) return _renouvelerBrut();
    Json? garde;
    try {
      garde = jsonDecode(t) as Json;
    } on FormatException {
      return _renouvelerBrut();
    }
    Json? compte;
    final essai = _enCours = _renouvelerBrut().then((u) {
      compte = u;
      return u != null;
    }).whenComplete(() {
      if (no == _numero) _enCours = null;
    });
    try {
      final ok = await essai.timeout(patience);
      return ok ? compte : null;
    } on TimeoutException {
      // Le renouvellement continue : l'interrompre perdrait le nouveau jeton. Les lectures l'attendent.
      essai.ignore();
    } on ErreurApi catch (e) {
      if (!e.injoignable) rethrow;
    }
    if (no != _numero) return null;
    // Le renouvellement a pu aboutir à l'instant même.
    if (compte != null) return compte;
    _aConfirmer = true;
    _id = (garde['id'] as num?)?.toInt();
    return garde;
  }

  /// Oublie la session sur ce téléphone d'abord, puis prévient le serveur : une connexion faite entre-temps n'est pas touchée.
  Future<void> fermer() async {
    final ancien = _renouvellement ?? await coffre.lire();
    await oublier();
    await coffre.viderSecours();
    try {
      await _envoi('POST', '/auth/logout/', corps: const {}, jeton: false, cookie: ancien);
    } on ErreurApi {
      // Sans réseau : la session du serveur expirera seule.
    }
  }

  Future<void> oublier() async {
    _changer();
    await coffre.ecrire(null);
    await memoire?.vider();
  }

  Future<dynamic> _appel(String methode, String chemin, {Object? corps, Object Function()? forme, Map<String, dynamic>? q, bool brut = false}) async =>
      _lire(await _reponse(methode, chemin, corps: corps, forme: forme, q: q, brut: brut));

  Future<Response> _reponse(String methode, String chemin, {Object? corps, Object Function()? forme, Map<String, dynamic>? q, bool brut = false, Map<String, String> entetes = const {}}) async {
    final no = _numero;
    // Session ouverte sans réseau : elle est confirmée avant le premier appel.
    if (_aConfirmer && !await _renouveler()) throw const ErreurApi('Session terminée.', code: 401);
    if (no != _numero) throw const ErreurApi('Session terminée.', code: 401);
    final envoye = _acces;
    Future<Response> essai() => _envoi(methode, chemin, corps: forme?.call() ?? corps, q: q, brut: brut, entetes: entetes);
    var r = await essai();
    if (no != _numero) throw const ErreurApi('Session terminée.', code: 401);
    if (r.statusCode == 401 && envoye != null) {
      // Un autre appel a pu renouveler le jeton entre-temps : on réessaie d'abord avec le nouveau.
      final ok = _acces != envoye && _acces != null || await _renouveler();
      if (ok && no == _numero) r = await essai();
    }
    return r;
  }

  Future<bool> _renouveler() {
    final no = _numero;
    return _enCours ??= _renouvelerBrut().then((u) => u != null).whenComplete(() {
      if (no == _numero) _enCours = null;
    });
  }

  Future<Json?> _renouvelerBrut() async {
    final no = _numero;
    final r = await _envoi('POST', '/auth/refresh/', corps: const {}, jeton: false, cookie: _renouvellement, entetes: {if (!kIsWeb) 'X-Stepup-Appli': '1'});
    if (no != _numero) {
      // Déconnecté entre-temps : le jeton reçu n'est jamais rangé, et le serveur ferme la session.
      final tardif = _jetonRecu(r);
      if (tardif != null) await _envoi('POST', '/auth/logout/', corps: const {}, jeton: false, cookie: tardif).then<void>((_) {}, onError: (_) {});
      return null;
    }
    if (r.statusCode == 401) {
      final avait = _acces != null || _aConfirmer, gardee = avait || _renouvellement != null;
      await oublier();
      if (avait) onFin?.call();
      if (gardee) onExpiree?.call();
      return null;
    }
    final d = _lire(r) as Json;
    await _retenir(r, d);
    final u = d['user'] as Json;
    _id = (u['id'] as num?)?.toInt();
    if (_aConfirmer) {
      _aConfirmer = false;
      onReprise?.call(u);
      if (_servi) {
        _servi = false;
        onRetour?.call();
      }
    }
    return u;
  }

  Future<void> _retenir(Response r, Json d) async {
    final no = _numero, j = _jetonRecu(r);
    if (j != null) {
      _renouvellement = j;
      // Sans « Rester connecté », le jeton reste en mémoire et disparaît à la fermeture de l'application.
      try {
        await coffre.ecrire(_garder ? j : null);
      } on Exception {
        // Coffre du téléphone en panne : la session continue jusqu'à la fermeture de l'application.
      }
    }
    // Après le rangement : dès que le jeton d'accès sert, le serveur refuse l'ancien jeton de renouvellement.
    if (no == _numero) _acces = d['access'] as String?;
  }

  static String? _jetonRecu(Response r) {
    for (final c in r.headers['set-cookie'] ?? const <String>[]) {
      final v = RegExp('(?:^|[,;]\\s*)$_cookie=([^;]+)').firstMatch(c)?.group(1);
      if (v != null && v != '""') return v;
    }
    return null;
  }

  Future<Response> _envoi(String methode, String chemin, {Object? corps, Map<String, dynamic>? q, bool jeton = true, String? cookie, bool brut = false, Map<String, String> entetes = const {}}) async {
    // Un renouvellement abandonné trop tôt ferait perdre la session : on lui laisse plus de temps.
    final long = corps is FormData || brut ? const Duration(minutes: 3) : chemin == '/auth/refresh/' ? const Duration(seconds: 90) : null;
    final phase = _phase, temoin = chemin == '/auth/me/' || chemin == '/auth/refresh/';
    try {
      final r = await _dio.request(chemin,
          data: corps,
          queryParameters: q,
          options: Options(method: methode, sendTimeout: kIsWeb ? null : long, receiveTimeout: long, responseType: brut ? ResponseType.bytes : null, contentType: corps is FormData ? null : Headers.jsonContentType, headers: {
            ...entetes,
            if (jeton && _acces != null) 'Authorization': 'Bearer $_acces',
            if (cookie != null && !kIsWeb) 'Cookie': '$_cookie=$cookie',
          }));
      final code = r.statusCode ?? 0;
      if (phase == _phase) {
        if (code < 502 || code > 504) {
          if (_coupe) _revenir();
        } else if (temoin) {
          _couper();
        } else if (!_coupe) {
          onDoute?.call();
        }
      }
      return r;
    } on DioException catch (e) {
      if (phase == _phase && !_coupe) {
        // Une réponse trop lente peut ne concerner qu'une adresse ; une connexion impossible, non.
        temoin || e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.unknown ? _couper() : onDoute?.call();
      }
      // Le détail technique (adresse, en-têtes) n'est ni affiché ni journalisé.
      throw const ErreurApi('Serveur injoignable : vérifiez votre connexion, puis réessayez.');
    }
  }

  dynamic _lire(Response r) {
    final code = r.statusCode ?? 0;
    var d = r.data;
    if (code >= 200 && code < 300) {
      if (code != 204 && d is String && d.isNotEmpty) throw ErreurApi('Réponse inattendue du serveur.', code: code);
      return d;
    }
    if (code >= 500 || code == 0) throw ErreurApi('Le serveur ne répond pas correctement. Réessayez dans un instant.', code: code);
    if (d is List<int>) {
      try {
        d = jsonDecode(utf8.decode(d)); // erreur d'un téléchargement
      } on FormatException {
        d = null;
      }
    }
    final champs = <String, String>{};
    String? message;
    List<String> manques = const [];
    if (d is Map) {
      if (d['detail'] is String) message = d['detail'] as String;
      if (d['issues'] is List) manques = [for (final x in d['issues'] as List) '$x'];
      // Les points et les sondages rangent leurs fautes sous `champs` ; les autres les donnent à plat.
      ({...d, if (d['champs'] is Map) ...d['champs'] as Map}).forEach((k, v) {
        final t = v is List && v.isNotEmpty ? '${v.first}' : v is String ? v : null;
        if (t != null && k != 'detail') champs['$k'] = t;
      });
    }
    if (code == 429 && !(message ?? '').contains('tentatives')) message = 'Trop de demandes. Patientez une minute, puis réessayez.';
    throw ErreurApi(message ?? champs.values.firstOrNull ?? 'La demande n’a pas abouti.', code: code, champs: champs, manques: manques);
  }
}
