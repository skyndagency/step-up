import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../core/api.dart';
import '../core/langue.dart';
import 'composants.dart';
import 'theme.dart';

/// PDF prêt, et ce qu'il faut en dire (vide : rien à signaler).
typedef DocumentPdf = ({Uint8List octets, String avis});

/// Aperçu d'un PDF, page par page, et partage du même fichier.
class EcranPdf extends StatefulWidget {
  const EcranPdf({super.key, required this.titre, required this.fichier, required this.faire});
  final String titre;

  /// Nom du fichier partagé, sans « .pdf ».
  final String fichier;
  final Future<DocumentPdf> Function() faire;
  @override
  State<EcranPdf> createState() => _EcranPdfState();
}

class _EcranPdfState extends State<EcranPdf> {
  DocumentPdf? _pdf;
  final _pages = <ImageProvider>[];

  /// Pages montrées au plus : un long document ne doit pas remplir la mémoire du téléphone.
  static const _maximum = 12;
  bool _sansImages = false, _coupe = false;
  Object? _echec;
  double _ratio = 210 / 297;

  @override
  void initState() {
    super.initState();
    _faire();
  }

  Future<void> _faire() async {
    try {
      final pdf = await widget.faire();
      if (!mounted) return;
      setState(() => _pdf = pdf);
      await for (final p in Printing.raster(pdf.octets, dpi: 130)) {
        if (_pages.length == _maximum) {
          if (mounted) setState(() => _coupe = true);
          break;
        }
        final png = await p.toPng();
        if (!mounted) return;
        setState(() {
          _ratio = p.width / p.height;
          _pages.add(MemoryImage(png));
        });
      }
    } catch (e) {
      if (mounted) setState(() => _pdf == null ? _echec = e : _sansImages = true);
    }
  }

  Future<void> _partager() async {
    try {
      await Printing.sharePdf(bytes: _pdf!.octets, filename: '${widget.fichier.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]+'), ' ').trim()}.pdf');
    } catch (_) {
      if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
    }
  }

  @override
  Widget build(BuildContext context) => Ecran(
        ecart: 12,
        marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        barre: Barre(widget.titre, retour: () => Navigator.pop(context)),
        pied: [Bouton(tr('Partager ou enregistrer le PDF'), icone: 'dl', action: _pdf == null ? null : _partager)],
        enfants: [
          if (_echec != null) ...[
            Alerte(_echec is ErreurApi ? messageErreur(_echec) : tr('Le PDF n’a pas pu être créé. Réessayez.'), ton: Ton.erreur),
            Bouton(tr('Réessayer'), genre: Genre.secondaire, action: () {
              setState(() => _echec = null);
              return _faire();
            }),
          ],
          if (_pdf case (octets: _, :final avis) when avis.isNotEmpty) Alerte(avis, ton: Ton.attente),
          if (_sansImages) Alerte(tr('Aperçu indisponible sur cet appareil. Le PDF est prêt à être partagé.')),
          if (_pages.isEmpty && _echec == null && !_sansImages) AspectRatio(aspectRatio: _ratio, child: const Squelette(hauteur: 400)),
          for (final (i, p) in _pages.indexed)
            Container(
                // Fond blanc : une page de PDF est transparente, donc illisible en mode sombre.
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: context.c.line)),
                child: AspectRatio(aspectRatio: _ratio, child: InteractiveViewer(maxScale: 4, child: Image(image: p, fit: BoxFit.fill, semanticLabel: tr('Page {n}', {'n': i + 1}))))),
          if (_coupe) Alerte(tr('Aperçu des {n} premières pages. Le fichier partagé est complet.', {'n': _maximum})),
        ],
      );
}
