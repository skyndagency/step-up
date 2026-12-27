import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api.dart';
import 'cadrage.dart';
import 'editeur.dart';

/// Feuille A4 du CV : les trois modèles du site (cvcore.jsx, cv.css), 794 px de large ramenés à 210 mm.
/// Le texte du CV reste en français, comme sur le site, quelle que soit la langue de l'application.

double _px(num v) => v * PdfPageFormat.a4.width / 794;

const _mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

/// « 2025-03 » → « mars 2025 »
String moisCv(Object? m) {
  final p = '${m ?? ''}'.split('-'), n = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  return n < 1 || n > 12 ? p[0] : '${_mois[n - 1]} ${p[0]}';
}

String _periode(Json e) {
  final a = moisCv(e['start']), b = e['current'] == true ? 'aujourd’hui' : moisCv(e['end']);
  return a.isNotEmpty && b.isNotEmpty ? '$a – $b' : a + b;
}

/// Adresse web utilisable, ou vide.
String lienSur(Object? u) {
  var s = '${u ?? ''}'.trim();
  if (s.isEmpty) return '';
  if (!RegExp('^[a-z]+://', caseSensitive: false).hasMatch(s)) s = 'https://$s';
  final x = Uri.tryParse(s);
  return x != null && (x.scheme == 'http' || x.scheme == 'https') && x.host.isNotEmpty ? x.toString() : '';
}

String _lienCourt(String u) => u.replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');

const _icones = {
  'phone': '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a1 1 0 0 1-1 1A16 16 0 0 1 4 5a1 1 0 0 1 1-1z"/>',
  'mail': '<rect x="3" y="5" width="18" height="14" rx="1"/><path d="M3 7l9 6 9-6"/>',
  'pin': '<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>',
  'linkedin': '<rect x="3" y="3" width="18" height="18" rx="2"/><path d="M8 10v7M8 7v.01M12 17v-4a2 2 0 0 1 4 0v4M12 10v7"/>',
  'github': '<path d="M9 19c-4 1.2-4-2-6-2.5M15 21v-3.5a3 3 0 0 0-.9-2.3c3-.3 6.1-1.5 6.1-6.6a5 5 0 0 0-1.4-3.6 4.7 4.7 0 0 0-.1-3.5s-1.1-.3-3.6 1.4a12.4 12.4 0 0 0-6.4 0C6.2 1.3 5.1 1.6 5.1 1.6a4.7 4.7 0 0 0-.1 3.5 5 5 0 0 0-1.4 3.6c0 5.1 3.1 6.3 6.1 6.6a3 3 0 0 0-.9 2.3V21"/>',
  'portfolio': '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3z"/>',
};

class _Polices {
  const _Polices(this.fine, this.normale, this.forte, this.titres, this.titresFort, this.titresItalique, {required this.serif});
  final pw.Font fine, normale, forte, titres, titresFort, titresItalique;
  final bool serif;
}

Future<_Polices> _polices(Json cv) async {
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/InterTight_$n.ttf'));
  final fine = await f('300Light'), normale = await f('400Regular'), forte = await f('500Medium');
  // Times intégrée au PDF ne connaît que l'alphabet latin de base (ni « œ » ni « € ») : sinon, tout le CV reste en Inter Tight.
  final serif = cv['template'] == 'classique' && _pourTimes(jsonEncode([cv['personal'], cv['sections']])).runes.every((r) => r <= 0xff);
  return serif ? _Polices(fine, normale, forte, pw.Font.times(), pw.Font.timesBold(), pw.Font.timesItalic(), serif: true) : _Polices(fine, normale, forte, normale, forte, normale, serif: false);
}

String _pourTimes(String s) => s.replaceAll(RegExp('[‘’]'), "'").replaceAll(RegExp('[“”]'), '"').replaceAll(RegExp('[–—]'), '-').replaceAll('…', '...').replaceAll(RegExp('[\u202f\u2009]'), ' ').replaceAll('•', '·');

/// Fabrique le PDF. [photo] : image complète, cadrée d'après le CV.
Future<Uint8List> construireCvPdf(Json cv, {Uint8List? photo}) async {
  final f = await _Feuille.creer(cv, photo);
  return f.document().save();
}

class _Feuille {
  _Feuille._(this.cv, this.p, this.image, this.cadrage);

  static Future<_Feuille> creer(Json cv, Uint8List? photo) async {
    pw.ImageProvider? i;
    final k = Cadrage.lire(cv['passport_crop_data']);
    if (photo != null && k != null && cv['show_passport_photo'] == true) {
      try {
        i = pw.MemoryImage(photo);
      } catch (_) {
        i = null; // photo illisible : le CV sort sans elle
      }
    }
    return _Feuille._(cv, await _polices(cv), i, k);
  }

