import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'echanger.dart';
import 'inviter.dart';
import 'participer.dart';
import 'points.dart';

/// Points de l'étudiant : solde, invitations, missions, événements payants, opportunités et échanges.
class EcranPoints extends ConsumerStatefulWidget {
  const EcranPoints({super.key, this.onglet = ''});

  /// Partie demandée par une notification (mêmes noms que sur le site).
  final String onglet;
  @override
  ConsumerState<EcranPoints> createState() => _EcranPointsState();
}

class _EcranPointsState extends ConsumerState<EcranPoints> {
  late String _o = widget.onglet;

  @override
  void didUpdateWidget(EcranPoints ancien) {
    super.didUpdateWidget(ancien);
    if (widget.onglet != ancien.onglet) _o = widget.onglet;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final parties = {'points': tr('Mes points'), 'inviter': tr('Inviter'), 'missions': tr('Missions'), 'payants': tr('Événements payants'), 'opportunites': tr('Opportunités'), 'echanger': tr('Échanger')};
    if (!parties.containsKey(_o)) _o = 'points';
    void retour() => context.canPop() ? context.pop() : context.go(R.accueil);
    final choix = BandeOnglets(options: parties, valeur: _o, change: (v) => setState(() => _o = v));
    EcranCharge<T> ecran<T>(AsyncValue<T> etat, Future<void> Function() recharger, List<Widget> Function(T) enfants) =>
        EcranCharge<T>(key: ValueKey(_o), etat: etat, titre: tr('Mes points'), onglets: choix, retour: retour, recharger: recharger, enfants: enfants);
    return switch (_o) {
      'inviter' => ecran(ref.watch(invitationsProvider), () => ref.refresh(invitationsProvider.future), (x) => [Inviter(x)]),
      'missions' => ecran(ref.watch(missionsProvider), () => ref.refresh(missionsProvider.future), (x) => [Missions(x)]),
      'payants' => ecran(ref.watch(evenementsProvider), () => ref.refresh(evenementsProvider.future), (x) => [EvenementsPayants(x.solde, x.liste)]),
      'opportunites' => ecran(ref.watch(opportunitesProvider), () => ref.refresh(opportunitesProvider.future), (x) => [Opportunites(x.solde, x.liste)]),
      'echanger' => ecran(ref.watch(echangesProvider), () => ref.refresh(echangesProvider.future), (x) => [Echanger(x)]),
      _ => ecran(ref.watch(pointsProvider), () => ref.refresh(pointsProvider.future), (x) => [_Resume(x, aller: (v) => setState(() => _o = v))]),
    };
  }
}

/// Un grand chiffre et ce qu'il compte.
class ChiffrePoints extends StatelessWidget {
  const ChiffrePoints(this.valeur, this.libelle, {super.key, this.couleur});
  final String valeur, libelle;
  final Color? couleur;
  @override
  Widget build(BuildContext context) => MergeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(valeur, style: Textes.titleLg.copyWith(color: couleur ?? context.c.ink)),
        Text(libelle, style: Textes.caption.copyWith(color: context.c.ink2)),
      ]));
}

class _Resume extends StatefulWidget {
  const _Resume(this.x, {required this.aller});
  final MesPoints x;
  final ValueChanged<String> aller;
  @override
  State<_Resume> createState() => _ResumeState();
}

class _ResumeState extends State<_Resume> {
  bool _tout = false;

