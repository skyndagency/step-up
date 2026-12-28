import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'api.dart';
import 'lecture.dart';
import 'session.dart';

/// Services de Google proposés par le serveur à l'application Android (`GET /auth/config/`).
/// Rien n'est écrit dans l'application : ils s'allument par un réglage du serveur, sans nouvelle version.
class Services {
  Services(Json j)
      : google = objet(j['android'])['google'] == true ? texte(j['google_client_id']) : '',
        firebase = objet(objet(j['android'])['firebase']);

  /// Identifiant pour lequel Google signe le jeton ; vide : connexion Google fermée.
  final String google;
  final Json firebase;
}

/// Connexion Google et notifications du téléphone n'existent que dans l'application Android.
bool get surAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<Services> lireServices(Api api) async => Services(surAndroid ? await api.get('/auth/config/') as Json : const {});

final servicesProvider = FutureProvider.autoDispose<Services>((ref) => lireServices(ref.watch(apiProvider)), retry: (_, _) => null);

/// Demande à Google un jeton d'identité ; null si la personne a renoncé.
typedef DemandeGoogle = Future<String?> Function(String serveur);

Future<void>? _googlePret;
final googleProvider = Provider<DemandeGoogle>((_) => (serveur) async {
      final g = GoogleSignIn.instance;
      try {
        await (_googlePret ??= g.initialize(serverClientId: serveur));
      } catch (_) {
        _googlePret = null;
        rethrow;
      }
      try {
        // Téléphone partagé : le compte se choisit à chaque fois.
        await g.signOut();
        return (await g.authenticate()).authentication.idToken;
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) return null;
        rethrow;
      }
    });

/// Notifications poussées par le téléphone. Une interface : les essais n'appellent jamais Google.
abstract class Pousse {
  Future<void> demarrer(Json config);
  Future<bool> permis();
  Future<bool> autoriser();
  Future<String?> jeton();

  /// Efface le jeton : plus rien n'arrive sur ce téléphone, même sans prévenir le serveur.
  Future<void> oublier();
  Stream<String> get jetons;

  /// Application ouverte : titre et lien d'une notification qui arrive.
  Stream<(String, String)> get recues;

  /// Lien d'une notification touchée, application en arrière-plan.
  Stream<String> get touchees;

  /// Lien de la notification qui a ouvert l'application.
  Future<String?> premiere();
}

final pousseProvider = Provider<Pousse>((_) => PousseFirebase());

// Jetons FCM classiques : le serveur et le site les emploient aussi. L'autre méthode (identifiant d'installation) reste éteinte sur Android.
// ignore_for_file: deprecated_member_use
class PousseFirebase implements Pousse {
  FirebaseMessaging get _m => FirebaseMessaging.instance;
  static String _lien(RemoteMessage m) => texte(m.data['link']);

  @override
  Future<void> demarrer(Json c) async {
    if (Firebase.apps.isNotEmpty) return;
    await Firebase.initializeApp(options: FirebaseOptions(apiKey: texte(c['apiKey']), appId: texte(c['appId']), messagingSenderId: texte(c['messagingSenderId']), projectId: texte(c['projectId'])));
  }

  @override
  Future<bool> permis() async => (await _m.getNotificationSettings()).authorizationStatus == AuthorizationStatus.authorized;
  @override
  Future<bool> autoriser() async => (await _m.requestPermission()).authorizationStatus == AuthorizationStatus.authorized;
  @override
  Future<String?> jeton() => _m.getToken();
  @override
  Future<void> oublier() => _m.deleteToken();
  @override
  Stream<String> get jetons => _m.onTokenRefresh;
  @override
  Stream<(String, String)> get recues => FirebaseMessaging.onMessage.map((m) => (texte(m.data['title']), _lien(m)));
  @override
  Stream<String> get touchees => FirebaseMessaging.onMessageOpenedApp.map(_lien);
  @override
  Future<String?> premiere() async => switch (await _m.getInitialMessage()) { null => null, final m => _lien(m) };
}
