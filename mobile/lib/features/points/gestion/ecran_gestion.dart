import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/session.dart';
import '../../../design/composants.dart';
import '../../../design/jetons.dart';
import '../../../design/theme.dart';
import 'budgets.dart';
import 'controle.dart';
import 'divers.dart';
import 'echanges.dart';
import 'elements.dart';
import 'formulaire.dart';
import 'gestion.dart';

const cheminConseil = '${racineGestion}conseil/', cheminFocaux = '${racineGestion}focaux/';

/// Gestion des points : une rubrique par rangée, comme les onglets du site. [onglet] : rubrique demandée par une notification.
class EcranGestionPoints extends ConsumerWidget {
  const EcranGestionPoints({super.key, this.onglet = ''});
  final String onglet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    return switch (onglet) {
      'conseil' => const _Conseil(),
      'controle' => const ControleGestion(),
      'missions' => const MissionsGestion(),
      'presences' || 'evenements' => const EvenementsGestion(payants: false),
      'payants' => const EvenementsGestion(payants: true),
      'opportunites' => const OpportunitesGestion(),
      'paiements' => const EchangesGestion(),
      'budgets' => const BudgetsGestion(),
      'regles' || 'recompenses' => const RecompensesGestion(),
      'informations' => const InformationsGestion(),
      'ajustements' => const AjustementsGestion(),
      'membre' => const MembreGestion(),
      'bareme' => const ReglagesGestion(),
      _ => const _Accueil(),
    };
  }
}

class _Accueil extends ConsumerWidget {
  const _Accueil();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(agentProvider).value;
    // Un contrôleur n'a que l'entrée des événements.
    if (g != null && !g.admin && g.controle) return const ControleGestion();
    return PageGestion(
        titre: tr('Points des étudiants'),
        chemin: cheminConseil,
        enfants: (g, d) {
          final n = liste(d).where((x) => x['a_signer'] == true).length;
          Widget r(String tab, String icone, String titre, String detail) => Rangee(icone: icone, titre: titre, detail: detail, action: () => context.push(R.pointsGestionOu(tab)));
          return [
            if (!g.gerer) Alerte(tr('Consultation seule : vos tâches ne permettent pas de modifier les points.')),
            if (!g.stepup && g.universite.isEmpty) Alerte(tr('Votre compte n’est pas encore rattaché à une université. Demandez au super administrateur de vous désigner comme coordination.'), ton: Ton.attente),
            r('conseil', 'shield', tr('Conseil'), n > 0 ? tr('Votre accord est attendu ({n})', {'n': n}) : tr('Rien à valider')),
            if (g.controle) r('controle', 'scan', tr('Contrôle d’entrée'), tr('Scanner la carte, enregistrer la présence')),
            const SizedBox(height: 4),
            TitrePartie(tr('Gagner des points')),
            r('missions', 'check', tr('Missions'), tr('Créer, choisir les participants, noter')),
            r('presences', 'users', tr('Événements'), tr('Points donnés aux présents')),
            r('informations', 'news', tr('Informations'), tr('Noter ce que les membres rapportent')),
            r('regles', 'star', tr('Récompenses'), tr('Versées seules quand la condition est remplie')),
            const SizedBox(height: 4),
            TitrePartie(tr('Utiliser des points')),
            r('payants', 'ticket', tr('Événements payants'), tr('Entrée moins chère avec des points')),
            r('opportunites', 'bag', tr('Opportunités'), tr('Emplois, recrutements, stages')),
            r('paiements', 'share', tr('Échanges en argent'), tr('Campagnes, demandes à payer, guichet')),
            const SizedBox(height: 4),
            TitrePartie(tr('Suivi')),
            r('budgets', 'pulse', tr('Budgets et barème'), tr('Points disponibles, lignes, règles')),
            r('membre', 'search', tr('Compte d’un membre'), tr('Solde et historique par matricule')),
            r('ajustements', 'sliders', tr('Ajustements'), tr('Bonus ou sanction, avec un motif')),
            r('bareme', 'pen', tr('Réglages'), tr('Pénalités et double validation')),
          ];
        });
  }
}

/// Tout ce qui touche aux points est validé par STEP-Up et par la coordination de l'université avant d'être en ligne.
class _Conseil extends ConsumerWidget {
  const _Conseil();

  Future<void> _decider(BuildContext context, WidgetRef ref, Json x, bool oui) async {
    final budget = x['type'] == 'budget';
    var motif = '';
    if (oui) {
      if (!await confirmer(context, titre: tr('Donner votre accord ?'), texte: '${isole(texte(x['titre']))}\n${texte(x['detail'])}', oui: tr('Donner mon accord'))) return;
    } else if (budget) {
      final m = await demanderRemarque(context, titre: tr('Que faut-il revoir ?'), texte: tr('La coordination recevra votre remarque.'), oui: tr('Renvoyer'), libelle: tr('Votre remarque'));
      if (m == null) return;
      motif = m;
    }
    if (!context.mounted) return;
    await agir(context, ref, (api) => budget ? api.post('$cheminBudgets${x['id']}/${oui ? 'valider' : 'refuser'}/', {'motif': motif}) : api.post('${cheminBudgets}recharges/${x['id']}/decision/', {'accorder': oui}), dit: oui ? tr('Accord donné.') : tr('Réponse envoyée.'));
  }

