import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'parcours.dart';

/// « Mon parcours » : les cinq étapes, reliées par un trait.
class BlocParcours extends StatelessWidget {
  const BlocParcours(this.parcours, {super.key});
  final Parcours parcours;

  @override
  Widget build(BuildContext context) {
    final c = context.c, l = parcours.etapes;
    return Bloc(ecart: 16, enfants: [
      Row(children: [
        Expanded(child: Semantics(header: true, child: Text(tr('Mon parcours'), style: Textes.title.copyWith(color: c.ink)))),
        const SizedBox(width: 8),
        Text(tr('{n} sur {t}', {'n': parcours.faites, 't': l.length}), style: Textes.caption.copyWith(color: c.ink3)),
      ]),
      Column(children: [for (final (i, e) in l.indexed) _etape(context, i, e, i == l.length - 1)]),
    ]);
  }

  Widget _etape(BuildContext context, int i, EtapeParcours e, bool derniere) {
    final c = context.c, a = e.avancee;
    final (fond, encre, bord, etat) = switch (a) {
      Avancee.fait => (c.brandIndigo, c.onBrand, Border.all(color: c.brandIndigo), tr('Étape terminée')),
      Avancee.ici => (c.surface, c.action, Border.all(color: c.action, width: 2), tr('Étape en cours')),
      Avancee.erreur => (c.errBg, c.err, Border.all(color: c.err), tr('À corriger')),
      Avancee.avenir => (c.surface, c.ink3, Border.all(color: c.lineControl), tr('Étape à venir')),
    };
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Column(children: [
            Semantics(
                label: etat,
                excludeSemantics: true,
                child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: fond, shape: BoxShape.circle, border: bord),
                    child: switch (a) {
                      Avancee.fait => Icone('check', taille: 18, couleur: encre),
                      Avancee.erreur => Icone('x', taille: 18, couleur: encre),
                      _ => Text('${i + 1}', textScaler: TextScaler.noScaling, style: Textes.caption.copyWith(color: encre)),
                    })),
            if (!derniere) Expanded(child: Container(width: 2, color: a == Avancee.fait ? c.brandIndigo : c.line)),
          ]),
          const SizedBox(width: 12),
          Expanded(
              child: Padding(
                  padding: EdgeInsets.only(top: 3, bottom: derniere ? 0 : 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.nom, style: Textes.bodyStrong.copyWith(color: a == Avancee.avenir ? c.ink3 : c.ink)),
                    if (e.detail.isNotEmpty) Text(e.detail, style: Textes.caption.copyWith(color: a == Avancee.erreur ? c.err : c.ink3)),
                  ]))),
        ]),
      ),
    );
  }
}
