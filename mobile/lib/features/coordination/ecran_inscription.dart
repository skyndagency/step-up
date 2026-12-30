import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/portrait.dart';
import 'coordination.dart';

/// Une inscription : ce que l'étudiant a déclaré, puis la décision.
class EcranInscription extends ConsumerStatefulWidget {
  const EcranInscription(this.inscrit, {super.key});
  final Inscrit inscrit;
  @override
  ConsumerState<EcranInscription> createState() => _EcranInscriptionState();
}

class _EcranInscriptionState extends ConsumerState<EcranInscription> {
  final _motif = TextEditingController();
  bool _refus = false, _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    _motif.dispose();
    super.dispose();
  }

  Future<void> _decider({String? motif}) async {
    final k = ProviderScope.containerOf(context, listen: false), u = widget.inscrit;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final r = await decider(ref.read(apiProvider), u, motif: motif);
      k.invalidate(inscriptionsProvider);
      if (!mounted) return;
      dire(context, motif == null ? tr('Inscription validée. Matricule : {m}', {'m': sens(r.matricule)}) : tr('Inscription refusée. L’étudiant est prévenu.'));
      fermer(context);
    } on ErreurApi catch (e) {
      if (e.code == 409 || e.code == 404) {
        // Un autre membre de la Coordination est passé avant.
        k.invalidate(inscriptionsProvider);
        if (!mounted) return;
        dire(context, messageErreur(e));
        return fermer(context);
      }
      if (mounted) {
        setState(() => _erreur = messageErreur(e));
        dire(context, messageErreur(e));
      }
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = widget.inscrit, decide = (ref.watch(moiProvider)?.peut('coord.insc.validate') ?? false) && u.statut != 'validee', etudes = u.etudes(ref.watch(referenceProvider).value);
    final court = _motif.text.trim().length < 5;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: Ecran(
                barre: Barre(tr('Inscription'), retour: () => Navigator.maybePop(context)),
                ecart: 16,
                pied: [
                  if (decide && _refus) ...[
                    Bouton(tr('Refuser l’inscription'), genre: Genre.danger, action: court ? null : () => _decider(motif: _motif.text.trim())),
                    Bouton(tr('Annuler'), genre: Genre.discret, action: () => setState(() => _refus = false)),
                  ] else if (decide) ...[
                    Bouton(tr('Accepter et attribuer le matricule'), icone: 'check', action: _decider),
                    if (u.statut == 'attente') Bouton(tr('Refuser'), genre: Genre.discret, action: () => setState(() => _refus = true)),
                  ],
                ],
                enfants: [
                  if (u.photo.isNotEmpty) Center(child: Portrait(u.photo, nom: u.nom, taille: 112)),
                  TitreEcran(u.nom, texte: switch (u.statut) { 'attente' => tr('Inscription en attente de votre validation.'), 'refusee' => tr('Inscription refusée, en attente de correction.'), _ => u.parCampagne ? tr('Inscription validée par une campagne.') : tr('Inscription validée.') }),
                  if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                  if (!u.profilComplet) Alerte(tr('Compte créé avec Google : l’étudiant n’a pas encore complété son profil.'), ton: Ton.attente),
                  if (u.statut == 'refusee' && u.motif.isNotEmpty) Alerte(tr('Motif : {x}', {'x': isole(u.motif)}), ton: Ton.erreur),
                  if (u.reexamen) Alerte(tr('Déjà refusée le {d} : « {x} ». L’étudiant demande un nouvel examen.', {'d': jour(u.traiteLe), 'x': isole(u.motif)}), ton: Ton.attente),
                  if (_refus) Champ(tr('Motif du refus'), controle: _motif, focusInitial: true, lignes: 2, max: 300, capitales: TextCapitalization.sentences, aide: tr('L’étudiant reçoit ce motif et peut corriger son profil. 5 caractères au moins.'), indice: tr('Établissement introuvable, nom incomplet, doublon…'), change: (_) => setState(() {})),
                  Recu([
                    if (u.matricule.isNotEmpty) (tr('Matricule'), u.matricule),
                    (tr('Établissement'), u.universite.isEmpty ? tr('Non renseigné') : u.universite),
                    if (etudes.isNotEmpty) (tr('Études'), etudes),
                    (tr('E-mail'), u.email),
                    if (u.tel.isNotEmpty) (tr('Téléphone'), telephone(u.tel)),
                    (tr('Inscrit le'), jour(u.inscritLe)),
                    if (u.statut != 'attente' && u.traiteLe != null) (tr('Traitée le'), jour(u.traiteLe)),
                    if (u.par.isNotEmpty) (tr('Traitée par'), u.par),
                  ], mono: {tr('Matricule'), tr('Téléphone')}),
                  if (u.tel.isNotEmpty)
                    Bouton(tr('Appeler l’étudiant'), genre: Genre.secondaire, action: () async {
                      if (!await ouvrirDehors(appel(u.tel)) && context.mounted) dire(context, tr('Appel impossible depuis cet appareil.'));
                    }),
                ])));
  }
}
