import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/site.dart';
import '../../design/theme.dart';
import 'activites.dart';

/// Texte des places : libres, dernières, complet, ou nombre d'inscrits.
String placesDe(Activite a) => a.complete
    ? tr('Complet')
    : a.restantes == null
        ? tr('{n} inscrit(s)', {'n': a.participants})
        : a.restantes! <= (a.places! / 5).clamp(5, double.infinity)
            ? tr('Dernières places : {n}', {'n': a.restantes!})
            : tr('{n} places sur {t}', {'n': a.restantes!, 't': a.places!});

class CarteActivite extends ConsumerWidget {
  const CarteActivite(this.a, {super.key});
  final Activite a;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                onTap: () {
                  final u = ref.read(moiProvider);
                  // Réserver et payer sont réservés aux étudiants : la Coordination ouvre la fiche de gestion, ou la page du site sans ce droit.
                  if (u == null || accessible(u, R.activite(a.code))) {
                    context.push(R.activite(a.code));
                  } else if (u.peut('coord.pay.view')) {
                    context.push(R.activiteGeree(a.code));
                  } else {
                    ouvrirSurSite(context, '#/payer/${a.code}');
                  }
                },
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (a.affiche) AspectRatio(aspectRatio: 16 / 9, child: ImageServeur('/paiements/media/${a.code}/affiche/', defaut: ColoredBox(color: c.wash, child: Center(child: Icone('ticket', couleur: c.action))))),
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 8, runSpacing: 4, children: [
                          Etiquette(a.prix, ton: a.gratuite ? Ton.ok : Ton.info),
                          if (a.billet != null) Etiquette(tr('Inscrit'), ton: Ton.ok) else if (a.paiementEnAttente) Etiquette(tr('Paiement en attente'), ton: Ton.attente),
                          if (a.annulee) Etiquette(tr('Annulée'), ton: Ton.erreur) else if (!a.ouverte && !a.complete) Etiquette(tr('Inscriptions fermées'), ton: Ton.attente),
                        ]),
                        const SizedBox(height: 8),
                        Text(a.titre, style: Textes.subtitle.copyWith(color: c.ink)),
                        Text([quand(a.debut), if (a.lieu.isNotEmpty) a.lieu].join(' · '), style: context.corps.copyWith(color: c.ink2)),
                        const SizedBox(height: 4),
                        Text(placesDe(a), style: Textes.caption.copyWith(color: a.complete ? c.err : c.ink3)),
                      ])),
                ]))));
  }
}

/// Activités annoncées à un endroit. Rien s'il n'y en a pas, ou si elles ne se chargent pas : le reste de l'écran suffit.
class BandeActivites extends ConsumerWidget {
  const BandeActivites(this.lieu, {super.key});
  final Lieu lieu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(diffusionProvider(lieu)).value ?? const [];
    if (l.isEmpty) return const SizedBox.shrink();
    final u = ref.watch(moiProvider), tout = u != null && accessible(u, R.activites);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [TitrePartie(tr('Activités à venir')), for (final a in tout ? l.take(2) : l) CarteActivite(a, key: ValueKey(a.code)), if (tout && l.length > 2) Bouton(tr('Toutes les activités ({n})', {'n': l.length}), genre: Genre.discret, petit: true, action: () {
        context.push(R.activites);
      })]);
  }
}
