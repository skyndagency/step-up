import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart' show quand;
import 'candidature.dart';
import 'ecran_vote.dart';
import 'elections.dart';
import 'urne.dart';

/// Une élection : candidats, enrôlement, candidature, vote, résultats et urne.
class EcranElection extends ConsumerStatefulWidget {
  const EcranElection(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranElection> createState() => _EcranElectionState();
}

class _EcranElectionState extends ConsumerState<EcranElection> {
  String? _onglet;

  void _relire() {
    ref.invalidate(electionProvider(widget.id));
    ref.invalidate(electionsProvider);
    ref.invalidate(urneProvider(widget.id));
  }

  Future<void> _voter(Election e) async {
    final vote = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => EcranVote(e)));
    if (!mounted) return;
    if (vote ?? false) setState(() => _onglet = 'urne');
    _relire();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Election>(
        etat: ref.watch(electionProvider(widget.id)),
        titre: tr('Élection'),
        // Code d'accès demandé : il se saisit dans la liste des élections.
        panne: (x) => x is ErreurApi && x.code == 403 ? Bouton(tr('Voir les élections'), petit: true, action: () => context.pushReplacement(R.elections)) : null,
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(urneProvider(widget.id));
          return ref.refresh(electionProvider(widget.id).future);
        },
        pied: (e) => [if (e.phase == Phase.vote && e.enrole && !e.aVote) Bouton(tr('Voter'), icone: 'vote', action: () => _voter(e))],
        enfants: (e) {
          final onglets = {
            'candidats': tr('Candidats'),
            'enrolement': tr('Enrôlement'),
            if (e.phase == Phase.candidatures || e.candidature != null) 'candidature': tr('Ma candidature'),
            'urne': e.phase == Phase.resultats ? tr('Résultats et urne') : tr('Urne'),
          };
          final o = onglets.containsKey(_onglet) ? _onglet! : e.phase == Phase.resultats ? 'urne' : !e.enrole && e.concerne || e.jeton.isNotEmpty && !e.aVote ? 'enrolement' : 'candidats';
          return [
            _Entete(e),
            Filtres(options: onglets, valeur: o, change: (v) => setState(() => _onglet = v)),
            ...switch (o) {
              'enrolement' => [_Enrolement(e, _relire)],
              'candidature' => [Candidature(e, _relire, key: ValueKey((e.candidature?.statut, e.candidature?.modifiable, e.candidature?.retirable, e.candidature?.corrigerAvant)))],
              'urne' => [if (e.resultats.isNotEmpty) Resultats(e), VueUrne(e.id)],
              _ => _candidats(e),
            },
          ];
        });
  }

  List<Widget> _candidats(Election e) => [
        if (e.candidats == 0) EtatVide(icone: 'users', titre: tr('Aucun candidat pour le moment'), texte: tr('Les candidatures validées par la Coordination s’affichent ici.')),
        for (final p in e.postes)
          if (p.candidats.isNotEmpty) ...[
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TitrePartie(p.titre),
              Text(p.sieges > 1 ? tr('{n} choix possibles', {'n': p.sieges}) : tr('Un seul choix'), style: Textes.caption.copyWith(color: context.c.ink3)),
            ]),
            for (final x in p.candidats) LigneCandidat(e.id, x, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _EcranCandidat(e.id, x, p)))),
          ],
        if (e.chaine.isNotEmpty) Bouton(tr('Chaîne YouTube de l’élection'), genre: Genre.discret, icone: 'play', action: () => _dehors(context, e.chaine)),
      ];
}

Future<void> _dehors(BuildContext context, String lien) async {
  final u = Uri.tryParse(lien);
  if ((u == null || !await ouvrirDehors(u)) && context.mounted) dire(context, tr('Lien impossible à ouvrir.'));
}

class _Entete extends StatelessWidget {
  const _Entete(this.e);
  final Election e;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (l, d) = switch (e.phase) {
      Phase.preparation => (tr('Ouverture du dépôt'), e.debutDepot),
      Phase.candidatures => (tr('Fin du dépôt'), e.finDepot),
      Phase.campagne => (tr('Ouverture du vote'), e.debutVote),
      Phase.vote => (tr('Clôture du vote'), e.finVote),
      Phase.resultats => (tr('Vote clos le'), e.finVote),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(e.phase.nom, ton: e.phase.ton), if (e.aVote) Etiquette(tr('A voté'), ton: Ton.ok) else if (e.enrole) Etiquette(tr('Enrôlé'))]),
      TitreEcran(e.titre, texte: [if (e.public.isNotEmpty) tr(e.public), if (e.description.isNotEmpty) e.description].join(' · ')),
      if (e.phase != Phase.resultats && d != null) CompteARebours(l, d),
      Recu([(l, quand(d)), (tr('Électeurs enrôlés'), '${e.electeurs}'), if (e.phase.index >= Phase.vote.index) (tr('Bulletins'), '${e.bulletins}')]),
      if (e.phase != Phase.resultats) _Etapes(e),
      if (e.phase == Phase.vote && e.enrole && !e.aVote) Text(tr('Le vote est ouvert. Préparez votre jeton de vote.'), style: context.corps.copyWith(color: c.ink2)),
    ]);
  }
}

