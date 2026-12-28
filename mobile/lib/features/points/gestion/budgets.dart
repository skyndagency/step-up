import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../design/chargement.dart';
import '../../../design/composants.dart';
import '../../../design/fichier_serveur.dart' show Jauge;
import '../../../design/jetons.dart';
import '../../../design/theme.dart';
import '../ecran_points.dart' show ChiffrePoints;
import '../points.dart';
import 'formulaire.dart';
import 'gestion.dart';

const cheminBudgets = '${racineGestion}budgets/';

(String, Ton) _etat(Object? s) => switch (s) { 'A_CONFIRMER' => (tr('À valider par STEP-Up'), Ton.attente), 'OUVERT' => (tr('Ouvert'), Ton.ok), 'CLOS' => (tr('Clos'), Ton.info), _ => (tr('Brouillon'), Ton.info) };
String _total(Object? n) => n == null ? tr('Sans plafond') : '${nombre(n)}';
String _periode(Json b) {
  final d = lireDate(b['debut']), f = lireDate(b['fin']);
  return d == null && f == null ? tr('Sans période') : joint([if (d != null) tr('du {x}', {'x': jour(d)}), f == null ? tr('sans date de fin') : tr('au {x}', {'x': jour(f)})]);
}

String _proprietaire(Json b) => texte(b['universite']).isEmpty ? 'STEP-Up' : isole(texte(b['universite']));
List<Widget> _consommation(Json x, int alerte) => [
      if (x['pourcentage'] != null) Jauge(libelle: tr('{n} distribués', {'n': nombre(x['distribue'])}), valeur: '${nombre(x['pourcentage'])} %', part: nombre(x['pourcentage']) / 100, forte: false),
      if (x['pourcentage'] != null && nombre(x['pourcentage']) >= alerte) Alerte(tr('{n} % consommé', {'n': nombre(x['pourcentage'])}), ton: Ton.attente),
    ];

Widget _formulaireBudget(Agent g, List<Json> l, [Json? b]) => FormulaireGestion(
        titre: b != null ? tr('Modifier le budget') : g.stepup ? tr('Nouveau budget de points') : tr('Proposer un budget de points'),
        initial: b ?? const {'alerte_pct': 80},
        oui: b == null ? tr('Créer le brouillon') : tr('Enregistrer'),
        dit: b == null ? tr('Budget créé : vérifiez ses lignes et son barème, puis envoyez-le.') : tr('Modifications enregistrées.'),
        envoi: (api, c) => b == null ? api.post(cheminBudgets, c) : api.put('$cheminBudgets${b['id']}/', c),
        fait: b == null ? dansLaListe(cheminBudgets, l, titre: 'nom', lire: (d) => liste(objet(d)['budgets'])) : null,
        cases: [
          if (b == null) caseUniversite(vide: tr('Budget de STEP-Up (invitations et activités de STEP-Up)')),
          Case('nom', tr('Nom du budget'), max: 120),
          Case('debut', tr('Début'), sorte: Sorte.date, facultatif: true),
          Case('fin', tr('Fin'), sorte: Sorte.date, facultatif: true),
          Case('total_points', tr('Total de points'), sorte: Sorte.nombre, facultatif: true, aide: tr('Vide : sans plafond (à fixer plus tard).')),
          Case('source', tr('Source du financement'), facultatif: true, max: 160),
          Case('description', tr('Description'), facultatif: true, max: 1000),
          Case('alerte_pct', tr('Prévenir à (%)'), sorte: Sorte.nombre),
        ]);

