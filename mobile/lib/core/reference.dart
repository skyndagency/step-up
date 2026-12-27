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
  Reference(this.pays, this.villes, this.niveaux, this.filieres, this.universites);
  final List<Choix> pays, niveaux, filieres, universites;
  final Map<String, List<String>> villes;
  String nomPays(String iso) => pays.where((p) => p.valeur == iso).firstOrNull?.nom ?? iso;
  String nomNiveau(String id) => niveaux.where((n) => n.valeur == id).firstOrNull?.nom ?? id;
}

final referenceProvider = FutureProvider<Reference>((ref) async {
  final l = jsonDecode(await rootBundle.loadString('assets/ref/listes.json')) as Map<String, dynamic>;
  final u = jsonDecode(await rootBundle.loadString('assets/ref/universites.json')) as List;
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
  );
});
