import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import 'activites_gestion.dart';
import 'motif.dart';

/// Une inscription ou un paiement : confirmer un virement reçu, ou annuler la participation.
class EcranPaiementRecu extends ConsumerStatefulWidget {
  const EcranPaiementRecu(this.activite, this.id, {super.key});
  final int activite, id;
  @override
  ConsumerState<EcranPaiementRecu> createState() => _EcranPaiementRecuState();
}

class _EcranPaiementRecuState extends ConsumerState<EcranPaiementRecu> {
  final _preuve = TextEditingController();
  bool _envoi = false;
  String? _erreur;

  /// Motif gardé si l'envoi échoue.
  String _motif = '';

  @override
  void dispose() {
    _preuve.dispose();
    super.dispose();
  }

  Future<void> _envoyer(String action, String note, String statut, String dit) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await agir(api, widget.activite, () => api.post('/paiements/admin/payments/${widget.id}/$action/', {'note': note}), (a) => a.paiements.any((p) => p.id == widget.id && p.statut == statut));
      actualiserGestion(k, widget.activite);
      if (mounted) dire(context, dit);
    } on ErreurApi catch (e) {
      // Déjà traité par un collègue : la fiche relue le montre.
      if (e.code == 409 || e.code == 404) k.invalidate(activiteGereeProvider(widget.activite));
      if (mounted) setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _confirmer(PaiementRecu p) async {
    if (!await confirmer(context, titre: tr('Le virement est bien arrivé ?'), texte: tr('Vérifiez {x} sur le compte. L’étudiant reçoit aussitôt son billet.', {'x': sens(p.prix)}), oui: tr('Confirmer le virement')) || !mounted) return;
    await _envoyer('confirm', _preuve.text.trim(), 'confirmed', tr('Virement confirmé. L’étudiant est prévenu.'));
  }

  Future<void> _annuler(PaiementRecu p) async {
    final m = await demanderMotif(context,
        titre: tr('Annuler cette participation ?'),
        texte: p.gratuit ? tr('Le billet de {x} n’ouvrira plus l’entrée.', {'x': isole(p.nom)}) : tr('Le billet de {x} n’ouvrira plus l’entrée. STEP-Up ne rend pas l’argent : remboursez {m} vous-même.', {'x': isole(p.nom), 'm': sens(p.prix)}),
        modeles: [tr('Vous avez demandé l’annulation de votre participation.'), tr('Paiement reçu en double.'), tr('L’activité est annulée.')],
        oui: tr('Annuler la participation'),
        initial: _motif,
        max: 300);
    if (m == null || !mounted) return;
    _motif = m;
    await _envoyer('refund', m, 'refunded', tr('Participation annulée. L’étudiant est prévenu.'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final gere = ref.watch(moiProvider)?.peut('coord.pay.manage') ?? false;
    PaiementRecu? lu(ActiviteGeree a) => a.paiements.where((p) => p.id == widget.id).firstOrNull;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<ActiviteGeree>(
                etat: ref.watch(activiteGereeProvider(widget.activite)),
                titre: tr('Inscription à l’activité'),
                retour: () => Navigator.maybePop(context),
                recharger: () => ref.refresh(activiteGereeProvider(widget.activite).future),
                pied: (a) {
                  final p = lu(a);
                  return [
                    if (gere && p != null && p.aConfirmer) Bouton(tr('Confirmer le virement'), icone: 'check', action: () => _confirmer(p)),
                    if (gere && p?.statut == 'confirmed') Bouton(tr('Annuler la participation'), genre: Genre.discret, action: () => _annuler(p!)),
                  ];
                },
                enfants: (a) {
                  final p = lu(a);
                  if (p == null) return [EtatVide(icone: 'user', titre: tr('Inscription introuvable'), texte: tr('L’étudiant l’a peut-être annulée.'))];
                  return [
                    TitreEcran(p.nom, texte: a.titre),
                    Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(p.statutLu.$1, ton: p.statutLu.$2)),
                    if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                    if (p.note.isNotEmpty) Alerte(isole(p.note), ton: p.statut == 'refunded' || p.statut == 'failed' ? Ton.erreur : Ton.info),
                    if (gere && p.aConfirmer) Champ(tr('Référence bancaire'), controle: _preuve, facultatif: true, max: 80, aide: tr('Numéro de l’opération sur le relevé, pour vos archives.')),
                    Recu([
                      (tr('Montant'), p.prix),
                      if (!p.gratuit) (tr('Moyen'), p.moyen),
                      (tr('Référence'), p.reference),
                      (tr('Date'), moment(p.creeLe)),
                      if (p.confirmeLe.isNotEmpty) (tr('Confirmé le'), moment(p.confirmeLe)),
                      if (p.billet.isNotEmpty) (tr('Billet'), p.billet),
                      if (p.entreLe.isNotEmpty) (tr('Entrée validée'), moment(p.entreLe)),
                      if (p.universite.isNotEmpty) (tr('Établissement'), p.universite),
                      (tr('E-mail'), p.email),
                      if (p.tel.isNotEmpty) (tr('Téléphone'), telephone(p.tel)),
                    ], mono: {tr('Référence'), tr('Billet'), tr('Téléphone')}),
                    if (p.tel.isNotEmpty)
                      Bouton(tr('Appeler l’étudiant'), genre: Genre.secondaire, action: () async {
                        if (!await ouvrirDehors(appel(p.tel)) && context.mounted) dire(context, tr('Appel impossible depuis cet appareil.'));
                      }),
                  ];
                })));
  }
}
