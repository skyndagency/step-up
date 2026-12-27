import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';

final campagneProvider = FutureProvider.autoDispose.family<Json, String>((ref, code) async => await ref.read(apiProvider).get('/campagnes/c/${Uri.encodeComponent(code)}/') as Json, retry: (_, _) => null);

/// Mes demandes à la Coordination (CP ou université absents de STEP-Up).
final activationsProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  final api = ref.read(apiProvider), l = liste((await api.get('/campagnes/activation/') as Json)['requests']);
  // Une demande ouverte pour une ancienne promotion n'empêche pas d'en envoyer une pour la nouvelle.
  if (l.any((x) => x['kind'] == 'auditoire' && x['status'] == 'open')) {
    try {
      final libelle = texte((await api.post('/campagnes/activation/', {'kind': 'auditoire', 'preview': true}) as Json)['label']);
      if (libelle.isNotEmpty) l.removeWhere((x) => x['kind'] == 'auditoire' && x['status'] == 'open' && texte(x['label']) != libelle);
    } on ErreurApi {
      // Sans réponse : les demandes restent toutes affichées.
    }
  }
  return l;
}, retry: (_, _) => null);

/// Lien affiché par une campagne (QR code et affiche).
String lienCampagne(String code) => '$siteUrl/c/$code';

/// Code d'une campagne, depuis le code lui-même ou le lien de l'affiche.
String codeCampagne(String s) => (RegExp(r'/(?:c|campagne)/([A-Za-z0-9-]+)').firstMatch(s)?.group(1) ?? s.trim()).toUpperCase();
