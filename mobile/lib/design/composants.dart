/// Composants du système de design STEP-Up Mobile (docs/mobile/design-system, docs/mobile/maquettes/kit.mjs).
/// Tous les textes reçus sont déjà traduits par l'écran (`tr`).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/api.dart' show ErreurApi;
import '../core/langue.dart';
import '../core/reference.dart';
import '../core/format.dart';
import 'jetons.dart';
import 'theme.dart';

/// Icône de la charte (assets/icons). Les icônes directionnelles se retournent en arabe.
class Icone extends StatelessWidget {
  const Icone(this.nom, {super.key, this.taille = 24, this.couleur});
  final String nom;
  final double taille;
  final Color? couleur;
  static const _miroir = {'back', 'send', 'reply', 'ext', 'login', 'logout'};
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icons/$nom.svg',
      width: taille,
      height: taille,
      excludeFromSemantics: true,
      matchTextDirection: _miroir.contains(nom),
      colorFilter: ColorFilter.mode(couleur ?? IconTheme.of(context).color ?? context.c.ink2, BlendMode.srcIn));
}

class Chevron extends StatelessWidget {
  const Chevron({super.key});
  @override
  Widget build(BuildContext context) => RotatedBox(quarterTurns: context.rtl ? 0 : 2, child: SvgPicture.asset('assets/icons/back.svg', width: 18, height: 18, excludeFromSemantics: true, colorFilter: ColorFilter.mode(context.c.ink3, BlendMode.srcIn)));
}

/// Quatre barres du logo.
class LogoStepUp extends StatelessWidget {
  const LogoStepUp({super.key, this.taille = 26, this.surMarque = false});
  final double taille;
  final bool surMarque;
  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(taille),
      painter: _Logo(surMarque ? const [Color(0xFFB9B9F9), Color(0xFFD6D9FC), Color(0xFFFFFFFF), Color(0xFFF7C918)] : const [Color(0xFFC9D4E3), Color(0xFFC9D4E3), Color(0xFF1F7AE0), Color(0xFFF7C918)]));
}

class _Logo extends CustomPainter {
  const _Logo(this.tons);
  final List<Color> tons;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 120);
    const r = [Rect.fromLTWH(8, 82, 22, 30), Rect.fromLTWH(36, 62, 22, 50), Rect.fromLTWH(64, 42, 22, 70), Rect.fromLTWH(92, 34, 22, 78)];
    for (var i = 0; i < 4; i++) {
      canvas.drawRRect(RRect.fromRectAndRadius(r[i], const Radius.circular(3)), Paint()..color = tons[i]);
    }
  }

  @override
  bool shouldRepaint(_Logo o) => o.tons != tons;
}

enum Genre { principal, secondaire, danger, discret }

/// Bouton. [action] peut être asynchrone : le bouton se bloque et montre l'attente jusqu'à la fin (pas de double envoi).
class Bouton extends StatefulWidget {
  const Bouton(this.libelle, {super.key, required this.action, this.genre = Genre.principal, this.icone, this.petit = false});
  final String libelle;
  final FutureOr<void> Function()? action;
  final Genre genre;
  final String? icone;
  final bool petit;
  @override
  State<Bouton> createState() => _BoutonState();
}

/// La pilule : on appuie, elle se resserre et une onde part du doigt. En petit, l'action principale est teintée.
class _BoutonState extends State<Bouton> {
  bool _occupe = false, _bas = false;
  Future<void> _appui() async {
    if (widget.genre == Genre.principal || widget.genre == Genre.danger) HapticFeedback.lightImpact().ignore();
    final r = widget.action!();
    if (r is! Future) return;
    setState(() => _occupe = true);
    try {
      await r;
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, off = widget.action == null;
    final (fond, texte, bord) = off
        ? (c.ink.withValues(alpha: .1), c.ink.withValues(alpha: .5), Colors.transparent)
        : switch (widget.genre) {
            Genre.principal => widget.petit ? (c.ton, c.surTon, Colors.transparent) : (c.brandIndigo, c.onBrand, Colors.transparent),
            Genre.secondaire => (Colors.transparent, c.action, c.lineControl),
            Genre.danger => (c.dangerTon, c.surDangerTon, Colors.transparent),
            Genre.discret => (Colors.transparent, c.action, Colors.transparent),
          };
    final h = widget.petit ? 40.0 : 48.0, forme = BorderRadius.circular(_bas ? 12 : h / 2);
    return Semantics(
      button: true,
      enabled: !off && !_occupe,
      label: widget.libelle,
      excludeSemantics: true,
      onTap: off || _occupe ? null : _appui,
      child: Material(
        color: fond,
        clipBehavior: Clip.antiAlias,
        animationDuration: context.duree(260),
        shape: RoundedRectangleBorder(borderRadius: forme, side: BorderSide(color: bord)),
        child: InkWell(
          splashColor: texte.withValues(alpha: .16),
          highlightColor: texte.withValues(alpha: .08),
          onHighlightChanged: (v) => setState(() => _bas = v),
          onTap: off || _occupe ? null : _appui,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.petit ? 16 : 22, vertical: 6),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: widget.petit ? MainAxisSize.min : MainAxisSize.max, children: [
                if (_occupe)
                  Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, strokeCap: StrokeCap.round, color: texte)))
                else if (widget.icone != null)
                  Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: Icone(widget.icone!, taille: 18, couleur: texte)),
                Flexible(child: Text(widget.libelle, textAlign: TextAlign.center, style: Textes.label.copyWith(color: texte))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lien texte, avec une zone de toucher de 48 dp.
/// Ferme l'écran de [context], même si un autre s'est ouvert par-dessus pendant une attente.
void fermer(BuildContext context) {
  final r = ModalRoute.of(context), n = Navigator.of(context);
  if (r == null || r.isCurrent) return n.pop();
  n.removeRoute(r);
}

class Lien extends StatelessWidget {
  const Lien(this.libelle, {super.key, required this.action});
  final String libelle;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => InkWell(
      borderRadius: rayon,
      onTap: action,
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Align(widthFactor: 1, heightFactor: 1, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(libelle, style: Textes.label.copyWith(color: context.c.action))))));
}

/// Bouton rond de 48 dp pour les barres.
class BoutonIcone extends StatelessWidget {
  const BoutonIcone(this.icone, {super.key, required this.libelle, required this.action, this.nombre = 0, this.couleur});
  final String icone, libelle;
  final VoidCallback? action;
  final int nombre;
  final Color? couleur;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: nombre > 0 ? '$libelle : $nombre' : libelle,
        excludeSemantics: true,
        onTap: action,
        child: Stack(children: [
          InkResponse(radius: 24, onTap: action, child: SizedBox.square(dimension: 48, child: Center(child: Icone(icone, couleur: couleur ?? context.c.ink2)))),
          if (nombre > 0) PositionedDirectional(top: 6, end: 4, child: IgnorePointer(child: Compteur(nombre))),
        ]),
      );
}

