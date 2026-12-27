import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/langue.dart';
import '../core/session.dart';
import '../design/composants.dart';

/// Reprise de la session. Sans réseau, propose de réessayer : la session n'est pas perdue.
class EcranDemarrage extends ConsumerWidget {
  const EcranDemarrage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    return Scaffold(
        body: SafeArea(
            child: s.hasError && !s.isLoading
                ? EtatVide(icone: 'globe', titre: tr('Pas de connexion'), texte: tr(s.error is ErreurApi ? (s.error! as ErreurApi).message : 'La demande n’a pas abouti.'), action: Bouton(tr('Réessayer'), petit: true, action: () => ref.invalidate(sessionProvider)))
                : Center(child: Semantics(label: tr('Chargement…'), child: const LogoStepUp(taille: 96)))));
  }
}
