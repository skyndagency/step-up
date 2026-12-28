import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/partage.dart';
import '../../design/theme.dart';
import '../agenda/rendez_vous.dart' show fichierAgenda;
import '../moderation/moderation.dart';
import 'actualites.dart';
import 'ecran_rediger.dart';

/// Une actualité en entier : sondage, « j'aime », commentaires et partage.
class EcranActualite extends ConsumerStatefulWidget {
  const EcranActualite(this.id, {super.key});
  final int id;
  @override
  ConsumerState<EcranActualite> createState() => _EcranActualiteState();
}

class _EcranActualiteState extends ConsumerState<EcranActualite> {
  bool _vue = false, _aime = false, _gere = false;

  Future<void> _agir(String action, [List<Object> r = const []]) => ref.read(actualitesProvider.notifier).agir(widget.id, action, r);

  Future<void> _aimer(Actualite n) async {
    if (_aime) return;
    setState(() => _aime = true);
    try {
      await _agir(n.aimee ? 'unlike' : 'like');
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    } finally {
      if (mounted) setState(() => _aime = false);
    }
  }

  /// L'actualité telle que le serveur la connaît à l'instant. null : supprimée.
  Future<Actualite?> _relue() async => [for (final x in liste((await ref.read(apiProvider).get('/news/sync/') as Json)['news'])) Actualite(x)].where((x) => x.id == widget.id).firstOrNull;

  Future<bool> _gerer(Future<void> Function() action, String dit) async {
    final k = ProviderScope.containerOf(context, listen: false);
    setState(() => _gere = true);
    try {
      await action();
      k.invalidate(actualitesProvider);
      if (mounted) dire(context, dit);
      return true;
    } on ErreurApi catch (e) {
      k.invalidate(actualitesProvider);
      if (mounted) dire(context, messageErreur(e));
      return false;
    } finally {
      if (mounted) setState(() => _gere = false);
    }
  }

  /// Un serveur plus ancien inverse l'état à chaque envoi : on n'envoie que si l'état n'est pas déjà celui voulu.
  Future<void> _mettreUne(bool voulue) => _gerer(() async {
        Future<bool> faite() async => (await _relue())?.une == voulue;
        if (!await faite()) await envoyer(() => ref.read(apiProvider).post('/news/${widget.id}/', {'action': 'feature', 'value': voulue}), fait: faite);
      }, voulue ? tr('Actualité mise à la une.') : tr('Actualité retirée de la une.'));

  Future<void> _supprimer(Actualite n) async {
    if (!await confirmer(context, titre: tr('Supprimer cette actualité ?'), texte: tr('« {x} » disparaît pour tout le monde, avec ses commentaires et ses réponses. Cette action est définitive.', {'x': isole(n.titre)}), oui: tr('Supprimer'), danger: true) || !mounted) return;
    if (await _gerer(() => envoyer(() => ref.read(apiProvider).supprimer('/news/${n.id}/'), fait: () async => await _relue() == null), tr('Actualité supprimée.')) && mounted) context.canPop() ? fermer(context) : context.go(R.accueil);
  }

  /// Le site ne donne que le jour : l'événement occupe la journée.
  Future<void> _agenda(Actualite n, DateTime d) async {
    final debut = DateTime(d.year, d.month, d.day), fin = DateTime(d.year, d.month, d.day + 1);
    try {
      await ajouterAgenda(titre: n.titre, debut: debut, fin: fin, lieu: n.lieuEvenement, note: 'STEP-Up', ics: fichierAgenda(id: 'actualite-${n.id}', titre: n.titre, debut: debut, fin: fin, lieu: n.lieuEvenement, note: 'STEP-Up'));
    } catch (_) {
      if (mounted) dire(context, tr('L’agenda n’a pas pu être ouvert.'));
    }
  }

