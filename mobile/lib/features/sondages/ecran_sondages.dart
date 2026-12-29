import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../points/points.dart' show pts;
import 'sondages.dart';

/// Sondages qui me concernent : à remplir d'abord, clos en dernier (ordre du serveur).
class EcranSondages extends ConsumerWidget {
  const EcranSondages({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    return EcranCharge<List<Sondage>>(
        etat: ref.watch(sondagesProvider),
        titre: tr('Sondages'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(sondagesProvider.future),
        enfants: (l) => [
              TitreEcran(tr('Donnez votre avis.'), texte: tr('Vos réponses sont anonymes : STEP-Up sait que vous avez répondu, jamais ce que vous avez répondu.')),
              if (l.isEmpty) EtatVide(icone: 'chart', titre: tr('Aucun sondage pour le moment'), texte: tr('Vous serez prévenu(e) dès qu’un sondage sera publié.')),
              for (final s in l) _Carte(s, key: ValueKey(s.id)),
            ]);
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.s, {super.key});
  final Sondage s;
  @override
  Widget build(BuildContext context) {
    final c = context.c, aFaire = s.etat == EtatSondage.ouvert && !s.repondu;
    return Bloc(accent: aFaire, ecart: 8, enfants: [
      EtiquettesSondage(s),
      TitrePartie(isole(s.titre), petit: true),
      Text('${isole(tr(s.public))} · ${tr('{n} question(s)', {'n': s.nombreQuestions})}', style: context.corps.copyWith(color: c.ink2)),
      if (s.periode.isNotEmpty) Text(s.periode, style: Textes.caption.copyWith(color: c.ink3)),
      Bouton(s.etat == EtatSondage.clos ? tr('Voir les résultats') : aFaire ? tr('Répondre') : tr('Ouvrir'), petit: true, genre: aFaire ? Genre.principal : Genre.secondaire, action: () {
        context.push(R.sondage(s.id));
      }),
    ]);
  }
}

/// État, points à gagner et « Vous avez répondu ».
class EtiquettesSondage extends StatelessWidget {
  const EtiquettesSondage(this.s, {super.key, this.auConseil = false});
  final Sondage s;
  final bool auConseil;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        if (auConseil) Etiquette(tr('Au conseil'), ton: Ton.attente) else Etiquette(s.etat.nom, ton: s.etat.ton),
        if (s.points > 0) Etiquette('${sens('+')}${pts(s.points)}'),
        if (s.repondu) Etiquette(tr('Vous avez répondu'), ton: Ton.ok),
      ]);
}
