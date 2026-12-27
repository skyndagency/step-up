import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../design/composants.dart';
import 'cohorte.dart';
import 'ecran_formulaire.dart';
import 'ecran_suivi.dart';

/// Candidature à la Cohorte : formulaire tant que le dossier est un brouillon, puis suivi.
class EcranCohorte extends ConsumerWidget {
  const EcranCohorte({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final e = ref.watch(cohorteProvider), r = ref.watch(referenceProvider).value;
    void sortir() => context.canPop() ? context.pop() : context.go(R.accueil);
    Widget page(Widget corps) => Scaffold(appBar: Barre(tr('Dossier Cohorte'), retour: sortir), body: SafeArea(child: corps));
    if (e.hasError && !e.isLoading) {
      final x = e.error;
      return page(EtatVide(icone: 'x', ton: Ton.erreur, titre: tr('Dossier indisponible'), texte: x is ErreurApi ? tr(x.message) : tr('La demande n’a pas abouti.'), action: Bouton(tr('Réessayer'), petit: true, action: () => ref.invalidate(cohorteProvider))));
    }
    if (!e.hasValue || r == null) return page(const Padding(padding: EdgeInsets.all(16), child: Column(spacing: 16, children: [Squelette(hauteur: 90), Squelette(hauteur: 320)])));
    final d = e.requireValue.dossier;
    if (d != null && !d.brouillon) return EcranSuivi(d);
    if (d == null || e.requireValue.ouverte == null) {
      return page(EtatVide(
          icone: 'clock',
          titre: tr('Candidatures fermées'),
          texte: d == null ? tr('La Coordination annonce l’ouverture de chaque cohorte : vous serez prévenu(e) dès que vous pourrez déposer votre dossier.') : tr('Votre brouillon est conservé. Vous pourrez le compléter et le déposer à l’ouverture de la prochaine cohorte.'),
          action: Bouton(tr('Retour à l’accueil'), petit: true, action: sortir)));
    }
    return EcranFormulaire(d, r, key: ValueKey('dossier-${d.id}'));
  }
}
