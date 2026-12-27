import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api.dart';
import '../emplois/emplois.dart' show texte;
import 'stage.dart';

const _mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

/// « 5 janvier 2027 », toujours en français : la lettre est un document officiel de l'établissement.
String dateLettre(Object? iso) {
  final d = iso is String ? DateTime.tryParse(iso)?.toLocal() : null;
  return d == null ? '…' : '${d.day == 1 ? '1er' : d.day} ${_mois[d.month - 1]} ${d.year}';
}

/// Lettre d'autorisation de stage académique, avec le texte de celle du site (frontend/src/pages/Stages.jsx, Letter).
Future<Uint8List> construireLettre(CodeStage c) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final fine = await f('300Light'), normale = await f('400Regular'), forte = await f('500Medium');
  final encre = PdfColor.fromHex('#0f1d2e'), doux = PdfColor.fromHex('#5b6b80'), trait = PdfColor.fromHex('#c9d3df'), marque = PdfColor.fromHex('#533afd'), fond = PdfColor.fromHex('#f4f6fb');
  final Json L = c.lettre, s = c.etudiant;
  String l(String k) => texte(L[k]);
  pw.TextStyle st(double t, {PdfColor? couleur, pw.Font? police}) => pw.TextStyle(font: police ?? normale, fontBold: forte, fontWeight: pw.FontWeight.normal, fontSize: t, color: couleur ?? encre, lineSpacing: 3);
  pw.TextSpan b(String t) => pw.TextSpan(text: t, style: st(11.5, police: forte));
  pw.TextSpan n(String t) => pw.TextSpan(text: t);
  pw.Widget p(List<pw.InlineSpan> x) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 11), child: pw.RichText(text: pw.TextSpan(style: st(11.5), children: x)));
  final noms = c.entreprises, matricule = texte(s['suId']);
  final doc = pw.Document(title: 'Lettre de stage académique - ${c.code}', author: 'STEP-Up');
  doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(56, 48, 56, 40),
      footer: (_) => pw.Center(child: pw.Text('Document généré par la plateforme STEP-Up · ${c.code}', style: st(8.5, couleur: doux))),
      build: (_) => [
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(flex: 3, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Text(c.etablissement, style: st(13, police: forte)), if (c.sigle.isNotEmpty) pw.Text(c.sigle, style: st(10.5, couleur: doux))])),
              pw.SizedBox(width: 20),
              pw.Expanded(flex: 2, child: pw.Text('Coordination des stages\nRéf. ${l('ref')}', textAlign: pw.TextAlign.right, style: st(10, couleur: doux))),
            ]),
            pw.Container(margin: const pw.EdgeInsets.only(top: 14, bottom: 26), height: 1, color: trait),
            pw.Center(child: pw.Text('Lettre d’autorisation de stage académique', textAlign: pw.TextAlign.center, style: st(18, police: fine))),
            pw.SizedBox(height: 24),
            p([
              n('Nous, Coordination des stages de ${c.etablissement}, certifions que '),
              b('${texte(s['prenom'])} ${texte(s['nom']).toUpperCase()}'.trim()),
              n('${matricule.isEmpty ? '' : ' (identifiant STEP-Up $matricule)'}, étudiant(e) régulièrement inscrit(e) en '),
              b(l('promotion').isEmpty ? '—' : l('promotion')),
              n(', ${l('faculte').isEmpty ? texte(s['filiere']) : l('faculte')}, est autorisé(e) à effectuer un '),
              b('stage académique'),
              n('${l('duree').isEmpty ? '' : ' d’une durée de ${l('duree')}'}, du '),
              b(dateLettre(L['debut'])),
              n(' au '),
              b(dateLettre(L['fin'])),
              n(', dans le cadre de la validation de son cursus.'),
            ]),
            if (l('objet').isNotEmpty) p([n('Objet du stage : ${l('objet')}.')]),
            if (noms.isNotEmpty) ...[
              p([n('Cette autorisation est valable '), b('uniquement'), n(' auprès des structures d’accueil suivantes :')]),
              for (final (i, x) in structures(c).indexed) pw.Padding(padding: const pw.EdgeInsets.only(left: 14, bottom: 6), child: pw.RichText(text: pw.TextSpan(style: st(11.5), children: [n('${i + 1}. '), b(x.$1), if (x.$2.isNotEmpty) n(' — ${x.$2}')]))),
              pw.SizedBox(height: 6),
            ],
            p([n('Encadreur académique : '), b(l('encadreur')), n('.')]),
            pw.Container(
                width: double.infinity,
                margin: const pw.EdgeInsets.only(top: 4, bottom: 16),
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(color: fond, border: pw.Border.all(color: trait)),
                child: pw.Column(children: [
                  pw.Text('Code d’autorisation', style: st(9.5, couleur: doux)),
                  pw.SizedBox(height: 4),
                  pw.Text(c.code, style: st(18, couleur: marque, police: forte)),
                  pw.SizedBox(height: 4),
                  pw.Text('${noms.isEmpty ? 'Valable pour ${c.maximum} structures d’accueil au maximum' : 'Valable uniquement auprès des structures ci-dessus'} · définitivement verrouillé dès qu’une structure valide le stage · vérifiable sur STEP-Up', textAlign: pw.TextAlign.center, style: st(9, couleur: doux)),
                ])),
            p([n('Le présent code vaut lettre officielle de stage académique. Nous remercions la structure d’accueil de bien vouloir encadrer l’étudiant(e) et de transmettre sa cotation de fin de stage à l’établissement par la plateforme STEP-Up.')]),
            pw.SizedBox(height: 14),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: pw.Text('Fait le ${dateLettre(c.creeLe)}', style: st(11.5))),
              pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [pw.Text('Pour la Coordination de l’établissement', style: st(11.5)), pw.Text(l('signataire'), style: st(11.5, police: forte)), pw.SizedBox(height: 4), pw.Text('Signature et cachet', style: st(9.5, couleur: doux))])),
            ]),
          ]));
  return doc.save();
}

/// Entreprises de la lettre : nom, puis adresse ou ville.
List<(String, String)> structures(CodeStage c) => [for (final e in (c.j['companies'] as List? ?? const [])) (texte((e as Map)['name']), texte(e['adresse']).isEmpty ? texte(e['ville']) : texte(e['adresse']))];