class Compteur extends StatelessWidget {
  const Compteur(this.nombre, {super.key});
  final int nombre;
  @override
  Widget build(BuildContext context) => Container(
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: ShapeDecoration(color: context.c.brandIndigo, shape: const StadiumBorder()),
      child: Text(nombre > 99 ? '99+' : '$nombre', textScaler: TextScaler.noScaling, style: Textes.caption.copyWith(fontSize: 11, height: 1, color: context.c.onBrand)));
}

/// Champ de saisie avec libellé, aide et erreur.
class Champ extends StatefulWidget {
  const Champ(this.libelle,
      {super.key, required this.controle, this.indice = '', this.aide, this.erreur, this.facultatif = false, this.secret = false, this.telephone = false, this.clavier, this.remplissage, this.action = TextInputAction.next, this.valider, this.change, this.icone, this.capitales = TextCapitalization.none, this.focusInitial = false, this.actif = true, this.max, this.lignes = 1});
  final String libelle, indice;
  final TextEditingController controle;
  final String? aide, erreur, icone;

  /// [secret] : mot de passe, avec le bouton « afficher ». [telephone] : préfixe +243 et chiffres groupés.
  final bool facultatif, secret, telephone, focusInitial, actif;
  final TextInputType? clavier;
  final Iterable<String>? remplissage;
  final TextInputAction action;
  final VoidCallback? valider;
  final ValueChanged<String>? change;
  final TextCapitalization capitales;
  final int? max;

  /// Plus d'une ligne : zone de texte qui grandit avec la saisie.
  final int lignes;
  @override
  State<Champ> createState() => _ChampState();
}

class _ChampState extends State<Champ> {
  bool _cache = true;
  @override
  Widget build(BuildContext context) {
    final c = context.c, w = widget, err = w.erreur != null;
    final style = w.telephone ? Textes.matricule.copyWith(color: c.ink) : context.corps.copyWith(color: w.actif ? c.ink : c.ink3);
    OutlineInputBorder b(Color x, [double e = 1]) => OutlineInputBorder(borderRadius: rayon, borderSide: BorderSide(color: x, width: e));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Libelle(w.libelle, facultatif: w.facultatif),
      const SizedBox(height: 4),
      Semantics(
        label: w.libelle,
        child: TextField(
          controller: w.controle,
          enabled: w.actif,
          autofocus: w.focusInitial,
          obscureText: w.secret && _cache,
          enableSuggestions: !w.secret,
          autocorrect: false,
          minLines: w.lignes > 1 ? w.lignes : null,
          maxLines: w.lignes > 1 ? w.lignes + 8 : 1,
          keyboardType: w.lignes > 1 ? TextInputType.multiline : w.telephone ? TextInputType.phone : w.clavier,
          autofillHints: w.actif ? w.remplissage : null,
          textInputAction: w.lignes > 1 ? TextInputAction.newline : w.action,
          textCapitalization: w.capitales,
          textDirection: w.telephone || w.clavier == TextInputType.phone || w.clavier == TextInputType.emailAddress || w.clavier == TextInputType.url ? TextDirection.ltr : null,
          inputFormatters: [if (w.telephone) const _GroupesTelephone(), if (w.max != null) LengthLimitingTextInputFormatter(w.max)],
          onChanged: w.change,
          onSubmitted: w.valider == null ? null : (_) => w.valider!(),
          style: style,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: w.actif ? c.surface : c.surfaceMuted,
            constraints: const BoxConstraints(minHeight: 48),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            hintText: w.indice.isEmpty ? null : w.indice,
            hintStyle: context.corps.copyWith(color: c.ink3),
            prefixIcon: w.telephone ? Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('+243', textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 15, color: c.ink2))) : null,
            prefixIconConstraints: const BoxConstraints(),
            suffixIcon: w.secret
                ? BoutonIcone('eye', libelle: _cache ? tr('Afficher le mot de passe') : tr('Masquer le mot de passe'), couleur: _cache ? c.ink3 : c.action, action: () => setState(() => _cache = !_cache))
                : w.icone != null
                    ? Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Icone(w.icone!, taille: 20, couleur: c.ink3))
                    : null,
            suffixIconConstraints: const BoxConstraints(),
            enabledBorder: b(err ? c.err : c.lineControl),
            disabledBorder: b(c.line),
            focusedBorder: b(err ? c.err : c.focus, 2),
          ),
        ),
      ),
      _Aide(aide: w.aide, erreur: w.erreur),
    ]);
  }
}

