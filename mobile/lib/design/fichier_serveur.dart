import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/langue.dart';
import '../core/session.dart';
import 'apercu_pdf.dart';
import 'composants.dart';
import 'jetons.dart';
import 'theme.dart';

/// Fichier protégé du serveur, gardé tant qu'un écran l'affiche et jamais écrit sur le téléphone.
final octetsProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, chemin) {
  ref.watch(moiProvider.select((u) => u?.id));
  return ref.read(apiProvider).octets(chemin);
}, retry: (_, _) => null);

/// Image protégée. Pendant l'attente ou en cas d'échec, [defaut] occupe la place.
class ImageServeur extends ConsumerWidget {
  const ImageServeur(this.chemin, {super.key, required this.defaut, this.libelle, this.largeur = 1000});
  final String chemin;
  final Widget defaut;

  /// Description lue à voix haute ; null : image décorative.
  final String? libelle;

  /// Largeur de décodage en pixels, pour ne pas remplir la mémoire.
  final int largeur;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = ref.watch(octetsProvider(chemin)).value;
    if (o == null) return defaut;
    return Image.memory(o, fit: BoxFit.cover, cacheWidth: largeur, gaplessPlayback: true, semanticLabel: libelle, excludeFromSemantics: libelle == null, errorBuilder: (_, _, _) => defaut);
  }
}

/// Ouvre un PDF ou une image du serveur en plein écran, avec le partage du même fichier.
Future<void> ouvrirFichier(BuildContext context, WidgetRef ref, {required String chemin, required String titre, required String nom, required bool pdf}) {
  final api = ref.read(apiProvider);
  return Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => pdf ? EcranPdf(titre: titre, fichier: nom.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), ''), faire: () async => (octets: await api.octets(chemin), avis: '')) : _EcranImage(titre: titre, nom: nom, lire: () => api.octets(chemin))));
}

class _EcranImage extends StatefulWidget {
  const _EcranImage({required this.titre, required this.nom, required this.lire});
  final String titre, nom;
  final Future<Uint8List> Function() lire;
  @override
  State<_EcranImage> createState() => _EcranImageState();
}

class _EcranImageState extends State<_EcranImage> {
  Uint8List? _o;
  Object? _erreur;
  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    try {
      final o = await widget.lire();
      if (mounted) setState(() => _o = o);
    } catch (e) {
      if (mounted) setState(() => _erreur = e);
    }
  }

  Future<void> _partager() async {
    final nom = '${widget.nom.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]+'), ' ').replaceFirst(RegExp(r'\.[^.]*$'), '').trim()}.jpg';
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(_o!, mimeType: 'image/jpeg', name: nom)], fileNameOverrides: [nom]));
    } catch (_) {
      if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
    }
  }

  @override
  Widget build(BuildContext context) => Ecran(
        ecart: 12,
        marge: const EdgeInsets.all(16),
        barre: Barre(widget.titre, retour: () => Navigator.pop(context)),
        pied: [Bouton(tr('Partager ou enregistrer l’image'), icone: 'dl', action: _o == null ? null : _partager)],
        enfants: [
          if (_erreur != null) ...[
            Alerte(messageErreur(_erreur), ton: Ton.erreur),
            Bouton(tr('Réessayer'), genre: Genre.secondaire, action: () {
              setState(() => _erreur = null);
              return _lire();
            }),
          ] else if (_o == null)
            const Squelette(hauteur: 360)
          else
            InteractiveViewer(maxScale: 5, child: Image.memory(_o!, cacheWidth: 2000, semanticLabel: widget.titre, errorBuilder: (_, _, _) => Alerte(tr('Aperçu indisponible sur cet appareil.'), ton: Ton.attente))),
        ],
      );
}

/// Fichier publié (avis, communiqué) : titre, détail, et ouverture en plein écran. [actions] : gestion par son auteur.
class CarteFichier extends StatelessWidget {
  const CarteFichier({super.key, required this.titre, required this.texte, required this.detail, required this.pdf, required this.nouveau, required this.epingle, this.miniature, required this.ouvrir, this.actions = const []});
  final String titre, texte, detail;
  final bool pdf, nouveau, epingle;
  final String? miniature;
  final VoidCallback ouvrir;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: epingle ? c.lineStrong : c.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
              button: true,
              child: InkWell(
                  onTap: ouvrir,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (miniature != null) AspectRatio(aspectRatio: 16 / 9, child: ImageServeur(miniature!, largeur: 800, defaut: ColoredBox(color: c.wash, child: Center(child: Icone('image', couleur: c.action))))),
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icone(pdf ? 'book' : 'image', couleur: c.action),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                            Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(pdf ? 'PDF' : 'JPEG'), if (nouveau) Etiquette(tr('Nouveau'), ton: Ton.ok), if (epingle) Etiquette(tr('Épinglé'), ton: Ton.attente)]),
                            Text(titre, style: Textes.subtitle.copyWith(color: c.ink)),
                            if (texte.isNotEmpty) Text(texte, style: context.corps.copyWith(color: c.ink2)),
                            Text(detail, style: Textes.caption.copyWith(color: c.ink3)),
                          ])),
                          const Chevron(),
                        ])),
                  ]))),
          if (actions.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Wrap(spacing: 16, runSpacing: 4, children: actions)),
        ]));
  }
}

/// Barre de résultat : libellé, valeur et part remplie (de 0 à 1).
class Jauge extends StatelessWidget {
  const Jauge({super.key, required this.libelle, required this.valeur, required this.part, this.forte = false});
  final String libelle, valeur;
  final double part;
  final bool forte;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (forte) Padding(padding: const EdgeInsetsDirectional.only(end: 6, top: 2), child: Icone('check', taille: 18, couleur: c.action)),
        Expanded(child: Text(libelle, style: Textes.bodyStrong.copyWith(color: c.ink))),
        const SizedBox(width: 8),
        Text(valeur, style: Textes.label.copyWith(color: c.ink2)),
      ]),
      ExcludeSemantics(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: part.clamp(0, 1), minHeight: 6, color: forte ? c.action : c.ink4, backgroundColor: c.wash))),
    ]));
  }
}
