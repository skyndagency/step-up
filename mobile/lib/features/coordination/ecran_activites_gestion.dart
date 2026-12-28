import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart';
import '../activites/carte_activite.dart';
import 'activites_gestion.dart';
import 'ecran_activite_form.dart';
import 'ecran_coordination.dart' show Chiffre;

/// Activités et formations : à venir, passées, annulées.
class EcranActivitesGestion extends ConsumerStatefulWidget {
  const EcranActivitesGestion({super.key});
  @override
  ConsumerState<EcranActivitesGestion> createState() => _EcranActivitesGestionState();
}

class _EcranActivitesGestionState extends ConsumerState<EcranActivitesGestion> {
  static const _pas = 25;
  final _q = TextEditingController();
  String _vue = 'a_venir';
  int _montrees = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _creer(GestionActivites g) async {
    final code = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => EcranActiviteForm(auditoires: g.auditoires, retablissables: g.retablissables)));
    if (code != null && mounted) context.push(R.activiteGeree(code));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final etat = ref.watch(gestionProvider), gere = ref.watch(moiProvider)?.peut('coord.pay.manage') ?? false;
    Future<void> recharger() => ref.refresh(gestionProvider.future);
    return Ecran(
        barre: Barre(tr('Activités et formations'), retour: () => context.canPop() ? context.pop() : context.go(R.coord)),
        ecart: 12,
        rafraichir: () async {
          try {
            await recharger();
          } catch (e) {
            if (context.mounted) dire(context, messageErreur(e));
          }
        },
        pied: [if (gere && etat.hasValue) Bouton(tr('Nouvelle activité'), icone: 'plus', action: () => _creer(etat.requireValue))],
        enfants: partie(etat, recharger: recharger, (g) {
          String vue(ActiviteGeree a) => a.annulee ? 'annulees' : a.passee ? 'passees' : 'a_venir';
          String compte(String nom, String v) => '$nom (${g.activites.where((a) => vue(a) == v).length})';
          final q = _q.text.trim(), loin = DateTime(9999);
          final l = [for (final a in g.activites) if (vue(a) == _vue && trouve(q, [a.titre, a.lieu, a.nature], [a.code])) a]
            ..sort((a, b) => _vue == 'a_venir' ? (a.debut ?? loin).compareTo(b.debut ?? loin) : (b.debut ?? loin).compareTo(a.debut ?? loin));
          return [
            if (g.test) Alerte(tr('Paiement en ligne en mode essai : aucun argent réel n’est débité.'), ton: Ton.attente),
            if (g.activites.isNotEmpty) ...[
              IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                Expanded(child: Chiffre('${g.ouvertes}', tr('Activités ouvertes'))),
                Expanded(child: Chiffre('${g.participations}', tr('Participations'))),
              ])),
              if (g.aEncaisse('CDF') || g.aEncaisse('USD')) Recu([for (final d in const ['CDF', 'USD']) if (g.aEncaisse(d)) (tr('Encaissé en {x}', {'x': d}), g.encaisse(d))]),
            ],
            Filtres(options: {'a_venir': compte(tr('À venir'), 'a_venir'), 'passees': compte(tr('Passées'), 'passees'), 'annulees': compte(tr('Annulées'), 'annulees')}, valeur: _vue, change: (v) => setState(() {
                  _vue = v;
                  _montrees = _pas;
                })),
            Champ(tr('Rechercher une activité'), controle: _q, indice: tr('Titre, lieu ou code'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montrees = _pas)),
            if (l.isEmpty)
              EtatVide(
                  icone: 'ticket',
                  titre: q.isEmpty ? tr('Aucune activité ici') : tr('Aucun résultat'),
                  texte: q.isEmpty ? tr('Formations, ateliers et événements, payants ou gratuits. L’inscription donne un QR code, contrôlé à l’entrée.') : tr('Aucune activité ne correspond dans cette liste. Essayez un autre onglet.')),
            for (final a in l.take(_montrees)) _Fiche(a, key: ValueKey(a.id)),
            if (l.length > _montrees) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
          ];
        }));
  }
}

class _Fiche extends StatelessWidget {
  const _Fiche(this.a, {super.key});
  final ActiviteGeree a;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (etat, ton) = a.etatLu;
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: () => context.push(R.activiteGeree(a.code)),
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(spacing: 8, children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                        Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(etat, ton: ton), Etiquette(a.prix), if (a.enAttente > 0) Etiquette(tr('Paiements en attente : {n}', {'n': a.enAttente}), ton: Ton.attente)]),
                        Text(a.titre, style: Textes.bodyStrong.copyWith(color: c.ink)),
                        Text([a.nature, quand(a.debut), if (a.lieu.isNotEmpty) isole(a.lieu)].join(' · '), style: context.corps.copyWith(color: c.ink2)),
                        Text([placesDe(a), if (a.restantes != null) tr('{n} inscrit(s)', {'n': a.participants}), if (!a.gratuite) tr('{x} encaissés', {'x': sens(a.encaisse)}), if (a.entres > 0) tr('{n} entrée(s)', {'n': a.entres})].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
                      ])),
                      const Chevron(),
                    ])))));
  }
}