class _Libelle extends StatelessWidget {
  const _Libelle(this.texte, {this.facultatif = false});
  final String texte;
  final bool facultatif;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: Text.rich(TextSpan(text: texte, children: [if (facultatif) TextSpan(text: ' ${tr('(facultatif)')}', style: TextStyle(color: context.c.ink3))]), style: Textes.label.copyWith(color: context.c.ink2)));
}

class _Aide extends StatelessWidget {
  const _Aide({this.aide, this.erreur});
  final String? aide, erreur;
  @override
  Widget build(BuildContext context) {
    final t = erreur ?? aide;
    if (t == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 4), child: Semantics(liveRegion: erreur != null, child: Text(t, style: Textes.caption.copyWith(color: erreur != null ? context.c.err : context.c.ink3))));
  }
}

class _GroupesTelephone extends TextInputFormatter {
  const _GroupesTelephone();
  @override
  TextEditingValue formatEditUpdate(TextEditingValue a, TextEditingValue n) {
    var d = chiffresCd(n.text);
    if (d.length > 9) d = d.substring(0, 9);
    final t = [d.substring(0, d.length.clamp(0, 3)), if (d.length > 3) d.substring(3, d.length.clamp(3, 6)), if (d.length > 6) d.substring(6)].join(' ');
    // Le curseur reste après le même nombre de chiffres.
    final avant = chiffresCd(n.text.substring(0, n.selection.end.clamp(0, n.text.length))).length.clamp(0, d.length);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: (avant + (avant > 6 ? 2 : avant > 3 ? 1 : 0)).clamp(0, t.length)));
  }
}

/// Champ qui ouvre une liste avec recherche en plein écran. [libre] : autorise « Utiliser « … » » pour un choix absent.
class ChampListe extends StatelessWidget {
  const ChampListe(this.libelle, {super.key, required this.valeur, required this.choix, required this.change, this.indice, this.erreur, this.libre = false, this.recherche, this.facultatif = false});
  final String libelle;
  final bool facultatif;

  /// Texte affiché (vide : rien de choisi).
  final String valeur;
  final List<Choix> choix;
  final ValueChanged<Choix> change;
  final String? indice, erreur, recherche;
  final bool libre;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Future<void> ouvrir() async {
      FocusManager.instance.primaryFocus?.unfocus();
      final r = await Navigator.of(context, rootNavigator: true).push<Choix>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => EcranListe(titre: libelle, choix: choix, actuel: valeur, libre: libre, recherche: recherche)));
      if (r != null) change(r);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Libelle(libelle, facultatif: facultatif),
      const SizedBox(height: 4),
      Semantics(
        button: true,
        label: '$libelle : ${valeur.isEmpty ? indice ?? tr('Choisir') : valeur}',
        excludeSemantics: true,
        onTap: ouvrir,
        child: Material(
          color: c.surface,
          shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: erreur != null ? c.err : c.lineControl)),
          child: InkWell(
            borderRadius: rayon,
            onTap: ouvrir,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(children: [
                      Expanded(child: Text(valeur.isEmpty ? indice ?? tr('Choisir') : valeur, style: context.corps.copyWith(color: valeur.isEmpty ? c.ink3 : c.ink))),
                      const SizedBox(width: 8),
                      Icone('search', taille: 20, couleur: c.ink3),
                    ]))),
          ),
        ),
      ),
      _Aide(erreur: erreur),
    ]);
  }
}

/// Date choisie dans un calendrier. [valeur] et [change] : « 2004-05-17 », ou vide.
class ChampDate extends StatelessWidget {
  const ChampDate(this.libelle, {super.key, required this.valeur, required this.change, required this.min, required this.max, this.initiale, this.erreur, this.parAnnee = false});
  final String libelle, valeur;
  final ValueChanged<String> change;
  final DateTime min, max;
  final DateTime? initiale;
  final String? erreur;

  /// Commence par le choix de l'année (date de naissance).
  final bool parAnnee;
  @override
  Widget build(BuildContext context) {
    final c = context.c, d = DateTime.tryParse(valeur), t = d == null ? tr('Choisir une date') : jour(d);
    Future<void> ouvrir() async {
      FocusManager.instance.primaryFocus?.unfocus();
      var i = d ?? initiale ?? max;
      if (i.isBefore(min)) i = min;
      if (i.isAfter(max)) i = max;
      final r = await showDatePicker(context: context, initialDate: i, firstDate: min, lastDate: max, initialDatePickerMode: parAnnee && d == null ? DatePickerMode.year : DatePickerMode.day);
      if (r != null) change(r.toIso8601String().substring(0, 10));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Libelle(libelle),
      const SizedBox(height: 4),
      Semantics(
        button: true,
        label: '$libelle : $t',
        excludeSemantics: true,
        onTap: ouvrir,
        child: Material(
          color: c.surface,
          shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: erreur != null ? c.err : c.lineControl)),
          child: InkWell(
            borderRadius: rayon,
            onTap: ouvrir,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(children: [Expanded(child: Text(t, style: context.corps.copyWith(color: d == null ? c.ink3 : c.ink))), const SizedBox(width: 8), Icone('clock', taille: 20, couleur: c.ink3)]))),
          ),
        ),
      ),
      _Aide(erreur: erreur),
    ]);
  }
}

