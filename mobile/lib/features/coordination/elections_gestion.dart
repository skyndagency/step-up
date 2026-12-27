import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../elections/elections.dart';

/// Toutes les élections, vues par la Coordination (`GET /elections/admin/`).
final electionsGestionProvider = FutureProvider.autoDispose<ElectionsGestion>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return ElectionsGestion(const {});
  return ElectionsGestion(await ref.read(apiProvider).get('/elections/admin/') as Json);
}, retry: (_, _) => null);

/// Une élection avec sa liste d'émargement.
final electionGereeProvider = FutureProvider.autoDispose.family<ElectionGeree, String>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return lireElection(ref.read(apiProvider), id);
}, retry: (_, _) => null);

final codesProvider = FutureProvider.autoDispose.family<List<CodeEnrolement>, String>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return lireCodes(ref.read(apiProvider), id);
}, retry: (_, _) => null);

Future<ElectionGeree> lireElection(Api api, String id) async => ElectionGeree(await api.get('/elections/admin/$id/') as Json);
Future<List<CodeEnrolement>> lireCodes(Api api, String id) async => [for (final x in liste((await api.get('/elections/admin/$id/codes/') as Json)['codes'])) CodeEnrolement(x)];

void actualiserElections(ProviderContainer k, String id) {
  k.invalidate(electionsGestionProvider);
  k.invalidate(electionGereeProvider(id));
  k.invalidate(urneProvider(id));
}

typedef AuditoireRef = ({int id, String nom, String universite});

class ElectionsGestion {
  ElectionsGestion(Json j)
      : elections = [for (final x in liste(j['elections'])) ElectionGeree(x)],
        auditoires = [for (final x in liste(j['auditoires'])) (id: nombre(x['id']), nom: texte(x['name']), universite: texte(x['university']))];
  final List<ElectionGeree> elections;
  final List<AuditoireRef> auditoires;
}

class ElectionGeree extends Election {
  ElectionGeree(super.j);
  String get codeAcces => texte(j['access_code']);

  /// tous | universite | auditoire, et l'université (nom) ou l'auditoire (numéro) visé.
  String get portee => texte(j['scope']);
  String get porteeValeur => texte(j['scope_value']);
  Json get _s => objet(j['stats']);
  int get acces => nombre(_s['accesses']);
  int get votes => nombre(_s['voted']);
  int get aValider => nombre(_s['pending']);
  int get codesFaits => nombre(objet(j['codes'])['total']);
  int get codesUtilises => nombre(objet(j['codes'])['used']);
  bool get urneIntacte => objet(j['chain'])['valid'] == true;
  int get rupture => nombre(objet(j['chain'])['broken_at']);

  /// Postes et candidatures ne changent plus dès l'ouverture du vote.
  bool get figee => phase.index >= Phase.vote.index;
  List<Json> get observateurs => liste(j['observers']);
  List<Votant> get votants => [for (final x in liste(j['voters'])) Votant(x)];
  List<PosteGere> get postesGeres => [for (final x in liste(j['posts'])) PosteGere(x)];
  (PosteGere, CandidatureElection)? dossier(int id) {
    for (final p in postesGeres) {
      for (final c in p.candidatures) {
        if (c.id == id) return (p, c);
      }
    }
    return null;
  }
}

class PosteGere extends Poste {
  PosteGere(super.j);

  /// À valider d'abord.
  List<CandidatureElection> get candidatures => [for (final x in liste(j['candidates'])) CandidatureElection(x)]..sort((a, b) => (a.statut == 'pending' ? 0 : 1) - (b.statut == 'pending' ? 0 : 1));
}

class CandidatureElection extends MaCandidature {
  CandidatureElection(super.j);
  String get email => texte(j['email']);
}

class Votant {
  Votant(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['name']);
  String get email => texte(j['email']);
  String get moyen => texte(j['via']);
  bool get aVote => j['voted'] == true;
  String get enroleLe => texte(j['enrolled_at']);
}

class CodeEnrolement {
  CodeEnrolement(this.j);
  final Json j;
  String get code => texte(j['code']);
  bool get utilise => j['used'] == true;
}

Map<String, String> porteesElection() => {'tous': tr('Tous les étudiants STEP-Up'), 'universite': tr('Une université ou un institut'), 'auditoire': tr('Un auditoire')};

/// Codes à découper, avec les textes de la feuille du site (frontend/src/pages/Elections.jsx) : elle est en français.
Future<Uint8List> codesPdf(ElectionGeree e, List<String> codes) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final normale = await f('400Regular'), forte = await f('500Medium');
  final encre = PdfColor.fromHex('#0f1d2e'), doux = PdfColor.fromHex('#5b6b80'), marque = PdfColor.fromHex('#533afd'), trait = PdfColor.fromHex('#b9b9f9');
  final petit = pw.TextStyle(font: normale, fontSize: 8, color: doux);
  final doc = pw.Document(title: 'Codes d’enrôlement - ${e.titre}', author: 'STEP-Up', theme: pw.ThemeData.withFont(base: normale, bold: forte, italic: normale, boldItalic: forte));
  pw.Widget carte(String? c) => pw.Expanded(
      child: c == null
          ? pw.SizedBox()
          : pw.Container(
              margin: const pw.EdgeInsets.all(4),
              padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: trait, style: pw.BorderStyle.dashed)),
              child: pw.Column(children: [
                pw.Text('STEP-Up · Élections', style: petit),
                pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5), child: pw.Text(c, style: pw.TextStyle(font: forte, fontSize: 14, color: marque, letterSpacing: 1))),
                pw.Text('Onglet « Enrôlement »', style: petit),
              ])));
  doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      maxPages: 400,
      footer: (x) => pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('${x.pageNumber} / ${x.pagesCount}', style: petit)),
      build: (_) => [
            pw.Text('${e.titre} · codes d’enrôlement', style: pw.TextStyle(font: normale, fontSize: 17, color: encre)),
            pw.Padding(padding: const pw.EdgeInsets.only(top: 4, bottom: 10), child: pw.Text('Module : code d’accès ${e.codeAcces} · un code par électeur, à usage unique.', style: pw.TextStyle(font: normale, fontSize: 10, color: doux))),
            for (var i = 0; i < codes.length; i += 3) pw.Row(children: [for (var k = i; k < i + 3; k++) carte(codes.elementAtOrNull(k))]),
          ]));
  return doc.save();
}
