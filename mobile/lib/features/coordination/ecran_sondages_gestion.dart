import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../sondages/ecran_sondages.dart' show EtiquettesSondage;
import '../sondages/sondages.dart';
import 'ecran_sondage_form.dart';
import 'sondages_gestion.dart';

/// Les sondages de la Coordination : brouillons et en cours d'abord, terminés ensuite.
class EcranSondagesGestion extends ConsumerWidget {
  const EcranSondagesGestion({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return EcranCharge<SondagesGestion>(
        etat: ref.watch(sondagesGestionProvider),
        titre: tr('Sondages'),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(sondagesGestionProvider.future),
        enfants: (g) {
          bool fini(SondageGere s) => s.etat == EtatSondage.clos || s.etat == EtatSondage.annule;
          final finis = [for (final s in g.sondages) if (fini(s)) s];
          return [
            if (u.peut('coord.sond.manage'))
              Bouton(tr('Nouveau sondage'), icone: 'plus', action: () async {
                final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => EcranSondageForm(auditoires: g.auditoires)));
                if (id != null && context.mounted) context.push(R.sondageGere(id));
              }),
            if (g.sondages.isNotEmpty)
              Recu([
                (tr('Sondages'), '${g.sondages.length}'),
                (tr('Ouverts'), '${g.sondages.where((s) => s.etat == EtatSondage.ouvert).length}'),
                (tr('Participations'), '${g.sondages.fold(0, (n, s) => n + s.participants)}'),
              ])
            else
              EtatVide(icone: 'chart', titre: tr('Aucun sondage pour le moment'), texte: tr('Créez le premier : il reste en brouillon jusqu’à sa publication.')),
            for (final s in g.sondages) if (!fini(s)) _Carte(s, key: ValueKey(s.id)),
            if (finis.isNotEmpty) TitrePartie(tr('Terminés')),
            for (final s in finis) _Carte(s, key: ValueKey(s.id)),
          ];
        });
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.s, {super.key});
  final SondageGere s;
  @override
  Widget build(BuildContext context) {
    final c = context.c, petit = Textes.caption.copyWith(color: c.ink3);
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: () => context.push(R.sondageGere(s.id)),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                        EtiquettesSondage(s, auConseil: s.auConseil),
                        Text(isole(s.titre), style: Textes.subtitle.copyWith(color: c.ink)),
                        Text(isole(tr(s.public)), style: context.corps.copyWith(color: c.ink2)),
                        if (s.periode.isNotEmpty) Text(s.periode, style: petit),
                        Text([tr('{n} question(s)', {'n': s.nombreQuestions}), if (!s.brouillon) tr('{n} participant(s)', {'n': s.participants})].join(' · '), style: petit),
                      ])),
                      const SizedBox(width: 8),
                      const Chevron(),
                    ])))));
  }
}
