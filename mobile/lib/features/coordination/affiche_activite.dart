import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/config.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/theme.dart' show rayon;
import 'activites_gestion.dart';

/// Affiche A4 d'une activité, avec les textes de celle du site (frontend/src/pages/Paiements.jsx) : elle est en français.
Future<Uint8List> afficheActivitePdf(ActiviteGeree a) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final fine = await f('300Light'), normale = await f('400Regular'), forte = await f('500Medium');
  final encre = PdfColor.fromHex('#0f1d2e'), doux = PdfColor.fromHex('#5b6b80'), marque = PdfColor.fromHex('#533afd'), lien = '$siteUrl/p/${a.code}';
  pw.Widget ligne(String t, {pw.Font? police, double taille = 16, PdfColor? couleur, double avant = 8, double? espace}) =>
      pw.Padding(padding: pw.EdgeInsets.only(top: avant), child: pw.Text(t, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: police ?? normale, fontSize: taille, color: couleur ?? encre, letterSpacing: espace)));
  final doc = pw.Document(title: '${a.titre} - STEP-Up', author: 'STEP-Up', theme: pw.ThemeData.withFont(base: normale, bold: forte, italic: normale, boldItalic: forte));
  doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => pw.Center(
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        ligne('STEP-UP · COORDINATION DES ÉTUDIANTS', police: forte, taille: 14, couleur: marque, espace: 2),
        ligne(a.titre, police: fine, taille: 34, avant: 16),
        if (a.debut != null || a.lieu.isNotEmpty) ligne([if (a.debut != null) _quandFr(a.debut!), if (a.lieu.isNotEmpty) a.lieu].join(' · '), taille: 18, couleur: doux),
        // Le prix sans les espaces insécables, absentes de la police.
        ligne(a.gratuite ? 'Gratuit' : a.prix.replaceAll(RegExp('[\u00a0\u202f]'), ' ').replaceAll(RegExp('[\u2066-\u2069\u200e\u200f]'), ''), police: forte, taille: 28, couleur: marque),
        pw.SizedBox(height: 28),
        pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: lien, width: 280, height: 280, color: encre),
        ligne(a.gratuite ? 'Scannez pour réserver votre place et recevoir votre billet d’entrée' : 'Scannez pour payer (Mobile Money ou virement) et recevoir votre billet d’entrée', taille: 18, avant: 24),
        ligne(lien, taille: 13, couleur: doux),
        ligne('ou saisissez ce code dans « Activités et paiements » :', taille: 13, couleur: doux, avant: 14),
        ligne(a.code, police: forte, taille: 24, espace: 4),
      ]))));
  return doc.save();
}

String _quandFr(DateTime d) {
  String x(int n) => '$n'.padLeft(2, '0');
  return '${x(d.day)}/${x(d.month)}/${d.year} à ${x(d.hour)} h ${x(d.minute)}';
}

/// Choisir plusieurs photos et leur légende. Se ferme avec les photos prêtes à partir.
class EcranPhotos extends ConsumerStatefulWidget {
  const EcranPhotos({super.key, required this.reste});

  /// Places restantes sur la fiche (40 photos au plus).
  final int reste;
  @override
  ConsumerState<EcranPhotos> createState() => _EcranPhotosState();
}

class _EcranPhotosState extends ConsumerState<EcranPhotos> {
  final _legende = TextEditingController();
  final _photos = <Fichier>[];
  bool _occupe = false;
  String? _erreur;
  @override
  void dispose() {
    _legende.dispose();
    super.dispose();
  }

  Future<void> _ajouter(Future<List<Fichier>> Function() choix) async {
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      final l = await choix();
      if (mounted) setState(() => _photos.addAll(l.take(widget.reste - _photos.length)));
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final reste = widget.reste - _photos.length;
    return Ecran(
        barre: Barre(tr('Ajouter des photos'), retour: () => Navigator.pop(context)),
        ecart: 16,
        pied: [
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Bouton(_photos.isEmpty ? tr('Envoyer') : tr('Envoyer {n} photo(s)', {'n': _photos.length}), icone: 'check', action: _photos.isEmpty || _occupe ? null : () => Navigator.pop(context, (_photos, _legende.text.trim()))),
        ],
        enfants: [
          Text(tr('Avant ou après l’activité : elles illustrent sa fiche. Encore {n} photo(s) possible(s).', {'n': reste}), style: Theme.of(context).textTheme.bodyMedium),
          Rangee(icone: 'image', titre: tr('Choisir des images'), detail: tr('Plusieurs à la fois'), action: _occupe || reste < 1 ? null : () => _ajouter(() => choisirImages(max: reste, cote: coteEcran))),
          Rangee(icone: 'scan', titre: tr('Prendre une photo'), action: _occupe || reste < 1
              ? null
              : () => _ajouter(() async {
                    final f = await choisirFichier(Source.camera, pdf: false, cote: coteEcran);
                    return [?f];
                  })),
          if (_occupe) const LinearProgressIndicator(minHeight: 2),
          if (_photos.isNotEmpty) ...[
            GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, children: [
              for (final f in _photos)
                Stack(fit: StackFit.expand, children: [
                  ClipRRect(borderRadius: rayon, child: Image.memory(f.octets, cacheWidth: 400, fit: BoxFit.cover, semanticLabel: tr('Photo de l’activité'))),
                  PositionedDirectional(top: 0, end: 0, child: Material(color: Theme.of(context).colorScheme.surface, shape: const CircleBorder(), child: BoutonIcone('x', libelle: tr('Retirer la photo'), action: () => setState(() => _photos.remove(f))))),
                ]),
            ]),
            Champ(tr('Légende'), controle: _legende, facultatif: true, max: 160, capitales: TextCapitalization.sentences, aide: tr('La même pour toutes ces photos.')),
          ],
        ]);
  }
}
