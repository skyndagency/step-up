import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart' show quand;
import '../elections/elections.dart';
import 'ecran_election_form.dart';
import 'elections_gestion.dart';

/// Les élections de la Coordination : en cours d'abord, terminées ensuite.
class EcranElectionsGestion extends ConsumerWidget {
  const EcranElectionsGestion({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return EcranCharge<ElectionsGestion>(
        etat: ref.watch(electionsGestionProvider),
        titre: tr('Élections'),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(electionsGestionProvider.future),
        enfants: (g) {
          final enCours = [for (final e in g.elections) if (e.phase != Phase.resultats) e], finies = [for (final e in g.elections) if (e.phase == Phase.resultats) e];
          return [
            if (u.peut('coord.elec.manage'))
              Bouton(tr('Nouvelle élection'), icone: 'plus', action: () async {
                final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => EcranElectionForm(auditoires: g.auditoires)));
                if (id != null && context.mounted) context.push(R.electionGeree(id));
              }),
            if (g.elections.isNotEmpty)
              Recu([
                (tr('Élections'), '${g.elections.length}'),
                (tr('Électeurs enrôlés'), '${g.elections.fold(0, (n, e) => n + e.electeurs)}'),
                (tr('Bulletins déposés'), '${g.elections.fold(0, (n, e) => n + e.bulletins)}'),
                (tr('Candidatures à valider'), '${g.elections.fold(0, (n, e) => n + (e.figee ? 0 : e.aValider))}'),
              ]),
            if (g.elections.isEmpty) EtatVide(icone: 'vote', titre: tr('Aucune élection pour le moment'), texte: tr('Créez une élection, distribuez son code d’accès, puis validez les candidatures.')),
            for (final e in enCours) _Carte(e, key: ValueKey(e.id)),
            if (finies.isNotEmpty) TitrePartie(tr('Terminées')),
            for (final e in finies) _Carte(e, key: ValueKey(e.id)),
          ];
        });
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.e, {super.key});
  final ElectionGeree e;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (l, d) = prochaineDate(e);
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: () => context.push(R.electionGeree(e.id)),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                        Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(e.phase.nom, ton: e.phase.ton), if (e.aValider > 0 && !e.figee) Etiquette(tr('À valider : {n}', {'n': e.aValider}), ton: Ton.erreur)]),
                        Text(e.titre, style: Textes.subtitle.copyWith(color: c.ink)),
                        Text(tr(e.public), style: context.corps.copyWith(color: c.ink2)),
                        Text('$l : ${quand(d)}', style: Textes.caption.copyWith(color: c.ink3)),
                        Text(tr('{n} électeur(s) enrôlé(s) · {b} bulletin(s)', {'n': e.electeurs, 'b': e.bulletins}), style: Textes.caption.copyWith(color: c.ink3)),
                      ])),
                      const SizedBox(width: 8),
                      const Chevron(),
                    ])))));
  }
}

/// La date qui compte dans la phase en cours.
(String, DateTime?) prochaineDate(Election e) => switch (e.phase) {
      Phase.preparation => (tr('Ouverture du dépôt'), e.debutDepot),
      Phase.candidatures => (tr('Fin du dépôt'), e.finDepot),
      Phase.campagne => (tr('Ouverture du vote'), e.debutVote),
      Phase.vote => (tr('Clôture du vote'), e.finVote),
      Phase.resultats => (tr('Vote clos le'), e.finVote),
    };
