import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../moderation/moderation.dart';
import 'auditoire.dart';
import 'durees.dart';
import 'lecteurs.dart';

/// Couleurs des post-it du site : papier clair, encre foncée, dans les deux modes.
const couleursPostit = {'jaune': Color(0xFFFFF3B8), 'rose': Color(0xFFFFDDE6), 'vert': Color(0xFFD9F2E1), 'bleu': Color(0xFFD9E8FF), 'lilas': Color(0xFFE8E0FF)};

/// Classement des communiqués, avec leur icône (backend/auditoires/models.py, CATEGORIES).
Map<String, (String, String)> categories() => {
      'annonce': (tr('Annonces'), 'bell'),
      'horaire': (tr('Horaires'), 'clock'),
      'cours': (tr('Cours'), 'book'),
      'tp': (tr('Travaux pratiques'), 'pen'),
      'examen': (tr('Examens et interrogations'), 'check'),
      'frais': (tr('Frais et cotisations'), 'card'),
      'vie': (tr('Vie de la promotion'), 'users'),
    };

/// Communiqués : à l'affiche (à lire, épinglés, autres), puis les archives rangées par date.
class TableauCommuniques extends ConsumerStatefulWidget {
  const TableauCommuniques(this.gere, {super.key});
  final bool gere;
  @override
  ConsumerState<TableauCommuniques> createState() => _TableauState();
}

class _TableauState extends ConsumerState<TableauCommuniques> {
  final _q = TextEditingController();
  bool _archives = false;
  String _cat = '';
  late final Timer _horloge;

  @override
  void initState() {
    super.initState();
    _horloge = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      // La durée d'un post-it vient de finir : il passe aux archives sous les yeux du lecteur.
      if (ref.read(communiquesProvider).value?.tous.any((x) => x.fini) ?? false) {
        ref.invalidate(communiquesProvider);
        ref.invalidate(archivesProvider);
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _horloge.cancel();
    _q.dispose();
    super.dispose();
  }

  List<(String, List<Communique>)> _groupes(List<Communique> l) {
    if (!_archives) {
      return [
        (tr('À lire'), [for (final x in l) if (!x.lu && !x.mien) x]),
        (tr('Épinglés'), [for (final x in l) if (x.epingle && (x.lu || x.mien)) x]),
        (tr('Autres communiqués'), [for (final x in l) if (!x.epingle && (x.lu || x.mien)) x]),
      ];
    }
    final t = DateTime.now(), minuit = DateTime(t.year, t.month, t.day);
    int rang(Communique x) {
      final d = lireDate(x.archive);
      return d == null || d.isBefore(minuit.subtract(const Duration(days: 31))) ? 3 : d.isBefore(minuit.subtract(const Duration(days: 7))) ? 2 : d.isBefore(minuit) ? 1 : 0;
    }

    return [for (final (i, n) in [tr('Aujourd’hui'), tr('Cette semaine'), tr('Ce mois-ci'), tr('Plus tôt')].indexed) (n, [for (final x in l) if (rang(x) == i) x])];
  }

  @override
  Widget build(BuildContext context) {
    final p = _archives ? archivesProvider : communiquesProvider, e = ref.watch(p), l = e.value, affiche = ref.watch(communiquesProvider).value;
    final tous = l?.tous ?? const <Communique>[], noms = categories();
    final presentes = [for (final k in noms.keys) if (tous.any((x) => x.categorie == k)) k];
    final vus = [for (final x in tous) if ((_cat.isEmpty || x.categorie == _cat) && trouve(_q.text, [x.titre, x.contenu, x.auteur])) x];
    var rang = 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      ChoixSegments(
          options: {'a': '${tr('À l’affiche')}${affiche == null ? '' : ' (${affiche.tous.length})'}', 'b': '${tr('Archives')}${affiche == null ? '' : ' (${affiche.archives})'}'},
          valeur: _archives ? 'b' : 'a',
          change: (v) => setState(() {
                _archives = v == 'b';
                _cat = '';
              })),
      if (presentes.length > 1) Filtres(options: {'': '${tr('Tout')} (${tous.length})', for (final k in presentes) k: '${noms[k]!.$1} (${tous.where((x) => x.categorie == k).length})'}, valeur: _cat, change: (v) => setState(() => _cat = v)),
      if (tous.length > 4) Champ(tr('Rechercher un communiqué'), controle: _q, icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
      if (l == null && e.hasError) ...[
        Alerte(messageErreur(e.error), ton: Ton.erreur),
        Bouton(tr('Réessayer'), genre: Genre.secondaire, action: () => ref.invalidate(p)),
      ] else if (l == null)
        const Squelette(hauteur: 160)
      else if (tous.isEmpty)
        EtatVide(
            icone: _archives ? 'inbox' : 'board',
            titre: _archives ? tr('Aucune archive') : tr('Rien à l’affiche'),
            texte: _archives
                ? tr('Un post-it arrive ici à la fin de sa durée d’affichage. Rien n’est supprimé.')
                : widget.gere
                    ? tr('Publiez un post-it ou un fichier pour votre promotion.')
                    : tr('Les communiqués de votre CP s’affichent ici. Les anciens sont dans les archives.'))
      else if (vus.isEmpty)
        EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Aucun communiqué ne correspond à votre recherche.')),
      for (final g in _groupes(vus))
        if (g.$2.isNotEmpty) ...[
          TitreGroupe(g.$1, g.$2.length),
          for (final x in g.$2) _Arrivee(rang++, key: ValueKey(x.id), child: _Carte(x, widget.gere)),
        ],
    ]);
  }
}

