import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/config.dart';
import '../core/langue.dart';
import '../core/session.dart';
import 'composants.dart';

/// Partage une actualité (`actualite`) ou une activité (`activite`) par le menu du téléphone, puis le signale au serveur.
/// Le lien ouvre la page d'aperçu publique du site.
Future<void> partager(BuildContext context, WidgetRef ref, {required String genre, required String cible, required String titre}) async {
  final api = ref.read(apiProvider), lien = '$siteUrl/s/${genre == 'actualite' ? 'n' : 'a'}/$cible';
  try {
    final r = await SharePlus.instance.share(ShareParams(text: '$titre\n$lien', subject: titre));
    if (r.status == ShareResultStatus.dismissed) return;
  } catch (_) {
    if (context.mounted) dire(context, tr('Le partage n’a pas abouti.'));
    return;
  }
  // Simple compteur : un échec ne concerne pas la personne.
  await api.post('/partages/', {'kind': genre, 'target': cible, 'network': 'autre'}).then<void>((_) {}, onError: (_) {});
}