  List<Widget> _gestion(Actualite n) {
    final u = ref.watch(moiProvider);
    if (u == null) return const [];
    final boutons = [
      if (modifiable(u, n)) Bouton(tr('Modifier'), icone: 'pen', petit: true, genre: Genre.secondaire, action: _gere ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranRediger(n: n)))),
      if (redige(u, 'coord.news.feature') && !n.brouillon) Bouton(n.une ? tr('Retirer de la une') : tr('Mettre à la une'), petit: true, genre: Genre.secondaire, action: _gere ? null : () => _mettreUne(!n.une)),
      if (redige(u, 'coord.news.delete')) Bouton(tr('Supprimer'), icone: 'trash', petit: true, genre: Genre.discret, action: _gere ? null : () => _supprimer(n)),
    ];
    if (boutons.isEmpty) return const [];
    return [
      Bloc(enfants: [
        TitrePartie(tr('Gestion'), petit: true),
        if (!n.brouillon) Text(tr('{n} lecture(s) · {p} partage(s)', {'n': n.lectures, 'p': n.partages}), style: Textes.caption.copyWith(color: context.c.ink3)),
        Wrap(spacing: 8, runSpacing: 8, children: boutons),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final etat = ref.watch(actualitesProvider), n = etat.value?.where((x) => x.id == widget.id).firstOrNull;
    if (n != null && !_vue) {
      _vue = true;
      if (!n.vue && !n.brouillon) WidgetsBinding.instance.addPostFrameCallback((_) => _agir('view').ignore());
    }
    return EcranCharge<List<Actualite>>(
        etat: etat,
        titre: n?.nomCategorie ?? tr('Actualité'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(commentairesProvider(widget.id));
          return ref.refresh(actualitesProvider.future);
        },
        enfants: (toutes) {
          if (n == null) return [EtatVide(icone: 'news', titre: tr('Actualité introuvable'), texte: tr('Elle a peut-être été retirée.'))];
          final c = context.c;
          return [
            if (n.brouillon) Alerte(tr('Brouillon : seule la Coordination voit cette actualité.'), ton: Ton.attente),
            ..._gestion(n),
            if (n.couverture) ClipRRect(borderRadius: rayon, child: AspectRatio(aspectRatio: 16 / 9, child: ImageServeur('/news/${n.id}/cover/', defaut: ColoredBox(color: c.wash)))),
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [TitreEcran(n.titre), Text(
                  [
                    if (n.auteur.isNotEmpty) tr('Par {x}', {'x': isole(n.auteur)}),
                    if (n.date.isNotEmpty) jour(lireDate(n.date)),
                    if (n.date.isNotEmpty && jour(lireDate(n.modifieeLe)) != jour(lireDate(n.date)) && n.modifieeLe.compareTo(n.date) > 0) tr('mis à jour le {x}', {'x': jour(lireDate(n.modifieeLe))}),
                    tr('{n} min de lecture', {'n': n.minutes}),
                  ].join(' · '),
                  style: Textes.caption.copyWith(color: c.ink3))]),
            if (n.dateEvenement.isNotEmpty || n.lieuEvenement.isNotEmpty)
              Recu([if (n.dateEvenement.isNotEmpty) (tr('Date'), jour(lireDate(n.dateEvenement)).isEmpty ? n.dateEvenement : jour(lireDate(n.dateEvenement))), if (n.lieuEvenement.isNotEmpty) (tr('Lieu'), n.lieuEvenement)]),
            if (lireDate(n.dateEvenement) case final d?) Bouton(tr('Ajouter à mon agenda'), icone: 'pulse', petit: true, genre: Genre.secondaire, action: () => _agenda(n, d)),
            if (n.resume.isNotEmpty && !n.corps.startsWith(n.resume)) Text(n.resume, style: Textes.subtitle.copyWith(color: c.ink2)),
            if (n.corps.isNotEmpty) SelectionArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [for (final p in n.corps.split(RegExp(r'\n+'))) if (p.trim().isNotEmpty) Text(p.trim(), style: context.corps.copyWith(color: c.ink))])),
            if (n.sondage case final s?) _Sondage(s, voter: (r) => _agir('vote', r)),
            if (!n.brouillon) Row(spacing: 8, children: [
              Expanded(child: Semantics(selected: n.aimee, child: Bouton(n.aimes == 0 ? tr('J’aime') : tr('J’aime · {n}', {'n': n.aimes}), icone: 'heart', petit: true, genre: n.aimee ? Genre.principal : Genre.secondaire, action: _aime ? null : () => _aimer(n)))),
              Expanded(child: Bouton(tr('Partager'), icone: 'share', petit: true, genre: Genre.secondaire, action: () => partager(context, ref, genre: 'actualite', cible: '${n.id}', titre: n.titre))),
            ]),
            if (!n.brouillon) _Commentaires(n.id),
            if (aLireAussi(n, toutes) case final l when l.isNotEmpty) ...[
              TitrePartie(tr('À lire aussi')),
              for (final x in l) Rangee(key: ValueKey('l${x.id}'), icone: 'news', titre: x.titre, detail: [x.nomCategorie, if (x.date.isNotEmpty) jour(lireDate(x.date))].join(' · '), action: () => context.push(R.actualite('${x.id}'))),
            ],
          ];
        });
  }
}

