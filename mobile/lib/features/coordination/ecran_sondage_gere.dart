import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart' show Jauge;
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../points/gestion/gestion.dart' show EtatConseil;
import '../sondages/ecran_sondage.dart' show EnteteSondage;
import '../sondages/resultats.dart';
import '../sondages/sondages.dart';
import 'ecran_coordination.dart' show Chiffre;
import 'ecran_sondage_form.dart';
import 'sondages_gestion.dart';

/// Un sondage côté Coordination : relire le brouillon, le publier ou le proposer au conseil, suivre, clore, lire les résultats.
class EcranSondageGere extends ConsumerStatefulWidget {
  const EcranSondageGere(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranSondageGere> createState() => _EcranSondageGereState();
}

class _EcranSondageGereState extends ConsumerState<EcranSondageGere> {
  bool _envoi = false;
  String get _url => '$cheminSondages${widget.id}';

  /// Une action à la fois ; la fiche est relue ensuite. [fait] : l'action est-elle passée malgré une réponse perdue ?
  Future<bool> _faire(Future<dynamic> Function(Api api) envoi, {required Future<bool> Function(Api api) fait, required String dit}) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() => _envoi = true);
    try {
      await envoyer(() => envoi(api), fait: () => fait(api));
      if (mounted) dire(context, dit);
      return true;
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
      return false;
    } finally {
      actualiserSondages(k, widget.id);
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _agir(String action, {required String titre, required String explication, required String oui, required bool Function(SondageGere) fait, required String dit, bool danger = false}) async {
    if (!await confirmer(context, titre: titre, texte: explication, oui: oui, danger: danger) || !mounted) return;
    await _faire((api) => api.post('$_url/$action/'), fait: (api) async => fait(await lireSondage(api, widget.id)), dit: dit);
  }

  Future<void> _supprimer() async {
    if (!await confirmer(context, titre: tr('Supprimer ce brouillon ?'), texte: tr('Ses questions seront effacées.'), oui: tr('Supprimer'), danger: true) || !mounted) return;
    Future<bool> disparu(Api api) async {
      try {
        await lireSondage(api, widget.id);
        return false;
      } on ErreurApi catch (e) {
        if (e.code == 404) return true;
        rethrow;
      }
    }

    if (await _faire((api) => api.supprimer('$_url/'), fait: disparu, dit: tr('Brouillon supprimé')) && mounted) _sortir();
  }

  Future<void> _modifier(SondageGere s) async {
    var auditoires = ref.read(sondagesGestionProvider).value?.auditoires;
    if (auditoires == null) {
      setState(() => _envoi = true);
      try {
        auditoires = SondagesGestion(await ref.read(apiProvider).get(cheminSondages) as Json).auditoires;
      } on ErreurApi catch (e) {
        if (mounted) dire(context, messageErreur(e));
        return;
      } finally {
        if (mounted) setState(() => _envoi = false);
      }
    }
    if (mounted) await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => EcranSondageForm(s: s, auditoires: auditoires!)));
  }

  void _sortir() => Navigator.of(context).canPop() ? fermer(context) : context.go(R.sondagesGestion);

  /// L'action principale du moment, collée en bas de l'écran.
  Widget? _principal(SondageGere s) {
    if (s.aProposer) {
      return Bouton(tr('Proposer au conseil'), icone: 'send', action: () => _agir('publier',
          titre: tr('Proposer au conseil ?'), explication: tr('Ce sondage rapporte des points : il sera publié dès la seconde signature.'), oui: tr('Proposer'), fait: (x) => !x.brouillon || x.auConseil, dit: tr('Proposé au conseil')));
    }
    if (s.brouillon && s.points == 0) {
      return Bouton(tr('Publier'), icone: 'send', action: () => _agir('publier',
          titre: tr('Publier ce sondage ?'), explication: tr('{n} étudiant(s) seront prévenus. Un sondage publié ne se modifie plus.', {'n': s.concernes}), oui: tr('Publier'), fait: (x) => !x.brouillon, dit: tr('Sondage publié')));
    }
    if (s.publie) {
      return Bouton(tr('Clore et publier les résultats'), icone: 'lock', action: () => _agir('clore',
          titre: tr('Clore le sondage ?'), explication: tr('Plus personne ne pourra répondre et les étudiants verront les résultats.'), oui: tr('Clore'), fait: (x) => x.statut == 'CLOS', dit: tr('Sondage clos')));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final gere = u.peut('coord.sond.manage');
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<SondageGere>(
                etat: ref.watch(sondageGereProvider(widget.id)),
                titre: tr('Sondage'),
                retour: _sortir,
                recharger: () {
                  ref.invalidate(sondagesGestionProvider);
                  return ref.refresh(sondageGereProvider(widget.id).future);
                },
                pied: (s) => [if (gere) ?_principal(s)],
                enfants: (s) => [
                      if (_envoi) const LinearProgressIndicator(minHeight: 2),
                      EnteteSondage(s, auConseil: s.auConseil),
                      // La signature demande la tâche « Gérer les points » ; la proposition part du bouton du bas.
                      if (s.brouillon && s.points > 0)
                        EtatConseil('sondage', {...s.conseil, 'id': widget.id, 'titre': s.titre, 'a_proposer': false}, apres: () => actualiserSondages(ProviderScope.containerOf(context, listen: false), widget.id)),
                      if (!s.budgetPret && s.etat != EtatSondage.clos && s.etat != EtatSondage.annule)
                        Alerte(tr('Aucun budget ouvert n’a de règle « Réponse à un sondage » : les points attendront. Ajoutez cette règle dans Points des étudiants, Budgets et barème.'), ton: Ton.attente, icone: 'star'),
                      if (s.brouillon)
                        Chiffre('${s.concernes}', tr('Étudiants concernés'))
                      else ...[
                        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [Expanded(child: Chiffre('${s.concernes}', tr('Étudiants concernés'))), Expanded(child: Chiffre('${s.participants}', tr('Participants')))])),
                        Jauge(libelle: tr('Participation'), valeur: '${(100 * s.participation).round()}\u00a0%', part: s.participation, forte: false),
                      ],
                      if (s.resultatsDirect && s.etat != EtatSondage.clos && s.etat != EtatSondage.annule) Text(tr('Résultats en direct pour ceux qui ont déjà répondu.'), style: Textes.caption.copyWith(color: context.c.ink3)),
                      if (gere && s.brouillon)
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Bouton(tr('Modifier'), icone: 'pen', petit: true, genre: Genre.secondaire, action: () => _modifier(s)),
                          Bouton(tr('Supprimer'), icone: 'trash', petit: true, genre: Genre.discret, action: _supprimer),
                        ]),
                      if (s.brouillon) for (final (i, q) in s.questions.indexed) ApercuQuestion(i, QuestionSaisie.de(q), key: ValueKey(q.id)) else ResultatsSondage(s),
                      if (gere && s.publie)
                        Bouton(tr('Annuler le sondage'), genre: Genre.discret, action: () => _agir('annuler',
                            titre: tr('Annuler ce sondage ?'), explication: tr('Il disparaîtra chez les étudiants, sans résultats. Les points déjà gagnés restent.'), oui: tr('Annuler le sondage'), fait: (x) => x.statut == 'ANNULEE', dit: tr('Sondage annulé'), danger: true)),
                    ])));
  }
}
