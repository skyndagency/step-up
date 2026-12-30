import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart';
import '../messages/messages.dart';
import '../notifications/notifications.dart';
import '../parcours/fenetre_compte.dart';
import '../profil/photo_profil.dart';
import '../scanner/ecran_scanner.dart';
import 'menus.dart';

/// Route d'un menu : la page dans le cadre de l'étudiant. La barre reste immobile d'un menu à l'autre, donc sans glissement.
GoRoute routeMenu(String lieu, Widget page) => GoRoute(
    path: lieu,
    pageBuilder: (context, e) {
      final etudiant = ProviderScope.containerOf(context, listen: false).read(moiProvider)?.etudiant ?? false;
      return etudiant ? NoTransitionPage<void>(key: e.pageKey, name: lieu, child: Cadre(lieu, child: page)) : MaterialPage<void>(key: e.pageKey, name: lieu, child: page);
    });

/// Sans geste pendant ce temps, la barre d'icônes se range et le tiroir se ferme.
const reposMenu = Duration(seconds: 5);

/// La petite barre d'icônes est-elle sortie ? Elle se range seule après [reposMenu] sans servir : il reste le bouton du menu.
class BarreSortie extends Notifier<({bool sortie, int usage})> {
  @override
  ({bool sortie, int usage}) build() => (sortie: true, usage: 0);

  /// Sort la barre, ou relance son temps de repos.
  void montrer() => state = (sortie: true, usage: state.usage + 1);
  void ranger() => state = (sortie: false, usage: state.usage);
}

final barreSortieProvider = NotifierProvider<BarreSortie, ({bool sortie, int usage})>(BarreSortie.new);