  final Json cv;
  final _Polices p;
  final pw.ImageProvider? image;
  final Cadrage? cadrage;

  static const _blanc = PdfColors.white;
  static final _encre = PdfColor.fromHex('#0f1d2e'), _doux = PdfColor.fromHex('#5b6b80'), _trait = PdfColor.fromHex('#e3e8ef'), _corps = PdfColor.fromHex('#2a3a4f');
  late final modele = modelesCv.containsKey(cv['template']) ? cv['template'] as String : 'moderne';
  late final accent = PdfColor.fromHex(RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch('${cv['color']}') ? cv['color'] as String : '#533afd');
  Json get _perso => (cv['personal'] as Map? ?? const {}).cast<String, dynamic>();
  String _v(Map m, String k) => '${m[k] ?? ''}'.trim();

  /// Blanc à [part] sur la couleur du CV.
  PdfColor _voile(double part) => PdfColor(accent.red + (1 - accent.red) * part, accent.green + (1 - accent.green) * part, accent.blue + (1 - accent.blue) * part);

  pw.Widget _t(String s, double taille, {PdfColor? c, pw.Font? f, double interligne = 1.4, double espace = 0, String? lien}) {
    final police = f ?? p.titres;
    final times = p.serif && (identical(police, p.titres) || identical(police, p.titresFort) || identical(police, p.titresItalique));
    final w = pw.Text(times ? _pourTimes(s) : s,
        style: pw.TextStyle(font: police, fontNormal: police, fontBold: police, fontItalic: police, fontSize: _px(taille), color: c ?? _encre, lineSpacing: _px(taille * (interligne - 1.2)), letterSpacing: _px(taille * espace), decoration: pw.TextDecoration.none));
    return lien == null ? w : pw.UrlLink(destination: lien, child: w);
  }

  pw.Widget _ecart(num v) => pw.SizedBox(height: _px(v));

  pw.Widget? _photo(double largeur) {
    final i = image, k = cadrage;
    if (i == null || k == null) return null;
    final l = _px(largeur), h = l / ratioPhoto, x = k.placer(l), arrondi = cv['photo_frame'] == 'rounded';
    final dessin = pw.SizedBox(width: l, height: h, child: pw.Stack(children: [pw.Positioned(left: x.x, top: x.y, child: pw.SizedBox(width: x.l, height: x.h, child: pw.Image(i, fit: pw.BoxFit.fill)))]));
    return arrondi ? pw.ClipRRect(horizontalRadius: _px(10), verticalRadius: _px(10), child: dessin) : pw.ClipRect(child: dessin);
  }

  // ── Blocs ──

  List<(String, String, String?)> _contacts() {
    final m = _perso, lieu = [_v(m, 'city'), _v(m, 'country')].where((s) => s.isNotEmpty).join(', ');
    return [
      if (_v(m, 'phone').isNotEmpty) ('phone', _v(m, 'phone'), null),
      if (_v(m, 'email').isNotEmpty) ('mail', _v(m, 'email'), 'mailto:${_v(m, 'email')}'),
      if (lieu.isNotEmpty) ('pin', lieu, null),
      for (final k in const ['linkedin', 'github', 'portfolio'])
        if (lienSur(m[k]) case final u when u.isNotEmpty) (k, _lienCourt(u), u),
    ];
  }