/// Date et heure. [change] reçoit null quand la personne retire la date.
class ChampMoment extends StatelessWidget {
  const ChampMoment(this.libelle, {super.key, required this.valeur, required this.change, this.min, this.initiale, this.erreur, this.facultatif = false});
  final String libelle;
  final DateTime? valeur, min, initiale;
  final ValueChanged<DateTime?> change;
  final String? erreur;
  final bool facultatif;
  @override
  Widget build(BuildContext context) {
    final c = context.c, v = valeur, t = v == null ? tr('Choisir la date et l’heure') : '${jour(v)} · ${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
    Future<void> ouvrir() async {
      FocusManager.instance.primaryFocus?.unfocus();
      final n = DateTime.now(), depart = v ?? initiale ?? DateTime(n.year, n.month, n.day + 1, 9);
      var premier = min ?? DateTime(n.year, n.month, n.day);
      if (v != null && v.isBefore(premier)) premier = DateTime(v.year, v.month, v.day);
      final d = await showDatePicker(context: context, initialDate: depart.isBefore(premier) ? premier : depart, firstDate: premier, lastDate: DateTime(n.year + 5, 12, 31));
      if (d == null || !context.mounted) return;
      final h = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(depart), builder: (x, w) => MediaQuery(data: MediaQuery.of(x).copyWith(alwaysUse24HourFormat: true), child: w!));
      if (h != null) change(DateTime(d.year, d.month, d.day, h.hour, h.minute));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Libelle(libelle, facultatif: facultatif),
      const SizedBox(height: 4),
      Material(
          color: c.surface,
          shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: erreur != null ? c.err : c.lineControl)),
          child: Row(children: [
            Expanded(
                child: Semantics(
                    button: true,
                    label: '$libelle : $t',
                    excludeSemantics: true,
                    onTap: ouvrir,
                    child: InkWell(borderRadius: rayon, onTap: ouvrir, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Row(children: [Expanded(child: Text(t, style: context.corps.copyWith(color: v == null ? c.ink3 : c.ink))), if (v == null) Icone('clock', taille: 20, couleur: c.ink3)])))))),
            if (v != null) BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': libelle}), couleur: c.ink3, action: () => change(null)),
          ])),
      _Aide(erreur: erreur),
    ]);
  }
}

/// Demande de confirmation avant une action qui ne se défait pas. Vrai si la personne confirme.
Future<bool> confirmer(BuildContext context, {required String titre, required String texte, required String oui, bool danger = false}) async =>
    await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (x) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                  Semantics(header: true, child: Text(titre, style: Textes.title.copyWith(color: x.c.ink))),
                  Text(texte, style: x.corps.copyWith(color: x.c.ink2)),
                  Bouton(oui, genre: danger ? Genre.danger : Genre.principal, action: () => Navigator.pop(x, true)),
                  Bouton(tr('Annuler'), genre: Genre.discret, action: () => Navigator.pop(x, false)),
                ])))) ??
    false;

class EcranListe extends StatefulWidget {
  const EcranListe({super.key, required this.titre, required this.choix, required this.actuel, this.libre = false, this.recherche});
  final String titre, actuel;
  final List<Choix> choix;
  final bool libre;
  final String? recherche;
  @override
  State<EcranListe> createState() => _EcranListeState();
}

class _EcranListeState extends State<EcranListe> {
  final _q = TextEditingController();
  late List<Choix> _vus = widget.choix;
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _filtrer(String s) {
    final mots = normaliser(s.trim()).split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
    setState(() => _vus = mots.isEmpty ? widget.choix : [for (final x in widget.choix) if (mots.every(x.recherche.contains)) x]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, saisie = _q.text.trim();
    final ajout = widget.libre && saisie.length > 1 && !_vus.any((x) => normaliser(x.nom) == normaliser(saisie));
    return Scaffold(
      appBar: Barre(widget.titre, retour: () => Navigator.pop(context)),
      body: SafeArea(
          child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), child: Champ(widget.recherche ?? tr('Rechercher'), controle: _q, icone: 'search', change: _filtrer, focusInitial: widget.choix.length > 12, action: TextInputAction.search)),
        Divider(color: c.line),
        Expanded(
          child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: _vus.length + (ajout ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == _vus.length) {
                return InkWell(
                    onTap: () => Navigator.pop(context, Choix(saisie, saisie)),
                    child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 56), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Row(children: [Icone('plus', taille: 20, couleur: c.action), const SizedBox(width: 12), Expanded(child: Text(tr('Utiliser « {x} »', {'x': saisie}), style: Textes.label.copyWith(color: c.action)))]))));
              }
              final x = _vus[i], on = x.nom == widget.actuel;
              return Semantics(
                selected: on,
                button: true,
                child: Material(
                    color: on ? c.wash : c.surface,
                    child: InkWell(
                        onTap: () => Navigator.pop(context, x),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 56),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                          child: Row(children: [
                            Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(x.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                              if (x.detail.isNotEmpty) Text(x.detail, style: Textes.caption.copyWith(color: on ? c.ink2 : c.ink3)),
                            ])),
                            if (on) Icone('check', taille: 20, couleur: c.action),
                          ]),
                        ))),
              );
            },
          ),
        ),
        if (_vus.isEmpty && !ajout) Expanded(child: EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Vérifiez l’orthographe ou essayez un autre mot.'))),
      ])),
    );
  }
}

