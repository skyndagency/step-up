import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';

/// Avis officiels visibles par le compte (`GET /valve/sync/`).
final valveProvider = FutureProvider.autoDispose<List<Avis>>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  final d = await ref.read(apiProvider).get('/valve/sync/') as Json;
  return [for (final x in liste(d['notices'])) Avis(x)]..sort((a, b) => a.epingle == b.epingle ? b.date.compareTo(a.date) : a.epingle ? -1 : 1);
}, retry: (_, _) => null);

class Avis {
  Avis(this.j);
  final Json j;
  int get id => nombre(j['srv']);

  /// Vrai : avis de l'établissement ; faux : avis de la Coordination STEP-Up.
  bool get etablissement => j['category'] == 'student';
  String get titre => texte(j['title']);
  String get description => texte(j['description']);
  bool get epingle => j['pinned'] == true;
  String get date => texte(j['published_at']);
  String get auteur => texte(j['publisher']);
  bool get lu => j['seen'] == true;
  Json get _f => objet(j['file']);
  String get nom => texte(_f['name']);
  bool get pdf => _f['kind'] == 'pdf';
  int get taille => nombre(_f['size']);
  String get chemin => '/valve/$id/fichier/';
}