  pw.Widget _contact((String, String, String?) x, PdfColor c, {double? largeur}) {
    final hex = c.toHex().substring(0, 7);
    final t = _t(_coupable(x.$2, largeur == null ? 90 : 30), 11.5, c: c, f: p.normale, lien: x.$3);
    return pw.Row(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Padding(padding: pw.EdgeInsets.only(top: _px(1)), child: pw.SvgImage(width: _px(13), height: _px(13), svg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none" stroke="$hex" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">${_icones[x.$1]}</g></svg>')),
      pw.SizedBox(width: _px(6)),
      if (largeur == null) t else pw.SizedBox(width: _px(largeur), child: t),
    ]);
  }

  /// Coupe un mot trop long (adresse, lien) : le PDF ne va à la ligne qu'aux espaces.
  static String _coupable(String s, int max) => s.split(' ').map((m) {
        final b = StringBuffer();
        for (var i = 0; i < m.length; i += max) {
          if (i > 0) b.write('\n');
          b.write(m.substring(i, i + max > m.length ? m.length : i + max));
        }
        return b.toString();
      }).join(' ');

  /// Paragraphes d'un texte long, coupés en morceaux qui tiennent toujours sur une page.
  static List<String> _morceaux(String s) {
    final out = <String>[];
    for (var l in s.trimRight().replaceAll('\t', ' ').replaceAll('\r', '').split('\n')) {
      l = _coupable(l, 70);
      while (l.length > 600) {
        var i = l.lastIndexOf('. ', 600);
        i = i > 300 ? i + 1 : l.lastIndexOf(' ', 600);
        if (i < 1) i = 600;
        out.add(l.substring(0, i));
        l = l.substring(i).trimLeft();
      }
      out.add(l);
    }
    return out;
  }

  /// Une rubrique découpée en lignes : le titre reste avec le début de la première entrée, la suite peut changer de page.
  List<pw.Widget> _rubrique(Json s, {bool cote = false}) {
    final cle = s['key'];
    if (!rubriques.containsKey(cle) || s['visible'] == false) return const [];
    final e = [for (final x in s['items'] as List? ?? const []) if (x is Map && x['visible'] != false && entreeRemplie(x)) x.cast<String, dynamic>()];
    if (e.isEmpty) return const [];
    final doux = cote ? _voile(.75) : _doux, encre = cote ? _blanc : _encre;
    final lignes = switch (cle) {
      'skills' => _grille(e, cote ? 1 : 2, 8, 28, (x) {
          final n = (x['level'] is num ? x['level'] as num : num.tryParse('${x['level']}') ?? 0).toInt();
          return pw.Row(children: [
            pw.Expanded(child: _t(_coupable(_v(x, 'name'), cote ? 18 : 30), 12.5, c: encre)),
            pw.SizedBox(width: _px(12)),
            for (var i = 1; i <= 5; i++) pw.Container(width: _px(8), height: _px(8), margin: pw.EdgeInsets.only(left: i == 1 ? 0 : _px(3)), decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, color: i <= n ? (cote ? _blanc : accent) : (cote ? _voile(.28) : _trait))),
          ]);
        }),
      'languages' => _grille(e, cote ? 1 : modele == 'minimal' ? 2 : 3, 8, 20, (x) => _colonne([_t(_v(x, 'name'), 12.5, c: encre, f: p.titresFort), if (_v(x, 'level').isNotEmpty) _t(_v(x, 'level'), 11.5, c: doux)])),
      'references' => _grille(e, 2, 12, 24, (x) => _colonne([
            if (_v(x, 'name').isNotEmpty) _t(_v(x, 'name'), 12.5, f: p.titresFort),
            if ([_v(x, 'role'), _v(x, 'company')].any((t) => t.isNotEmpty)) _t([_v(x, 'role'), _v(x, 'company')].where((t) => t.isNotEmpty).join(' · '), 11.5),
            if (_v(x, 'contact').isNotEmpty) _t(_coupable(_v(x, 'contact'), 44), 11.5, c: _doux),
          ])),
      _ => [for (final (i, x) in e.indexed) ..._entree(cle as String, x, derniere: i == e.length - 1)],
    };
    return _section(rubriques[cle]!.titre, lignes, cote: cote);
  }

  pw.Widget _colonne(List<pw.Widget> l) => pw.Column(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.start, children: l);