/// Budgets de points : STEP-Up fixe le sien ; une université propose le sien ou reçoit un forfait.
class BudgetsGestion extends StatelessWidget {
  const BudgetsGestion({super.key});
  @override
  Widget build(BuildContext context) => PageGestion(
      titre: tr('Budgets et barème'),
      chemin: cheminBudgets,
      pied: (g, d) {
        final fixer = objet(d)['peut_fixer'] == true;
        return [if (fixer || g.gerer && g.universite.isNotEmpty) Bouton(fixer ? tr('Nouveau budget') : tr('Proposer un budget'), icone: 'plus', action: () => ouvrirPage(context, _formulaireBudget(g, liste(objet(d)['budgets']))))];
      },
      enfants: (g, d) {
        final l = liste(objet(d)['budgets']), attentes = liste(objet(d)['attentes']);
        return [
          corpsTexte(context, tr('Les points de chaque université viennent de son budget. S’il manque des points, ceux des étudiants attendent, puis arrivent tout seuls dès que le budget est approvisionné.')),
          if (attentes.isNotEmpty) Alerte('${tr('Points en attente de budget')} : ${attentes.map((a) => '${_proprietaire(a)} ${nombre(a['points'])}').join(' · ')}', ton: Ton.attente),
          if (l.isEmpty) EtatVide(icone: 'pulse', titre: tr('Aucun budget pour l’instant'), texte: tr('Sans budget, les points gagnés attendent.')),
          for (final b in l)
            Bloc(key: ValueKey('b${b['id']}'), enfants: [
              Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(_etat(b['statut']).$1, ton: _etat(b['statut']).$2)),
              TitrePartie(isole(texte(b['nom'])), petit: true),
              petitTexte(context, joint([_proprietaire(b), _periode(b), texte(b['source'])])),
              Recu([(tr('Total'), _total(b['total_points'])), (tr('Distribués'), '${nombre(b['distribue'])}'), (tr('Restants'), b['reste'] == null ? '—' : '${nombre(b['reste'])}'), (tr('Membres'), '${nombre(b['membres'])}')]),
              ..._consommation(b, nombre(b['alerte_pct'])),
              if (nombre(b['attente']) > 0) Alerte(tr('{n} action(s) en attente de budget', {'n': nombre(b['attente'])}), ton: Ton.attente),
              Bouton(tr('Ouvrir le détail'), petit: true, genre: Genre.secondaire, action: () => ouvrirPage(context, _Detail(nombre(b['id'])))),
            ]),
        ];
      });
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail(this.id);
  final int id;
  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  String _o = 'resume';
  String get _chemin => '$cheminBudgets${widget.id}/';

  Future<void> _action(String quoi, {String? titre, String? explication, String? oui, String motif = ''}) async {
    if (titre != null && !await confirmer(context, titre: titre, texte: explication ?? '', oui: oui ?? titre)) return;
    if (mounted) await agir(context, ref, (api) => api.post('$_chemin$quoi/', {'motif': motif}), resultat: (r) => texte(objet(r)['message']).isEmpty ? tr('C’est enregistré.') : tr(texte(objet(r)['message'])));
  }

  @override
  Widget build(BuildContext context) {
    final vu = objet(ref.watch(gestionProvider(_chemin)).value);
    String avec(String t, int n) => n == 0 ? t : '$t ($n)';
    final onglets = BandeOnglets(options: {'resume': tr('Résumé'), 'lignes': avec(tr('Lignes'), liste(vu['lignes']).length), 'bareme': avec(tr('Barème'), liste(vu['regles']).length), 'attente': avec(tr('En attente'), nombre(objet(vu['attente'])['n'])), 'journal': tr('Journal')}, valeur: _o, change: (v) => setState(() => _o = v));
    return PageGestion(
        key: ValueKey(_o),
        titre: tr('Budget de points'),
        onglets: onglets,
        chemin: _o == 'attente' || _o == 'journal' ? '$_chemin$_o/' : _chemin,
        pied: _o == 'lignes' || _o == 'bareme'
            ? (g, d) {
                final x = objet(d), lignes = liste(x['lignes']);
                return [
                  if (x['peut_modifier'] == true && _o == 'lignes') ...[
                    Bouton(tr('Nouvelle ligne'), icone: 'plus', action: () => ouvrirPage(context, _ligne(objet(x['budget'])))),
                    if (lignes.where((l) => l['plafond'] != null).length >= 2) Bouton(tr('Déplacer des points'), genre: Genre.secondaire, action: () => ouvrirPage(context, _deplacer(lignes))),
                  ],
                  if (x['peut_modifier'] == true && _o == 'bareme' && lignes.isNotEmpty) Bouton(tr('Nouvelle règle'), icone: 'plus', action: () => ouvrirPage(context, _FormulaireRegle(_chemin, lignes))),
                ];
              }
            : null,
        enfants: (g, d) => switch (_o) { 'attente' => _attente(context, liste(d)), 'journal' => _journal(context, liste(d)), 'lignes' => _lignes(context, objet(d)), 'bareme' => _bareme(context, objet(d)), _ => _resume(context, g, objet(d)) });
  }

  List<Widget> _resume(BuildContext context, Agent g, Json x) {
    final b = objet(x['budget']), att = objet(x['attente']), paye = objet(b['paye']), nom = isole(texte(b['nom'])), demandeur = texte(b['demande_par_nom']);
    final recharge = liste(x['recharges']).where((r) => r['statut'] == 'EN_ATTENTE').firstOrNull, propose = b['statut'] == 'A_CONFIRMER';
    return [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(_etat(b['statut']).$1, ton: _etat(b['statut']).$2)),
      TitreEcran(nom, texte: joint([_proprietaire(b), _periode(b), texte(b['source']), texte(b['description'])])),
      if (propose) Alerte(tr('Proposé par {x} : le super administrateur de STEP-Up doit le valider.', {'x': demandeur.isEmpty ? tr('la coordination') : isole(demandeur)}), ton: Ton.attente),
      if (recharge != null) Alerte(tr('Demande de {n} points en cours : réponse de STEP-Up attendue (rubrique Conseil).', {'n': nombre(recharge['points'])}), ton: Ton.attente),
      Bloc(enfants: [
        Wrap(spacing: 24, runSpacing: 12, children: [ChiffrePoints(_total(b['total_points']), tr('Total')), ChiffrePoints('${nombre(b['distribue'])}', tr('Distribués')), ChiffrePoints(b['reste'] == null ? '—' : '${nombre(b['reste'])}', tr('Restants')), ChiffrePoints('${nombre(att['p'])}', tr('En attente'))]),
        ..._consommation(b, nombre(b['alerte_pct'])),
      ]),
      Recu([
        (tr('Répartis en lignes'), '${nombre(b['reparti'])}'),
        (tr('Membres récompensés'), '${nombre(b['membres'])}'),
        (tr('Payé lors des échanges'), '${francs(paye['montant'])} (${pts(nombre(paye['points']))})'),
      ]),
      if (x['a_envoyer'] == true)
        Bouton(g.budgets ? tr('Ouvrir le budget') : tr('Envoyer à STEP-Up'), icone: 'send', action: () => g.budgets
            ? _action('envoyer', titre: tr('Ouvrir « {x} » ?', {'x': nom}), explication: tr('Ses points sont disponibles aussitôt.'), oui: tr('Ouvrir le budget'))
            : _action('envoyer', titre: tr('Envoyer « {x} » à STEP-Up ?', {'x': nom}), explication: tr('Le super administrateur le validera.'), oui: tr('Envoyer'))),
      if (x['peut_valider'] == true) Bouton(tr('Valider le budget'), icone: 'check', action: () => _action('valider', titre: tr('Valider « {x} » ?', {'x': nom}), explication: '${tr('Total')} : ${_total(b['total_points'])}', oui: tr('Valider le budget'))),
      if (propose && g.gerer)
        g.budgets
            ? Bouton(tr('À revoir'), genre: Genre.secondaire, action: () async {
                final m = await demanderRemarque(context, titre: tr('Que faut-il revoir ?'), texte: tr('La coordination recevra votre remarque.'), oui: tr('Renvoyer'), libelle: tr('Votre remarque'));
                if (m != null && mounted) await _action('refuser', motif: m);
              })
            : Bouton(tr('Reprendre'), genre: Genre.secondaire, action: () => _action('refuser', titre: tr('Reprendre ce budget pour le modifier ?'), oui: tr('Reprendre'))),
      if (b['statut'] == 'OUVERT' && b['total_points'] != null && g.gerer && (g.budgets || b['peut_demander'] == true && recharge == null))
        Bouton(g.budgets ? tr('Ajouter des points') : tr('Demander des points'), icone: 'plus', action: () => ouvrirPage(
            context,
            FormulaireGestion(titre: g.budgets ? tr('Ajouter des points') : tr('Demander des points à STEP-Up'), initial: const {}, oui: g.budgets ? tr('Ajouter') : tr('Envoyer la demande'), dit: tr('C’est enregistré.'), envoi: (api, c) => api.post('${_chemin}recharges/', c), fait: (api, c) async => nombre(objet(objet(await api.get(_chemin))['budget'])['total_points']) > nombre(b['total_points']) || liste(objet(await api.get(_chemin))['recharges']).any((r) => r['statut'] == 'EN_ATTENTE'), cases: [
              Case('points', tr('Nombre de points'), sorte: Sorte.nombre),
              Case('motif', tr('Raison'), facultatif: true, max: 300),
            ]))),
      if (x['peut_modifier'] == true) Bouton(tr('Modifier le budget'), genre: Genre.secondaire, icone: 'pen', action: () => ouvrirPage(context, _formulaireBudget(g, const [], b))),
      if (g.budgets && b['statut'] == 'OUVERT') Bouton(tr('Clore le budget'), genre: Genre.discret, action: () => _action('clore', titre: tr('Clore « {x} » ?', {'x': nom}), explication: tr('Ses règles s’arrêtent. Les étudiants gardent leurs points.'), oui: tr('Clore le budget'))),
    ];
  }

  Widget _ligne(Json b, [Json? l]) => FormulaireGestion(
          titre: l == null ? tr('Nouvelle ligne du budget') : tr('Modifier la ligne'),
          initial: l ?? const {},
          oui: tr('Enregistrer'),
          dit: tr('Ligne enregistrée.'),
          envoi: (api, c) => l == null ? api.post('${_chemin}lignes/', c) : api.put('${cheminBudgets}lignes/${l['id']}/', c),
          cases: [
            Case('nom', tr('Service'), max: 120, indice: tr('Ex. Vie associative')),
            Case('plafond', tr('Plafond (points)'), sorte: Sorte.nombre, facultatif: true, aide: b['total_points'] == null ? tr('Vide : sans plafond propre.') : tr('{n} points disponibles. Vide : sans plafond propre.', {'n': nombre(b['total_points']) - nombre(b['reparti']) + nombre(l?['plafond'])})),
            if (l != null) Case.note(tr('Déjà {n} points distribués sur cette ligne.', {'n': nombre(l['distribue'])})),
          ]);

  Widget _deplacer(List<Json> lignes) {
    final choix = {for (final l in lignes) if (l['plafond'] != null) '${l['id']}': '${isole(texte(l['nom']))} (${tr('{n} restants', {'n': nombre(l['reste'])})})'};
    return FormulaireGestion(
        titre: tr('Déplacer des points'),
        initial: {'de': choix.keys.first, 'vers': choix.keys.elementAt(1)},
        oui: tr('Déplacer'),
        dit: tr('Points déplacés.'),
        envoi: (api, c) => api.post('${_chemin}deplacer/', {'de': int.parse('${c['de']}'), 'vers': int.parse('${c['vers']}'), 'points': c['points']}),
        cases: [
          Case('de', tr('De la ligne'), sorte: Sorte.liste, choix: choix),
          Case('vers', tr('Vers la ligne'), sorte: Sorte.liste, choix: choix),
          Case('points', tr('Points à déplacer'), sorte: Sorte.nombre),
          Case.note(tr('Le total du budget ne change pas. Le déplacement est inscrit au journal.')),
        ]);
  }

  List<Widget> _lignes(BuildContext context, Json x) {
    final b = objet(x['budget']), l = liste(x['lignes']), m = x['peut_modifier'] == true;
    return [
      corpsTexte(context, tr('Répartition par service. Une ligne épuisée s’arrête seule, sans toucher les autres : les actions suivantes sont mises en attente.')),
      if (b['total_points'] != null) petitTexte(context, tr('{n} points répartis sur {t}.', {'n': nombre(b['reparti']), 't': nombre(b['total_points'])})),
      if (l.isEmpty) EtatVide(icone: 'pulse', titre: tr('Aucune ligne'), texte: tr('Ajoutez les services de ce budget : recommandations, missions, événements…')),
      for (final y in l)
        Bloc(key: ValueKey('l${y['id']}'), enfants: [
          TitrePartie(isole(texte(y['nom'])), petit: true),
          Recu([(tr('Plafond'), _total(y['plafond'])), (tr('Distribués'), '${nombre(y['distribue'])}'), (tr('Restants'), y['reste'] == null ? '—' : '${nombre(y['reste'])}'), (tr('Règles actives'), '${nombre(y['nb_regles'])}')]),
          ..._consommation(y, nombre(b['alerte_pct'])),
          if (m) Bouton(tr('Modifier'), petit: true, genre: Genre.secondaire, action: () => ouvrirPage(context, _ligne(b, y))),
        ]),
    ];
  }

  List<Widget> _bareme(BuildContext context, Json x) {
    final l = liste(x['regles']), m = x['peut_modifier'] == true;
    return [
      corpsTexte(context, tr('Qui gagne combien, pour quoi, sur quelle ligne. Si deux budgets ouverts récompensent la même action, celle du budget qui finit le plus tôt s’applique.')),
      if (l.isEmpty) EtatVide(icone: 'star', titre: tr('Aucune règle'), texte: tr('Sans règle active, ce budget ne verse aucun point.')),
      for (final r in l)
        Bloc(key: ValueKey('r${r['id']}'), enfants: [
          Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(r['statut'] == 'ACTIVE' ? tr('Active') : tr('Arrêtée'), ton: r['statut'] == 'ACTIVE' ? Ton.ok : Ton.info)),
          TitrePartie(tr(texte(r['libelle'])), petit: true),
          petitTexte(context, joint([r['mode'] == 'AUTO' ? tr('Automatique') : tr('Manuel'), tr(texte(r['moment'])), if (r['debut'] != null || r['fin'] != null) _periode(r)])),
          Recu([
            (tr('Points'), r['fixe'] == true ? '${nombre(r['points'])}' : tr(texte(r['formule']))),
            (tr('Ligne'), isole(texte(r['ligne_nom']))),
            for (final (cle, nom) in [('plafond_jour', tr('Plafond par jour')), ('plafond_mois', tr('Plafond par mois')), ('plafond_total', tr('Plafond total'))]) if (r[cle] != null) (nom, '${nombre(r[cle])}'),
            (tr('Versés'), nombre(r['membres']) > 0 ? '${nombre(r['verses'])} (${tr('{n} membre(s)', {'n': nombre(r['membres'])})})' : '${nombre(r['verses'])}'),
          ]),
          if (m) ...[
            Bouton(tr('Modifier'), petit: true, genre: Genre.secondaire, action: () => ouvrirPage(context, _FormulaireRegle(_chemin, liste(x['lignes']), r))),
            Bouton(r['statut'] == 'ACTIVE' ? tr('Arrêter la règle') : tr('Activer la règle'), petit: true, genre: Genre.discret, action: () => agir(context, ref, (api) => api.put('${cheminBudgets}regles/${r['id']}/', {'statut': r['statut'] == 'ACTIVE' ? 'ARRETEE' : 'ACTIVE'}))),
          ],
        ]),
    ];
  }

  List<Widget> _attente(BuildContext context, List<Json> l) => [
        corpsTexte(context, tr('Points déjà gagnés que le budget ne couvre pas encore. Ils sont versés tout seuls dès que le budget est approvisionné.')),
        if (l.isEmpty) EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Rien en attente'), texte: tr('Tous les points gagnés sont versés.')) else Recu([(tr('Actions'), '${l.length}'), (tr('Points'), '${l.fold<int>(0, (s, a) => s + nombre(a['points']))}')]),
        for (final a in l.take(200)) LignePoints(nombre(a['points']), isole(texte(a['nom'])), joint([sens(texte(a['matricule'])), texte(a['motif']), jour(lireDate(a['cree_le']))])),
      ];

  List<Widget> _journal(BuildContext context, List<Json> l) => [
        if (l.isEmpty) EtatVide(icone: 'clock', titre: tr('Aucune opération enregistrée'), texte: tr('Chaque changement du budget s’inscrit ici.')),
        for (final j in l)
          Bloc(key: ValueKey('j${j['id']}'), ecart: 4, enfants: [
            Text(_operation(texte(j['action'])), style: Textes.bodyStrong.copyWith(color: context.c.ink)),
            if (texte(j['detail']).isNotEmpty) corpsTexte(context, texte(j['detail'])),
            petitTexte(context, joint([moment(j['le']), isole(texte(j['par_nom']))])),
          ]),
      ];
}

