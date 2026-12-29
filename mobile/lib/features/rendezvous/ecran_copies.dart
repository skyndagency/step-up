import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import 'ecran_audiences.dart';
import 'rendezvous.dart';

/// Copie des demandes de rendez-vous de la promotion, pour le CP et son adjoint. Lecture seule.
class EcranCopies extends ConsumerWidget {
  const EcranCopies({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EcranCharge<List<Audience>>(
      etat: ref.watch(copiesProvider),
      titre: tr('Rendez-vous des étudiants'),
      retour: () => Navigator.pop(context),
      recharger: () => ref.refresh(copiesProvider.future),
      ecart: 12,
      longue: true,
      enfants: (l) => [
            Text(tr('Copie des demandes de votre promotion à la coordination. Seule la coordination accorde ou refuse.'), style: context.corps.copyWith(color: context.c.ink2)),
            if (l.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucune demande'), texte: tr('Aucun étudiant n’a encore demandé de rendez-vous.')),
            for (final a in l) CarteAudience(a, key: ValueKey(a.id), etudiant: true),
          ]);
}
