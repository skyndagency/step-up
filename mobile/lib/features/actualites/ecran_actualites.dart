import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import 'actualites.dart';
import 'ecran_rediger.dart';

/// Actualités du programme, avec les activités annoncées.
class EcranActualites extends ConsumerStatefulWidget {
  const EcranActualites({super.key});
  @override
  ConsumerState<EcranActualites> createState() => _EcranActualitesState();
}

class _EcranActualitesState extends ConsumerState<EcranActualites> {
  final _q = TextEditingController();
  String _categorie = '';
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), ecrit = u != null && redige(u);
    return EcranCharge<List<Actualite>>(
        etat: ref.watch(actualitesProvider),
        titre: tr('Actualités'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(diffusionProvider(Lieu.actualites));
          return ref.refresh(actualitesProvider.future);
        },
        longue: true, enfants: (toutes) {
          final mots = normaliser(_q.text.trim());
          final vues = [for (final n in toutes) if ((_categorie.isEmpty || n.categorie == _categorie) && (mots.isEmpty || normaliser('${n.titre} ${n.resume} ${n.corps}').contains(mots))) n];
          final libre = _categorie.isEmpty && mots.isEmpty;
          // Les brouillons (Coordination), puis à la une, sinon l'ordre des dates.
          int rang(Actualite n) => n.brouillon ? 0 : n.une ? 1 : 2;
          if (libre) vues.sort((a, b) => rang(a) == rang(b) ? b.date.compareTo(a.date) : rang(a) - rang(b));
          return [
            if (ecrit) Bouton(tr('Écrire une actualité'), icone: 'pen', action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EcranRediger()))),
            if (toutes.isNotEmpty) ...[
              Champ(tr('Rechercher une actualité'), controle: _q, indice: tr('Un mot du titre ou du texte'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
              Filtres(options: {'': tr('Toutes'), for (final x in categoriesActualite().entries) if (x.key == _categorie || toutes.any((n) => n.categorie == x.key)) x.key: x.value}, valeur: _categorie, change: (v) => setState(() => _categorie = v)),
            ],
            if (libre) const BandeActivites(Lieu.actualites),
            if (toutes.isEmpty)
              EtatVide(icone: 'news', titre: tr('Aucune actualité pour le moment'), texte: tr('Les annonces et opportunités du programme s’affichent ici.'))
            else if (vues.isEmpty)
              EtatVide(icone: 'search', titre: tr('Aucune actualité trouvée'), texte: tr('Essayez un autre mot ou un autre thème.'))
            else ...[if (libre && (ref.watch(diffusionProvider(Lieu.actualites)).value ?? const []).isNotEmpty) TitrePartie(tr('Actualités')), for (final n in vues) _Carte(n, key: ValueKey(n.id))],
          ];
        });
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.n, {super.key});
  final Actualite n;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                onTap: () => context.push(R.actualite('${n.id}')),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (n.couverture) ImageListe('/news/${n.id}/cover/'),
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 8, runSpacing: 4, children: [if (n.brouillon) Etiquette(tr('Brouillon'), ton: Ton.erreur), Etiquette(n.nomCategorie), if (n.une) Etiquette(tr('À la une'), ton: Ton.attente), if (!n.vue && !n.brouillon) Etiquette(tr('Nouveau'), ton: Ton.ok)]),
                        const SizedBox(height: 8),
                        Text(n.titre, style: Textes.subtitle.copyWith(color: c.ink)),
                        if (n.resume.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(n.resume, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.corps.copyWith(color: c.ink2))),
                        const SizedBox(height: 8),
                        Text([
                          if (n.date.isNotEmpty) jour(lireDate(n.date)),
                          if (n.sondage == null) tr('{n} min de lecture', {'n': n.minutes}),
                          if (n.sondage != null) tr('{n} participant(s)', {'n': n.sondage!.votants}),
                          if (n.aimes > 0) tr('{n} j’aime', {'n': n.aimes}),
                          if (n.commentaires > 0) tr('{n} commentaire(s)', {'n': n.commentaires}),
                        ].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
                      ])),
                ]))));
  }
}
