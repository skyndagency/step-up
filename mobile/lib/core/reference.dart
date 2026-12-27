import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'format.dart';

/// Un choix d'une liste avec recherche. [valeur] est envoyée au serveur, [nom] est affiché.
class Choix {
  Choix(this.valeur, this.nom, {this.detail = '', String cles = ''}) : recherche = normaliser('$nom $detail $cles');
  final String valeur, nom, detail, recherche;
}

/// Listes de référence du site (pays, villes, niveaux, filières, universités), embarquées pour fonctionner sans réseau.
class Reference {
  Reference(this.pays, this.villes, this.niveaux, this.filieres, this.universites, [this.promotions = const [], this._idsUniversites = const {}, this._adresses = const [], this._quartiers = const {}]);
  final List<Choix> pays, niveaux, filieres, universites, promotions;
  final Map<String, String> _idsUniversites;
  final List<dynamic> _adresses;
  final Map<String, dynamic> _quartiers;
  final Map<String, List<String>> villes;
  String nomPays(String iso) => pays.where((p) => p.valeur == iso).firstOrNull?.nom ?? iso;
  String nomNiveau(String id) => niveaux.where((n) => n.valeur == id).firstOrNull?.nom ?? id;
  String nomPromotion(String id) => promotions.where((p) => p.valeur == id).firstOrNull?.nom ?? id;

  /// Identifiant du site pour un établissement connu, sinon null (établissement écrit à la main).
  String? idUniversite(String nom) => _idsUniversites[normaliser(nom.trim())];
  String? nomUniversite(String id) => _nomsUniversites[id];
  late final _nomsUniversites = {for (final u in universites) ?_idsUniversites[normaliser(u.nom)]: u.nom};

  /// Communes d'une ville, ou secteurs, chefferies et cités d'un territoire (frontend/src/lib/adresse.js, subdivisions). Vide : saisie libre.
  List<Choix> communes(String localite) {
    final k = _cle(localite);
    for (final p in _adresses.cast<List>()) {
      for (final v in (p[3] as List).cast<List>()) {
        if (_cle(v[0] as String) == k) return [for (final c in v[1] as List) Choix(c as String, c)];
      }
      for (final t in (p[4] as List).cast<List>()) {
        if (_cle('Territoire ${_de(t[0] as String)}') != k && _cle(t[0] as String) != k) continue;
        return [
          for (final s in (t[2] as List).cast<List>()) () {
            final n = '${s[1] == 'c' ? 'Chefferie' : 'Secteur'} ${_de(s[0] as String)}';
            return Choix(n, n, cles: '${s[3]}');
          }(),
          for (final c in t[3] as List) Choix('Cité ${_de(c as String)}', 'Cité ${_de(c)}'),
        ];
      }
    }
    return const [];
  }

  /// Quartiers d'une commune (Kinshasa). Vide : saisie libre.
  List<Choix> quartiers(String localite, String commune) {
    String serre(String s) => _cle(s).replaceAll(RegExp('[^a-z0-9]'), '');
    final v = _quartiers.entries.where((e) => _cle(e.key) == _cle(localite)).firstOrNull?.value as Map?;
    final c = v?.entries.where((e) => serre(e.key as String) == serre(commune)).firstOrNull?.value as List?;
    return [for (final q in (c ?? const []).cast<List>()) Choix(q[0] as String, q[0] as String, detail: '${q[1]}'.isEmpty ? '' : 'Section ${q[1]}')];
  }

  static String _cle(String s) => normaliser(s.trim());
  static String _de(String nom) => (RegExp('^[aeiouyh]').hasMatch(normaliser(nom)) ? "d'" : 'de ') + nom;
}

final referenceProvider = FutureProvider<Reference>((ref) async {
  final l = jsonDecode(await rootBundle.loadString('assets/ref/listes.json')) as Map<String, dynamic>;
  final u = jsonDecode(await rootBundle.loadString('assets/ref/universites.json')) as List;
  final a = jsonDecode(await rootBundle.loadString('assets/ref/adresses.json')) as Map<String, dynamic>;
  Choix c3(List x) => Choix(x[0] as String, x[1] as String, cles: x.last as String);
  return Reference(
    [for (final x in l['countries'] as List) c3(x as List)],
    (l['cities'] as Map).map((k, v) => MapEntry(k as String, (v as List).cast<String>())),
    [for (final x in l['levels'] as List) Choix(x[0] as String, x[1] as String, detail: x[2] as String, cles: x[3] as String)],
    [for (final x in l['fields'] as List) Choix(x as String, x)],
    [
      for (final x in u.cast<List>())
        Choix(x[0] as String, x[0] as String,
            detail: [x[1], [x[2], x[3]].where((s) => s != '').join(', ')].where((s) => s != '').join(' · '), cles: x[4] as String)
    ],
    [for (final x in l['promotions'] as List) Choix(x[0] as String, x[1] as String)],
    {for (final x in u.cast<List>()) normaliser(x[0] as String): x[6] as String},
    a['provinces'] as List,
    a['quartiers'] as Map<String, dynamic>,
  );
});