  @override
  Widget build(BuildContext context) {
    final x = widget.x, c = context.c, d = x.detail;
    final h = _tout ? x.historique : x.historique.take(10).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      _Solde(x),
      if (x.attente > 0) Alerte(tr('{n} point(s) en attente : déjà gagnés, ils arriveront tout seuls dès que le budget de points sera approvisionné.', {'n': x.attente}), ton: Ton.attente),
      Bloc(enfants: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          Expanded(child: ChiffrePoints('${x.reserve}', tr('en réserve'))),
          Expanded(child: ChiffrePoints('${x.mois}', tr('gagnés ce mois-ci'))),
          Expanded(child: ChiffrePoints('${x.cumul}', tr('gagnés en tout'))),
        ]),
      ]),
      _Niveaux(x),
      TitrePartie(tr('Comment gagner des points')),
      Rangee(icone: 'check', titre: tr('Missions'), detail: tr('Rendez service : vos points dépendent de votre travail.'), action: () => widget.aller('missions')),
      Rangee(icone: 'users', titre: tr('Inviter un camarade'), detail: tr('Le point est gagné quand son CP le confirme.'), action: () => widget.aller('inviter')),
      Rangee(icone: 'id', titre: tr('Présences'), detail: tr('Présentez votre carte ou votre matricule à l’entrée des événements.'), action: () => context.push(R.carte)),
      Rangee(icone: 'book', action: null, titre: tr('Informations utiles'), detail: tr('Une information vraie rapporte des points, davantage si elle est importante. Une fausse information en fait perdre.')),
      TitrePartie(tr('Utiliser mes points')),
      Rangee(icone: 'bag', titre: tr('Postuler aux opportunités'), detail: tr('Emplois, recrutements et stages chez nos partenaires.'), action: () => widget.aller('opportunites')),
      Rangee(icone: 'ticket', titre: tr('Payer moins cher un événement'), detail: tr('Moins d’argent, plus des points.'), action: () => widget.aller('payants')),
      Rangee(icone: 'card', titre: tr('Recevoir de l’argent'), detail: tr('Quand un échange est ouvert.'), action: () => widget.aller('echanger')),
      Text(tr('Un point n’a pas de prix fixe : le montant est décidé à chaque échange. Les points ne s’achètent pas et ne se donnent pas.'), style: Textes.caption.copyWith(color: c.ink3)),
      TitrePartie(tr('Mon score : {n}', {'n': x.score})),
      Text(tr('Il départage les candidats quand une opportunité a trop de demandes. Il ne baisse pas quand vous utilisez vos points.'), style: context.corps.copyWith(color: c.ink2)),
      Recu([
        (tr('Points gagnés récemment'), '${nombre(d['recents'])}'),
        (tr('Informations fiables'), '${nombre(d['fiabilite'])} %'),
        (tr('Présence aux missions'), '${nombre(d['assiduite'])} %'),
      ]),
      Text(tr('Score = points gagnés récemment × fiabilité × présence. Un gain compte moitié moins après 6 mois. Rendez des services régulièrement, envoyez des informations vraies et venez aux missions où vous êtes retenu(e).'), style: Textes.caption.copyWith(color: c.ink3)),
      _Parrain(x.parrain),
      TitrePartie(tr('Historique')),
      if (h.isEmpty) Text(tr('Aucun mouvement pour l’instant.'), style: context.corps.copyWith(color: c.ink2)),
      if (h.isNotEmpty) Bloc(ecart: 14, enfants: [for (final l in h) _Mouvement(l)]),
      if (!_tout && x.historique.length > h.length) Bouton(tr('Voir tout l’historique'), genre: Genre.secondaire, petit: true, action: () => setState(() => _tout = true)),
    ]);
  }
}

/// Le solde et le niveau, sur le violet de la marque.
class _Solde extends StatelessWidget {
  const _Solde(this.x);
  final MesPoints x;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: c.brandIndigo, borderRadius: rayonGrand),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          MergeSemantics(
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 10, children: [
            Text('${x.solde}', style: Textes.titleLg.copyWith(fontSize: 48, height: 1, color: c.onBrand)),
            Expanded(child: Text(tr('point(s) disponible(s)'), style: Textes.bodyStrong.copyWith(color: c.onBrand))),
          ])),
          const SizedBox(height: 8),
          Text(tr('Niveau : {x}', {'x': tr(x.niveau)}), style: Textes.bodyStrong.copyWith(color: c.onBrand)),
          ExcludeSemantics(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: x.avance, minHeight: 6, color: c.brandYellow, backgroundColor: c.onBrand.withValues(alpha: .25)))),
          Text(
              x.suivant.isEmpty ? tr('Vous avez atteint le plus haut niveau. Merci pour votre engagement !') : tr('Encore {n} point(s) pour le niveau « {x} ».', {'n': nombre(x.suivant['manque']), 'x': tr(texte(x.suivant['niveau']))}).replaceAll('« ', '«\u00a0').replaceAll(' »', '\u00a0»'),
              style: Textes.caption.copyWith(color: c.onBrand)),
        ]));
  }
}