/// « 2 j 5 h » avant la prochaine étape. Se met à jour chaque minute.
class CompteARebours extends StatefulWidget {
  const CompteARebours(this.libelle, this.quand, {super.key});
  final String libelle;
  final DateTime quand;
  @override
  State<CompteARebours> createState() => _CompteAReboursState();
}

/// Temps qui reste jusqu'à [d] ; vide si l'heure est passée.
String reste(DateTime d, [DateTime? maintenant]) {
  final x = d.difference(maintenant ?? DateTime.now()), h = x.inHours % 24, m = x.inMinutes % 60;
  if (x.isNegative) return '';
  if (x.inDays > 0) return tr('{j} j {h} h', {'j': x.inDays, 'h': h});
  if (x.inHours > 0) return tr('{h} h {m} min', {'h': h, 'm': m});
  return x.inMinutes < 1 ? tr('moins d’une minute') : tr('{m} min', {'m': m});
}

class _CompteAReboursState extends State<CompteARebours> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 30), (_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = reste(widget.quand);
    if (r.isEmpty) return const SizedBox.shrink();
    return Bloc(accent: true, ecart: 0, enfants: [
      Text(tr('{x} dans', {'x': widget.libelle}), style: Textes.caption.copyWith(color: context.c.ink3)),
      Text(r, style: Textes.titleLg.copyWith(color: context.c.action)),
    ]);
  }
}

/// Le parcours de l'élection, avec ses dates.
class _Etapes extends StatelessWidget {
  const _Etapes(this.e);
  final Election e;
  @override
  Widget build(BuildContext context) => Bloc(enfants: [
        TitrePartie(tr('Calendrier'), petit: true),
        for (final (i, (p, d)) in [(Phase.candidatures, e.debutDepot), (Phase.campagne, e.finDepot), (Phase.vote, e.debutVote), (Phase.resultats, e.finVote)].indexed)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LigneEtape(i + 1, p == Phase.vote ? tr('Vote') : p.nom, fait: e.phase.index > p.index || e.phase == Phase.resultats, ici: e.phase == p && p != Phase.resultats),
            Padding(padding: const EdgeInsetsDirectional.only(start: 40), child: Text(quand(d), style: Textes.caption.copyWith(color: context.c.ink3))),
          ]),
      ]);
}

/// Photo ronde du candidat, ou ses initiales.
class PhotoCandidat extends StatelessWidget {
  const PhotoCandidat(this.election, this.x, {super.key, this.taille = 48});
  final String election;
  final Candidat x;
  final double taille;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final initiales = ColoredBox(color: c.wash, child: Center(child: Text(x.initiales, style: Textes.label.copyWith(color: c.action))));
    return ExcludeSemantics(child: ClipOval(child: SizedBox.square(dimension: taille, child: x.photo ? ImageServeur('/elections/$election/candidats/${x.id}/photo/', largeur: 400, defaut: initiales) : initiales)));
  }
}

class LigneCandidat extends StatelessWidget {
  const LigneCandidat(this.election, this.x, {super.key, required this.action, this.choisi});
  final String election;
  final Candidat x;
  final VoidCallback action;

  /// Sur le bulletin : coché ou non. null : simple fiche.
  final bool? choisi;
  @override
  Widget build(BuildContext context) {
    final c = context.c, on = choisi ?? false;
    return Semantics(
        button: true,
        checked: choisi,
        child: Material(
            color: on ? c.wash : c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: on ? c.brandIndigo : c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      PhotoCandidat(election, x),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                        if (x.slogan.isNotEmpty) Text('« ${x.slogan} »', style: context.corps.copyWith(color: c.ink2)),
                        if (choisi == null && x.universite.isNotEmpty) Text(x.universite, style: Textes.caption.copyWith(color: c.ink3)),
                      ])),
                      const SizedBox(width: 8),
                      if (on) Icone('check', couleur: c.action) else if (choisi == null) const Chevron(),
                    ])))));
  }
}

class _EcranCandidat extends ConsumerWidget {
  const _EcranCandidat(this.election, this.x, this.poste);
  final String election;
  final Candidat x;
  final Poste poste;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c, promo = ref.watch(referenceProvider).value?.promotions.where((p) => p.valeur == x.promotion).firstOrNull?.nom ?? x.promotion;
    return Ecran(barre: Barre(tr('Candidat'), retour: () => Navigator.pop(context)), ecart: 16, enfants: [
      Center(child: PhotoCandidat(election, x, taille: 128)),
      TitreEcran(x.nom, texte: [poste.titre, if (x.universite.isNotEmpty) x.universite, if (promo.isNotEmpty) promo].join(' · ')),
      if (x.slogan.isNotEmpty) Text('« ${x.slogan} »', style: Textes.subtitle.copyWith(color: c.action)),
      if (x.video.isNotEmpty) Bouton(tr('Regarder son discours'), icone: 'play', genre: Genre.secondaire, action: () => _dehors(context, 'https://www.youtube.com/watch?v=${x.video}')),
      TitrePartie(tr('Programme')),
      for (final l in x.programme) Text(l, style: context.corps.copyWith(color: c.ink)),
    ]);
  }
}

