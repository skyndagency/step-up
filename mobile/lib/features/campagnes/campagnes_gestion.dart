import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import 'campagnes.dart';

/// Campagnes d'inscription (`GET /campagnes/admin/`), réservées à l'administrateur.
final campagnesProvider = FutureProvider.autoDispose<List<Campagne>>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  return lireCampagnes(ref.read(apiProvider));
}, retry: (_, _) => null);

Future<List<Campagne>> lireCampagnes(Api api) async => [for (final x in liste((await api.get('/campagnes/admin/') as Json)['campaigns'])) Campagne(x)];

/// Une campagne avec ses inscrits (`GET /campagnes/admin/<id>/`).
final campagneGereeProvider = FutureProvider.autoDispose.family<Campagne, int>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Campagne(await ref.read(apiProvider).get('/campagnes/admin/$id/') as Json);
}, retry: (_, _) => null);

class Campagne {
  Campagne(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['name']);
  String get description => texte(j['description']);
  String get code => texte(j['code']);
  String get lien => lienCampagne(code);
  bool get active => j['active'] == true;
  String get public => texte(j['audience']);
  String get etat => texte(j['state']);
  DateTime? get debut => lireDate(j['starts_at']);
  DateTime? get fin => lireDate(j['ends_at']);
  int? get maximum => entier(j['max_signups']);
  int get inscrits => nombre(j['signups']);
  int get nouveaux => nombre(j['new_accounts']);
  List<(String, int)> get parUniversite => [for (final x in liste(j['by_university'])) (texte(x['university']), nombre(x['n']))];
  List<Json> get personnes => liste(j['people']);

  (String, Ton) get etatLu => switch (etat) {
        'open' => (tr('Ouverte'), Ton.ok),
        'paused' => (tr('En pause'), Ton.attente),
        'upcoming' => (tr('Pas encore ouverte'), Ton.info),
        'full' => (tr('Complète'), Ton.attente),
        _ => (tr('Terminée'), Ton.erreur),
      };

  /// « Du 3 janvier au 5 janvier 2027 »
  String get periode => [if (debut != null) tr('Dès le {x}', {'x': isole(moment(j['starts_at']))}), fin == null ? tr('Sans date de fin') : tr('Jusqu’au {x}', {'x': isole(moment(j['ends_at']))})].join(' · ');
}

Map<String, String> publicsCampagne() => {'etudiant': tr('Étudiants'), 'entreprise': tr('Entreprises'), 'universite': tr('Universités')};

/// Affiche A4 à imprimer, avec les textes de celle du site (frontend/src/pages/Campagnes.jsx) : elle est en français.
Future<Uint8List> affichePdf(Campagne c) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final fine = await f('300Light'), normale = await f('400Regular'), forte = await f('500Medium');
  final encre = PdfColor.fromHex('#0f1d2e'), doux = PdfColor.fromHex('#5b6b80'), marque = PdfColor.fromHex('#533afd');
  final invitation = switch (c.public) {
    'entreprise' => 'Scannez pour identifier votre entreprise et recevoir les demandes de stage',
    'auditoire' => 'Scannez avec votre téléphone : inscription en une minute, votre CP valide votre entrée',
    'universite' => 'Scannez pour identifier votre administration (département des stages)',
    _ => 'Scannez pour créer votre compte étudiant et votre CV',
  };
  final doc = pw.Document(title: '${c.nom} - STEP-Up', author: 'STEP-Up', theme: pw.ThemeData.withFont(base: normale, bold: forte, italic: normale, boldItalic: forte));
  doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => pw.Center(
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        pw.Text('STEP-UP PROGRAM', style: pw.TextStyle(font: forte, fontSize: 14, color: marque, letterSpacing: 2)),
        pw.SizedBox(height: 16),
        pw.Text(c.nom, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: fine, fontSize: 34, color: encre)),
        if (c.description.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 10), child: pw.Text(c.description, textAlign: pw.TextAlign.center, maxLines: 6, style: pw.TextStyle(font: normale, fontSize: 15, color: doux, lineSpacing: 3))),
        pw.SizedBox(height: 32),
        pw.BarcodeWidget(barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium), data: c.lien, width: 300, height: 300, color: encre),
        pw.SizedBox(height: 28),
        pw.Text(invitation, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: normale, fontSize: 18, color: encre)),
        pw.SizedBox(height: 8),
        pw.Text(c.lien, style: pw.TextStyle(font: normale, fontSize: 13, color: doux)),
        pw.SizedBox(height: 14),
        pw.Text(c.code, style: pw.TextStyle(font: forte, fontSize: 24, color: encre, letterSpacing: 5)),
        if (c.fin != null) pw.Padding(padding: const pw.EdgeInsets.only(top: 14), child: pw.Text('Jusqu’au ${_jourFr(c.fin!)}', style: pw.TextStyle(font: normale, fontSize: 12, color: doux))),
      ]))));
  return doc.save();
}

String _jourFr(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