/// Case à cocher avec son libellé.
class Coche extends StatelessWidget {
  const Coche(this.libelle, {super.key, required this.valeur, required this.change});
  final String libelle;
  final bool valeur;
  final ValueChanged<bool> change;
  @override
  Widget build(BuildContext context) => MergeSemantics(
      child: InkWell(
          borderRadius: rayon,
          onTap: () => change(!valeur),
          child: Row(children: [
            Checkbox(value: valeur, onChanged: (v) => change(v ?? false), activeColor: context.c.brandIndigo, checkColor: context.c.onBrand, side: BorderSide(color: context.c.lineControl, width: 1.5), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(3)))),
            Expanded(child: Text(libelle, style: context.corps.copyWith(color: context.c.ink))),
          ])));
}

/// Choix entre quelques options côte à côte (vacation, opérateur…). [colonnes] : nombre par ligne.
class ChoixSegments extends StatelessWidget {
  const ChoixSegments({super.key, this.libelle, required this.options, required this.valeur, required this.change, this.colonnes = 2, this.erreur});
  final String? libelle, valeur, erreur;

  /// Valeur → texte affiché.
  final Map<String, String> options;
  final ValueChanged<String> change;
  final int colonnes;
  @override
  Widget build(BuildContext context) {
    final c = context.c, e = options.entries.toList();
    Widget un(MapEntry<String, String> o) {
      final on = o.key == valeur;
      return Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          button: true,
          child: Material(
              color: on ? c.brandIndigo : c.ton,
              clipBehavior: Clip.antiAlias,
              animationDuration: context.duree(260),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(on ? 24 : 10)),
              child: InkWell(
                  onTap: () => change(o.key),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(padding: const EdgeInsets.all(8), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [if (on) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Icone('check', taille: 18, couleur: c.onBrand)), Flexible(child: Text(o.value, textAlign: TextAlign.center, style: Textes.label.copyWith(color: on ? c.onBrand : c.surTon)))]))))));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (libelle != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: _Libelle(libelle!)),
      for (var i = 0; i < e.length; i += colonnes)
        Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var k = 0; k < colonnes; k++) ...[if (k > 0) const SizedBox(width: 8), Expanded(child: i + k < e.length ? un(e[i + k]) : const SizedBox())]]))),
      _Aide(erreur: erreur),
    ]);
  }
}

enum Ton { ok, attente, erreur, info }

(Color, Color) _ton(Couleurs c, Ton t) => switch (t) { Ton.ok => (c.ok, c.okBg), Ton.attente => (c.warn, c.warnBg), Ton.erreur => (c.err, c.errBg), Ton.info => (c.ink, c.wash) };

class Etiquette extends StatelessWidget {
  const Etiquette(this.texte, {super.key, this.ton = Ton.info});
  final String texte;
  final Ton ton;
  @override
  Widget build(BuildContext context) {
    var (f, b) = _ton(context.c, ton);
    if (ton == Ton.info) f = context.c.action;
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: b, borderRadius: rayon),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 6, height: 6, decoration: BoxDecoration(color: f, shape: BoxShape.circle)), const SizedBox(width: 6), Flexible(child: Text(texte, style: Textes.caption.copyWith(color: f)))]));
  }
}

class Alerte extends StatelessWidget {
  const Alerte(this.texte, {super.key, this.ton = Ton.info, this.icone});
  final String texte;
  final Ton ton;
  final String? icone;
  @override
  Widget build(BuildContext context) {
    final (f, b) = _ton(context.c, ton);
    return Semantics(
        liveRegion: ton == Ton.erreur,
        child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: b, borderRadius: rayon),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icone(icone ?? switch (ton) { Ton.ok => 'check', Ton.erreur => 'x', Ton.attente => 'clock', Ton.info => 'shield' }, taille: 20, couleur: f), const SizedBox(width: 12), Expanded(child: Text(texte, style: Textes.bodyStrong.copyWith(fontSize: 14, height: 20 / 14, color: f)))])));
  }
}

/// Bloc bordé (pas d'ombre dans la charte). Les enfants sont espacés de [ecart].
class Bloc extends StatelessWidget {
  const Bloc({super.key, required this.enfants, this.ecart = 12, this.marge = const EdgeInsets.all(16), this.accent = false});
  final List<Widget> enfants;
  final double ecart;
  final EdgeInsetsGeometry marge;
  final bool accent;
  @override
  Widget build(BuildContext context) => Container(
      width: double.infinity,
      padding: marge,
      decoration: BoxDecoration(color: context.c.surface, borderRadius: rayon, border: Border.all(color: accent ? context.c.lineStrong : context.c.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: ecart, children: enfants));
}

/// Rangée cliquable avec icône, titre et détail. [choisie] : rangée d'un choix (cochée au lieu du chevron).
class Rangee extends StatelessWidget {
  const Rangee({super.key, required this.icone, required this.titre, this.detail, required this.action, this.choisie});
  final String icone, titre;
  final String? detail;
  final VoidCallback? action;
  final bool? choisie;
  @override
  Widget build(BuildContext context) {
    final c = context.c, on = choisie ?? false;
    return Semantics(
        button: true,
        checked: choisie,
        inMutuallyExclusiveGroup: choisie == null ? null : true,
        child: Material(
            color: on ? c.wash : c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: on ? c.brandIndigo : c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(children: [
                          Icone(icone, couleur: on ? c.action : c.ink2),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(titre, style: Textes.bodyStrong.copyWith(color: c.ink)), if (detail != null) Text(detail!, style: Textes.caption.copyWith(color: on ? c.ink2 : c.ink3))])),
                          const SizedBox(width: 8),
                          if (on) Icone('check', taille: 20, couleur: c.action) else if (choisie == null) const Chevron(),
                        ]))))));
  }
}

