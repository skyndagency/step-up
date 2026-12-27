import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart' show quand;
import 'elections.dart';

/// Élections qui me concernent, et ouverture par code d'accès.
class EcranElections extends ConsumerStatefulWidget {
  const EcranElections({super.key});
  @override
  ConsumerState<EcranElections> createState() => _EcranElectionsState();
}

class _EcranElectionsState extends ConsumerState<EcranElections> {
  final _code = TextEditingController();
  String? _erreur;
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _ouvrir() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) return setState(() => _erreur = tr('Saisissez le code d’accès.'));
    setState(() => _erreur = null);
    try {
      final d = await ref.read(apiProvider).post('/elections/acces/', {'code': code}) as Json;
      if (!mounted) return;
      _code.clear();
      FocusManager.instance.primaryFocus?.unfocus();
      ref.invalidate(electionsProvider);
      context.push(R.election('${d['id']}'));
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<List<Election>>(
        etat: ref.watch(electionsProvider),
        titre: tr('Élections'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(electionsProvider.future),
        enfants: (l) => [
              TitreEcran(tr('Votre voix compte.'), texte: tr('Vote secret, unique et vérifiable : votre bulletin n’est jamais relié à votre compte.')),
              if (l.isEmpty) EtatVide(icone: 'vote', titre: tr('Aucune élection pour le moment'), texte: tr('Les élections qui vous concernent s’affichent ici.')),
              for (final e in l) _Carte(e, key: ValueKey(e.id)),
              Bloc(enfants: [
                TitrePartie(tr('J’ai un code d’accès'), petit: true),
                Champ(tr('Code d’accès de l’élection'), controle: _code, indice: 'ELX-XXXXX', icone: 'key', capitales: TextCapitalization.characters, max: 12, action: TextInputAction.done, valider: _ouvrir, erreur: _erreur),
                Bouton(tr('Ouvrir l’élection'), genre: Genre.secondaire, action: _ouvrir),
              ]),
            ]);
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.e, {super.key});
  final Election e;
  @override
  Widget build(BuildContext context) {
    final c = context.c, entrer = e.ouverte || e.phase == Phase.resultats;
    return Bloc(accent: e.phase == Phase.vote, ecart: 8, enfants: [
      Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(e.phase.nom, ton: e.phase.ton), if (e.aVoteListe) Etiquette(tr('A voté'), ton: Ton.ok) else if (e.enroleListe) Etiquette(tr('Enrôlé'))]),
      TitrePartie(e.titre, petit: true),
      if (e.public.isNotEmpty) Text(tr(e.public), style: context.corps.copyWith(color: c.ink2)),
      Text(tr('Vote du {a} au {b}', {'a': isole(quand(e.debutVote)), 'b': isole(quand(e.finVote))}), style: Textes.caption.copyWith(color: c.ink3)),
      if (entrer)
        Bouton(e.phase == Phase.resultats ? tr('Voir les résultats') : tr('Entrer'), petit: true, action: () {
          context.push(R.election(e.id));
        })
      else
        Alerte(tr('Saisissez le code d’accès remis par la Coordination.'), icone: 'key'),
    ]);
  }
}