/// Menu de l'étudiant : un tiroir avec le nom de tous les menus, qui laisse en se fermant une petite barre d'icônes.
/// Les écrans ouverts depuis une page (une offre, un formulaire) couvrent la barre et prennent toute la largeur.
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
  Timer? _repos;

  /// Doigts posés sur la page, et liste défilée en dernier : la barre ne se range ni sous un geste, ni en faisant perdre la place.
  int _doigts = 0;
  ScrollableState? _liste;
  final _page = GlobalKey();

  @override
  void initState() {
    super.initState();
    _compter();
  }

  @override
  void dispose() {
    _repos?.cancel();
    super.dispose();
  }

  void _compter([Duration delai = reposMenu]) {
    _repos?.cancel();
    _repos = Timer(delai, () {
      // Page couverte par une autre, ou tiroir ouvert : on recompte.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return _compter();
      // Un geste est en cours sur la page : juste après.
      final l = _liste;
      if (_doigts > 0 || l != null && l.mounted && l.position.isScrollingNotifier.value) return _compter(const Duration(milliseconds: 300));
      ref.read(barreSortieProvider.notifier).ranger();
    });
  }

  /// La page change de largeur : le texte se réorganise. On remet sous les yeux ce qui y était.
  void _garderLaPlace() {
    final l = _liste, page = _page.currentContext?.findRenderObject();
    if (l == null || !l.mounted || !l.position.hasPixels || l.position.pixels <= 0 || page is! RenderBox || !page.hasSize || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final cadre = l.context.findRenderObject();
    if (cadre is! RenderBox || !cadre.attached || !cadre.hasSize) return;
    final haut = cadre.localToGlobal(Offset.zero, ancestor: page).dy;
    RenderBox? repere;
    for (var y = 12.0; y < cadre.size.height && repere == null; y += 24) {
      final touche = BoxHitTestResult();
      page.hitTest(touche, position: cadre.localToGlobal(Offset(cadre.size.width / 2, y), ancestor: page));
      for (final x in touche.path.map((e) => e.target)) {
        // Un élément entier, dont le haut est visible.
        if (x is RenderBox && x.size.height < cadre.size.height / 2 && x.localToGlobal(Offset.zero, ancestor: page).dy >= haut) {
          repere = x;
          break;
        }
      }
    }
    final r = repere;
    if (r == null) return;
    final avant = r.localToGlobal(Offset.zero, ancestor: page).dy;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !l.mounted || !r.attached || !page.attached) return;
      final ecart = r.localToGlobal(Offset.zero, ancestor: page).dy - avant, p = l.position;
      if (ecart.abs() > 1) p.jumpTo((p.pixels + ecart).clamp(p.minScrollExtent, p.maxScrollExtent));
    });
  }

  Future<void> _ouvrir() async {
    var oublie = false;
    final m = await showGeneralDialog<Menu>(
        context: context,
        barrierDismissible: true,
        barrierLabel: tr('Fermer le menu'),
        barrierColor: context.c.scrim,
        transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
        pageBuilder: (_, a, _) => _Tiroir(widget.lieu, a, oublier: () => oublie = true));
    if (!mounted) return;
    final barre = ref.read(barreSortieProvider.notifier);
    // Tiroir fermé faute de geste : la barre ne revient pas pour autant.
    oublie ? barre.ranger() : barre.montrer();
    if (m != null) await _aller(m);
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
    ref.listen(barreSortieProvider, (a, b) {
      if (a?.sortie != b.sortie && !MediaQuery.accessibleNavigationOf(context)) _garderLaPlace();
      if (b.sortie) _compter();
    });
    final u = ref.watch(moiProvider);
    if (u == null || !u.etudiant) return widget.child;
    final menu = situer(rubriquesMenu(), widget.lieu), rtl = Directionality.of(context) == TextDirection.rtl;
    // Avec un lecteur d'écran, la barre ne disparaît pas sous les doigts.
    final sortie = ref.watch(barreSortieProvider).sortie || MediaQuery.accessibleNavigationOf(context);
    final page = menu.libre || u.inscrit
        ? widget.child
        : Scaffold(appBar: Barre(menu.nom), body: SafeArea(child: EtatVide(icone: 'lock', ton: Ton.attente, titre: tr('Menu pas encore ouvert'), texte: _texteFerme())));
    final p = MediaQuery.paddingOf(context), barre = ref.read(barreSortieProvider.notifier);
    return ColoredBox(
        color: context.c.surfaceMuted,
        child: Stack(children: [
          // La page prend sa largeur en une fois ; la barre glisse par-dessus.
          Positioned.fill(
              child: Padding(
                  padding: EdgeInsetsDirectional.only(start: sortie ? _largeurBarre + (rtl ? p.right : p.left) : 0),
                  child: MediaQuery.removePadding(
                      context: context,
                      removeLeft: sortie && !rtl,
                      removeRight: sortie && rtl,
                      child: Listener(
                          key: _page,
                          onPointerDown: (_) {
                            _doigts++;
                            // La personne a repris la page : le menu demandé avant ne s'ouvrira plus tout seul.
                            _voulu = null;
                          },
                          onPointerUp: (_) => _doigts--,
                          onPointerCancel: (_) => _doigts--,
                          child: NotificationListener<ScrollNotification>(
                              onNotification: (n) {
                                if (n.metrics.axis == Axis.vertical && n.context != null) _liste = Scrollable.maybeOf(n.context!);
                                return false;
                              },
                              child: DansCadre(cloche: const Cloche(), menu: sortie ? null : _ouvrir, child: page)))))),
          PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              child: TweenAnimationBuilder<double>(
                  tween: Tween(end: sortie ? 1 : 0),
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
                  curve: Curves.easeInOutCubic,
                  builder: (_, v, b) => v == 0 ? const SizedBox.shrink() : ClipRect(child: Align(alignment: AlignmentDirectional.centerEnd, widthFactor: v, child: b)),
                  child: IgnorePointer(
                      ignoring: !sortie,
                      child: ExcludeSemantics(
                          excluding: !sortie,
                          child: Listener(
                              // Jamais rangée sous le doigt : le temps repart quand il se lève.
                              onPointerDown: (_) => _repos?.cancel(),
                              onPointerUp: (_) => barre.montrer(),
                              onPointerCancel: (_) => barre.montrer(),
                              onPointerSignal: (_) => barre.montrer(),
                              child: _BarreIcones(widget.lieu, u, ouvrir: _ouvrir, choisir: _aller)))))),
        ]));
  }
}

const _largeurBarre = 56.0;

