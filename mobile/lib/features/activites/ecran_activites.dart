import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import 'activites.dart';
import 'carte_activite.dart';
import 'ecran_billet.dart';

/// Activités proposées, billets d'entrée et reçus.
class EcranActivites extends ConsumerStatefulWidget {
  const EcranActivites({super.key});
  @override
  ConsumerState<EcranActivites> createState() => _EcranActivitesState();
}

class _EcranActivitesState extends ConsumerState<EcranActivites> {
  bool _mes = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    void retour() => context.canPop() ? context.pop() : context.go(R.accueil);
    final choix = ChoixSegments(options: {'a': tr('À venir'), 'b': tr('Mes billets')}, valeur: _mes ? 'b' : 'a', change: (v) => setState(() => _mes = v == 'b'));
    if (_mes) {
      return EcranCharge<MesBillets>(etat: ref.watch(billetsProvider), titre: tr('Activités et billets'), retour: retour, recharger: () => ref.refresh(billetsProvider.future), longue: true, enfants: (x) => [choix, ..._billets(x)]);
    }
    return EcranCharge<List<Activite>>(
        etat: ref.watch(activitesProvider),
        titre: tr('Activités et billets'),
        retour: retour,
        recharger: () {
          ref.invalidate(diffusionProvider);
          return ref.refresh(activitesProvider.future);
        },
        longue: true, enfants: (l) => [
              choix,
              if (l.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucune activité à venir'), texte: tr('Les formations, ateliers et événements annoncés pour vous s’affichent ici.')),
              for (final a in l) CarteActivite(a, key: ValueKey(a.code)),
            ]);
  }

  List<Widget> _billets(MesBillets x) => [
        if (x.billets.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucun billet'), texte: tr('Réservez ou payez une activité : son QR code d’entrée s’affichera ici.')),
        for (final b in x.billets)
          Rangee(
              icone: 'ticket',
              titre: b.titre,
              detail: [quand(b.debut), if (b.lieu.isNotEmpty) b.lieu, if (!b.valable) tr('Annulé') else if (b.entree.isNotEmpty) tr('Entrée validée')].join(' · '),
              action: b.valable ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranBillet(b))) : null),
        if (x.paiements.isNotEmpty) TitrePartie(tr('Mes paiements')),
        for (final p in x.paiements) _Paiement(p),
      ];
}

class _Paiement extends ConsumerWidget {
  const _Paiement(this.p);
  final Json p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (l, ton) = switch (p['status']) {
      'confirmed' => (tr('Confirmé'), Ton.ok),
      'pending' => (tr('En attente'), Ton.attente),
      _ => (tr('Non abouti'), Ton.erreur),
    };
    final a = objet(p['activity']);
    return Bloc(ecart: 8, enfants: [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(l, ton: ton)),
      TitrePartie(texte(a['title']), petit: true),
      Text([p['method'] == 'gratuit' ? tr('Gratuit') : montant(p['amount'], texte(p['currency'])), jour(lireDate(p['created_at'])), sens(texte(p['reference']))].join(' · ')),
      if (p['status'] == 'pending') Bouton(tr('Reprendre le paiement'), petit: true, genre: Genre.secondaire, action: () {
        context.push(R.payer(texte(a['code']))).then((_) {
          if (context.mounted) actualiserActivites(ref);
        });
      }),
    ]);
  }
}
