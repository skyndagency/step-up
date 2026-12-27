import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';

/// Hors ligne : ce qui est affiché vient du téléphone. [depuis] : date de la plus ancienne donnée montrée.
typedef EtatReseau = ({bool coupe, DateTime? depuis});

class ReseauNotifier extends Notifier<EtatReseau> {
  Future<void>? _enCours;
  Timer? _differe;
  DateTime? _dernier;

  /// Pause entre deux relectures générales : un réseau instable ne doit pas tout recharger sans cesse.
  static const pause = Duration(seconds: 30);

  @override
  EtatReseau build() {
    final api = ref.watch(apiProvider);
    api.onCoupure = (date) {
      if (!ref.mounted) return;
      final d = state.depuis;
      state = (coupe: true, depuis: date == null || d != null && d.isBefore(date) ? d : date);
    };
    api.onRetour = () {
      if (!ref.mounted) return;
      state = (coupe: false, depuis: null);
      final d = _dernier, reste = d == null ? Duration.zero : pause - DateTime.now().difference(d);
      _differe?.cancel();
      reste <= Duration.zero ? _signaler() : _differe = Timer(reste, _signaler);
    };
    api.onDoute = () {
      if (ref.mounted) verifier();
    };
    ref.onDispose(() => _differe?.cancel());
    return (coupe: api.coupe, depuis: null);
  }

  void _signaler() {
    if (!ref.mounted || state.coupe) return;
    _dernier = DateTime.now();
    ref.read(retourProvider.notifier).signaler();
  }

  /// Demande au serveur s'il répond. Sa réponse, quelle qu'elle soit, met fin au mode hors ligne.
  Future<void> verifier() => _enCours ??= ref.read(apiProvider).get('/auth/me/').then<void>((_) {}, onError: (_) {}).whenComplete(() => _enCours = null);
}

final reseauProvider = NotifierProvider<ReseauNotifier, EtatReseau>(ReseauNotifier.new);

/// Change à chaque retour du réseau : les lectures gardées se refont, les envois en attente partent.
class RetourNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void signaler() => state++;
}

final retourProvider = NotifierProvider<RetourNotifier, int>(RetourNotifier.new);

/// Lecture d'un écran : le serveur d'abord, sinon la dernière réponse gardée. À appeler avant tout `await` du fournisseur.
/// Pour vérifier si un envoi est passé, utiliser `Api.get`, qui ne répond jamais avec une donnée ancienne.
Future<dynamic> lireGarde(Ref ref, String chemin, {Map<String, dynamic>? q}) {
  ref.watch(retourProvider);
  ref.read(reseauProvider);
  return ref.read(apiProvider).lire(chemin, q: q);
}
