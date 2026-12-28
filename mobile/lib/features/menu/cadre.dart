import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart';
import '../notifications/notifications.dart';
import '../parcours/fenetre_compte.dart';
import '../scanner/ecran_scanner.dart';
import 'menus.dart';

const _largeurRail = 74.0, _largeurPanneau = 262.0;

/// Route d'un menu : la page dans le cadre de l'étudiant. Le rail reste immobile d'un menu à l'autre, donc sans glissement.
GoRoute routeMenu(String lieu, Widget page) => GoRoute(
    path: lieu,
    pageBuilder: (context, e) {
      final etudiant = ProviderScope.containerOf(context, listen: false).read(moiProvider)?.etudiant ?? false;
      return etudiant ? NoTransitionPage<void>(key: e.pageKey, name: lieu, child: Cadre(lieu, child: page)) : MaterialPage<void>(key: e.pageKey, name: lieu, child: page);
    });

/// Menu à gauche de l'étudiant : un rail de rubriques, et un panneau qui sort avec les menus de la rubrique touchée.
/// Les écrans ouverts depuis une page (une offre, un formulaire) couvrent le rail et prennent toute la largeur.
class Cadre extends ConsumerStatefulWidget {
  const Cadre(this.lieu, {super.key, required this.child});
  final String lieu;
  final Widget child;
  @override
  ConsumerState<Cadre> createState() => _CadreState();
}

class _CadreState extends ConsumerState<Cadre> {
  /// Menu demandé pendant qu'une page enregistre ou demande confirmation avant de se fermer.
  Menu? _voulu;

  Future<void> _rubrique(List<Rubrique> l, int i) async {
    if (i == 0) return _aller(l.first.menus.first);
    final m = await showGeneralDialog<Menu>(
        context: context,
        barrierDismissible: true,
        barrierLabel: tr('Fermer le menu'),
        barrierColor: context.c.scrim,
        transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
        pageBuilder: (_, a, _) => _Ouvert(i, widget.lieu, a));
    if (m != null && mounted) await _aller(m);
  }

  Future<void> _aller(Menu m) async {
    if (m.lieu == widget.lieu) return;
    final u = ref.read(moiProvider), routeur = GoRouter.of(context), route = ModalRoute.of(context);
    if (u == null) return;
    if (!m.libre && !u.inscrit) return _expliquer(m);
    var lieu = m.lieu;
    if (lieu == R.carte && !(ref.read(carteProvider).value?.carte?.payee ?? false)) {
      // Pas encore payée : l'accueil montre l'aperçu à régler, ou l'étape qui manque.
      if (ref.read(carteProvider).value?.carte == null) dire(context, tr('Votre carte s’affiche à l’accueil dès le dépôt de votre dossier Cohorte.'));
      lieu = R.accueil;
      if (widget.lieu == lieu) return;
    }
    void partir({required bool remplacer}) {
      if (lieu == R.accueil) return routeur.go(lieu);
      remplacer ? routeur.pushReplacement<void>(lieu) : routeur.push<void>(lieu);
    }

    if (route != null && route.popDisposition == RoutePopDisposition.doNotPop) {
      // La page a sa propre sortie (enregistrer, confirmer) : on la laisse faire, puis on ouvre le menu demandé.
      _voulu = m;
      route.popped.then((_) => Future(() {
            if (_voulu == m) partir(remplacer: false);
          }));
      await Navigator.of(context).maybePop();
      return;
    }
    partir(remplacer: widget.lieu != R.accueil);
  }

  Future<void> _expliquer(Menu m) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (x) => SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                Row(spacing: 12, children: [Icone('lock', couleur: x.c.action), Expanded(child: Semantics(header: true, child: Text(m.nom, style: Textes.title.copyWith(color: x.c.ink))))]),
                Text(_texteFerme(), style: x.corps.copyWith(color: x.c.ink2)),
                Bouton(tr('Compris'), action: () => Navigator.pop(x)),
              ]))));

  String _texteFerme() => ref.read(moiProvider)?.inscription == 'refusee'
      ? tr('Ce menu s’ouvrira quand votre inscription sera validée. Corrigez d’abord votre profil depuis l’accueil.')
      : tr('Ce menu s’ouvrira dès que votre inscription sera validée. Vous recevrez une notification.');

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null || !u.etudiant) return widget.child;
    final l = rubriquesMenu(), rtl = Directionality.of(context) == TextDirection.rtl;
    final (actif, menu) = situer(l, widget.lieu);
    final page = menu.libre || u.inscrit
        ? widget.child
        : Scaffold(appBar: Barre(menu.nom), body: SafeArea(child: EtatVide(icone: 'lock', ton: Ton.attente, titre: tr('Menu pas encore ouvert'), texte: _texteFerme())));
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Rail(l, actif, u, choisir: (i) => _rubrique(l, i)),
      Expanded(
          child: MediaQuery.removePadding(
              context: context,
              removeLeft: !rtl,
              removeRight: rtl,
              child: Listener(
                  // La personne a repris la page : le menu demandé avant ne s'ouvrira plus tout seul.
                  onPointerDown: (_) => _voulu = null,
                  child: DansCadre(cloche: const Cloche(), child: page)))),
    ]);
  }
}