  List<pw.Widget> _grille(List<Json> e, int n, num ecartV, num ecartH, pw.Widget Function(Json) un) => [
        for (var i = 0; i < e.length; i += n)
          pw.Padding(
              padding: pw.EdgeInsets.only(top: i == 0 ? 0 : _px(ecartV)),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                for (var k = 0; k < n; k++) ...[if (k > 0) pw.SizedBox(width: _px(ecartH)), pw.Expanded(child: i + k < e.length ? un(e[i + k]) : pw.SizedBox())],
              ])),
      ];

  List<pw.Widget> _entree(String cle, Json x, {required bool derniere}) {
    final (titre, org, quand, lien) = switch (cle) {
      'experience' => (_v(x, 'role'), [_v(x, 'company'), _v(x, 'city')], _periode(x), ''),
      'education' => (_v(x, 'diploma'), [_v(x, 'school'), _v(x, 'city')], _periode(x), ''),
      _ => (_v(x, 'title'), const <String>[], moisCv(x['date']), lienSur(x['link'])),
    };
    final texte = _v(x, 'description').isEmpty ? const <String>[] : _morceaux(_v(x, 'description')), o = org.where((t) => t.isNotEmpty).join(' · ');
    pw.Widget para(String t) => t.trim().isEmpty ? _ecart(10) : pw.Padding(padding: pw.EdgeInsets.only(bottom: _px(4)), child: _t(t, 12.5, c: _corps, interligne: 1.5));
    final tete = _colonne([
      if (titre.isNotEmpty) _t(_coupable(titre, 60), 13.5, f: p.titresFort),
      if (o.isNotEmpty) pw.Padding(padding: pw.EdgeInsets.only(top: _px(1)), child: _t(_coupable(o, 60), 12, c: _doux, f: p.normale)),
      if (lien.isNotEmpty) pw.Padding(padding: pw.EdgeInsets.only(top: _px(2)), child: _t(_coupable(_lienCourt(lien), 70), 11.5, c: accent, f: p.normale, lien: lien)),
      if (texte.isNotEmpty) pw.Padding(padding: pw.EdgeInsets.only(top: _px(6)), child: para(texte.first)),
    ]);
    final date = _t(quand, 11, c: _doux, f: p.normale);
    final debut = modele == 'minimal'
        ? pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Expanded(child: tete), pw.SizedBox(width: _px(16)), date])
        : pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(width: _px(_colDate), child: pw.Padding(padding: pw.EdgeInsets.only(top: _px(2)), child: date)), pw.SizedBox(width: _px(16)), pw.Expanded(child: tete)]);
    return [
      debut,
      for (final t in texte.skip(1)) modele == 'minimal' ? para(t) : pw.Padding(padding: pw.EdgeInsets.only(left: _px(_colDate + 16)), child: para(t)),
      if (!derniere) _ecart(14),
    ];
  }

  double get _colDate => modele == 'moderne' ? 96 : 112;

  List<pw.Widget> _section(String titre, List<pw.Widget> lignes, {bool cote = false}) {
    if (lignes.isEmpty) return const [];
    final couleur = cote ? _voile(.72) : modele == 'moderne' ? accent : modele == 'minimal' ? _doux : _encre;
    if (modele == 'minimal') {
      pw.Widget ligne(pw.Widget x, [pw.Widget? t]) => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(width: _px(128), child: t), pw.SizedBox(width: _px(20)), pw.Expanded(child: x)]);
      return [
        _ecart(20),
        pw.Container(
            padding: pw.EdgeInsets.only(top: _px(16)),
            decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _trait, width: _px(1)))),
            child: ligne(lignes.first, pw.Padding(padding: pw.EdgeInsets.only(top: _px(2)), child: _t(titre.toUpperCase(), 11, c: couleur, f: p.normale, espace: .1)))),
        for (final l in lignes.skip(1)) ligne(l),
      ];
    }
    final t = modele == 'classique' ? _t(titre.toUpperCase(), 12, c: couleur, espace: .16) : _t(titre.toUpperCase(), 11, c: couleur, f: p.forte, espace: .12);
    final tete = modele == 'classique'
        ? pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisSize: pw.MainAxisSize.min, children: [
            t,
            _ecart(6),
            pw.Stack(children: [pw.Container(height: _px(1), color: _trait), pw.Container(height: _px(1), width: _px(36), color: accent)]),
          ])
        : cote
            ? t
            : pw.Row(children: [t, pw.SizedBox(width: _px(10)), pw.Expanded(child: pw.Container(height: _px(1), color: _trait))]);
    return [_ecart(26), _colonne([tete, _ecart(12), lignes.first]), ...lignes.skip(1)];
  }

  List<pw.Widget> _profil() {
    final s = _v(_perso, 'summary');
    return s.isEmpty ? const [] : _section('Profil', [for (final t in _morceaux(s)) t.trim().isEmpty ? _ecart(10) : pw.Padding(padding: pw.EdgeInsets.only(bottom: _px(5)), child: _t(t, 13, interligne: 1.6))]);
  }

  pw.Widget _identite() {
    final titre = _v(_perso, 'title'), nom = _v(_perso, 'full_name');
    return _colonne([
      _t(nom.isEmpty ? 'Votre nom' : nom, switch (modele) { 'moderne' => 38, 'minimal' => 40, _ => 32 }, f: modele == 'classique' ? p.titres : p.fine, interligne: 1.15, espace: modele == 'classique' ? 0 : modele == 'minimal' ? -.03 : -.02),
      if (titre.isNotEmpty)
        pw.Padding(
            padding: pw.EdgeInsets.only(top: _px(6)),
            child: modele == 'minimal'
                ? pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [pw.Container(width: _px(18), height: _px(2), color: accent), pw.SizedBox(width: _px(10)), pw.Expanded(child: _t(titre, 15, c: _doux, f: p.fine))])
                : _t(titre, 15, c: accent, f: modele == 'classique' ? p.titresItalique : p.normale)),
    ]);
  }

  /// Pastille « Candidat · Cohorte 1 » et matricule, envoyée par le serveur.
  pw.Widget? _pastille({bool cote = false}) {
    final b = cv['badge'];
    if (b is! Map || _v(b, 'matricule').isEmpty) return null;
    final c = cote ? _blanc : accent;
    return pw.Container(
        padding: pw.EdgeInsets.symmetric(horizontal: _px(10), vertical: _px(cote ? 8 : 5)),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: cote ? _voile(.45) : accent, width: _px(1)), borderRadius: pw.BorderRadius.circular(_px(4))),
        child: _colonne([
          _t(_v(b, 'label'), 10.5, c: cote ? _voile(.8) : _doux, f: p.normale),
          _t(_v(b, 'matricule'), 12.5, c: c, f: p.forte),
          if (cote) _t('STEP-Up Program', 10, c: _voile(.72), f: p.normale),
        ]));
  }

  // ── Page ──

  pw.Document document() {
    final nom = _v(_perso, 'full_name');
    final d = pw.Document(title: nom.isEmpty ? 'CV' : 'CV - $nom', author: nom, creator: 'STEP-Up', theme: pw.ThemeData.withFont(base: p.normale, bold: p.forte, italic: p.normale, boldItalic: p.forte));
    final s = [for (final x in cv['sections'] as List? ?? const []) if (x is Map) x.cast<String, dynamic>()];
    if (modele == 'moderne') {
      final contacts = _contacts(), photo = _photo(186), pastille = _pastille(cote: true);
      List<pw.Widget> marge(List<pw.Widget> l, double m) => [for (final x in l) pw.Padding(padding: pw.EdgeInsets.symmetric(horizontal: _px(m)), child: x)];
      final cote = [
        if (photo != null) pw.Center(child: photo),
        if (pastille != null) ...[_ecart(photo == null ? 0 : 18), pastille],
        ..._section('Contact', [for (final (i, x) in contacts.indexed) pw.Padding(padding: pw.EdgeInsets.only(top: i == 0 ? 0 : _px(9)), child: _contact(x, _voile(.92), largeur: 167))], cote: true),
        for (final x in s) if (x['key'] == 'skills' || x['key'] == 'languages') ..._rubrique(x, cote: true),
      ];
      final centre = [_ecart(8), _identite(), ..._profil(), for (final x in s) if (x['key'] != 'skills' && x['key'] != 'languages') ..._rubrique(x)];
      pw.Column colonne(List<pw.Widget> l) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: l);
      d.addPage(pw.MultiPage(
        pageTheme: pw.PageTheme(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.only(top: _px(44), bottom: _px(40)),
            buildBackground: (_) => pw.FullPage(ignoreMargins: true, child: pw.Align(alignment: pw.Alignment.centerLeft, child: pw.Container(width: _px(238), color: accent)))),
        build: (_) => [
          pw.Partitions(children: [
            pw.Partition(width: _px(238), child: colonne(marge(cote, 26))),
            pw.Partition(child: colonne(marge(centre, 44))),
          ])
        ],
      ));
      return d;
    }
    final mini = modele == 'minimal', photo = _photo(mini ? 92 : 118), pastille = _pastille(), contacts = _contacts();
    final ident = pw.Expanded(
        child: _colonne([
      _identite(),
      if (pastille != null) ...[_ecart(10), pastille],
      if (contacts.isNotEmpty) ...[_ecart(14), pw.Wrap(spacing: _px(16), runSpacing: _px(6), children: [for (final x in contacts) _contact(x, _doux)])],
    ]));
    d.addPage(pw.MultiPage(
      pageTheme: pw.PageTheme(pageFormat: PdfPageFormat.a4, margin: mini ? pw.EdgeInsets.symmetric(horizontal: _px(72), vertical: _px(68)) : pw.EdgeInsets.symmetric(horizontal: _px(60), vertical: _px(56))),
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      build: (_) => [
        pw.Container(
            padding: pw.EdgeInsets.only(bottom: _px(mini ? 10 : 22)),
            decoration: mini ? null : pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: accent, width: _px(2)))),
            child: pw.Row(crossAxisAlignment: mini ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start, children: [
              if (mini && photo != null) ...[photo, pw.SizedBox(width: _px(24))],
              ident,
              if (!mini && photo != null) ...[pw.SizedBox(width: _px(28)), photo],
            ])),
        ..._profil(),
        for (final x in s) ..._rubrique(x),
      ],
    ));
    return d;
  }
}