/// La barre d'icônes : un menu par icône, un trait entre les rubriques. Un appui long donne le nom.
class _BarreIcones extends ConsumerWidget {
  const _BarreIcones(this.lieu, this.moi, {required this.ouvrir, required this.choisir});
  final String lieu;
  final Utilisateur moi;
  final VoidCallback ouvrir;
  final ValueChanged<Menu> choisir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c, p = MediaQuery.paddingOf(context), bord = Directionality.of(context) == TextDirection.rtl ? p.right : p.left;
    final controle = controleDesEntrees(ref), nonLus = moi.inscrit ? ref.watch(messagesProvider).value?.nonLus ?? 0 : 0;
    return Material(
        // La barre d'état garde le fond des pages : l'heure y reste lisible.
        color: c.surfaceMuted,
        child: Padding(
            padding: EdgeInsets.only(top: p.top),
            child: Container(
                width: _largeurBarre + bord,
                color: c.brandIndigo,
                padding: EdgeInsetsDirectional.only(start: bord, bottom: p.bottom),
                child: Material(
                    type: MaterialType.transparency,
                    child: Column(children: [
                      SizedBox(height: 56, child: Center(child: BoutonIcone('menu', libelle: tr('Ouvrir le menu'), couleur: c.onBrand, action: ouvrir))),
                      Expanded(
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(children: [
                                for (final (i, r) in rubriquesMenu().indexed) ...[
                                  if (i > 0) Container(width: 24, height: 1, margin: const EdgeInsets.symmetric(vertical: 4), color: c.onBrand.withValues(alpha: .3)),
                                  for (final m in r.menus)
                                    if (m.lieu != R.scanner || controle) _IconeMenu(m, nombre: m.lieu == R.messages ? nonLus : 0, actif: m.lieu == lieu, ferme: !m.libre && !moi.inscrit, choisir: () => choisir(m)),
                                ],
                              ]))),
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Semantics(
                              button: true,
                              label: tr('Mon compte'),
                              excludeSemantics: true,
                              onTap: () => ouvrirCompte(context),
                              child: InkResponse(onTap: () => ouvrirCompte(context), child: SizedBox.square(dimension: 48, child: Center(child: _Pastille(moi)))))),
                    ])))));
  }
}

class _IconeMenu extends StatelessWidget {
  const _IconeMenu(this.menu, {this.nombre = 0, required this.actif, required this.ferme, required this.choisir});
  final Menu menu;
  final bool actif, ferme;

  /// Éléments non lus : une pastille jaune, et le nombre pour un lecteur d'écran.
  final int nombre;
  final VoidCallback choisir;
  @override
  Widget build(BuildContext context) {
    final c = context.c, encre = actif ? c.brandIndigo : c.onBrand;
    return Tooltip(
        message: menu.nom,
        excludeFromSemantics: true,
        child: Semantics(
            button: true,
            selected: actif,
            label: ferme ? tr('{x}, pas encore ouvert', {'x': menu.nom}) : nombre > 0 ? '${menu.nom} · ${tr('{n} non lu(s)', {'n': nombre})}' : menu.nom,
            excludeSemantics: true,
            onTap: choisir,
            child: Material(
                color: actif ? c.onBrand : Colors.transparent,
                borderRadius: rayonGrand,
                child: InkWell(
                    borderRadius: rayonGrand,
                    onTap: choisir,
                    child: SizedBox.square(
                        dimension: 48,
                        child: Stack(alignment: Alignment.center, children: [
                          Opacity(opacity: ferme && !actif ? .65 : 1, child: Icone(menu.icone, taille: 22, couleur: encre)),
                          if (nombre > 0) PositionedDirectional(top: 8, end: 8, child: Container(width: 10, height: 10, decoration: BoxDecoration(color: c.brandYellow, shape: BoxShape.circle, border: Border.all(color: c.brandNight)))),
                          if (ferme) PositionedDirectional(bottom: 5, end: 4, child: Icone('lock', taille: 13, couleur: encre)),
                        ]))))));
  }
}

/// Photo de la personne, sinon ses initiales.
class _Pastille extends ConsumerWidget {
  const _Pastille(this.moi);
  final Utilisateur moi;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = ref.watch(photoProfilProvider).value?.adresse ?? '';
    if (photo.isNotEmpty) return Portrait(photo, nom: '${moi.prenom} ${moi.nom}', taille: 40);
    final c = context.c, i = [moi.prenom, moi.nom].map((x) => x.trim()).where((x) => x.isNotEmpty).map((x) => x.characters.first.toUpperCase()).join();
    return Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.brandYellow, shape: BoxShape.circle),
        child: i.isEmpty ? Icone('user', couleur: c.brandNight) : Text(i, textScaler: TextScaler.noScaling, style: Textes.bodyStrong.copyWith(color: c.brandNight)));
  }
}

/// Le tiroir : tous les menus par rubrique, le compte en bas. Il se ferme par la croix, le fond, le retour, en le poussant, ou seul après [reposMenu] sans geste.
class _Tiroir extends ConsumerStatefulWidget {
  const _Tiroir(this.lieu, this.animation, {required this.oublier});
  final String lieu;
  final Animation<double> animation;

  /// Appelé juste avant la fermeture faute de geste.
  final VoidCallback oublier;
  @override
  ConsumerState<_Tiroir> createState() => _TiroirState();
}

