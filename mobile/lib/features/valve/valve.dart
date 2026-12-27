import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';

/// Avis officiels visibles par le compte (`GET /valve/sync/`).
final valveProvider = FutureProvider.autoDispose<List<Avis>>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  return lireAvis(ref.read(apiProvider));
}, retry: (_, _) => null);

Future<List<Avis>> lireAvis(Api api) async => [for (final x in liste((await api.get('/valve/sync/') as Json)['notices'])) Avis(x)]..sort((a, b) => a.epingle == b.epingle ? b.date.compareTo(a.date) : a.epingle ? -1 : 1);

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

  /// Épingler et retirer, selon le serveur.
  bool get gere => j['can_manage'] == true;
  int get telechargements => nombre(j['downloads']);
  Json get _f => objet(j['file']);
  String get nom => texte(_f['name']);
  bool get pdf => _f['kind'] == 'pdf';
  int get taille => nombre(_f['size']);
  String get chemin => '/valve/$id/fichier/';
}
