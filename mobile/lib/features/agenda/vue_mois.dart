import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'rendez_vous.dart';

/// Un mois de rendez-vous : un point sous chaque jour occupé, puis les cartes du jour choisi.
class VueMois extends StatefulWidget {
  const VueMois(this.rendezVous, {super.key, required this.carte});
  final List<RendezVous> rendezVous;
  final Widget Function(RendezVous r) carte;
  @override
  State<VueMois> createState() => _VueMoisState();
}

class _VueMoisState extends State<VueMois> {
  static DateTime _du(DateTime d) => DateTime(d.year, d.month, d.day);
  late DateTime _choisi = _du([for (final r in widget.rendezVous) if (r.aVenir()) r.debut].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a) ?? DateTime.now());
  late DateTime _mois = DateTime(_choisi.year, _choisi.month);

  void _aller(int pas) => setState(() => _mois = DateTime(_mois.year, _mois.month + pas));

  @override
  Widget build(BuildContext context) {
    final c = context.c, loc = langueActuelle, auj = _du(DateTime.now());
    final parJour = <DateTime, List<RendezVous>>{};
    for (final r in widget.rendezVous) {
      (parJour[_du(r.debut)] ??= []).add(r);
    }
    // La semaine commence le lundi, comme sur le site.
    final vides = _mois.weekday - 1, jours = DateTime(_mois.year, _mois.month + 1, 0).day, titre = DateFormat.yMMMM(loc).format(_mois);
    Widget cellule(int i) {
      final n = i - vides + 1;
      if (n < 1 || n > jours) return const SizedBox(height: 44);
      final d = DateTime(_mois.year, _mois.month, n), l = parJour[d] ?? const <RendezVous>[], on = d == _choisi, vivants = l.where((r) => !r.annule).length;
      return Semantics(
          button: true,
          selected: on,
          label: [jourComplet(d), if (d == auj) tr('Aujourd’hui'), if (l.isNotEmpty) tr('{n} rendez-vous', {'n': l.length})].join(', '),
          excludeSemantics: true,
          child: InkWell(
              borderRadius: rayon,
              onTap: () => setState(() => _choisi = d),
              child: Container(
                  height: 44,
                  decoration: BoxDecoration(color: on ? c.action : null, borderRadius: rayon, border: d == auj && !on ? Border.all(color: c.lineStrong) : null),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
                        Text('$n', style: Textes.label.copyWith(color: on ? c.onBrand : c.ink)),
                        Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: l.isEmpty ? Colors.transparent : on ? c.onBrand : vivants > 0 ? c.action : c.ink4)),
                      ])))));
    }

    final duJour = [...parJour[_choisi] ?? const <RendezVous>[]]..sort((a, b) => a.debut.compareTo(b.debut));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      Bloc(marge: const EdgeInsets.all(8), ecart: 4, enfants: [
        Row(children: [
          BoutonIcone('back', libelle: tr('Mois précédent'), action: () => _aller(-1)),
          Expanded(child: Semantics(liveRegion: true, child: Text(titre[0].toUpperCase() + titre.substring(1), textAlign: TextAlign.center, style: Textes.subtitle.copyWith(color: c.ink)))),
          RotatedBox(quarterTurns: 2, child: BoutonIcone('back', libelle: tr('Mois suivant'), action: () => _aller(1))),
        ]),
        ExcludeSemantics(
            child: Row(children: [
          for (var i = 0; i < 7; i++) Expanded(child: Text(DateFormat.E(loc).format(DateTime(2024, 1, 1 + i)), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.clip, softWrap: false, style: Textes.caption.copyWith(color: c.ink3))),
        ])),
        for (var s = 0; s * 7 < vides + jours; s++) Row(children: [for (var i = 0; i < 7; i++) Expanded(child: cellule(s * 7 + i))]),
      ]),
      TitrePartie(jourComplet(_choisi)),
      if (duJour.isEmpty) Text(tr('Aucun rendez-vous ce jour-là.'), style: context.corps.copyWith(color: c.ink2)),
      for (final r in duJour) widget.carte(r),
    ]);
  }
}