/// Trois autres actualités publiées, celles du même thème d'abord.
List<Actualite> aLireAussi(Actualite n, List<Actualite> toutes) {
  final l = [for (final x in toutes) if (x.id != n.id && !x.brouillon) x];
  return [for (final x in l) if (x.categorie == n.categorie) x, for (final x in l) if (x.categorie != n.categorie) x].take(3).toList();
}

class _Sondage extends StatefulWidget {
  const _Sondage(this.s, {required this.voter});
  final Sondage s;
  final Future<void> Function(List<Object>) voter;
  @override
  State<_Sondage> createState() => _SondageState();
}

class _SondageState extends State<_Sondage> {
  final _choix = <Object>{};
  String? _erreur;

  Future<void> _envoyer() async {
    if (_choix.isEmpty) return setState(() => _erreur = tr('Choisissez une réponse.'));
    setState(() => _erreur = null);
    try {
      await widget.voter(_choix.toList());
      if (mounted) dire(context, tr('Merci pour votre réponse.'));
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = widget.s;
    return Bloc(accent: true, enfants: [
      Text([s.multiple ? tr('Plusieurs réponses possibles') : tr('Une seule réponse'), if (s.clos) tr('Sondage clos') else if (s.cloture.isNotEmpty) tr('Clôture : {x}', {'x': moment(s.cloture)})].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
      if (s.resultats)
        for (final o in s.options) _Resultat(texte(o['label']), nombre(o['pct']), mien: s.miens.contains(o['id']))
      else
        for (final o in s.options)
          Rangee(
              icone: 'vote',
              titre: texte(o['label']),
              choisie: _choix.contains(o['id']),
              action: s.clos
                  ? null
                  : () => setState(() {
                        final id = o['id'] as Object;
                        _erreur = null;
                        if (_choix.remove(id)) return;
                        if (!s.multiple) _choix.clear();
                        _choix.add(id);
                      })),
      Text([tr('{n} participant(s)', {'n': s.votants}), if (s.repondu) tr('vous avez répondu')].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
      if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
      if (!s.resultats && !s.clos && !s.repondu) Bouton(tr('Voter'), icone: 'vote', action: _envoyer),
    ]);
  }
}

class _Resultat extends StatelessWidget {
  const _Resultat(this.libelle, this.part, {required this.mien});
  final String libelle;
  final int part;
  final bool mien;
  @override
  Widget build(BuildContext context) => Jauge(libelle: libelle, valeur: '$part\u00a0%', part: part / 100, forte: mien);
}

class _Commentaires extends ConsumerStatefulWidget {
  const _Commentaires(this.id);
  final int id;
  @override
  ConsumerState<_Commentaires> createState() => _CommentairesState();
}

class _CommentairesState extends ConsumerState<_Commentaires> {
  final _t = TextEditingController();
  String? _erreur;
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _relire() {
    ref.invalidate(commentairesProvider(widget.id));
    ref.read(actualitesProvider.notifier).actualiser().ignore();
  }

  Future<void> _publier() async {
    final corps = _t.text.trim();
    if (corps.length < 2) return setState(() => _erreur = tr('Écrivez votre commentaire.'));
    setState(() => _erreur = null);
    final avant = {for (final x in ref.read(commentairesProvider(widget.id)).value ?? const <Json>[]) x['id']};
    try {
      await ref.read(apiProvider).post('/news/${widget.id}/comments/', {'body': corps});
    } on ErreurApi catch (e) {
      // Sans réponse : le commentaire est peut-être déjà publié. On regarde avant de proposer un second envoi.
      var publie = false;
      if (e.reseau || e.code >= 500) {
        try {
          final l = await ref.refresh(commentairesProvider(widget.id).future);
          publie = l.any((x) => !avant.contains(x['id']) && x['can_delete'] == true && texte(x['body']) == corps.replaceAll(RegExp(r'\s+'), ' '));
        } catch (_) {
          // Toujours pas de réponse : la saisie reste en place.
        }
      }
      if (!publie) {
        if (mounted) setState(() => _erreur = messageErreur(e));
        return;
      }
    }
    if (!mounted) return;
    _t.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    _relire();
    dire(context, tr('Commentaire publié.'));
  }

  Future<void> _retirer(Json x) async {
    if (!await confirmer(context, titre: tr('Retirer ce commentaire ?'), texte: texte(x['body']), oui: tr('Retirer'), danger: true)) return;
    try {
      await ref.read(apiProvider).supprimer('/news/${widget.id}/comments/${x['id']}/');
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) _relire();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, e = ref.watch(commentairesProvider(widget.id)), l = e.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      TitrePartie(l == null || l.isEmpty ? tr('Commentaires') : tr('Commentaires ({n})', {'n': l.length})),
      Champ(tr('Votre commentaire'), controle: _t, lignes: 2, max: 1000, action: TextInputAction.newline, capitales: TextCapitalization.sentences, erreur: _erreur),
      Bouton(tr('Publier'), petit: true, genre: Genre.secondaire, action: _publier),
      if (l == null && e.hasError)
        Alerte(messageErreur(e.error), ton: Ton.erreur)
      else if (l == null)
        const Squelette(hauteur: 80)
      else if (l.isEmpty)
        Text(tr('Aucun commentaire pour le moment.'), style: context.corps.copyWith(color: c.ink3)),
      for (final x in l ?? const <Json>[])
        Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(texte(x['author']), style: Textes.bodyStrong.copyWith(color: c.ink)),
            if (x['role'] == 'coordination') Etiquette(tr('Coordination')),
          ]),
          Text(texte(x['body']), style: context.corps.copyWith(color: c.ink2)),
          Row(children: [
            Expanded(child: Text(moment(x['created_at']), style: Textes.caption.copyWith(color: c.ink3))),
            if (x['can_delete'] == true) Lien(tr('Retirer'), action: () => _retirer(x)),
          ]),
          if (x['mine'] == false)
            Wrap(spacing: 20, children: [
              Lien(tr('Signaler'), action: () async {
                if (await signaler(context, Contenu.commentaire, nombre(x['id']), auteur: texte(x['author']), blocable: x['role'] != 'coordination') && mounted) _relire();
              }),
              if (x['role'] != 'coordination')
                Lien(tr('Bloquer'), action: () async {
                  if (await bloquer(context, ref, Contenu.commentaire, nombre(x['id']), texte(x['author'])) && mounted) _relire();
                }),
            ]),
        ]),
    ]);
  }
}
