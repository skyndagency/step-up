import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'rendezvous.dart';

typedef Instant = ({String jour, String heure});

String _date(String motif, DateTime d) => DateFormat(motif, langueActuelle).format(d);

/// Choisir un jour, puis une heure libre. La première place libre est proposée d'office.
class ChoixCreneau extends ConsumerStatefulWidget {
  const ChoixCreneau(this.personne, {super.key, this.sauf, required this.valeur, required this.change});
  final int personne;

  /// Rendez-vous que l'on déplace : sa place compte comme libre.
  final int? sauf;
  final Instant? valeur;
  final ValueChanged<Instant?> change;
  @override
  ConsumerState<ChoixCreneau> createState() => _ChoixCreneauState();
}

class _ChoixCreneauState extends ConsumerState<ChoixCreneau> {
  Json? _d;
  Object? _erreur;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    try {
      final d = await ref.read(apiProvider).get('/rendez-vous/responsables/${widget.personne}/places/${widget.sauf == null ? '' : '?sauf=${widget.sauf}'}') as Json;
      if (!mounted) return;
      setState(() {
        _d = d;
        _erreur = null;
      });
      final p = objet(d['premier']);
      if (widget.valeur == null && p.isNotEmpty) widget.change((jour: texte(p['jour']), heure: texte(p['heure'])));
    } catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, d = _d;
    if (_erreur != null) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [Alerte(messageErreur(_erreur), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, petit: true, action: _lire)]);
    if (d == null) return const Squelette(hauteur: 150);
    final jours = liste(d['jours']), complets = [for (final m in d['complets'] as List? ?? const []) DateTime.tryParse('$m-15')].nonNulls, v = widget.valeur;
    if (!jours.any((x) => nombre(x['libres']) > 0)) return EtatVide(icone: 'clock', titre: tr('Aucune place libre'), texte: tr('Revenez plus tard : la coordination ouvre d’autres heures.'));
    final jour = jours.where((x) => x['jour'] == v?.jour).firstOrNull, heures = liste(jour?['heures']);
    Widget plage(String nom, List<Json> l) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          Text(nom, style: Textes.caption.copyWith(color: c.ink3)),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final h in l) _Pave(choisi: h['heure'] == v?.heure, action: () => widget.change((jour: v!.jour, heure: texte(h['heure']))), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text(texte(h['heure']), textDirection: TextDirection.ltr, style: Textes.bodyStrong)))]),
        ]);
    final matin = [for (final h in heures) if (texte(h['heure']).compareTo('12:30') < 0) h], soir = [for (final h in heures) if (texte(h['heure']).compareTo('12:30') >= 0) h];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      if (complets.isNotEmpty) Alerte(tr('{x} : c’est complet. Voici les premières places libres.', {'x': complets.map((m) => _date('MMMM yyyy', m)).join(', ')}), ton: Ton.attente),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
            for (final x in jours)
              if (DateTime.tryParse(texte(x['jour'])) case final t?)
                _Pave(
                    choisi: x['jour'] == v?.jour,
                    libelle: '${jourDit(texte(x['jour']))}, ${nombre(x['libres']) == 0 ? tr('complet') : tr('{n} place(s)', {'n': nombre(x['libres'])})}',
                    action: nombre(x['libres']) == 0
                        ? null
                        : () {
                            final l = liste(x['heures']);
                            widget.change((jour: texte(x['jour']), heure: texte((l.where((h) => h['heure'] == v?.heure).firstOrNull ?? l.first)['heure'])));
                          },
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 48),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 2, children: [
                              Text(_date('E', t), style: Textes.caption),
                              Text('${t.day}', style: Textes.title),
                              Text(_date('MMM', t), style: Textes.caption),
                              Text(nombre(x['libres']) == 0 ? tr('complet') : tr('{n} pl.', {'n': nombre(x['libres'])}), style: Textes.caption.copyWith(color: nombre(x['libres']) == 0 ? c.ink3 : c.ok)),
                            ])))),
          ]))),
      if (jour != null) ...[
        Text(jourDit(texte(jour['jour'])), style: Textes.subtitle.copyWith(color: c.ink)),
        if (matin.isNotEmpty) plage(tr('Matin'), matin),
        if (soir.isNotEmpty) plage(tr('Après-midi'), soir),
      ],
    ]);
  }
}

class _Pave extends StatelessWidget {
  const _Pave({required this.choisi, required this.action, required this.child, this.libelle});
  final bool choisi;
  final VoidCallback? action;
  final Widget child;
  final String? libelle;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: choisi,
        button: true,
        enabled: action != null,
        label: libelle,
        excludeSemantics: libelle != null,
        onTap: libelle == null ? null : action,
        child: Material(
            color: choisi ? c.brandIndigo : action == null ? c.surfaceMuted : c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: choisi ? c.brandIndigo : c.lineControl)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Center(widthFactor: 1, heightFactor: 1, child: choisi ? _Blanc(child) : DefaultTextStyle.merge(style: TextStyle(color: action == null ? c.ink3 : c.ink), child: child))))));
  }
}

/// Sur le pavé choisi, tout le texte prend la couleur prévue sur l'indigo.
class _Blanc extends StatelessWidget {
  const _Blanc(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => ColorFiltered(colorFilter: ColorFilter.mode(context.c.onBrand, BlendMode.srcIn), child: child);
}
