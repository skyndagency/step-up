import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart';
import 'paiement.dart';

/// Un numéro reste de gauche à droite dans une phrase en arabe.
String _numero(String s) => langueActuelle == 'ar' ? '\u2066${telephone(s)}\u2069' : telephone(s);

class EcranPaiement extends ConsumerStatefulWidget {
  const EcranPaiement({super.key, required this.code, this.retour = false});
  final String code;

  /// Paiement ouvert par un autre module (enrôlement électoral) : on y revient une fois réglé.
  final bool retour;
  @override
  ConsumerState<EcranPaiement> createState() => _EcranPaiementState();
}

class _EcranPaiementState extends ConsumerState<EcranPaiement> {
  late final TextEditingController _tel;
  PaiementNotifier get _n => ref.read(paiementProvider(widget.code).notifier);

  @override
  void initState() {
    super.initState();
    // Numéro du compte, s'il est congolais.
    final t = ref.read(moiProvider)?.telephone ?? '';
    final cd = chiffresCd(t).length == 9 && (!t.trim().startsWith('+') || t.trim().startsWith('+243'));
    _tel = TextEditingController(text: cd ? telephone(t).substring(5) : '');
  }

  @override
  void dispose() {
    _tel.dispose();
    super.dispose();
  }

  void _quitter() => context.canPop() ? context.pop() : context.go(R.accueil);

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final e = ref.watch(paiementProvider(widget.code)), surMobile = e.etape == EtapePaiement.mobile;
    return PopScope(
      // Le retour du téléphone revient d'abord au choix du moyen.
      canPop: !surMobile,
      onPopInvokedWithResult: (sorti, _) {
        if (!sorti) _n.revenir(auMoyen: true);
      },
      child: switch (e.etape) {
        EtapePaiement.chargement => _ecran(e, tr('Paiement'), const [Squelette(hauteur: 72), Squelette(hauteur: 160)]),
        EtapePaiement.panne => _ecran(e, tr('Paiement'), [EtatVide(icone: 'x', ton: Ton.erreur, titre: tr('Paiement indisponible'), texte: e.erreur == null ? tr('La demande n’a pas abouti.') : tr(e.erreur!))], [Bouton(tr('Réessayer'), action: _n.charger), _accueil()]),
        EtapePaiement.ferme => _ecran(e, tr('Paiement'), [_somme(e), Alerte(_motifFerme(e.objet!), ton: Ton.attente)], [if (e.objet!.gratuit && !e.objet!.complet) _activite(tr('Voir l’activité')), _accueil()]),
        EtapePaiement.moyen => _moyen(e),
        EtapePaiement.mobile => _mobile(e),
        EtapePaiement.attente => e.paiement!.virement ? _virement(e) : _attente(e),
        EtapePaiement.confirme => _confirme(e),
        EtapePaiement.refuse => _refuse(e),
      },
    );
  }

  Widget _ecran(EtatPaiement e, String titre, List<Widget> enfants, [List<Widget> pied = const []]) => Ecran(
        // Chaque étape repart du haut.
        key: ValueKey(e.etape),
        barre: Barre(titre, retour: e.etape == EtapePaiement.mobile ? () => _n.revenir(auMoyen: true) : _quitter),
        enfants: [
          if ((e.objet?.modeTest ?? false) && e.etape != EtapePaiement.confirme) Alerte(tr('Mode test : aucun argent ne circule.'), ton: Ton.attente, icone: 'shield'),
          ...enfants,
          if (e.erreur != null && e.etape != EtapePaiement.panne) Alerte(tr(e.erreur!), ton: Ton.erreur),
        ],
        pied: pied,
      );

  Widget _activite(String libelle) => Bouton(libelle, action: () {
        context.pushReplacement(R.activite(widget.code));
      });

  Widget _accueil() => Bouton(tr('Retour à l’accueil'), genre: Genre.discret, action: () => context.go(R.accueil));

  String _motifFerme(APayer o) => o.complet
      ? tr('C’est complet : plus de place disponible.')
      : o.gratuit
          ? tr('Activité gratuite : réservez votre place, sans paiement.')
          : tr('Les paiements sont fermés pour le moment. Adressez-vous à la Coordination.');

  /// Rappel de ce qui est payé. Le montant vient toujours du serveur.
  Widget _somme(EtatPaiement e) {
    final c = context.c, o = e.objet!, u = ref.watch(moiProvider);
    final cohorte = o.carte ? nomCohorte(ref.watch(carteProvider).value?.carte?.cohorte ?? '') : '';
    return Bloc(enfants: [
      Row(children: [
        Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: c.wash, borderRadius: rayon), child: Icone(o.carte ? 'id' : 'ticket', couleur: c.action)),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(o.carte ? tr('Carte de membre') : o.titre, style: Textes.bodyStrong.copyWith(color: c.ink)),
          Text([cohorte, '${u?.prenom ?? ''} ${u?.nom ?? ''}'.trim()].where((x) => x.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
        ])),
        const SizedBox(width: 8),
        Text(montant(o.prix, o.devise), style: Textes.title.copyWith(color: c.ink)),
      ]),
    ]);
  }

  Widget _titre(String t) => Semantics(header: true, child: Text(t, style: Textes.title.copyWith(color: context.c.ink)));

  Widget _note(String t) => Text(t, textAlign: TextAlign.center, style: Textes.caption.copyWith(color: context.c.ink3));

  Widget _remplace() => Alerte(tr('Une demande est déjà en attente : la nouvelle la remplacera. N’en validez qu’une.'), ton: Ton.attente);

  Widget _moyen(EtatPaiement e) => _ecran(e, e.objet!.carte ? tr('Payer ma carte') : tr('Paiement'), [
        _somme(e),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          _titre(tr('Moyen de paiement')),
          for (final m in e.objet!.moyens)
            m == 'virement'
                ? Rangee(icone: 'book', titre: tr('Virement bancaire'), detail: tr('Confirmé par la Coordination à réception'), choisie: e.moyen == m, action: () => _n.choisirMoyen(m))
                : Rangee(icone: 'card', titre: tr('Mobile Money'), detail: tr('Confirmation sur votre téléphone'), choisie: e.moyen == m, action: () => _n.choisirMoyen(m)),
        ]),
        if (e.remplace) _remplace(),
        Alerte(tr('STEP-Up ne vous demande jamais votre code secret Mobile Money.')),
      ], [Bouton(tr('Continuer'), action: _n.continuer)]);

  Widget _mobile(EtatPaiement e) => _ecran(e, tr('Mobile Money'), [
        _somme(e),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          _titre(tr('Opérateur')),
          ChoixSegments(options: e.objet!.operateurs, valeur: e.operateur, change: _n.choisirOperateur, erreur: e.sansOperateur ? tr('Choisissez votre opérateur Mobile Money.') : null),
        ]),
        Champ(tr('Numéro Mobile Money'), controle: _tel, telephone: true, actif: !e.envoi, action: TextInputAction.done, aide: tr('Le numéro qui recevra la demande de paiement.'), erreur: e.numeroIncomplet ? tr('Numéro Mobile Money incomplet.') : null),
        if (e.remplace) _remplace(),
      ], [
        Bouton(tr('Payer {m}', {'m': montant(e.objet!.prix, e.objet!.devise)}), action: () {
          FocusManager.instance.primaryFocus?.unfocus();
          return _n.payer(_tel.text);
        })
      ]);

  Widget _recu(List<(String, String)> lignes) => Recu(lignes, mono: {tr('Référence')});
  (String, String) _ligneMontant(Paiement p) => (tr('Montant'), montant(p.montant, p.devise));
  (String, String) _ligneReference(Paiement p) => (tr('Référence'), p.reference);

  Widget _attente(EtatPaiement e) {
    final p = e.paiement!;
    return _ecran(e, tr('Paiement en cours'), [
      EtatVide(
          icone: 'clock',
          titre: e.objet!.modeTest ? tr('En attente de confirmation') : tr('Validez sur votre téléphone'),
          texte: e.objet!.modeTest
              ? tr('Mode test : aucune demande n’est envoyée sur votre téléphone.')
              : tr('{op} vient d’envoyer une demande au {n}. Tapez votre code secret pour confirmer.', {'op': p.operateur.isEmpty ? tr('Votre opérateur') : p.operateur, 'n': _numero(p.telephone)})),
      _recu([_ligneMontant(p), _ligneReference(p)]),
      if (e.horsLigne) _horsLigne(),
      if (e.simulation) _simulation(e),
      _note(tr('Cet écran se met à jour tout seul. Vous pouvez quitter l’application : le paiement sera repris à votre retour.')),
    ], [Bouton(tr('Je n’ai rien reçu'), genre: Genre.secondaire, action: e.envoi ? null : _n.revenir)]);
  }

  Widget _horsLigne() => Alerte(tr('Connexion interrompue : la vérification reprend automatiquement.'), ton: Ton.attente);

  Widget _simulation(EtatPaiement e) => Bloc(enfants: [
        Text(tr('Simulation (mode test)').toUpperCase(), style: Textes.overline.copyWith(color: context.c.ink3)),
        Text(tr('Choisissez la réponse de l’opérateur.'), style: context.corps.copyWith(color: context.c.ink2)),
        Bouton(tr('Paiement réussi'), genre: Genre.secondaire, action: () => _n.simuler(reussi: true)),
        Bouton(tr('Paiement refusé'), genre: Genre.discret, action: () => _n.simuler(reussi: false)),
      ]);

  Widget _virement(EtatPaiement e) {
    final p = e.paiement!;
    // Libellés du serveur (providers.py, bank_lines).
    String libelle(String l) => switch (l) { 'Bénéficiaire' => tr('Bénéficiaire'), 'Banque' => tr('Banque'), 'Compte' => tr('Compte'), 'Montant' => tr('Montant'), 'Motif à indiquer' => tr('Motif à indiquer'), _ => l };
    return _ecran(e, tr('Virement bancaire'), [
      TitreEcran(tr('Effectuez le virement'), texte: e.objet!.carte ? tr('Votre carte s’ouvre dès que la Coordination confirme la réception.') : tr('Confirmé par la Coordination à réception')),
      if (p.lignes.isEmpty)
        const Squelette(hauteur: 220)
      else
        Recu([for (final l in p.lignes) if (l.length == 2) (libelle(l[0]), l[0] == 'Montant' ? montant(p.montant, p.devise) : l[1])], mono: {tr('Motif à indiquer')}),
      Alerte(tr('Indiquez bien le motif : il relie le virement à votre carte.'), ton: Ton.attente, icone: 'shield'),
      if (e.horsLigne) _horsLigne(),
      if (e.simulation) _simulation(e),
      Bouton(tr('Changer de moyen de paiement'), genre: Genre.discret, action: e.envoi ? null : () => _n.revenir(auMoyen: true)),
    ], [
      Bouton(tr('Copier le motif'), action: () async {
        await Clipboard.setData(ClipboardData(text: p.reference));
        if (mounted) dire(context, tr('Motif copié'));
      }),
      _accueil(),
    ]);
  }

  Widget _confirme(EtatPaiement e) {
    final p = e.paiement, carte = e.objet!.carte;
    return _ecran(e, tr('Paiement'), [
      EtatVide(
          icone: 'check',
          ton: Ton.ok,
          titre: tr('Paiement confirmé'),
          texte: carte ? tr('Votre carte de membre est débloquée. Son QR code sert d’entrée aux activités.') : tr('Votre billet d’entrée est prêt, avec son QR code.')),
      if (p != null)
        _recu([
          _ligneMontant(p),
          (tr('Moyen'), p.virement ? tr('Virement bancaire') : p.operateur.isEmpty ? tr('Mobile Money') : p.operateur),
          if (p.confirmeLe != null) (tr('Date'), jour(p.confirmeLe!.toLocal())),
          _ligneReference(p),
        ]),
    ], [
      if (carte)
        Bouton(tr('Ouvrir ma carte'), action: () {
          context.pushReplacement(R.carte);
        })
      else if (widget.retour)
        Bouton(tr('Continuer'), action: _quitter)
      else
        _activite(tr('Voir mon billet')),
      _accueil(),
    ]);
  }

  Widget _refuse(EtatPaiement e) {
    final p = e.paiement!;
    return _ecran(e, tr('Paiement'), [
      EtatVide(
          icone: 'x',
          ton: Ton.erreur,
          titre: tr('Le paiement n’a pas abouti'),
          texte: p.virement ? tr('Aucun montant n’a été confirmé.') : tr('Aucun montant n’a été confirmé. Vérifiez votre solde et votre numéro, puis réessayez.')),
      if (p.note.isNotEmpty) _note(tr(p.note)),
      _recu([_ligneMontant(p), if (p.telephone.isNotEmpty) (tr('Numéro'), _numero(p.telephone)), _ligneReference(p)]),
    ], [
      Bouton(tr('Réessayer'), action: _n.revenir),
      Bouton(tr('Changer de moyen de paiement'), genre: Genre.discret, action: () => _n.revenir(auMoyen: true)),
    ]);
  }
}
