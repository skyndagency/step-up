import 'package:material_ui/material_ui.dart';

import 'composants.dart';
import 'jetons.dart';
import 'theme.dart';

typedef Destination = ({String icone, String libelle, int nombre});

/// Navigation principale en bas de l'écran (docs/mobile/design-system/components/BottomNav).
class BarreNavigation extends StatelessWidget {
  const BarreNavigation({super.key, required this.destinations, required this.active, required this.change});
  final List<Destination> destinations;
  final int active;
  final ValueChanged<int> change;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return DecoratedBox(
        decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.line))),
        child: SafeArea(
            top: false,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, d) in destinations.indexed)
                Expanded(
                    child: Semantics(
                        button: true,
                        selected: i == active,
                        label: d.nombre > 0 ? '${d.libelle} : ${d.nombre}' : d.libelle,
                        excludeSemantics: true,
                        onTap: () => change(i),
                        child: InkWell(
                            onTap: () => change(i),
                            child: Padding(
                                padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
                                child: Column(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
                                  Stack(clipBehavior: Clip.none, children: [
                                    Container(width: 56, height: 28, alignment: Alignment.center, decoration: ShapeDecoration(color: i == active ? c.wash : null, shape: const StadiumBorder()), child: Icone(d.icone, taille: 22, couleur: i == active ? c.action : c.ink2)),
                                    if (d.nombre > 0) PositionedDirectional(top: -4, end: 2, child: Compteur(d.nombre)),
                                  ]),
                                  // Une barre fixe : l'agrandissement du texte y est limité pour garder une ligne.
                                  Text(d.libelle, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2), style: Textes.caption.copyWith(color: i == active ? c.action : c.ink2)),
                                ])))))
            ])));
  }
}
