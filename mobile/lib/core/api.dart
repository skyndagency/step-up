import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'coffre.dart';
import 'fichiers.dart' show Fichier;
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
  @override
  String toString() => 'ErreurApi($code)';
}

typedef Json = Map<String, dynamic>;

/// Client de l'API STEP-Up.
/// · Jeton d'accès (15 min) gardé en mémoire ; jeton de renouvellement dans le coffre du téléphone, envoyé seulement à /auth/.
/// · Un seul renouvellement à la fois : le serveur annule l'ancien jeton, deux renouvellements parallèles fermeraient la session.
/// · Une panne de réseau ne déconnecte pas ; une réponse 401 du serveur, oui. Limite connue : si la réponse d'un renouvellement
///   se perd en route, l'ancien jeton est déjà annulé et il faut se reconnecter (phase 9A, côté serveur).
/// · Chaque ouverture ou oubli de session change [_numero] : une réponse tardive d'une session précédente est ignorée.
class Api {
  Api({required String base, required this.coffre, HttpClientAdapter? adaptateur, this.onFin})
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

  /// Appelé quand le serveur met fin à la session (révoquée, expirée, compte suspendu).
  void Function()? onFin;

  /// Appelé quand une session gardée n'est plus valable, pour l'expliquer à l'écran.
  void Function()? onExpiree;

  String? _acces, _renouvellement;
  bool _garder = true;
  int _numero = 0;
  Future<bool>? _enCours;

  /// Change à chaque connexion et déconnexion : une saisie commencée dans une session ne part jamais dans une autre.
  int get session => _numero;

  Future<dynamic> get(String chemin, {Map<String, dynamic>? q}) => _appel('GET', chemin, q: q);
  Future<dynamic> post(String chemin, [Object? corps]) => _appel('POST', chemin, corps: corps ?? const {});
  Future<dynamic> supprimer(String chemin) => _appel('DELETE', chemin);
  Future<dynamic> put(String chemin, Object corps) => _appel('PUT', chemin, corps: corps);

  /// Envoie un formulaire avec un fichier (null : aucun). Le formulaire est refait à chaque essai : il ne se relit pas après un renouvellement de session.
  Future<dynamic> televerser(String chemin, Fichier? f, {String champ = 'file', Map<String, String> champs = const {}}) => _appel('POST', chemin,
      forme: () => FormData.fromMap({...champs, if (f != null) champ: MultipartFile.fromBytes(f.octets, filename: f.nom, contentType: DioMediaType.parse(f.type))}));

  /// Télécharge un fichier protégé.
  Future<Uint8List> octets(String chemin) async => Uint8List.fromList((await _appel('GET', chemin, brut: true) as List).cast<int>());
  Future<dynamic> patch(String chemin, Object corps) => _appel('PATCH', chemin, corps: corps);

  /// Ouvre une session (connexion ou inscription) et renvoie l'utilisateur. [garder] : rester connecté.
  Future<Json> ouvrir(String chemin, Json corps, {bool garder = true}) async {
    _changer();
    final r = await _envoi('POST', chemin, corps: {...corps, 'remember': garder}, jeton: false);
    final d = _lire(r) as Json;
    _changer();
    _garder = garder;
    await _retenir(r, d);
    return d['user'] as Json;
  }

  void _changer() {
    _numero++;
    _enCours = null;
    _acces = _renouvellement = null;
  }

  /// Reprend la session gardée sur le téléphone. Renvoie l'utilisateur, ou null si aucune session.
  /// Lève [ErreurApi] (réseau) si le serveur est injoignable.
  Future<Json?> reprendre() async {
    _renouvellement ??= await coffre.lire();
    if (_renouvellement == null && !kIsWeb) return null;
    final r = await _renouvelerBrut();
    return r;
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
  }

  Future<dynamic> _appel(String methode, String chemin, {Object? corps, Object Function()? forme, Map<String, dynamic>? q, bool brut = false}) async {
    final envoye = _acces, no = _numero;
    Future<Response> essai() => _envoi(methode, chemin, corps: forme?.call() ?? corps, q: q, brut: brut);
    var r = await essai();
    if (no != _numero) throw const ErreurApi('Session terminée.', code: 401);
    if (r.statusCode == 401 && envoye != null) {
      // Un autre appel a pu renouveler le jeton entre-temps : on réessaie d'abord avec le nouveau.
      final ok = _acces != envoye && _acces != null || await _renouveler();
      if (ok && no == _numero) r = await essai();
    }
    return _lire(r);
  }

  Future<bool> _renouveler() {
    final no = _numero;
    return _enCours ??= _renouvelerBrut().then((u) => u != null).whenComplete(() {
      if (no == _numero) _enCours = null;
    });
  }

  Future<Json?> _renouvelerBrut() async {
    final no = _numero;
    final r = await _envoi('POST', '/auth/refresh/', corps: const {}, jeton: false, cookie: _renouvellement);
    if (no != _numero) {
      // Déconnecté entre-temps : le jeton reçu n'est jamais rangé, et le serveur ferme la session.
      final tardif = _jetonRecu(r);
      if (tardif != null) await _envoi('POST', '/auth/logout/', corps: const {}, jeton: false, cookie: tardif).then<void>((_) {}, onError: (_) {});
      return null;
    }
    if (r.statusCode == 401) {
      final avait = _acces != null, gardee = avait || _renouvellement != null;
      await oublier();
      if (avait) onFin?.call();
      if (gardee) onExpiree?.call();
      return null;
    }
    final d = _lire(r) as Json;
    await _retenir(r, d);
    return d['user'] as Json;
  }

  Future<void> _retenir(Response r, Json d) async {
    _acces = d['access'] as String?;
    final j = _jetonRecu(r);
    if (j == null) return;
    _renouvellement = j;
    // Sans « Rester connecté », le jeton reste en mémoire et disparaît à la fermeture de l'application.
    await coffre.ecrire(_garder ? j : null);
  }

  static String? _jetonRecu(Response r) {
    for (final c in r.headers['set-cookie'] ?? const <String>[]) {
      final v = RegExp('(?:^|[,;]\\s*)$_cookie=([^;]+)').firstMatch(c)?.group(1);
      if (v != null && v != '""') return v;
    }
    return null;
  }

  Future<Response> _envoi(String methode, String chemin, {Object? corps, Map<String, dynamic>? q, bool jeton = true, String? cookie, bool brut = false}) async {
    final long = corps is FormData || brut ? const Duration(minutes: 3) : null;
    try {
      return await _dio.request(chemin,
          data: corps,
          queryParameters: q,
          options: Options(method: methode, sendTimeout: kIsWeb ? null : long, receiveTimeout: long, responseType: brut ? ResponseType.bytes : null, contentType: corps is FormData ? null : Headers.jsonContentType, headers: {
            if (jeton && _acces != null) 'Authorization': 'Bearer $_acces',
            if (cookie != null && !kIsWeb) 'Cookie': '$_cookie=$cookie',
          }));
    } on DioException {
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
      d.forEach((k, v) {
        final t = v is List && v.isNotEmpty ? '${v.first}' : v is String ? v : null;
        if (t != null && k != 'detail') champs['$k'] = t;
      });
    }
    if (code == 429 && !(message ?? '').contains('tentatives')) message = 'Trop de demandes. Patientez une minute, puis réessayez.';
    throw ErreurApi(message ?? champs.values.firstOrNull ?? 'La demande n’a pas abouti.', code: code, champs: champs, manques: manques);
  }
}
