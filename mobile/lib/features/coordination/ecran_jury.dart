import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/site.dart';
import '../../design/theme.dart';
import 'ecran_dossier.dart';
import 'jury.dart';

/// Dossiers de la Cohorte, rangés par étape. [onglet] : affiché dans la navigation du bas.
class EcranJury extends ConsumerStatefulWidget {
  const EcranJury({super.key, this.onglet = false});
  final bool onglet;
  @override
  ConsumerState<EcranJury> createState() => _EcranJuryState();
}

class _EcranJuryState extends ConsumerState<EcranJury> {
  static const _pas = 25;
  final _q = TextEditingController();
  int? _numero;
  Vue _vue = Vue.traiter;
  int _montres = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final c = context.c, etat = ref.watch(juryProvider(_numero));
    Future<void> recharger() => ref.refresh(juryProvider(_numero).future);
    String nom(Json x) => '${nomDe(x)} · ${sens(texte(x['year']))}';
    return Ecran(
        barre: Barre(tr('Cohortes'), retour: widget.onglet ? null : () => context.canPop() ? context.pop() : context.go(R.coord)),
        ecart: 12,
        rafraichir: () async {
          try {
            await recharger();
          } catch (e) {
            if (context.mounted) dire(context, messageErreur(e));
          }
        },
        enfants: partie(etat, recharger: recharger, (jury) {
          final co = jury.cohorte;
          if (co == null) return [EtatVide(icone: 'id', titre: tr('Aucune cohorte'), texte: tr('La première cohorte se crée sur le site, dans « Gérer les cohortes ».'))];
          final places = entier(co['places']), admis = jury.dossiers.where((d) => d.dans(Vue.admis)).length;
          final trouves = [for (final d in jury.dossiers) if (d.dans(_vue) && d.correspond(_q.text)) d];
          // À traiter : le plus ancien d'abord. En délibération : le meilleur score d'abord.
          if (_vue == Vue.traiter) trouves.sort((a, b) => (a.deposeLe ?? DateTime(9999)).compareTo(b.deposeLe ?? DateTime(9999)));
          if (_vue == Vue.deliberation || _vue == Vue.attente) trouves.sort((a, b) => b.score.compareTo(a.score));
          return [
            TitreEcran(tr('Sélection {x}', {'x': nomDe(co)}),
                texte: [
                  etatCohorte(co),
                  if (periodeDepots(co).isNotEmpty) periodeDepots(co),
                  tr('Seuil {a}/100 · stage à l’étranger {b}/100', {'a': nombre(co['seuil']), 'b': nombre(co['seuil_etranger'])}),
                  places == null ? tr('Admis : {n}', {'n': admis}) : tr('Admis : {n} sur {p} places', {'n': admis, 'p': places}),
                ].join('\n')),
            if (jury.cohortes.length > 1)
              ChampListe(tr('Cohorte'), valeur: nom(co), choix: [for (final x in jury.cohortes.reversed) Choix('${nombre(x['number'])}', nom(x), detail: '${etatCohorte(x)} · ${tr('Dossiers : {n}', {'n': nombre(x['dossiers'])})}')], change: (x) => setState(() {
                    _numero = int.parse(x.valeur);
                    _montres = _pas;
                  })),
            Filtres(options: {for (final v in Vue.values) v.name: '${nomVue(v)} (${jury.dossiers.where((d) => d.dans(v)).length})'}, valeur: _vue.name, change: (v) => setState(() {
                  _vue = Vue.values.byName(v);
                  _montres = _pas;
                })),
            Champ(tr('Rechercher un dossier'), controle: _q, indice: tr('Nom, matricule, référence, université'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            if (trouves.isEmpty)
              EtatVide(
                  icone: _q.text.trim().isEmpty && _vue == Vue.traiter ? 'check' : 'inbox',
                  ton: _q.text.trim().isEmpty && _vue == Vue.traiter ? Ton.ok : Ton.info,
                  titre: _q.text.trim().isNotEmpty ? tr('Aucun résultat') : _vue == Vue.traiter ? tr('Tout est traité') : tr('Aucun dossier ici'),
                  texte: _q.text.trim().isNotEmpty ? tr('Aucun dossier ne correspond dans cette liste. Essayez un autre onglet.') : tr('Les dossiers apparaissent ici selon leur étape.')),
            for (final d in trouves.take(_montres)) _Carte(d, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranDossier(_numero, d.id))), key: ValueKey(d.id)),
            if (trouves.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
            if (u.peut('coord.coh.decide')) ...[
              Bouton(tr('Gérer les cohortes'), genre: Genre.discret, icone: 'ext', action: () => ouvrirSurSite(context, '#/coord/cohorte')),
              Text(tr('Le calendrier, les seuils et l’ouverture des candidatures se règlent sur le site.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
            ],
          ];
        }));
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.d, this.ouvrir, {super.key});
  final DossierJury d;
  final VoidCallback ouvrir;
  @override
  Widget build(BuildContext context) {
    final (etape, ton) = etapeJury(d.statut);
    final c = context.c, note = d.grillesCompletes > 0 || d.score > 0;
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: ouvrir,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                        Text(d.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                        if (d.universite.isNotEmpty) Text(d.universite, style: context.corps.copyWith(color: c.ink2)),
                        Text([sens(d.reference), tr('Volets : {x}', {'x': sens(d.voletsVises.join(' + '))}), jour(d.deposeLe)].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
                        Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(etape, ton: ton), if (d.etranger) Etiquette(tr('Stage à l’étranger'))]),
                      ])),
                      if (note)
                        Semantics(
                            label: tr('Score moyen : {n} sur 100', {'n': points(d.score)}),
                            excludeSemantics: true,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(points(d.score), style: Textes.titleLg.copyWith(color: d.score >= d.seuil ? c.ok : c.ink)),
                              Text(d.grillesCompletes > 0 ? sens('/100') : tr('provisoire'), style: Textes.caption.copyWith(color: c.ink3)),
                            ])),
                    ])))));
  }
}
