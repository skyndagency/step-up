import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'candidatures.dart';
import 'coordination.dart';
import 'ecran_examen.dart';

/// Candidatures aux offres : à examiner, complément demandé, transmises, non transmises.
class EcranCandidatures extends ConsumerStatefulWidget {
  const EcranCandidatures({super.key});
  @override
  ConsumerState<EcranCandidatures> createState() => _EcranCandidaturesState();
}

class _EcranCandidaturesState extends ConsumerState<EcranCandidatures> {
  static const _pas = 25;
  final _q = TextEditingController();
  String _vue = 'a_examiner', _offre = '';
  int _montrees = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final c = context.c;
    Future<void> recharger() => ref.refresh(candidaturesProvider.future);
    return Ecran(
        barre: Barre(tr('Candidatures aux offres'), retour: () => context.canPop() ? context.pop() : context.go(R.coord)),
        ecart: 12,
        rafraichir: () async {
          try {
            await recharger();
          } catch (e) {
            if (context.mounted) dire(context, messageErreur(e));
          }
        },
        enfants: partie(ref.watch(candidaturesProvider), recharger: recharger, (r) {
          bool dans(CandidatureRecue a, String v) => v == 'toutes' || !a.retiree && a.verification == v;
          final q = _q.text.trim(), offres = {for (final a in r.recues) a.offreId: r.offre(a.offreId)};
          final l = [
            for (final a in r.recues)
              if (dans(a, _vue) && (_offre.isEmpty || a.offreId == _offre) && trouve(q, [a.nom, a.email, a.universite, a.entreprise, a.reference, offres[a.offreId]?.titre ?? ''], [a.matricule, a.reference])) a
          ]..sort((a, b) => _vue == 'a_examiner' ? (a.attendDepuis ?? DateTime(9999)).compareTo(b.attendDepuis ?? DateTime(9999)) : b.envoyeeLe.compareTo(a.envoyeeLe));
          String compte(String nom, String v) => '$nom (${r.recues.where((a) => dans(a, v)).length})';
          final choisie = _offre.isEmpty ? tr('Toutes les offres') : offres[_offre]?.titre ?? '';
          return [
            Text(tr('L’entreprise ne voit que les candidatures que vous transmettez.'), style: context.corps.copyWith(color: c.ink2)),
            Filtres(options: {'a_examiner': compte(tr('À examiner'), 'a_examiner'), 'complement': compte(tr('Complément demandé'), 'complement'), 'validee': compte(tr('Transmises'), 'validee'), 'refusee': compte(tr('Non transmises'), 'refusee'), 'toutes': compte(tr('Toutes'), 'toutes')}, valeur: _vue, change: (v) => setState(() {
                  _vue = v;
                  _montrees = _pas;
                })),
            Champ(tr('Rechercher une candidature'), controle: _q, indice: tr('Candidat, matricule, offre, entreprise'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montrees = _pas)),
            if (offres.length > 1)
              ChampListe(tr('Offre'), valeur: choisie, choix: [Choix('', tr('Toutes les offres')), for (final o in offres.entries) if (o.value != null) Choix(o.key, o.value!.titre, detail: o.value!.entreprise)], change: (x) => setState(() {
                    _offre = x.valeur;
                    _montrees = _pas;
                  })),
            if (l.isEmpty)
              EtatVide(
                  icone: _vue == 'a_examiner' && q.isEmpty && _offre.isEmpty ? 'check' : 'inbox',
                  ton: _vue == 'a_examiner' && q.isEmpty && _offre.isEmpty ? Ton.ok : Ton.info,
                  titre: q.isNotEmpty || _offre.isNotEmpty ? tr('Aucun résultat') : _vue == 'a_examiner' ? tr('Tout est traité') : tr('Aucune candidature ici'),
                  texte: q.isNotEmpty || _offre.isNotEmpty ? tr('Aucune candidature ne correspond dans cette liste. Essayez un autre onglet.') : tr('Les candidatures apparaissent ici selon leur étape.')),
            for (final a in l.take(_montrees))
              Semantics(
                  key: ValueKey(a.id),
                  button: true,
                  child: Material(
                      color: c.surface,
                      shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
                      child: InkWell(
                          borderRadius: rayon,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranExamen(a.id))),
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(spacing: 8, children: [
                                Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                                  Text(a.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                                  Text([isole(offres[a.offreId]?.titre ?? a.reference), isole(a.entreprise)].join(' · '), style: context.corps.copyWith(color: c.ink2)),
                                  Text([sens(a.reference), jour(a.recueLe)].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
                                  Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(a.verificationLue.$1, ton: a.verificationLue.$2), if (a.suiviLu.isNotEmpty) Etiquette(a.suiviLu, ton: a.suivi == 'retenue' ? Ton.ok : a.suivi == 'non_retenue' ? Ton.erreur : Ton.info)]),
                                ])),
                                const Chevron(),
                              ]))))),
            if (l.length > _montrees) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
          ];
        }));
  }
}