class _TiroirState extends ConsumerState<_Tiroir> {
  Timer? _repos;

  @override
  void initState() {
    super.initState();
    _compter();
  }

  @override
  void dispose() {
    _repos?.cancel();
    super.dispose();
  }

  void _compter() {
    _repos?.cancel();
    _repos = Timer(reposMenu, () {
      // Lecteur d'écran, ou compte ouvert par-dessus : le tiroir attend.
      if (MediaQuery.accessibleNavigationOf(context) || !(ModalRoute.of(context)?.isCurrent ?? false)) return _compter();
      widget.oublier();
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lieu = widget.lieu, animation = widget.animation;
    final u = ref.watch(moiProvider), c = context.c, p = MediaQuery.paddingOf(context), rtl = Directionality.of(context) == TextDirection.rtl;
    if (u == null) return const SizedBox.shrink();
    final bord = EdgeInsets.only(left: rtl ? 0 : p.left, right: rtl ? p.right : 0), largeur = MediaQuery.sizeOf(context).width;
    return Align(
        alignment: AlignmentDirectional.centerStart,
        child: SlideTransition(
            position: animation.drive(Tween(begin: Offset(rtl ? 1 : -1, 0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))),
            child: Listener(
                onPointerDown: (_) => _repos?.cancel(),
                onPointerUp: (_) => _compter(),
                onPointerCancel: (_) => _compter(),
                onPointerSignal: (_) => _compter(),
                child: GestureDetector(
                onHorizontalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) * (rtl ? 1 : -1) > 200) Navigator.maybePop(context);
                },
                child: AnnotatedRegion(
                    // L'heure et la batterie restent lisibles sur l'en-tête violet.
                    value: barres(context).copyWith(statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark),
                    child: Material(
                        color: c.surface,
                        child: SizedBox(
                            width: (largeur - 56).clamp(0, 304) + bord.horizontal,
                            height: double.infinity,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Container(
                                  color: c.brandIndigo,
                                  padding: EdgeInsets.only(top: p.top) + bord,
                                  child: Material(
                                      type: MaterialType.transparency,
                                      child: ConstrainedBox(
                                          constraints: const BoxConstraints(minHeight: 56),
                                          child: Row(children: [
                                            const SizedBox(width: 16),
                                            const LogoStepUp(taille: 28, surMarque: true),
                                            const SizedBox(width: 10),
                                            Expanded(child: Text('STEP-Up', style: Textes.title.copyWith(color: c.onBrand))),
                                            BoutonIcone('x', libelle: tr('Fermer le menu'), couleur: c.onBrand, action: () => Navigator.pop(context)),
                                            const SizedBox(width: 4),
                                          ])))),
                              Expanded(
                                  child: SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12) + bord,
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
                                        for (final (i, r) in rubriquesMenu().indexed) ...[
                                          if (i > 0) Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 2), child: Semantics(header: true, child: Text(r.nom, style: Textes.caption.copyWith(color: c.ink3)))),
                                          for (final m in r.menus)
                                            if (m.lieu != R.scanner || controleDesEntrees(ref)) _Ligne(m, actif: m.lieu == lieu, ferme: !m.libre && !u.inscrit),
                                        ],
                                      ]))),
                              Padding(padding: EdgeInsets.fromLTRB(8, 0, 8, 8 + p.bottom) + bord, child: _Compte(u)),
                            ]))))))));
  }
}

/// Le compte, en bas du tiroir.
class _Compte extends StatelessWidget {
  const _Compte(this.moi);
  final Utilisateur moi;
  @override
  Widget build(BuildContext context) {
    final c = context.c, noms = [moi.prenom, moi.nom].map((x) => x.trim()).where((x) => x.isNotEmpty);
    void ouvrir() => ouvrirCompte(context);
    return Semantics(
        button: true,
        label: tr('Mon compte'),
        excludeSemantics: true,
        onTap: ouvrir,
        child: Material(
            color: c.surfaceMuted,
            borderRadius: rayonGrand,
            child: InkWell(
                borderRadius: rayonGrand,
                onTap: ouvrir,
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(spacing: 12, children: [
                      _Pastille(moi),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (noms.isNotEmpty) Text(noms.join(' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: Textes.bodyStrong.copyWith(color: c.ink)),
                        Text(tr('Mon compte'), style: Textes.caption.copyWith(color: c.ink2)),
                      ])),
                    ])))));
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
                    constraints: const BoxConstraints(minHeight: 48),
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
