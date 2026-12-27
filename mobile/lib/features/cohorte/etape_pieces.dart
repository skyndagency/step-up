import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/protection.dart';
import '../../design/theme.dart';
import '../cv/cv.dart';
import 'candidature.dart';
import 'cohorte.dart';

/// Pièces justificatives et CV du dossier.
class EtapePieces extends ConsumerStatefulWidget {
  const EtapePieces(this.k, {super.key});
  final Candidature k;
  @override
  ConsumerState<EtapePieces> createState() => _EtapePiecesState();
}

class _EtapePiecesState extends ConsumerState<EtapePieces> {
  /// Pièce concernée et message affiché sous elle.
  (String, String)? _erreur;
  Candidature get k => widget.k;
  static const _attendue = 'photo_attendue';
  String get _moi => '${ref.read(moiProvider)?.id}:';

  @override
  void initState() {
    super.initState();
    _retrouver().ignore();
  }

  /// Android a pu fermer l'application pendant la photo : on la retrouve et on la joint à la bonne pièce.
  Future<void> _retrouver() async {
    final p = await SharedPreferences.getInstance(), a = p.getString(_attendue);
    if (a == null) return;
    await p.remove(_attendue);
    final f = await photoPerdue();
    if (f == null || !mounted || !a.startsWith(_moi)) return;
    final nature = a.substring(_moi.length);
    await _envoyer(nature, () async => f);
  }

  Future<void> _joindre(String nature, String titre) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_attendue, '$_moi$nature');
    try {
      await _envoyer(nature, () => demanderFichier(context, titre: titre, images: nature != 'cv'));
    } finally {
      await p.remove(_attendue);
    }
  }

  Future<void> _envoyer(String nature, Future<Fichier?> Function() choisir) async {
    if (!mounted) return;
    setState(() => _erreur = null);
    String? m;
    try {
      final f = await choisir();
      if (f == null) return;
      await k.joindre(nature, f);
    } on ErreurFichier catch (e) {
      m = tr(e.message);
    } on ErreurApi catch (e) {
      m = tr(e.message);
    }
    if (mounted && m != null) setState(() => _erreur = (nature, m!));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, cv = ref.watch(cvProvider), pret = cv.hasValue && cvPret(cv.requireValue), joint = (k.pieces['cv'] as Map?)?.cast<String, dynamic>(), enLigne = joint?['online'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      Text(tr('PDF, JPG ou PNG · 5 Mo maximum par fichier.'), style: context.corps.copyWith(color: c.ink2)),
      for (final e in pieces(etranger: aLEtranger(k.f)).entries) _piece(context, e.key, e.value),
      Bloc(accent: joint != null, enfants: [
        _tete(context, tr('CV'), joint != null, true, enLigne ? tr('CV STEP-Up en ligne (dernière version transmise)') : joint == null ? (pret ? tr('Votre CV en ligne est prêt à être joint') : tr('Complétez votre CV en ligne ou joignez un fichier PDF')) : _detail(joint)),
        if (_erreur?.$1 == 'cv') Alerte(_erreur!.$2, ton: Ton.erreur),
        if (!enLigne)
          pret
              ? Bouton(tr('Joindre mon CV en ligne'), genre: joint == null ? Genre.principal : Genre.secondaire, icone: 'cv', action: k.pieceEnCours != null ? null : k.joindreCvEnLigne)
              : Bouton(tr('Compléter mon CV'), genre: Genre.secondaire, icone: 'cv', action: () async {
                  await context.push(R.cv);
                  if (mounted) ref.invalidate(cvProvider);
                }),
        if (joint != null && !enLigne) _voir(joint),
        Bouton(joint == null || enLigne ? tr('Joindre un PDF') : tr('Remplacer'), genre: Genre.discret, icone: 'plus', action: k.pieceEnCours != null && k.pieceEnCours != 'cv' ? null : () => _joindre('cv', tr('CV'))),
      ]),
    ]);
  }

  String _detail(Json p) => '${p['name']} · ${(((p['size'] ?? 0) as num) / 1024).ceil()} Ko';

  Widget _tete(BuildContext context, String titre, bool ok, bool exigee, String detail) {
    final c = context.c;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
        Text(titre, style: Textes.bodyStrong.copyWith(color: c.ink)),
        Text(detail, style: Textes.caption.copyWith(color: c.ink3)),
      ])),
      const SizedBox(width: 8),
      ok ? Etiquette(tr('Jointe'), ton: Ton.ok) : Etiquette(exigee ? tr('Exigée') : tr('Facultative'), ton: exigee ? Ton.attente : Ton.info),
    ]);
  }

  Widget _voir(Json p) => Bouton(tr('Voir le fichier'), genre: Genre.secondaire, icone: 'eye', action: () => Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => EcranPiece(p))));

  Widget _piece(BuildContext context, String nature, String titre) {
    final p = (k.pieces[nature] as Map?)?.cast<String, dynamic>(), autre = k.pieceEnCours != null && k.pieceEnCours != nature;
    return Bloc(accent: p != null, enfants: [
      _tete(context, titre, p != null, piecesExigees.contains(nature), p == null ? tr('Aucun fichier') : _detail(p)),
      if (_erreur?.$1 == nature) Alerte(_erreur!.$2, ton: Ton.erreur),
      if (p != null) _voir(p),
      Bouton(p == null ? tr('Joindre') : tr('Remplacer'), genre: Genre.secondaire, icone: 'plus', action: autre ? null : () => _joindre(nature, titre)),
      if (p != null) Bouton(tr('Retirer'), genre: Genre.discret, icone: 'trash', action: k.pieceEnCours != null ? null : () => k.retirer(nature)),
    ]);
  }
}

/// Aperçu d'une pièce déjà envoyée, relue sur le serveur.
class EcranPiece extends ConsumerStatefulWidget {
  const EcranPiece(this.piece, {super.key});
  final Json piece;
  @override
  ConsumerState<EcranPiece> createState() => _EcranPieceState();
}

class _EcranPieceState extends ConsumerState<EcranPiece> {
  late var _octets = ref.read(apiProvider).octets('/cohorte/piece/${widget.piece['srv']}/');
  @override
  Widget build(BuildContext context) => Protege(
      child: Scaffold(
      appBar: Barre('${widget.piece['name']}', retour: () => Navigator.pop(context)),
      body: SafeArea(
          child: FutureBuilder(
              future: _octets,
              builder: (context, s) {
                if (s.hasError) {
                  final e = s.error;
                  return EtatVide(icone: 'x', ton: Ton.erreur, titre: tr('Fichier indisponible'), texte: e is ErreurApi ? tr(e.message) : tr('La demande n’a pas abouti.'), action: Bouton(tr('Réessayer'), petit: true, action: () {
                    setState(() => _octets = ref.read(apiProvider).octets('/cohorte/piece/${widget.piece['srv']}/'));
                  }));
                }
                if (!s.hasData) return Center(child: CircularProgressIndicator(semanticsLabel: tr('Chargement…')));
                return widget.piece['type'] == 'application/pdf'
                    ? PdfPreview(build: (_) => s.data!, useActions: false, canChangePageFormat: false, canChangeOrientation: false, canDebug: false)
                    : InteractiveViewer(maxScale: 5, child: Center(child: Image.memory(s.data!, semanticLabel: '${widget.piece['name']}')));
              }))));
}