/// Les cartes arrivent l'une après l'autre. Sans mouvement si le téléphone le demande.
class _Arrivee extends StatelessWidget {
  const _Arrivee(this.rang, {super.key, required this.child});
  final int rang;
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 260 + 50 * rang.clamp(0, 6)),
          curve: Curves.easeOutCubic,
          builder: (_, v, w) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: w)),
          child: child);
}

class _Carte extends ConsumerStatefulWidget {
  const _Carte(this.x, this.gere);
  final Communique x;
  final bool gere;
  @override
  ConsumerState<_Carte> createState() => _CarteState();
}

class _CarteState extends ConsumerState<_Carte> {
  @override
  void initState() {
    super.initState();
    // Un post-it se lit en l'affichant ; un fichier, en l'ouvrant.
    if (widget.x.postit && !widget.x.lu) ref.read(apiProvider).post(widget.x.chemin).then<void>((_) {}, onError: (_) {});
  }

  Future<void> _ouvrir() async {
    final x = widget.x;
    await ouvrirFichier(context, ref, chemin: x.chemin, titre: x.titre, nom: x.fichier, pdf: x.pdf);
    if (mounted) ref.invalidate(communiquesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    // Le post-it garde son papier clair, même la nuit.
    return x.postit ? Theme(data: theme(Brightness.light), child: Builder(builder: (context) => _dessin(context, couleursPostit[x.couleur] ?? couleursPostit['jaune']!))) : _dessin(context, context.c.surface);
  }

  Widget _dessin(BuildContext context, Color fond) {
    final x = widget.x, c = context.c, cat = categories()[x.categorie] ?? categories()['annonce']!, nouveau = !x.lu && !x.mien, fin = x.archive.isEmpty ? lireDate(x.expire) : null, debut = lireDate(x.date);
    final reste = fin?.difference(DateTime.now()), vite = reste != null && reste.inMinutes < 60;
    final part = reste == null || debut == null ? 0.0 : (reste.inSeconds / fin!.difference(debut).inSeconds.clamp(1, 1 << 31)).clamp(0.0, 1.0);
    final encart = Textes.caption.copyWith(color: c.ink2);
    return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: fond, borderRadius: rayon, border: Border.all(color: nouveau ? c.brandIndigo : c.line, width: nouveau ? 1.5 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (nouveau) Etiquette(tr('Nouveau')),
                  _Repere(cat.$2, cat.$1, c.action),
                  if (x.epingle) Semantics(label: tr('Épinglé'), child: Icone('star', taille: 16, couleur: c.action)),
                  if (x.archive.isNotEmpty) Text(tr('Archivé le {x}', {'x': jour(lireDate(x.archive))}), style: encart)
                  else if (reste != null) _Repere('clock', tr('encore {x}', {'x': dureeCourte(reste)}), vite ? c.err : c.ink2),
                ]),
                if (x.titre.isNotEmpty) Text(x.titre, style: Textes.subtitle.copyWith(color: c.ink)),
                if (x.contenu.isNotEmpty) Text(x.contenu, style: context.corps.copyWith(fontSize: 16, height: 1.5, color: c.ink)),
                if (!x.postit) Rangee(icone: x.pdf ? 'cv' : 'image', titre: x.pdf ? tr('Ouvrir le PDF') : tr('Voir l’image'), detail: poids(x.taille), action: _ouvrir),
                Signes(x, gere: widget.gere),
                Text([x.auteur, moment(x.date)].where((s) => s.isNotEmpty).join(' · '), style: encart),
                if (widget.gere) _Actions(x) else Align(alignment: AlignmentDirectional.centerStart, child: Lien(tr('Signaler'), action: () => signaler(context, Contenu.communique, x.id, auteur: x.auteur))),
              ])),
          // Le temps d'affichage qui reste, d'un coup d'œil.
          if (reste != null) Align(alignment: AlignmentDirectional.centerStart, child: FractionallySizedBox(widthFactor: part, child: ColoredBox(color: vite ? c.err : c.brandIndigo, child: const SizedBox(height: 4)))),
        ]));
  }
}

