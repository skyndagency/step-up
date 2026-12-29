import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import 'rendezvous.dart';

/// En tête de l'e-Valve : président et vice-présidents de l'établissement, ou coordonnateur et adjoint de STEP-Up.
class BandeDirection extends ConsumerWidget {
  const BandeDirection({super.key, required this.etablissement});
  final bool etablissement;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(directionProvider).value, u = ref.watch(moiProvider), c = context.c;
    if (d == null || u == null) return const SizedBox.shrink();
    final l = etablissement ? d.etablissement : d.stepup, gere = d.gere && etablissement == (u.role == 'universite');
    if (l.isEmpty && !gere) return const SizedBox.shrink();
    void regler() => context.push(u.coordination ? R.audienceCoord : R.audiencePro);
    if (l.isEmpty) return Rangee(icone: 'image', titre: tr('Ajouter les photos de la direction'), detail: tr('Président, vice-présidents : vos étudiants les voient ici.'), action: regler);
    return Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(borderRadius: rayon, border: Border.all(color: c.lineStrong), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.wash, c.surface])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(spacing: 8, children: [Expanded(child: TitrePartie(etablissement ? tr('La direction de l’établissement') : tr('La Coordination STEP-Up'), petit: true)), if (gere) Lien(tr('Modifier'), action: regler)])),
          LayoutBuilder(builder: (context, b) {
            // Deux ou trois visages tiennent côte à côte ; au-delà, la bande défile.
            final large = b.maxWidth - 32, w = l.length > 3 ? 116.0 : (large - 12 * (l.length - 1)) / l.length;
            return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 12, children: [
                  for (final p in l) SizedBox(width: w, child: Visage(photo: p.photo, nom: p.nom, fonction: p.fonction, taille: (p.premier ? 108.0 : 88.0).clamp(0, w), accent: p.premier)),
                ]));
          }),
          if (u.etudiant && l.any((p) => p.recoit)) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Bouton(tr('Prendre rendez-vous'), icone: 'clock', genre: Genre.secondaire, petit: true, action: () => context.push(R.audiences))),
        ]));
  }
}
