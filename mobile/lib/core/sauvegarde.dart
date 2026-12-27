import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';

enum EtatSauvegarde { ok, modifie, enCours, erreur }

/// Enregistrement automatique d'un brouillon : attend une pause dans la saisie, envoie une seule requête à la fois,
/// et recommence si le contenu a changé pendant l'envoi. Après une panne de réseau, nouvel essai toutes les 15 secondes.
class Sauvegarde extends ChangeNotifier {
  Sauvegarde(this._envoyer, {this.delai = const Duration(milliseconds: 1200), this.reprise = const Duration(seconds: 15)});
  final Future<void> Function() _envoyer;
  final Duration delai, reprise;
  EtatSauvegarde etat = EtatSauvegarde.ok;

  /// Message français de la dernière erreur, et heure du dernier enregistrement réussi.
  String? erreur;
  DateTime? faiteLe;
  Timer? _minuteur;
  bool _sale = false, _fini = false, _abandon = false, _reserve = false;
  Future<void>? _verrou;

  /// Nombre de modifications : permet d'ignorer une relecture arrivée après une nouvelle saisie.
  int compteur = 0;

  /// Un fichier est en cours d'envoi.
  bool get occupe => _reserve;

  /// Se termine quand aucun fichier n'est en cours d'envoi.
  Future<void> get libre async {
    while (_reserve) {
      await _fin!.future;
    }
  }

  Completer<void>? _fin;
  Future<bool>? _enCours;
  bool get enAttente => _sale || _enCours != null || _reserve;

  void _dire(EtatSauvegarde e) {
    etat = e;
    if (!_fini) notifyListeners();
  }

  void modifier() {
    if (_abandon) return;
    compteur++;
    _sale = true;
    _minuteur?.cancel();
    _minuteur = Timer(delai, vider);
    if (_enCours == null) _dire(EtatSauvegarde.modifie);
  }

  /// Envoie tout de suite ce qui attend. Vrai si tout est enregistré.
  Future<bool> vider() {
    _minuteur?.cancel();
    return _enCours ??= _boucle().whenComplete(() => _enCours = null);
  }

  /// Envoi à part (fichier) : tout ce qui est saisi part avant, et aucun enregistrement ne part pendant,
  /// car le serveur efface les fichiers absents du brouillon. Un seul à la fois.
  Future<T> exclusif<T>(Future<T> Function() envoi) async {
    if (_reserve) throw const ErreurApi('Un fichier est déjà en cours d’envoi. Patientez un instant.');
    _reserve = true;
    final fin = _fin = Completer<void>();
    try {
      while (_sale || _enCours != null) {
        if (!await vider()) throw ErreurApi(erreur ?? 'La demande n’a pas abouti.');
      }
      _verrou = fin.future;
      return await envoi();
    } finally {
      _reserve = false;
      _verrou = null;
      fin.complete();
    }
  }

  Future<bool> _boucle() async {
    while (true) {
      while (_verrou != null) {
        await _verrou;
      }
      if (!_sale) break;
      _sale = false;
      _dire(EtatSauvegarde.enCours);
      try {
        await _envoyer();
        erreur = null;
        faiteLe = DateTime.now();
      } on ErreurApi catch (e) {
        _sale = true;
        erreur = e.message;
        _dire(EtatSauvegarde.erreur);
        if (!_fini && (e.reseau || e.code >= 500 || e.code == 429)) _minuteur = Timer(reprise, vider);
        return false;
      } catch (_) {
        _sale = true;
        erreur = 'La demande n’a pas abouti.';
        _dire(EtatSauvegarde.erreur);
        return false;
      }
    }
    _dire(EtatSauvegarde.ok);
    return true;
  }

  /// Fin définitive, sans rien envoyer de plus (dossier déposé, ou sortie en abandonnant la saisie).
  void oublier() {
    _abandon = true;
    _minuteur?.cancel();
    _sale = false;
    erreur = null;
    _dire(EtatSauvegarde.ok);
  }

  @override
  void dispose() {
    // L'écran se ferme : on tente un dernier envoi, sans reprise.
    _fini = true;
    _minuteur?.cancel();
    if (_sale) unawaited(vider());
    super.dispose();
  }
}
