import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import 'scanner.dart';

/// Même lecture d'un code que le serveur (backend/paiements/services.py, scan) : lien, mention « · C1 », espaces.
String codeLu(String brut) {
  final c = brut.split('·').first.replaceAll(RegExp(r'\s+'), '').toUpperCase().replaceFirst(RegExp(r'/+$'), '');
  return c.split('/').last.split('=').last;
}

/// Même calcul que le serveur (empreinte).
String empreinte(String sel, String code) => '${sha256.convert(utf8.encode(sel + code))}'.substring(0, 32);

/// Billets d'une activité, gardés pour le contrôle sans réseau. Les codes n'y sont pas en clair.
class ListeBillets {
  ListeBillets(this.j, this.le) {
    for (final b in liste(j['tickets'])) {
      _parCode[texte(b['k'])] = b;
      for (final c in b['c'] as List? ?? const []) {
        _parCarte['$c'] = b;
      }
    }
  }
  final Json j;

  /// Dernière mise à jour depuis le serveur.
  final DateTime le;
  final _parCode = <String, Json>{}, _parCarte = <String, Json>{};

  /// Billet du code, et vrai si c'est la carte de membre qui a été présentée.
  (Json, bool)? chercher(String brut) {
    final h = empreinte(texte(j['salt']), codeLu(brut));
    if (_parCode[h] case final b?) return (b, false);
    final b = _parCarte[h];
    return b == null ? null : (b, true);
  }

  Json? parEmpreinte(String k) => _parCode[k];
  Iterable<Json> get _valides => _parCode.values.where((b) => b['x'] != true);
  int get inscrits => _valides.length;
  int get entres => _valides.where((b) => b['e'] != null).length;
}

/// Entrée acceptée par ce téléphone et pas encore connue du serveur.
class EntreeFaite {
  const EntreeFaite({required this.activite, required this.k, required this.le, this.perdue = false, this.erreur = ''});
  factory EntreeFaite.fromJson(Json j) => EntreeFaite(activite: nombre(j['a']), k: texte(j['k']), le: texte(j['le']), perdue: j['p'] == true, erreur: texte(j['err']));
  final int activite;
  final String k, le;

  /// Un envoi est resté sans réponse : le serveur connaît peut-être déjà cette entrée.
  final bool perdue;

  /// Refus du serveur (accès retiré, activité annulée).
  final String erreur;
  bool memeQue(EntreeFaite e) => activite == e.activite && k == e.k;
  EntreeFaite avec({bool? perdue, String? erreur}) => EntreeFaite(activite: activite, k: k, le: le, perdue: perdue ?? this.perdue, erreur: erreur ?? this.erreur);
  Json toJson() => {'a': activite, 'k': k, 'le': le, 'p': perdue, 'err': erreur};
}

/// [attente] : entrées à envoyer. [soucis] : entrées acceptées sans réseau que le serveur ne confirme pas. [pretes] : listes gardées et leur heure.
typedef EtatEntrees = ({List<EntreeFaite> attente, List<Json> soucis, Map<int, DateTime> pretes});

/// Contrôle des entrées sans réseau : listes gardées, entrées en attente, envoi au retour du réseau.
class EntreesLocales extends Notifier<EtatEntrees> {
  static const vide = (attente: <EntreeFaite>[], soucis: <Json>[], pretes: <int, DateTime>{});

  /// Au-delà, la liste est redemandée tant que l'écran de contrôle est ouvert.
  static const fraicheur = Duration(minutes: 3);
  static const _lot = 100;

  final _listes = <int, ListeBillets>{};
  final _chargements = <int, Future<void>>{};

  /// Entrées marquées ici, et quand : une liste demandée avant ne les efface pas.
  final _marques = <String, DateTime>{};
  Future<void>? _envoi;
  Future<void> _ecriture = Future.value();
  late Future<void> _pret;
  int? _moi;

  Api get _api => ref.read(apiProvider);

  @override
  EtatEntrees build() {
    _moi = ref.watch(moiProvider.select((u) => u?.id));
    _listes.clear();
    _chargements.clear();
    _marques.clear();
    _envoi = null;
    ref.listen(retourProvider, (_, _) => partir());
    _pret = _moi == null ? Future.value() : _relire(_moi!);
    return vide;
  }

  String _cle(int moi) => 'entrees-$moi';
  bool _actuel(int? moi) => ref.mounted && moi != null && moi == _moi;

  Future<void> _relire(int moi) async {
    final t = await _api.coffre.lireSecours(_cle(moi));
    if (t == null || !_actuel(moi)) return;
    try {
      final j = jsonDecode(t) as Json;
      state = (attente: [for (final x in liste(j['attente'])) EntreeFaite.fromJson(x)], soucis: liste(j['soucis']), pretes: state.pretes);
    } on FormatException {
      return;
    }
    if (!_api.coupe) Future(partir).ignore();
  }