/// Lignes « libellé, valeur » d'un reçu. [mono] : libellés dont la valeur est un code.
class Recu extends StatelessWidget {
  const Recu(this.lignes, {super.key, this.mono = const {}});
  final List<(String, String)> lignes;
  final Set<String> mono;
  @override
  Widget build(BuildContext context) => Bloc(marge: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), ecart: 0, enfants: [
        for (final (i, (l, v)) in lignes.indexed)
          MergeSemantics(
              child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: context.c.line))),
                  child: LayoutBuilder(builder: (context, k) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // Le libellé prend sa largeur, jusqu'à 60 % : un mot long n'est pas coupé.
                    ConstrainedBox(constraints: BoxConstraints(maxWidth: (k.maxWidth - 16) * .6), child: Text(l, style: Textes.label.copyWith(color: context.c.ink2))),
                    const SizedBox(width: 16),
                    Expanded(child: Text(v, textAlign: TextAlign.end, textDirection: mono.contains(l) ? TextDirection.ltr : null, style: (mono.contains(l) ? Textes.matricule.copyWith(fontSize: 13, letterSpacing: .3) : Textes.bodyStrong).copyWith(color: context.c.ink)))
                  ])))),
      ]);
}

/// Message centré : attente, succès, échec, liste vide.
class EtatVide extends StatelessWidget {
  const EtatVide({super.key, required this.icone, required this.titre, required this.texte, this.ton = Ton.info, this.action});
  final String icone, titre, texte;
  final Ton ton;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    var (f, b) = _ton(context.c, ton);
    if (ton == Ton.info) f = context.c.action;
    return Center(
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              Container(width: 64, height: 64, alignment: Alignment.center, decoration: BoxDecoration(color: b, shape: BoxShape.circle), child: Icone(icone, taille: 28, couleur: f)),
              Semantics(header: true, child: Text(titre, textAlign: TextAlign.center, style: Textes.titleLg.copyWith(color: context.c.ink))),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: Text(texte, textAlign: TextAlign.center, style: context.corps.copyWith(color: context.c.ink2))),
              if (action != null) Padding(padding: const EdgeInsets.only(top: 12), child: action),
            ])));
  }
}

/// Bloc gris animé pendant un chargement.
class Squelette extends StatefulWidget {
  const Squelette({super.key, this.hauteur = 120});
  final double hauteur;
  @override
  State<Squelette> createState() => _SqueletteState();
}

class _SqueletteState extends State<Squelette> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), lowerBound: .45, upperBound: 1, value: 1);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _a.stop() : _a.repeat(reverse: true);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(label: tr('Chargement…'), child: FadeTransition(opacity: _a, child: Container(height: widget.hauteur, decoration: BoxDecoration(color: context.c.line, borderRadius: rayon))));
}

/// Barre du haut (56 dp). Sans [titre] : logo STEP-Up. Avec [retour] : flèche de retour.
/// [interne] : retour vers une vue de la même page, gardé même quand le menu à gauche remplace la flèche. [onglets] : parties de la page, sous le titre.
class Barre extends StatelessWidget implements PreferredSizeWidget {
  const Barre(this.titre, {super.key, this.retour, this.fin, this.interne = false, this.onglets});
  final bool interne;
  final Widget? onglets;
  final String? titre;
  final VoidCallback? retour;
  final Widget? fin;
  @override
  Size get preferredSize => Size.fromHeight(onglets == null ? 57 : 57 + BandeOnglets.hauteur);
  @override
  Widget build(BuildContext context) {
    final c = context.c, cadre = DansCadre.de(context), retour = cadre != null && !interne ? null : this.retour, fin = this.fin ?? cadre?.cloche, menu = interne ? null : cadre?.menu;
    return AnnotatedRegion(
        value: barres(context),
        child: Container(
            decoration: BoxDecoration(color: c.surfaceMuted, border: Border(bottom: BorderSide(color: c.line))),
            child: SafeArea(
                bottom: false,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [SizedBox(
                    height: 56,
                    child: Padding(
                        padding: EdgeInsetsDirectional.only(start: retour == null && menu == null ? 16 : 4, end: 4),
                        child: Row(children: [
                          if (menu != null) BoutonIcone('menu', libelle: tr('Ouvrir le menu'), action: menu) else if (retour != null) BoutonIcone('back', libelle: tr('Retour'), action: retour),
                          if (titre == null) ...[const LogoStepUp(), const SizedBox(width: 8)],
                          Expanded(child: Semantics(header: true, child: Text(titre ?? 'STEP-Up', maxLines: 1, overflow: TextOverflow.ellipsis, style: Textes.subtitle.copyWith(color: c.ink)))),
                          ?fin,
                        ]))), ?onglets]))));
  }
}

