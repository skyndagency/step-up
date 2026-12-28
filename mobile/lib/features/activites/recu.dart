import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/lecture.dart';

/// Texte lisible par la police du PDF : sans espaces insécables ni marques de sens.
String _net(String s) => s.replaceAll(RegExp('[\u00a0\u202f]'), ' ').replaceAll(RegExp('[\u2066-\u2069\u200e\u200f]'), '');
String _quand(Object? iso) {
  final d = lireDate(iso);
  String x(int n) => '$n'.padLeft(2, '0');
  return d == null ? '' : '${x(d.day)}/${x(d.month)}/${d.year} à ${x(d.hour)} h ${x(d.minute)}';
}

/// Lignes du reçu, celles du site (frontend/src/pages/Paiements.jsx, receipt).
List<(String, String)> lignesRecu(Json p, String nom) => [
      ('Reçu n°', texte(p['reference'])),
      ('Payé par', nom),
      ('Activité', texte(objet(p['activity'])['title'])),
      ('Montant', _net(montant(p['amount'], texte(p['currency'])))),
      ('Moyen', [texte(p['method_label']), texte(p['operator_label'])].where((x) => x.isNotEmpty).join(' · ')),
      ('Confirmé le', _quand(p['confirmed_at'])),
      if (p['provider'] == 'test') ('Mode', 'TEST : aucun argent réel'),
    ];

/// Reçu d'un paiement confirmé. Document en français, comme sur le site.
Future<Uint8List> recuPdf(Json p, String nom) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final fine = await f('300Light'), normale = await f('400Regular'), forte = await f('500Medium');
  final encre = PdfColor.fromHex('#0f1d2e'), doux = PdfColor.fromHex('#5b6b80'), marque = PdfColor.fromHex('#533afd'), trait = PdfColor.fromHex('#c9d3df');
  final doc = pw.Document(title: 'Reçu ${texte(p['reference'])} - STEP-Up', author: 'STEP-Up', theme: pw.ThemeData.withFont(base: normale, bold: forte, italic: normale, boldItalic: forte));
  doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(56),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('STEP-UP · COORDINATION DES ÉTUDIANTS', style: pw.TextStyle(font: forte, fontSize: 11, color: marque, letterSpacing: 1.5)),
            pw.SizedBox(height: 14),
            pw.Text('Reçu de paiement', style: pw.TextStyle(font: fine, fontSize: 30, color: encre)),
            pw.SizedBox(height: 24),
            for (final (k, v) in lignesRecu(p, nom))
              pw.Container(
                  padding: const pw.EdgeInsets.symmetric(vertical: 9),
                  decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: trait, width: .7))),
                  child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.SizedBox(width: 130, child: pw.Text(k, style: pw.TextStyle(fontSize: 12, color: doux))),
                    pw.Expanded(child: pw.Text(v, style: pw.TextStyle(fontSize: 12, color: encre))),
                  ])),
          ])));
  return doc.save();
}