class _Rail extends StatelessWidget {
  const _Rail(this.rubriques, this.actif, this.moi, {required this.choisir});
  final List<Rubrique> rubriques;
  final int actif;
  final Utilisateur moi;
  final ValueChanged<int> choisir;

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = MediaQuery.paddingOf(context), bord = Directionality.of(context) == TextDirection.rtl ? p.right : p.left;
    final initiales = [moi.prenom, moi.nom].map((x) => x.trim()).where((x) => x.isNotEmpty).map((x) => x.characters.first.toUpperCase()).join();
    return Material(
        // La barre d'état garde le fond des pages : l'heure y reste lisible.
        color: c.surfaceMuted,
        child: Padding(
            padding: EdgeInsets.only(top: p.top),
            child: Container(
                width: _largeurRail + bord,
                color: c.brandIndigo,
                padding: EdgeInsetsDirectional.only(start: bord, bottom: p.bottom),
                child: Material(
                    type: MaterialType.transparency,
                    child: Column(children: [
                      const SizedBox(height: 56, child: Center(child: LogoStepUp(taille: 30, surMarque: true))),
                      Expanded(
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(spacing: 6, children: [
                                for (final (i, r) in rubriques.indexed)
                                  Semantics(
                                      button: true,
                                      selected: i == actif,
                                      label: r.nom,
                                      excludeSemantics: true,
                                      onTap: () => choisir(i),
                                      child: Material(
                                          color: i == actif ? c.onBrand : Colors.transparent,
                                          borderRadius: rayonGrand,
                                          child: InkWell(
                                              borderRadius: rayonGrand,
                                              onTap: () => choisir(i),
                                              child: SizedBox(
                                                  width: 66,
                                                  height: 60,
                                                  child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 4, children: [
                                                    Icone(r.icone, taille: 22, couleur: i == actif ? c.brandIndigo : c.onBrand),
                                                    Text(r.court, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1), style: Textes.caption.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: i == actif ? c.brandIndigo : c.onBrand)),
                                                  ]))))),
                              ]))),
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Semantics(
                              button: true,
                              label: tr('Mon compte'),
                              excludeSemantics: true,
                              onTap: () => ouvrirCompte(context),
                              child: Material(
                                  color: c.brandYellow,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () => ouvrirCompte(context),
                                      child: SizedBox.square(dimension: 48, child: Center(child: initiales.isEmpty ? Icone('user', couleur: c.brandNight) : Text(initiales, textScaler: TextScaler.noScaling, style: Textes.bodyStrong.copyWith(color: c.brandNight)))))))),
                    ])))));
  }
}

/// Menu ouvert, au-dessus de la page : le même rail, pour passer d'une rubrique à l'autre, et le panneau de ses menus.
class _Ouvert extends ConsumerStatefulWidget {
  const _Ouvert(this.depart, this.lieu, this.animation);
  final int depart;
  final String lieu;
  final Animation<double> animation;
  @override
  ConsumerState<_Ouvert> createState() => _OuvertState();
}

class _OuvertState extends ConsumerState<_Ouvert> {
  late int _i = widget.depart;

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(moiProvider), c = context.c, p = MediaQuery.paddingOf(context), rtl = Directionality.of(context) == TextDirection.rtl;
    if (u == null) return const SizedBox.shrink();
    final l = rubriquesMenu(), r = l[_i];
    return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Rail(l, _i, u, choisir: (i) {
            if (i == 0) return Navigator.pop(context, l.first.menus.first);
            i == _i ? Navigator.pop(context) : setState(() => _i = i);
          }),
          Flexible(
              child: ClipRect(
                  child: SlideTransition(
                      position: widget.animation.drive(Tween(begin: Offset(rtl ? 1 : -1, 0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))),
                      child: Material(
                          color: c.surface,
                          child: SizedBox(
                              width: _largeurPanneau,
                              child: SingleChildScrollView(
                                  padding: EdgeInsets.fromLTRB(8, p.top + 4, 8, p.bottom + 16),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
                                    Row(children: [
                                      const SizedBox(width: 12),
                                      Expanded(child: Semantics(header: true, child: Text(r.nom, style: Textes.title.copyWith(color: c.ink)))),
                                      BoutonIcone('x', libelle: tr('Fermer le menu'), action: () => Navigator.pop(context)),
                                    ]),
                                    for (final m in r.menus)
                                      if (m.lieu != R.scanner || controleDesEntrees(ref)) _Ligne(m, actif: m.lieu == widget.lieu, ferme: !m.libre && !u.inscrit),
                                  ]))))))),
        ]));
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.menu, {required this.actif, required this.ferme});
  final Menu menu;
  final bool actif, ferme;
  @override
  Widget build(BuildContext context) {
    final c = context.c, encre = actif ? c.action : ferme ? c.ink3 : c.ink;
    void choisir() => Navigator.pop(context, menu);
    return Semantics(
        button: true,
        selected: actif,
        label: ferme ? tr('{x}, pas encore ouvert', {'x': menu.nom}) : menu.nom,
        excludeSemantics: true,
        onTap: choisir,
        child: Material(
            color: actif ? c.wash : Colors.transparent,
            borderRadius: rayon,
            child: InkWell(
                borderRadius: rayon,
                onTap: choisir,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 54),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(spacing: 12, children: [
                          Icone(menu.icone, couleur: encre),
                          Expanded(child: Text(menu.nom, style: Textes.bodyStrong.copyWith(color: encre))),
                          if (ferme) Icone('lock', taille: 18, couleur: c.ink3),
                        ]))))));
  }
}

/// Cloche et compteur : ouvre la liste des notifications.
class Cloche extends ConsumerWidget {
  const Cloche({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(nonLuesProvider);
    return Semantics(
        button: true,
        label: tr('Notifications non lues : {n}', {'n': n}),
        excludeSemantics: true,
        onTap: () => context.push(R.notifications),
        child: InkResponse(
            onTap: () => context.push(R.notifications),
            child: SizedBox.square(dimension: 48, child: Stack(alignment: Alignment.center, children: [Icone('bell', couleur: context.c.ink2), if (n > 0) PositionedDirectional(top: 6, end: 4, child: Compteur(n))]))));
  }
}
