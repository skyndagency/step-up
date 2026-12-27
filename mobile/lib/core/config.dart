import 'package:flutter/foundation.dart';

/// Adresse de l'API. En développement : `--dart-define=API=http://127.0.0.1:8000/api`.
const apiUrl = String.fromEnvironment('API', defaultValue: 'https://stepup.oyobiso.org/api');

/// Refuse de démarrer une version publiée qui parlerait à un serveur sans HTTPS.
void verifierConfiguration() {
  if (kReleaseMode && !apiUrl.startsWith('https://')) throw StateError('API sans HTTPS dans une version publiée.');
}