class _Enrolement extends ConsumerStatefulWidget {
  const _Enrolement(this.e, this.relire);
  final Election e;
  final VoidCallback relire;
  @override
  ConsumerState<_Enrolement> createState() => _EnrolementState();
}

class _EnrolementState extends ConsumerState<_Enrolement> {
  final _code = TextEditingController();
  String? _erreur;
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _envoyer(Json corps) async {
    setState(() => _erreur = null);
    try {
      await ref.read(apiProvider).post('/elections/${widget.e.id}/enrolement/', corps);
      if (mounted) dire(context, tr('Enrôlement confirmé : votre jeton de vote est prêt.'));
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
    // Même sans réponse : l'écran montre l'enrôlement si le serveur l'a enregistré.
    if (mounted) widget.relire();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, e = widget.e;
    if (!e.concerne) return Alerte(tr('Cette élection est réservée aux étudiants concernés : {x}.', {'x': tr(e.public)}));
    if (e.enrole) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
        Alerte(e.aVote ? tr('Vous avez voté. Merci !') : e.phase == Phase.vote ? tr('Vous êtes enrôlé(e) : le vote est ouvert.') : e.phase == Phase.resultats ? tr('Vous étiez enrôlé(e) pour ce vote.') : tr('Vous êtes enrôlé(e). Le vote ouvre le {x}.', {'x': isole(quand(e.debutVote))}), ton: Ton.ok),
        if (e.jeton.isNotEmpty && !e.aVote) _Jeton(e, widget.relire),
      ]);
    }
    if (e.phase == Phase.resultats) return Alerte(tr('Le vote est clos.'));
    if (!e.inscriptionValidee) return Alerte(tr('Votre inscription STEP-Up doit d’abord être validée par la Coordination.'), ton: Ton.attente);
    return Bloc(enfants: [
      TitrePartie(tr('S’enrôler comme électeur')),
      Text(tr('L’enrôlement vous inscrit sur la liste électorale et vous donne un jeton de vote personnel, à usage unique.'), style: context.corps.copyWith(color: c.ink2)),
      if (e.gratuite) ...[
        if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
        Bouton(tr('M’enrôler gratuitement'), action: () => _envoyer(const {})),
      ] else ...[
        Champ(tr('Code d’enrôlement acheté'), controle: _code, indice: 'ENR-XXXX-XXXX', icone: 'key', capitales: TextCapitalization.characters, action: TextInputAction.done, erreur: _erreur),
        Bouton(tr('Valider mon code'), action: () => _code.text.trim().isEmpty ? setState(() => _erreur = tr('Saisissez votre code d’enrôlement.')) : _envoyer({'code': _code.text.trim().toUpperCase()})),
        if (e.codePaiement.isNotEmpty)
          Bouton(tr('Payer en ligne · {m}', {'m': e.prix}), genre: Genre.secondaire, icone: 'card', action: () async {
            await context.push('${R.payer(e.codePaiement)}?retour=1');
            if (mounted) widget.relire();
          }),
      ],
    ]);
  }
}

/// Jeton de vote : caché, montré à la demande, puis effacé du serveur quand la personne dit l'avoir noté.
class _Jeton extends ConsumerStatefulWidget {
  const _Jeton(this.e, this.relire);
  final Election e;
  final VoidCallback relire;
  @override
  ConsumerState<_Jeton> createState() => _JetonState();
}

class _JetonState extends ConsumerState<_Jeton> {
  bool _visible = false;

  Future<void> _note() async {
    if (!await confirmer(context, titre: tr('Avez-vous bien noté votre jeton ?'), texte: tr('Il ne sera plus affiché. Sans lui, vous ne pourrez pas voter avant d’en demander un nouveau à la Coordination.'), oui: tr('Oui, je l’ai noté'))) return;
    try {
      await ref.read(apiProvider).post('/elections/${widget.e.id}/jeton/');
      if (mounted) widget.relire();
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Bloc(accent: true, enfants: [
      TitrePartie(tr('Votre jeton de vote'), petit: true),
      Text(_visible ? widget.e.jeton : 'VOTE-••••-••••', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 20, height: 28 / 20, color: c.ink)),
      Text(tr('Il sert une seule fois, pour valider votre vote. Notez-le et ne le donnez à personne. En cas de perte, la Coordination peut en émettre un nouveau tant que vous n’avez pas voté.'), style: context.corps.copyWith(color: c.ink2)),
      if (!_visible)
        Bouton(tr('Afficher mon jeton'), icone: 'eye', action: () => setState(() => _visible = true))
      else ...[
        Bouton(tr('J’ai noté mon jeton'), action: _note),
        Bouton(tr('Copier'), genre: Genre.discret, action: () async {
          await Clipboard.setData(ClipboardData(text: widget.e.jeton));
          if (context.mounted) dire(context, tr('Jeton copié'));
        }),
      ],
    ]);
  }
}
