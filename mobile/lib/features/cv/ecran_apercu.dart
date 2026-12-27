import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart' show photoDonnees;
import 'editeur.dart';
import 'pdf.dart';

/// Octets de la photo du CV : seulement depuis notre serveur, ou embarqués.
Future<Uint8List?> lirePhotoCv(Api api, String? adresse) async {
  final o = photoDonnees(adresse);
  if (o != null || adresse == null || !adresse.startsWith('/api/cv/photo/?t=')) return o;
  return api.octets(adresse.substring('/api'.length));
}

/// Aperçu du PDF, page par page, et partage du même fichier.
class EcranApercuCv extends ConsumerStatefulWidget {
  const EcranApercuCv(this.ed, {super.key});
  final EditeurCv ed;
  @override
  ConsumerState<EcranApercuCv> createState() => _EcranApercuCvState();
}

class _EcranApercuCvState extends ConsumerState<EcranApercuCv> {
  Uint8List? _pdf;
  final _pages = <ImageProvider>[];
  bool _photoAbsente = false, _sansImages = false, _echec = false;
  double _ratio = 210 / 297;

  @override
  void initState() {
    super.initState();
    _faire();
  }

  Future<void> _faire() async {
    final cv = copie(widget.ed.cv);
    Uint8List? photo;
    if (cv['show_passport_photo'] == true && cv['passport_photo_url'] != null) {
      try {
        photo = await lirePhotoCv(ref.read(apiProvider), cv['passport_photo_url'] as String?);
      } on ErreurApi {
        photo = null;
      }
      _photoAbsente = photo == null;
    }
    try {
      final pdf = await construireCvPdf(cv, photo: photo);
      if (!mounted) return;
      setState(() => _pdf = pdf);
      await for (final p in Printing.raster(pdf, dpi: 130)) {
        final png = await p.toPng();
        if (!mounted) return;
        setState(() {
          _ratio = p.width / p.height;
          _pages.add(MemoryImage(png));
        });
      }
    } catch (_) {
      if (mounted) setState(() => _pdf == null ? _echec = true : _sansImages = true);
    }
  }

  Future<void> _partager() async {
    final n = '${widget.ed.perso['full_name'] ?? ''}'.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]+'), ' ').trim();
    try {
      await Printing.sharePdf(bytes: _pdf!, filename: 'CV - ${n.isEmpty ? 'STEP-Up' : n}.pdf');
    } catch (_) {
      if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
    }
  }

  @override
  Widget build(BuildContext context) => Ecran(
        ecart: 12,
        marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        barre: Barre(tr('Aperçu du CV'), retour: () => Navigator.pop(context)),
        pied: [Bouton(tr('Partager ou enregistrer le PDF'), icone: 'dl', action: _pdf == null ? null : _partager)],
        enfants: [
          if (_echec) Alerte(tr('Le PDF n’a pas pu être créé. Réessayez.'), ton: Ton.erreur),
          if (_photoAbsente && _pdf != null) Alerte(tr('La photo n’a pas pu être chargée : ce PDF est sans photo.'), ton: Ton.attente),
          if (_sansImages) Alerte(tr('Aperçu indisponible sur cet appareil. Le PDF est prêt à être partagé.')),
          if (_pages.isEmpty && !_echec && !_sansImages) AspectRatio(aspectRatio: _ratio, child: const Squelette(hauteur: 400)),
          for (final (i, p) in _pages.indexed)
            Container(
                decoration: BoxDecoration(border: Border.all(color: context.c.line)),
                child: AspectRatio(aspectRatio: _ratio, child: InteractiveViewer(maxScale: 4, child: Image(image: p, fit: BoxFit.fill, semanticLabel: tr('Page {n}', {'n': i + 1}))))),
        ],
      );
}