String _operation(String a) => switch (a) {
      'BUDGET_CREE' => tr('Budget créé'),
      'BUDGET_TOTAL' => tr('Total modifié'),
      'BUDGET_MODIFIE' => tr('Budget modifié'),
      'BUDGET_PROPOSE' => tr('Budget proposé'),
      'BUDGET_A_REVOIR' => tr('À revoir'),
      'BUDGET_OUVERT' => tr('Budget ouvert'),
      'BUDGET_APPROVISIONNE' => tr('Points ajoutés'),
      'POINTS_DEMANDES' => tr('Points demandés'),
      'POINTS_REFUSES' => tr('Demande refusée'),
      'BUDGET_CLOS' => tr('Budget clos'),
      'LIGNE_CREEE' => tr('Ligne créée'),
      'LIGNE_PLAFOND' => tr('Plafond modifié'),
      'LIGNE_SUPPRIMEE' => tr('Ligne supprimée'),
      'LIGNE_DEPLACEMENT' => tr('Points déplacés'),
      'REGLE_CREEE' => tr('Règle créée'),
      'REGLE_MODIFIEE' => tr('Règle modifiée'),
      _ => a,
    };

/// Une règle du barème : quelle action rapporte combien, sur quelle ligne, avec quels plafonds.
class _FormulaireRegle extends ConsumerWidget {
  const _FormulaireRegle(this.chemin, this.lignes, [this.r]);
  final String chemin;
  final List<Json> lignes;
  final Json? r;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = this.r, lu = ref.watch(gestionProvider('${cheminBudgets}actions/')), actions = liste(objet(lu.value)['actions']);
    // Le formulaire garde ses cases : il s'ouvre quand la liste des actions est connue.
    if (r == null && actions.isEmpty) return Scaffold(appBar: Barre(tr('Nouvelle règle'), retour: () => fermer(context)), body: ListView(padding: const EdgeInsets.all(16), children: partie(lu, (_) => const [], recharger: () => ref.refresh(gestionProvider('${cheminBudgets}actions/').future))));
    Json action(Json v) => r ?? actions.where((a) => a['code'] == v['action']).firstOrNull ?? const {};
    return FormulaireGestion(
        titre: r == null ? tr('Nouvelle règle') : tr('Modifier la règle'),
        initial: {...?r, 'action': r?['action'] ?? 'PRESENCE', 'ligne_id': '${r?['ligne_id'] ?? lignes.first['id']}', 'points': r?['points'] ?? 1},
        oui: tr('Enregistrer la règle'),
        dit: tr('Règle enregistrée.'),
        envoi: (api, c) {
          final corps = {...c, 'action': r?['action'] ?? c['action'], 'ligne_id': int.parse('${c['ligne_id']}'), 'statut': r?['statut'] ?? 'ACTIVE'};
          return r == null ? api.post('${chemin}regles/', corps) : api.put('${cheminBudgets}regles/${r['id']}/', corps);
        },
        resume: (v) {
          final a = action(v);
          return a.isEmpty ? null : joint([a['mode'] == 'AUTO' ? tr('Automatique') : tr('Manuel'), '${tr('versé')} ${tr(texte(a['moment']))}', if (texte(a['formule']).isNotEmpty) tr(texte(a['formule']))]);
        },
        cases: [
          if (r == null) Case('action', tr('Action'), sorte: Sorte.liste, choix: {for (final a in actions) texte(a['code']): tr(texte(a['libelle']))}) else Case.note(tr(texte(r['libelle']))),
          Case('points', tr('Points'), sorte: Sorte.nombre, si: (v) => action(v)['fixe'] == true),
          Case('ligne_id', tr('Ligne du budget'), sorte: Sorte.liste, choix: {for (final l in lignes) '${l['id']}': isole(texte(l['nom']))}),
          Case.note(tr('Plafonds par membre, en points. Vide : sans limite.')),
          Case('plafond_jour', tr('Plafond par jour'), sorte: Sorte.nombre, facultatif: true),
          Case('plafond_mois', tr('Plafond par mois'), sorte: Sorte.nombre, facultatif: true),
          Case('plafond_total', tr('Plafond total'), sorte: Sorte.nombre, facultatif: true),
          Case('debut', tr('Active du'), sorte: Sorte.date, facultatif: true),
          Case('fin', tr('Active jusqu’au'), sorte: Sorte.date, facultatif: true),
        ]);
  }
}

/// Une ligne de points : quantité, titre, explication.
class LignePoints extends StatelessWidget {
  const LignePoints(this.n, this.titre, this.detail, {super.key});
  final int n;
  final String titre, detail;
  @override
  Widget build(BuildContext context) => MergeSemantics(
      child: Bloc(marge: const EdgeInsets.all(12), enfants: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(titre, style: Textes.bodyStrong.copyWith(color: context.c.ink)), petitTexte(context, detail)])),
          Text(signe(n), style: Textes.bodyStrong.copyWith(color: n < 0 ? context.c.err : context.c.ok)),
        ]),
      ]));
}
