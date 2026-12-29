import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';

/// « 42 min », « 1 h 30 », « 2 j 4 h » : temps d'affichage restant.
String dureeCourte(Duration d) {
  final m = (d.inSeconds / 60).ceil().clamp(1, 1 << 31), j = m ~/ 1440, h = m % 1440 ~/ 60, r = m % 60;
  if (j > 0) return h > 0 ? tr('{j} j {h} h', {'j': j, 'h': h}) : tr('{j} j', {'j': j});
  if (h > 0) return r > 0 ? tr('{h} h {m}', {'h': h, 'm': '$r'.padLeft(2, '0')}) : tr('{h} h', {'h': h});
  return tr('{m} min', {'m': r});
}

/// Combien de temps le communiqué reste à l'affiche, en minutes. 0 : jusqu'à ce que le CP l'archive.
class ChoixDuree extends StatefulWidget {
  const ChoixDuree({super.key, required this.valeur, required this.change});
  final int valeur;
  final ValueChanged<int> change;
  @override
  State<ChoixDuree> createState() => _ChoixDureeState();
}

class _ChoixDureeState extends State<ChoixDuree> {
  bool _libre = false;
  int _n = 4;
  String _unite = '60';

  void _poser() => widget.change(_n * int.parse(_unite));

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        ChoixSegments(
            libelle: tr('Durée d’affichage'),
            colonnes: 3,
            options: {'60': tr('1 heure'), '90': tr('1 h 30'), '180': tr('3 heures'), '1440': tr('24 heures'), '2880': tr('2 jours'), '10080': tr('1 semaine'), '0': tr('Sans limite'), 'x': tr('Autre')},
            valeur: _libre ? 'x' : '${widget.valeur}',
            change: (v) {
              setState(() => _libre = v == 'x');
              _libre ? _poser() : widget.change(int.parse(v));
            }),
        if (_libre) ...[
          ChoixSegments(options: {'60': tr('Heures'), '1440': tr('Jours')}, valeur: _unite, change: (v) {
            setState(() => _unite = v);
            _poser();
          }),
          ChampNombre(_unite == '60' ? tr('Nombre d’heures') : tr('Nombre de jours'), valeur: _n, min: 1, max: 60, change: (v) {
            setState(() => _n = v);
            _poser();
          }),
        ],
        Text(widget.valeur == 0 ? tr('Il reste à l’affiche jusqu’à ce que vous l’archiviez.') : tr('Ensuite, il se range tout seul dans les archives. Rien n’est supprimé.'), style: Textes.caption.copyWith(color: context.c.ink3)),
      ]);
}