  /// Les écritures se suivent : la dernière version est toujours celle qui reste.
  Future<void> _garder({List<EntreeFaite>? attente, List<Json>? soucis}) {
    state = (attente: attente ?? state.attente, soucis: soucis ?? state.soucis, pretes: state.pretes);
    final moi = _moi!, s = state, coffre = _api.coffre;
    final t = s.attente.isEmpty && s.soucis.isEmpty ? null : jsonEncode({'attente': s.attente, 'soucis': s.soucis});
    return _ecriture = _ecriture.then((_) => _actuel(moi) ? coffre.ecrireSecours(_cle(moi), t) : null);
  }

  // ─── Listes ───

  String _fichier(int id) => _api.cleMemoire('billets $id');

  void _poser(int id, ListeBillets l) {
    _listes[id] = l;
    // Une entrée pas encore envoyée reste une entrée, quoi que dise le serveur.
    for (final e in state.attente) {
      if (e.activite == id) l.parEmpreinte(e.k)?.putIfAbsent('e', () => e.le);
    }
    state = (attente: state.attente, soucis: state.soucis, pretes: {...state.pretes, id: l.le});
  }

  Future<void> _enregistrer(int id) async {
    final l = _listes[id];
    if (l != null && _api.garde) await _api.memoire!.ecrire(_fichier(id), jsonEncode({'le': l.le.toIso8601String(), 'd': l.j}));
  }

  /// Liste gardée sur ce téléphone, ou null.
  Future<ListeBillets?> listeDe(int id) async {
    final moi = _moi;
    await _pret;
    if (_listes[id] case final l?) return l;
    final t = await _api.memoire?.lire(_fichier(id));
    if (!_actuel(moi)) return null;
    if (t == null || _listes[id] != null) return _listes[id];
    try {
      final j = jsonDecode(t) as Json, le = DateTime.tryParse(texte(j['le']));
      if (le != null) _poser(id, ListeBillets(j['d'] as Json, le));
    } on FormatException {
      return null;
    }
    return _listes[id];
  }

  /// Demande la liste au serveur. Une panne laisse la liste gardée ; un accès retiré l'efface.
  Future<void> charger(int id) => _chargements[id] ??= _charger(id).whenComplete(() {
        _chargements.remove(id);
      });

  Future<void> _charger(int id) async {
    final moi = _moi, depart = DateTime.now();
    await listeDe(id);
    if (!_actuel(moi)) return;
    try {
      final d = await _api.get('/paiements/scan/$id/') as Json;
      if (!_actuel(moi)) return;
      final l = ListeBillets(d, depart);
      for (final MapEntry(key: k, value: le) in _marques.entries) {
        if (le.isAfter(depart.subtract(const Duration(seconds: 30)))) l.parEmpreinte(k)?.putIfAbsent('e', () => le.toUtc().toIso8601String());
      }
      _poser(id, l);
      await _enregistrer(id);
    } on ErreurApi catch (e) {
      if (e.code != 403 || !_actuel(moi)) return;
      _listes.remove(id);
      state = (attente: state.attente, soucis: state.soucis, pretes: {...state.pretes}..remove(id));
      if (_api.garde) await _api.memoire!.ecrire(_fichier(id), '');
    }
  }

  /// Prépare d'avance les activités du moment.
  Future<void> preparer(List<Entree> l) async {
    final n = DateTime.now();
    for (final e in l.where((e) => e.debut != null && e.debut!.difference(n).inHours.abs() <= 36).take(5)) {
      await listeDe(e.id);
      if (!ref.mounted) return;
      if (vieille(e.id)) await charger(e.id);
      if (!ref.mounted) return;
    }
  }

  bool vieille(int id) => switch (state.pretes[id]) { null => true, final le => DateTime.now().difference(le) > fraicheur };

  // ─── Contrôle ───

  /// Billet déjà entré selon ce téléphone : inutile de demander au serveur, qui ne le sait peut-être pas encore.
  Controle? dejaEntre(int id, String code) {
    final l = _listes[id], t = l?.chercher(code);
    if (t == null || t.$1['e'] == null || t.$1['x'] == true || t.$2 && t.$1['r'] != true) return null;
    return _rep(l!, 'already', t.$1, {'at': t.$1['e']});
  }

  Controle _rep(ListeBillets l, String r, Json? b, [Json plus = const {}]) =>
      Controle({'result': r, 'local': true, 'liste': l.le.toIso8601String(), 'entered': l.entres, 'paid': l.inscrits, if (b != null) ...{'name': b['n'], 'university': b['u'], 'promotion': b['p']}, ...plus});

