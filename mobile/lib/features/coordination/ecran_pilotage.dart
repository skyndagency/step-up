import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart' show Jauge;
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'coordination.dart';
import 'ecran_coordination.dart' show Chiffre;

/// Chiffres du recrutement et, pour l'administrateur, des comptes.
class EcranPilotage extends ConsumerStatefulWidget {
  const EcranPilotage({super.key});
  @override
  ConsumerState<EcranPilotage> createState() => _EcranPilotageState();
}

class _EcranPilotageState extends ConsumerState<EcranPilotage> {
  int _jours = 30, _joursInscrits = 30;

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final offres = u.peut('coord.cand.view'), admin = u.role == 'superadmin';
    Future<void> recharger() => Future.wait<void>([if (offres) ref.refresh(candidaturesProvider.future), if (admin) ...[ref.refresh(comptesProvider.future), ref.refresh(inscritsParJourProvider.future)]]);
    Widget paire(Widget a, Widget b) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [Expanded(child: a), Expanded(child: b)]));
    return Ecran(
        barre: Barre(tr('Pilotage'), retour: () => context.canPop() ? context.pop() : context.go(R.coord)),
        ecart: 12,
        rafraichir: () async {
          try {
            await recharger();
          } catch (e) {
            if (context.mounted) dire(context, messageErreur(e));
          }
        },
        enfants: [
          if (offres) ...[
            TitrePartie(tr('Candidatures aux offres')),
            ...partie(ref.watch(candidaturesProvider), recharger: () => ref.refresh(candidaturesProvider.future), (r) {
              final s = r.serie(_jours);
              return [
                paire(Chiffre('${r.aExaminer}', tr('Candidatures à examiner')), Chiffre('${r.taux} %', tr('Taux de transmission'))),
                paire(Chiffre('${r.apps.length}', tr('Candidatures reçues')), Chiffre('${r.offresOuvertes}', tr('Offres ouvertes'))),
                Bloc(enfants: [
                  Text(tr('Du dépôt à l’embauche'), style: Textes.subtitle.copyWith(color: context.c.ink)),
                  for (final (l, n) in [(tr('Déposées'), r.apps.length), (tr('Transmises'), r.transmises), (tr('Entretiens'), r.entretiens), (tr('Retenues'), r.retenues)]) Jauge(libelle: l, valeur: '$n', part: r.apps.isEmpty ? 0 : n / r.apps.length),
                ]),
                Bloc(enfants: [
                  Text(tr('Candidatures reçues'), style: Textes.subtitle.copyWith(color: context.c.ink)),
                  Filtres(options: {'7': tr('7 jours'), '30': tr('30 jours'), '90': tr('90 jours')}, valeur: '$_jours', change: (v) => setState(() => _jours = int.parse(v))),
                  Colonnes(s, key: ValueKey(_jours)),
                ]),
              ];
            }),
          ],
          if (admin) ...[
            TitrePartie(tr('Comptes')),
            ...partie(ref.watch(comptesProvider), recharger: () => ref.refresh(comptesProvider.future), (j) {
              final roles = objet(j['by_role']), statuts = objet(j['by_statut']);
              return [
                paire(Chiffre('${nombre(j['total'])}', tr('Comptes')), Chiffre('${nombre(statuts['en_attente'])}', tr('Comptes à valider'))),
                Recu([for (final (cle, l) in [('etudiant', tr('Étudiants')), ('entreprise', tr('Entreprises')), ('universite', tr('Universités')), ('coordination', tr('Coordination'))]) (l, '${nombre(roles[cle])}')]),
              ];
            }),
            ...partie(ref.watch(inscritsParJourProvider), recharger: () => ref.refresh(inscritsParJourProvider.future), (s) => [
                  if (s.isNotEmpty)
                    Bloc(enfants: [
                      Text(tr('Nouvelles inscriptions'), style: Textes.subtitle.copyWith(color: context.c.ink)),
                      Filtres(options: {'7': tr('7 jours'), '30': tr('30 jours'), '90': tr('90 jours')}, valeur: '$_joursInscrits', change: (v) => setState(() => _joursInscrits = int.parse(v))),
                      Colonnes(regrouper(s, _joursInscrits), key: ValueKey('i$_joursInscrits')),
                    ]),
                ]),
          ],
          if (!offres && !admin) EtatVide(icone: 'shield', titre: tr('Accès non attribué'), texte: tr('Le responsable de votre équipe ne vous a pas confié ces chiffres.')),
        ]);
  }
}

/// Colonnes d'une seule série. Toucher ou glisser sur une colonne affiche sa valeur.
class Colonnes extends StatefulWidget {
  const Colonnes(this.serie, {super.key});
  final List<(DateTime, DateTime, int)> serie;
  @override
  State<Colonnes> createState() => _ColonnesState();
}

class _ColonnesState extends State<Colonnes> {
  int? _i;
  static const _hauteur = 120.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = widget.serie, haut = s.map((x) => x.$3).fold(0, max), total = s.fold(0, (n, x) => n + x.$3);
    final choisi = _i == null || _i! >= s.length ? null : s[_i!];
    final lecture = choisi == null ? tr('Total de la période : {n}', {'n': total}) : '${choisi.$1 == choisi.$2 ? jour(choisi.$1) : tr('Du {a} au {b}', {'a': jour(choisi.$1), 'b': jour(choisi.$2)})} : ${choisi.$3}';
    final petit = Textes.caption.copyWith(color: c.ink3);
    return Semantics(
        label: [tr('Total de la période : {n}', {'n': total}), for (final (a, _, n) in s) if (n > 0) '${jour(a)} : $n'].join(', '),
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
          Text(lecture, style: Textes.bodyStrong.copyWith(color: c.ink)),
          LayoutBuilder(builder: (context, b) {
            final droite = Directionality.of(context) == TextDirection.rtl;
            void viser(Offset p) => setState(() => _i = ((droite ? b.maxWidth - p.dx : p.dx) / b.maxWidth * s.length).floor().clamp(0, s.length - 1));
            return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => viser(d.localPosition),
                onHorizontalDragUpdate: (d) => viser(d.localPosition),
                child: Container(
                    height: _hauteur,
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.lineControl))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (final (i, x) in s.indexed)
                        Expanded(
                            child: Center(
                                heightFactor: 1,
                                child: Container(
                                    width: min(24, b.maxWidth / s.length - 2),
                                    height: haut == 0 ? 0 : (_hauteur - 8) * x.$3 / haut,
                                    decoration: BoxDecoration(color: _i == null || _i == i ? c.action : c.action.withValues(alpha: .4), borderRadius: const BorderRadius.vertical(top: Radius.circular(4)))))),
                    ])));
          }),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, spacing: 8, children: [Flexible(child: Text(jour(s.first.$1), style: petit)), Flexible(child: Text(jour(s.last.$2), textAlign: TextAlign.end, style: petit))]),
        ]));
  }
}
