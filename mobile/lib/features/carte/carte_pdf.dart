import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/modeles.dart';

/// Carte de membre à imprimer, au format d'une carte bancaire (85,6 × 54 mm) sur une page A4. Texte français, comme sur le site.
Future<Uint8List> cartePdf(CarteMembre m, {Uint8List? photo}) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final normale = await f('400Regular'), forte = await f('500Medium');
  final nuit = PdfColor.fromHex('#182659'), indigo = PdfColor.fromHex('#533afd'), blanc = PdfColors.white, doux = PdfColor.fromHex('#d6d9fc'), jaune = PdfColor.fromHex('#f7c918');
  const mm = PdfPageFormat.mm, l = 85.6 * mm, h = 54 * mm;
  pw.Widget t(String s, double taille, PdfColor c, {bool gras = false, int max = 1, double espace = 0}) => pw.Text(s, maxLines: max, overflow: pw.TextOverflow.clip, style: pw.TextStyle(font: gras ? forte : normale, fontSize: taille, color: c, letterSpacing: espace));

  pw.Widget portrait() {
    const lp = 15 * mm, hp = 18.75 * mm;
    pw.Widget fond(pw.Widget? x) => pw.ClipRRect(horizontalRadius: 4, verticalRadius: 4, child: pw.Container(width: lp, height: hp, color: doux, child: x));
    if (photo == null) return fond(null);
    final pw.MemoryImage image;
    try {
      image = pw.MemoryImage(photo);
    } catch (_) {
      return fond(null); // Photo d'un format que le PDF ne lit pas : la carte reste utilisable sans elle.
    }
    final k = m.cadrage, cadre = k != null && k['w'] is num && k['w'] != 0;
    if (!cadre) return fond(pw.Image(image, width: lp, height: hp, fit: pw.BoxFit.cover));
    // Même cadrage que sur la carte à l'écran : largeur agrandie de « zoom », centrée sur « cx » et « cy ».
    double v(String n, double d) => k[n] is num ? (k[n] as num).toDouble() : d;
    final li = lp * v('zoom', 1).clamp(1, 6), hi = li * (image.height ?? 1) / (image.width ?? 1);
    return fond(pw.Stack(overflow: pw.Overflow.clip, children: [pw.Positioned(left: (lp - li) * v('cx', .5), top: (hp - hi) * v('cy', .45), child: pw.Image(image, width: li, height: hi, fit: pw.BoxFit.fill))]));
  }

  final e = m.emiseLe?.toLocal();
  String x(int n) => '$n'.padLeft(2, '0');
  final doc = pw.Document(title: 'Carte de membre STEP-Up - ${m.matricule}', author: 'STEP-Up', theme: pw.ThemeData.withFont(base: normale, bold: forte, italic: normale, boldItalic: forte));
  doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20 * mm),
      build: (_) => pw.Align(
          alignment: pw.Alignment.topLeft,
          child: pw.ClipRRect(
              horizontalRadius: 3 * mm,
              verticalRadius: 3 * mm,
              child: pw.Container(
                  width: l,
                  height: h,
                  color: nuit,
                  child: pw.Stack(children: [
                    pw.Positioned(top: -15 * mm, right: -10 * mm, child: pw.Container(width: 46 * mm, height: 46 * mm, decoration: pw.BoxDecoration(color: PdfColor(indigo.red, indigo.green, indigo.blue, .55), shape: pw.BoxShape.circle))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 4.4 * mm, vertical: 4 * mm),
                        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [t('STEP-UP', 8, blanc, gras: true, espace: .8), t('CARTE DE MEMBRE', 6.5, doux, gras: true, espace: .6)]),
                          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                            portrait(),
                            pw.SizedBox(width: 3 * mm),
                            pw.Expanded(
                                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                              t('${m.nom} ${m.postnom}'.trim().toUpperCase(), 9.5, blanc, gras: true, max: 2),
                              t(m.prenom, 9.5, blanc, gras: true),
                              pw.SizedBox(height: 2),
                              t(m.universite, 6.5, doux, max: 2),
                              pw.SizedBox(height: 3),
                              t(m.matricule, 7.5, blanc, gras: true),
                            ])),
                            pw.SizedBox(width: 3 * mm),
                            pw.Container(padding: const pw.EdgeInsets.all(3), color: blanc, child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: m.matricule, width: 16 * mm, height: 16 * mm)),
                          ]),
                          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [t(e == null ? '' : 'Émise le ${x(e.day)}/${x(e.month)}/${e.year}', 6.5, doux), t(m.cohorte.length < 2 ? '' : 'Cohorte ${m.cohorte.substring(1)}', 6.5, jaune)]),
                        ])),
                  ]))))));
  return doc.save();
}