/// Icône et mot sur la première ligne d'une carte.
class _Repere extends StatelessWidget {
  const _Repere(this.icone, this.nom, this.couleur);
  final String icone, nom;
  final Color couleur;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Icone(icone, taille: 16, couleur: couleur), Flexible(child: Text(nom, style: Textes.caption.copyWith(color: couleur)))]);
}

/// Actions du CP sur un communiqué. Une seule à la fois : « Épingler » touché deux fois s'annulerait.
class _Actions extends ConsumerStatefulWidget {
  const _Actions(this.x);
  final Communique x;
  @override
  ConsumerState<_Actions> createState() => _ActionsState();
}

class _ActionsState extends ConsumerState<_Actions> {
  bool _occupe = false;

  Future<void> _faire(Future<void> Function() f, String fait) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    try {
      await f();
      if (mounted) dire(context, fait);
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    try {
      if (mounted) {
        ref.invalidate(communiquesProvider);
        ref.invalidate(archivesProvider);
        await ref.read(communiquesProvider.future);
      }
    } catch (_) {
      // La liste montre déjà la panne.
    }
    if (mounted) setState(() => _occupe = false);
  }

  Future<void> _remettre() async {
    final m = await showModalBottomSheet<int>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _Remettre());
    if (m != null && mounted) await _faire(() => ref.read(apiProvider).post(widget.x.chemin, {'action': 'restore', 'duree': m}), tr('Communiqué remis à l’affiche.'));
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x, api = ref.read(apiProvider);
    return Wrap(spacing: 16, runSpacing: 4, children: [
      if (x.archive.isNotEmpty) Lien(tr('Remettre à l’affiche'), action: _occupe ? null : _remettre) else ...[
        Lien(x.epingle ? tr('Désépingler') : tr('Épingler'), action: _occupe ? null : () => _faire(() => api.post(x.chemin, {'action': 'pin'}), x.epingle ? tr('Communiqué désépinglé.') : tr('Communiqué épinglé en tête.'))),
        Lien(tr('Archiver'), action: _occupe ? null : () => _faire(() => api.post(x.chemin, {'action': 'archive'}), tr('Communiqué rangé dans les archives.'))),
      ],
      Lien(tr('Supprimer'), action: _occupe ? null : () async {
        if (await confirmer(context, titre: tr('Supprimer ce communiqué ?'), texte: tr('Il disparaît aussi des archives, pour tous les membres. Pour le garder, archivez-le.'), oui: tr('Supprimer'), danger: true)) await _faire(() => api.supprimer(x.chemin), tr('Communiqué supprimé.'));
      }),
    ]);
  }
}

class _Remettre extends StatefulWidget {
  const _Remettre();
  @override
  State<_Remettre> createState() => _RemettreState();
}

class _RemettreState extends State<_Remettre> {
  int _m = 1440;
  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
            TitrePartie(tr('Remettre à l’affiche')),
            ChoixDuree(valeur: _m, change: (v) => setState(() => _m = v)),
            Bouton(tr('Remettre à l’affiche'), action: () => Navigator.pop(context, _m)),
          ])));
}