  /// Contrôle avec la liste du téléphone. [perdue] : le même code vient d'être envoyé au serveur, sans réponse.
  Future<Controle?> controler(int id, String code, {bool perdue = false}) async {
    final l = await listeDe(id);
    if (l == null) return null;
    if (codeLu(code).isEmpty) return _rep(l, 'refused', null, {'reason': 'Code vide.'});
    final t = l.chercher(code);
    if (t == null) return _rep(l, 'unknown', null);
    final (b, carte) = t;
    if (carte && b['r'] != true) return _rep(l, 'refused', b, {'reason': 'Carte de membre non réglée : présentez le code Keyer de cette activité.'});
    if (b['x'] == true) return _rep(l, 'refused', b, {'reason': 'Participation annulée par la Coordination.'});
    if (b['e'] != null) return _rep(l, 'already', b, {'at': b['e']});
    final le = DateTime.now().toUtc().toIso8601String();
    // Noté avant toute attente : le même billet présenté aussitôt après est déjà connu.
    b['e'] = le;
    await _garder(attente: [...state.attente, EntreeFaite(activite: id, k: texte(b['k']), le: le, perdue: perdue)]);
    _enregistrer(id).ignore();
    return _rep(l, 'ok', b, {'at': le});
  }

  /// Réponse du serveur à un code : la liste du téléphone retient l'entrée.
  void marquer(int id, String code, Controle r) {
    final b = _listes[id]?.chercher(code)?.$1;
    if (b == null || r.issue != Issue.acceptee && r.issue != Issue.dejaEntre) return;
    _marques[texte(b['k'])] = DateTime.now();
    if (b['e'] != null) return;
    b['e'] = (r.quand ?? DateTime.now()).toUtc().toIso8601String();
    _enregistrer(id).ignore();
  }

  // ─── Envoi ───

  Future<void> partir() {
    if (_envoi case final f?) return f;
    late final Future<void> f;
    f = _tout().whenComplete(() {
      if (identical(_envoi, f)) _envoi = null;
    });
    return _envoi = f;
  }

  Future<void> _tout() async {
    final moi = _moi;
    await _pret;
    final touchees = <int>{};
    while (_actuel(moi)) {
      final premiere = state.attente.where((x) => x.erreur.isEmpty).firstOrNull;
      if (premiere == null) break;
      final id = premiere.activite, lot = state.attente.where((x) => x.activite == id && x.erreur.isEmpty).take(_lot).toList();
      bool envoyee(EntreeFaite e) => lot.any(e.memeQue);
      try {
        final d = await _api.post('/paiements/scan/$id/', {'entries': [for (final e in lot) {'h': e.k, 'at': e.le, if (e.perdue) 'lost': true}], 'now': DateTime.now().toUtc().toIso8601String()}) as Json;
        if (!_actuel(moi)) return;
        final n = DateTime.now();
        for (final e in lot) {
          _marques[e.k] = n;
        }
        await _garder(
            attente: [for (final e in state.attente) if (!envoyee(e)) e],
            soucis: [...state.soucis, for (final r in liste(d['results'])) if (r['result'] != 'ok') {...r, 'activite': id, 'le': lot.where((e) => e.k == r['h']).firstOrNull?.le}]);
        touchees.add(id);
      } on ErreurApi catch (e) {
        if (!_actuel(moi)) return;
        if (e.code == 401 || e.code == 429) break;
        final doute = incertain(e);
        await _garder(attente: [for (final x in state.attente) envoyee(x) ? doute ? x.avec(perdue: true) : x.avec(erreur: e.message) : x]);
        if (doute) break;
      }
    }
    if (touchees.isEmpty || !_actuel(moi)) return;
    ref.invalidate(entreesProvider);
    for (final id in touchees) {
      charger(id).ignore();
    }
  }

  /// Remet en route les entrées refusées.
  Future<void> relancer() async {
    await _garder(attente: [for (final x in state.attente) x.avec(erreur: '')]);
    await partir();
  }

  Future<void> oublierRefusees() => _garder(attente: [for (final x in state.attente) if (x.erreur.isEmpty) x]);
  Future<void> soucisLus() => _garder(soucis: const []);
}

final entreesLocalesProvider = NotifierProvider<EntreesLocales, EtatEntrees>(EntreesLocales.new);

/// Tant qu'un écran l'observe : les listes des activités du moment sont chargées d'avance.
final preparationProvider = FutureProvider.autoDispose<void>((ref) async {
  final n = ref.watch(entreesLocalesProvider.notifier);
  await n.preparer(await ref.watch(entreesProvider.future));
}, retry: (_, _) => null);