/// Posé par le menu à gauche de l'étudiant : la page n'a pas besoin de flèche de retour, et sa barre montre la cloche.
/// [menu] : la barre d'icônes est rangée, le titre de la page porte le bouton qui sort le tiroir.
class DansCadre extends InheritedWidget {
  const DansCadre({super.key, required this.cloche, this.menu, required super.child});
  final VoidCallback? menu;
  final Widget cloche;
  static DansCadre? de(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DansCadre>();
  @override
  bool updateShouldNotify(DansCadre ancien) => (menu == null) != (ancien.menu == null);
}

/// Parties d'une page, sous son titre. Elles défilent si la place manque ; la partie choisie reste visible.
class BandeOnglets extends StatefulWidget {
  const BandeOnglets({super.key, required this.options, required this.valeur, required this.change});
  static const hauteur = 46.0;
  final Map<String, String> options;
  final String valeur;
  final ValueChanged<String> change;
  @override
  State<BandeOnglets> createState() => _BandeOngletsState();
}

class _BandeOngletsState extends State<BandeOnglets> {
  final _choisi = GlobalKey();

  @override
  void initState() {
    super.initState();
    _montrer();
  }

  @override
  void didUpdateWidget(BandeOnglets ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.valeur != widget.valeur) _montrer();
  }

  void _montrer() => WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final p in const [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
          final x = _choisi.currentContext;
          if (x != null && x.mounted) Scrollable.ensureVisible(x, alignmentPolicy: p);
        }
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c, options = widget.options, valeur = widget.valeur;
    return SizedBox(
        height: BandeOnglets.hauteur,
        child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(children: [
              for (final o in options.entries)
                Semantics(
                    key: o.key == valeur ? _choisi : null,
                    inMutuallyExclusiveGroup: true,
                    checked: o.key == valeur,
                    button: true,
                    child: InkWell(
                        onTap: () => widget.change(o.key),
                        child: Container(
                            height: BandeOnglets.hauteur,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: o.key == valeur ? c.action : Colors.transparent))),
                            child: Text(o.value, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: Textes.label.copyWith(color: o.key == valeur ? c.action : c.ink2)))))
            ])));
  }
}

/// Écran défilant : barre, contenu espacé, pied d'action collé en bas. [centre] : contenu limité à 560 dp sur tablette.
class Ecran extends StatelessWidget {
  const Ecran({super.key, this.barre, required this.enfants, this.pied = const [], this.ecart = 24, this.marge = const EdgeInsets.fromLTRB(16, 24, 16, 24), this.rafraichir, this.longue = false});

  /// Longue liste : seuls les éléments proches de l'écran sont construits. À éviter pour un formulaire, dont les champs perdraient leur état.
  final bool longue;
  final PreferredSizeWidget? barre;
  final List<Widget> enfants, pied;
  final double ecart;
  final EdgeInsets marge;
  final Future<void> Function()? rafraichir;
  @override
  Widget build(BuildContext context) {
    // Clés stables : un élément ajouté en tête ne recrée pas les suivants (un champ de recherche garde son clavier).
    final rangs = <Type, int>{};
    Key cle(Widget e) => ValueKey(e.key ?? (e.runtimeType, rangs[e.runtimeType] = (rangs[e.runtimeType] ?? 0) + 1));
    Widget corps = ListView(
        padding: longue ? EdgeInsets.only(top: marge.top, bottom: marge.bottom) : EdgeInsets.zero,
        physics: rafraichir == null ? null : const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: longue
            ? [
                for (final (i, e) in enfants.indexed)
                  Center(
                      key: cle(e),
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Padding(padding: EdgeInsets.fromLTRB(marge.left, i == 0 ? 0 : ecart, marge.right, 0), child: SizedBox(width: double.infinity, child: e))))
              ]
            : [Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Padding(padding: marge, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: ecart, children: enfants))))]);
    if (rafraichir != null) corps = RefreshIndicator(onRefresh: rafraichir!, color: context.c.action, backgroundColor: context.c.surface, child: corps);
    return Scaffold(
        appBar: barre,
        body: SafeArea(bottom: pied.isEmpty, child: corps),
        // Barre du bas du Scaffold : les messages brefs s'affichent au-dessus des boutons. La marge la garde au-dessus du clavier.
        bottomNavigationBar: pied.isEmpty
            ? null
            : Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: DecoratedBox(
                    decoration: BoxDecoration(color: context.c.surface, border: Border(top: BorderSide(color: context.c.line))),
                    child: SafeArea(top: false, child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: 4, children: pied))))))));
  }
}

class TitreEcran extends StatelessWidget {
  const TitreEcran(this.titre, {super.key, this.texte});
  final String titre;
  final String? texte;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [Semantics(header: true, child: Text(titre, style: Textes.titleLg.copyWith(color: context.c.ink))), if (texte != null) Text(texte!, style: context.corps.copyWith(color: context.c.ink2))]);
}

/// Matricule dans sa pastille, toujours de gauche à droite. [mention] : « C1 », « C1-A », « À valider »…
class PastilleMatricule extends StatelessWidget {
  const PastilleMatricule(this.matricule, {super.key, this.mention = '', this.ton = Ton.info});
  final String matricule, mention;
  final Ton ton;
  @override
  Widget build(BuildContext context) {
    var (f, b) = _ton(context.c, ton);
    if (ton == Ton.info) f = context.c.action;
    return Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
            padding: EdgeInsets.fromLTRB(12, 4, mention.isEmpty ? 12 : 4, 4),
            decoration: ShapeDecoration(color: context.c.surface, shape: StadiumBorder(side: BorderSide(color: context.c.lineStrong))),
            child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(matricule, style: Textes.matricule.copyWith(fontSize: 14, color: context.c.ink)),
              if (mention.isNotEmpty) Container(margin: const EdgeInsets.only(left: 8), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: ShapeDecoration(color: b, shape: const StadiumBorder()), child: Text(mention, style: Textes.caption.copyWith(color: f))),
            ]))));
  }
}

