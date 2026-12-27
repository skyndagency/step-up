import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

/// CV du compte connecté (`GET /cv/me/`), gardé tel que le serveur l'envoie.
final cvProvider = FutureProvider.autoDispose<Json>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return lireCv(await lireGarde(ref, '/cv/me/'));
}, retry: (_, _) => null);

/// Le CV, que la réponse le contienne sous `cv` ou directement.
Json lireCv(Object? d) {
  final m = d is Map ? d.cast<String, dynamic>() : const <String, dynamic>{};
  return m['cv'] is Map ? (m['cv'] as Map).cast<String, dynamic>() : m;
}

/// Vrai si le CV peut être joint à un dossier : déjà enregistré, avec un titre professionnel (même règle que le site).
bool cvPret(Json cv) => cv['updated_at'] != null && '${(cv['personal'] as Map?)?['title'] ?? ''}'.trim().isNotEmpty;