  Widget _carte(BuildContext context, WidgetRef ref, Agent g, Json x) => Bloc(key: ValueKey('${x['type']}${x['id']}'), enfants: [
        Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(tr(texte(x['libelle'])))),
        TitrePartie(isole(texte(x['titre'])), petit: true),
        petitTexte(context, joint([pourQui(x), jour(lireDate(x['le'])), isole(texte(x['par']))])),
        corpsTexte(context, texte(x['detail'])),
        if (x['type'] == 'sondage' && (ref.watch(moiProvider)?.peut('coord.sond.view') ?? false)) Bouton(tr('Lire les questions'), petit: true, icone: 'eye', genre: Genre.secondaire, action: () => context.push<void>(R.sondageGere('${x['id']}'))),
        if (x['accords'] != null)
          EtatConseil(texte(x['type']), x)
        else if (x['a_signer'] == true && g.gerer)
          if (x['type'] == 'ajustement')
            ...decisionAjustement(context, ref, x['id'])
          else ...[
            Bouton(tr('Donner mon accord'), petit: true, icone: 'check', action: () => _decider(context, ref, x, true)),
            Bouton(x['type'] == 'budget' ? tr('À revoir') : tr('Refuser'), petit: true, genre: Genre.secondaire, action: () => _decider(context, ref, x, false)),
          ],
      ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageGestion(
      titre: tr('Conseil'),
      chemin: cheminConseil,
      enfants: (g, d) {
        final a = [for (final x in liste(d)) if (x['a_signer'] == true) x], b = [for (final x in liste(d)) if (x['a_signer'] != true) x];
        return [
          corpsTexte(context, tr('Missions, événements, récompenses, échanges et budgets : rien n’est ouvert aux étudiants sans l’accord de STEP-Up et de la coordination de l’université.')),
          TitrePartie(tr('Votre accord est attendu ({n})', {'n': a.length})),
          if (a.isEmpty) corpsTexte(context, tr('Rien à valider.')),
          for (final x in a) _carte(context, ref, g, x),
          if (b.isNotEmpty) ...[
            TitrePartie(g.stepup ? tr('En attente de la coordination ({n})', {'n': b.length}) : tr('En attente de STEP-Up ({n})', {'n': b.length})),
            for (final x in b) _carte(context, ref, g, x),
          ],
          const _Focaux(),
        ];
      });
}

/// Coordination de chaque université pour les points : désignée par STEP-Up.
class _Focaux extends ConsumerWidget {
  const _Focaux();
  static const _autre = '\u0000autre';
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(agentProvider).value, x = objet(ref.watch(gestionProvider(cheminFocaux)).value), l = liste(x['focaux']), droit = g != null && g.stepup && g.gerer;
    if (x.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      const SizedBox(height: 4),
      TitrePartie(tr('Coordinations des universités')),
      corpsTexte(context, tr('La coordination propose, cosigne et suit les points de son université avec STEP-Up.')),
      if (l.isEmpty) corpsTexte(context, tr('Aucune coordination désignée.')),
      for (final f in l)
        Bloc(key: ValueKey('f${f['id']}'), marge: const EdgeInsetsDirectional.fromSTEB(12, 8, 0, 8), enfants: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(isole(texte(f['universite'])), style: Textes.bodyStrong.copyWith(color: context.c.ink)), petitTexte(context, joint([isole(texte(f['nom'])), if (lireDate(f['le']) case final d?) tr('depuis le {d}', {'d': jour(d)})]))])),
            if (droit)
              BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': texte(f['nom'])}), couleur: context.c.ink3, action: () async {
                if (await confirmer(context, titre: tr('Retirer {x} ?', {'x': isole(texte(f['nom']))}), texte: tr('Cette université n’aura plus de coordination pour les points.'), oui: tr('Retirer'), danger: true) && context.mounted) await agir(context, ref, (api) => api.supprimer('$cheminFocaux?id=${f['id']}'));
              }),
          ]),
        ]),
      if (droit)
        Bouton(tr('Désigner une coordination'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => ouvrirPage(
            context,
            FormulaireGestion(titre: tr('Désigner une coordination'), initial: const {}, oui: tr('Désigner'), dit: tr('Coordination désignée : elle est prévenue.'), envoi: (api, c) => api.post(cheminFocaux, {'compte': int.parse('${c['compte']}'), 'universite': c['universite'] == _autre ? c['autre'] : c['universite']}), cases: [
              Case('compte', tr('Compte de la coordination'), sorte: Sorte.liste, choix: {for (final c in liste(x['comptes'])) '${c['id']}': '${isole(texte(c['nom']))} · ${texte(c['email'])}'}),
              Case('universite', tr('Université'), sorte: Sorte.liste, choix: {for (final u in x['universites'] as List? ?? const []) '$u': '$u', _autre: tr('Autre université')}),
              Case('autre', tr('Nom de l’université'), max: 160, si: (v) => v['universite'] == _autre),
            ]))),
    ]);
  }
}
