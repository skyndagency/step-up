import 'package:flutter/foundation.dart';

/// Adresse de l'API. En développement : `--dart-define=API=http://127.0.0.1:8000/api`.
const apiUrl = String.fromEnvironment('API', defaultValue: 'https://stepup.oyobiso.org/api');

/// Adresse du site, pour les liens partagés et ce qui ne se fait que sur le site.
final siteUrl = apiUrl.replaceFirst(RegExp(r'/api/?$'), '');

/// Refuse de démarrer une version publiée qui parlerait à un serveur sans HTTPS.
void verifierConfiguration() {
  if (kReleaseMode && !apiUrl.startsWith('https://')) throw StateError('API sans HTTPS dans une version publiée.');
}
