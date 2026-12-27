import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/format.dart';
import '../../core/modeles.dart';
import '../../core/reference.dart';
import '../../core/sauvegarde.dart';
import 'cohorte.dart';

/// Brouillon en cours de saisie : formulaire, pièces, enregistrement automatique et dépôt.
class Candidature extends ChangeNotifier {
  Candidature(this._api, Dossier d, this.ref, Utilisateur? u)
      : _session = _api.session,
        _cle = '${u?.id}_${d.id}',
        majServeur = '${d.j['updated_at']}',
        f = jsonDecode(jsonEncode(d.formulaire)) as Json,
        pieces = jsonDecode(jsonEncode(d.pieces)) as Json {
    for (final k in ['A', 'B', 'C', 'D', 'E', 'F']) {
      if (f[k] is! Map) f[k] = <String, dynamic>{};
    }
    if (a['adresse'] is! Map) a['adresse'] = <String, dynamic>{};
    // Ce que le compte connaît déjà et que le serveur ne recopie pas.
    if (_nul(a['postnom']) && u != null) a['postnom'] = u.postnom;
    if (_nul(b['university_id']) && (u?.universite ?? '').isNotEmpty) b['university_id'] = ref.idUniversite(u!.universite) ?? universiteLibre(u.universite);
    ajusterParcours(b, ref);
  }
  final Api _api;
  final Reference ref;
  final Json f, pieces;
  final int _session;
  final String _cle;

  /// Date de la version connue du serveur.
  String majServeur;
  Json get a => f['A'] as Json;
  Json get b => f['B'] as Json;
  bool _fermee = false;
  static bool _nul(Object? v) => v == null || '$v'.trim().isEmpty;

  late final sauvegarde = Sauvegarde(_envoyer);

  /// Pièce en cours d'envoi.
  String? pieceEnCours;

  Future<void> _envoyer() async {
    if (_api.session != _session) throw const ErreurApi('Session terminée.', code: 401);
    try {
      final r = await _api.post('/cohorte/brouillon/', {'form': f, 'pieces': pieces});
      if (r is Map && r['dossier'] is Map) majServeur = '${(r['dossier'] as Map)['updated_at']}';
    } catch (_) {
      await garderSecours();
      rethrow;
    }
    await _api.coffre.ecrireSecours(_cle, null);
  }

  /// Garde sur le téléphone, chiffré, ce que le serveur n'a pas encore reçu.
  Future<void> garderSecours() => _api.coffre.ecrireSecours(_cle, jsonEncode({'base': majServeur, 'form': f}));

  /// Reprend une saisie restée sur le téléphone, si le dossier n'a pas changé ailleurs entre-temps. Vrai si elle est reprise.
  Future<bool> reprendreSecours() async {
    final t = await _api.coffre.lireSecours(_cle);
    if (t == null) return false;
    final s = jsonDecode(t) as Json;
    if (s['base'] != majServeur || sauvegarde.compteur > 0 || _fermee) {
      if (s['base'] != majServeur) await _api.coffre.ecrireSecours(_cle, null);
      return false;
    }
    f
      ..clear()
      ..addAll(s['form'] as Json);
    for (final c in _controles.entries) {
      c.value.text = texte(c.key);
    }
    change();
    return true;
  }

  Object? lire(String chemin) => chemin.split('.').fold<Object?>(f, (o, k) => o is Map ? o[k] : null);
  String texte(String chemin) => '${lire(chemin) ?? ''}';
  List<String> liste(String chemin) => ((lire(chemin) ?? const []) as List).cast<String>();

  void ecrire(String chemin, Object? v) {
    if (chemin == 'A.email') v = '$v'.trim(); // une espace ajoutée par le clavier serait refusée au dépôt
    final k = chemin.split('.');
    var o = f;
    for (final x in k.take(k.length - 1)) {
      o = o[x] as Json;
    }
    if (o[k.last] == v) return;
    o[k.last] = v;
    change();
  }

  void change() {
    sauvegarde.modifier();
    if (!_fermee) notifyListeners();
  }

  List<String> get manque => manques(f, pieces);

  /* ── champs de texte ── */
  final _controles = <String, TextEditingController>{};
  TextEditingController controle(String chemin) => _controles.putIfAbsent(chemin, () => TextEditingController(text: texte(chemin)));

  /// Numéro congolais (+243 et chiffres groupés) ou étranger (saisi au format international).
  late bool telCongolais = _congolais();
  bool _congolais() {
    final t = texte('A.tel').trim();
    return !t.startsWith('+') || t.startsWith('+243');
  }

  late final telephoneCd = TextEditingController(text: telCongolais ? telephone(texte('A.tel')).replaceFirst('+243 ', '') : '');
  late final telephoneInter = TextEditingController(text: telCongolais ? '' : texte('A.tel'));
  void changerFormatTel(bool congolais) {
    telCongolais = congolais;
    saisirTel();
    if (!_fermee) notifyListeners();
  }

  void saisirTel() {
    final d = chiffresCd(telephoneCd.text);
    ecrire('A.tel', telCongolais ? (d.isEmpty ? '' : '+243$d') : telephoneInter.text.replaceAll(RegExp(r'[^\d+]'), '').replaceFirst(RegExp('^00'), '+'));
  }

  /* ── pièces ── */
  Future<void> joindre(String nature, Fichier x) async {
    if (pieceEnCours != null) return;
    pieceEnCours = nature;
    notifyListeners();
    try {
      await sauvegarde.exclusif(() async {
        final r = await _api.televerser('/cohorte/piece/', x, champs: {'kind': nature}) as Json;
        pieces[nature] = r['piece'];
        change();
      });
    } finally {
      pieceEnCours = null;
      if (!_fermee) notifyListeners();
    }
    await sauvegarde.vider();
  }

  void joindreCvEnLigne() {
    pieces['cv'] = {'name': 'CV STEP-Up en ligne', 'online': true, 'size': 0};
    change();
  }

  void retirer(String nature) {
    pieces.remove(nature);
    change();
  }

  /// Dépose le dossier, après un dernier enregistrement (il contient aussi ce que l'application a prérempli).
  /// En cas d'échec, on relit le dossier : la réponse d'un dépôt réussi a pu se perdre en route.
  Future<void> deposer() async {
    await sauvegarde.libre;
    sauvegarde.modifier();
    if (!await sauvegarde.vider()) throw ErreurApi(sauvegarde.erreur ?? 'La demande n’a pas abouti.');
    try {
      await _api.post('/cohorte/deposer/', {'university_name': nomUniversite(b['university_id'], ref)});
    } on ErreurApi catch (e) {
      if (e.manques.isNotEmpty) rethrow;
      final j = await _api.get('/cohorte/sync/') as Json;
      if ((j['mine'] as Json?)?['status'] != 'deposee') rethrow;
    }
    sauvegarde.oublier();
  }

  @override
  void dispose() {
    _fermee = true;
    sauvegarde.dispose();
    for (final c in [..._controles.values, telephoneCd, telephoneInter]) {
      c.dispose();
    }
    super.dispose();
  }
}