/// QR code sur papier blanc dans les deux modes, pour rester lisible par un lecteur.
class CodeQr extends StatelessWidget {
  const CodeQr(this.texte, {super.key, required this.taille});
  final String texte;
  final double taille;
  @override
  Widget build(BuildContext context) => Container(
      width: taille,
      height: taille,
      padding: EdgeInsets.all(taille * .09),
      decoration: BoxDecoration(color: context.c.paper, borderRadius: taille > 100 ? rayonGrand : rayon),
      child: QrImageView(
          data: texte,
          padding: EdgeInsets.zero,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          semanticsLabel: 'QR code $texte',
          eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: Couleurs.clair.ink),
          dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Couleurs.clair.ink)));
}

/// Message bref en bas de l'écran.
void dire(BuildContext context, String texte) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(texte)));

/// Message prêt à afficher pour une erreur de l'API.
String messageErreur(Object? e) => e is ErreurApi ? tr(e.message) : tr('La demande n’a pas abouti.');

/// Titre d'un groupe dans une liste classée : « À lire · 3 », suivi d'un filet.
class TitreGroupe extends StatelessWidget {
  const TitreGroupe(this.nom, this.nombre, {super.key});
  final String nom;
  final int nombre;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(builder: (context, b) => Row(spacing: 12, children: [ConstrainedBox(constraints: BoxConstraints(maxWidth: b.maxWidth - 40), child: Semantics(header: true, child: Text('$nom · $nombre', style: Textes.bodyStrong.copyWith(color: context.c.ink)))), Expanded(child: Divider(height: 1, color: context.c.line))])));
}

/// Filtres sur une ligne qui défile. [valeur] : clé choisie.
class Filtres extends StatelessWidget {
  const Filtres({super.key, required this.options, required this.valeur, required this.change});
  final Map<String, String> options;
  final String valeur;
  final ValueChanged<String> change;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(spacing: 8, children: [
          for (final o in options.entries)
            Semantics(
                inMutuallyExclusiveGroup: true,
                checked: o.key == valeur,
                button: true,
                child: Material(
                    color: o.key == valeur ? c.brandIndigo : Colors.transparent,
                    clipBehavior: Clip.antiAlias,
                    animationDuration: context.duree(260),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(o.key == valeur ? 24 : 12), side: BorderSide(color: o.key == valeur ? c.brandIndigo : c.lineControl)),
                    child: InkWell(
                        onTap: () => change(o.key),
                        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Center(widthFactor: 1, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(mainAxisSize: MainAxisSize.min, children: [if (o.key == valeur) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Icone('check', taille: 16, couleur: c.onBrand)), Text(o.value, style: Textes.label.copyWith(color: o.key == valeur ? c.onBrand : c.ink2))]))))))),
        ]));
  }
}

/// Une étape numérotée d'un suivi : faite, en cours, à venir ou refusée.
class LigneEtape extends StatelessWidget {
  const LigneEtape(this.numero, this.nom, {super.key, this.fait = false, this.ici = false, this.echec = false});
  final int numero;
  final String nom;
  final bool fait, ici, echec;
  @override
  Widget build(BuildContext context) {
    final c = context.c, ton = echec ? c.err : fait ? c.onBrand : ici ? c.action : c.ink3;
    return MergeSemantics(
        child: Row(children: [
      Semantics(
          label: echec ? tr('Non retenu') : fait ? tr('Étape terminée') : ici ? tr('Étape en cours') : tr('Étape à venir'),
          excludeSemantics: true,
          child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: echec ? c.errBg : fait ? c.brandIndigo : c.surface, shape: BoxShape.circle, border: Border.all(color: echec ? c.err : fait ? c.brandIndigo : ici ? c.action : c.lineControl, width: ici ? 2 : 1)),
              child: fait || echec ? Icone(echec ? 'x' : 'check', taille: 18, couleur: ton) : Text('$numero', textScaler: TextScaler.noScaling, style: Textes.caption.copyWith(color: ton)))),
      const SizedBox(width: 12),
      Expanded(child: Text(nom, style: Textes.bodyStrong.copyWith(color: fait || ici || echec ? c.ink : c.ink3))),
    ]));
  }
}

/// Titre d'une partie d'écran ou d'un bloc.
class TitrePartie extends StatelessWidget {
  const TitrePartie(this.texte, {super.key, this.petit = false});
  final String texte;
  final bool petit;
  @override
  Widget build(BuildContext context) => Semantics(header: true, child: Text(texte, style: (petit ? Textes.subtitle : Textes.title).copyWith(color: context.c.ink)));
}

/// Historique d'un dossier, du plus récent au plus ancien.
class Historique extends StatelessWidget {
  const Historique(this.lignes, {super.key, this.auteurs = false});
  final List<Map<String, dynamic>> lignes;
  final bool auteurs;
  @override
  Widget build(BuildContext context) => Bloc(enfants: [
        TitrePartie(tr('Historique'), petit: true),
        for (final (h, action) in lignes.reversed.map((h) => (h, '${h['action'] ?? ''}')))
          MergeSemantics(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(action), style: Textes.bodyStrong.copyWith(color: context.c.ink)),
            Text([if (auteurs && '${h['actor'] ?? ''}'.isNotEmpty) '${h['actor']}', jour(lireDate(h['at']))].join(' · '), style: Textes.caption.copyWith(color: context.c.ink3)),
            if ('${h['detail'] ?? ''}'.isNotEmpty) Text('${h['detail']}', style: context.corps.copyWith(color: context.c.ink2)),
          ])),
      ]);
}