/// Tous les niveaux et les points gagnés qu'ils demandent.
class _Niveaux extends StatelessWidget {
  const _Niveaux(this.x);
  final MesPoints x;
  @override
  Widget build(BuildContext context) => x.niveaux.isEmpty
      ? const SizedBox.shrink()
      : Bloc(ecart: 10, enfants: [
          TitrePartie(tr('Les niveaux'), petit: true),
          for (final (nom, min) in x.niveaux)
            MergeSemantics(
                child: Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(tr(nom), style: nom == x.niveau ? Textes.bodyStrong.copyWith(color: context.c.ink) : context.corps.copyWith(color: context.c.ink2)),
              if (nom == x.niveau) Etiquette(tr('Votre niveau'), ton: Ton.ok),
              Text(tr('dès {n} point(s)', {'n': min}), style: Textes.caption.copyWith(color: context.c.ink3)),
            ])),
        ]);
}

class _Mouvement extends StatelessWidget {
  const _Mouvement(this.l);
  final Json l;
  @override
  Widget build(BuildContext context) {
    final c = context.c, n = nombre(l['points']), motif = texte(l['motif']);
    return MergeSemantics(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(nomMouvement(texte(l['type'])), style: Textes.bodyStrong.copyWith(color: c.ink)),
        if (motif.isNotEmpty) Text(isole(motif), style: Textes.caption.copyWith(color: c.ink2)),
        Text(moment(l['cree_le']), style: Textes.caption.copyWith(color: c.ink3)),
      ])),
      Text(sens(n > 0 ? '+$n' : '$n'), style: Textes.subtitle.copyWith(color: n > 0 ? c.ok : c.ink2)),
    ]));
  }
}

/// Pour qui s'est inscrit sans le lien : le matricule de la personne qui l'a invité, une seule fois.
class _Parrain extends ConsumerStatefulWidget {
  const _Parrain(this.nom);
  final String nom;
  @override
  ConsumerState<_Parrain> createState() => _ParrainState();
}

class _ParrainState extends ConsumerState<_Parrain> {
  final _m = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _m.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final m = _m.text.trim().toUpperCase();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _erreur = m.isEmpty ? tr('Saisissez son matricule.') : null);
    if (m.isEmpty || !await confirmer(context, titre: tr('Confirmer ce matricule ?'), texte: tr('La personne qui vous a invité(e) a le matricule {x}. Ce choix ne se modifie plus.', {'x': sens(m)}), oui: tr('Confirmer')) || !mounted) return;
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false);
    try {
      await envoyer(() => api.post(cheminParrain, {'matricule': m}), fait: () async => texte(objet(await api.get(cheminPoints))['parrain']).isNotEmpty);
      k.invalidate(pointsProvider);
      if (mounted) dire(context, tr('Invitation enregistrée'));
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) => widget.nom.isNotEmpty
      ? Recu([(tr('Qui m’a invité(e)'), isole(widget.nom))])
      : Bloc(enfants: [
          TitrePartie(tr('Qui m’a invité(e)'), petit: true),
          Text(tr('Vous vous êtes inscrit(e) sans lien d’invitation ? Donnez le matricule de votre camarade, dans le premier mois.'), style: Textes.caption.copyWith(color: context.c.ink2)),
          Champ(tr('Son matricule'), controle: _m, indice: 'ETU-…', erreur: _erreur, capitales: TextCapitalization.characters, action: TextInputAction.done, change: (_) => _erreur == null ? null : setState(() => _erreur = null)),
          Bouton(tr('Enregistrer'), petit: true, genre: Genre.secondaire, action: _enregistrer),
        ]);
}
