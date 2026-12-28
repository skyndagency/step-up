import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

Map<String, String> categoriesActualite() => {
      'officielle': tr('Annonces officielles'),
      'opportunites': tr('Opportunités'),
      'partenariats': tr('Partenariats'),
      'evenements': tr('Événements'),
      'success': tr('Réussites'),
      'sondage': tr('Sondages'),
    };

/// Actualités publiées (`GET /news/sync/`). Chaque action renvoie l'actualité à jour, qui remplace l'ancienne.
class ActualitesNotifier extends AsyncNotifier<List<Actualite>> {
  @override
  Future<List<Actualite>> build() async {
    if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
    final d = await lireGarde(ref, '/news/sync/') as Json;
    return _trier(d);
  }

  static List<Actualite> _trier(Json d) => [for (final x in liste(d['news'])) Actualite(x)]..sort((a, b) => b.date.compareTo(a.date));

  /// `view`, `like`, `unlike`, ou `vote` avec les réponses choisies.
  Future<void> agir(int id, String action, [List<Object> reponses = const []]) async {
    try {
      final d = await ref.read(apiProvider).post('/news/$id/', {'action': action, if (action == 'vote') 'options': reponses}) as Json;
      if (!ref.mounted || !state.hasValue) return;
      final n = Actualite(objet(d['news']));
      state = AsyncData([for (final x in state.requireValue) x.id == id ? n : x]);
    } on ErreurApi catch (e) {
      // Réponse perdue, ou vote déjà enregistré : le serveur dit où on en est.
      if (action == 'vote' && ref.mounted && (e.reseau || e.code >= 500 || e.code == 409)) {
        try {
          // Relecture du serveur, jamais d'une donnée gardée.
          final l = _trier(await ref.read(apiProvider).get('/news/sync/') as Json);
          if (ref.mounted) state = AsyncData(l);
        } on ErreurApi {
          // Toujours pas de réponse : l'échec est annoncé.
        }
        if (ref.mounted && (state.value ?? const []).any((x) => x.id == id && (x.sondage?.repondu ?? false))) return;
      }
      rethrow;
    }
  }

  Future<void> actualiser() async {
    ref.invalidateSelf();
    await future;
  }
}

final actualitesProvider = AsyncNotifierProvider.autoDispose<ActualitesNotifier, List<Actualite>>(ActualitesNotifier.new, retry: (_, _) => null);

final commentairesProvider = FutureProvider.autoDispose.family<List<Json>, int>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return liste((await ref.read(apiProvider).get('/news/$id/comments/') as Json)['comments']);
}, retry: (_, _) => null);

class Actualite {
  Actualite(this.j);
  final Json j;
  int get id => entier(j['srv']) ?? int.tryParse(texte(j['id']).replaceFirst('sn-', '')) ?? 0;
  String get titre => texte(j['title']);
  String get categorie => texte(j['category']);
  String get nomCategorie => categoriesActualite()[categorie] ?? texte(j['category_label']);
  String get resume => texte(j['excerpt']);
  String get corps => texte(j['body']);

  /// Le serveur montre aussi les brouillons à la Coordination.
  bool get brouillon => j['status'] == 'brouillon';
  bool get une => j['is_featured'] == true;
  bool get couverture => j['cover_file_id'] != null;
  String get auteur => texte(j['author']);

  /// Environ 200 mots par minute, comme sur le site.
  int get minutes => max(1, (corps.split(RegExp(r'\s+')).length / 200).round());
  String get modifieeLe => texte(j['updated_at']);
  String get date => texte(j['published_at']);
  bool get vue => j['viewed'] == true;
  Json get _social => objet(j['social']);
  int get aimes => nombre(_social['likes']);
  bool get aimee => _social['liked'] == true;
  int get commentaires => nombre(_social['comments']);
  int get partages => nombre(objet(_social['shares'])['total']);
  int get lectures => nombre(j['views']);
  String get dateEvenement => texte(objet(j['event'])['date']);
  String get lieuEvenement => texte(objet(j['event'])['lieu']);
  Sondage? get sondage => j['poll'] == null ? null : Sondage(objet(j['poll']));
}

class Sondage {
  Sondage(this.j);
  final Json j;
  bool get multiple => j['multiple'] == true;
  bool get clos => j['closed'] == true;
  String get cloture => texte(j['closes_at']);
  int get votants => nombre(j['voters']);
  List<Object> get miens => [for (final x in j['voted'] as List? ?? const []) x as Object];
  bool get repondu => miens.isNotEmpty;

  /// Le serveur ne donne les résultats qu'après le vote ou la clôture.
  bool get resultats => j['show'] == true;
  List<Json> get options => liste(j['options']);
}
