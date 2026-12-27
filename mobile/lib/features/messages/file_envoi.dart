import 'dart:convert';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import 'messages.dart';

/// Message écrit sans réseau, gardé dans le coffre chiffré du téléphone jusqu'à son départ.
class EnAttente {
  const EnAttente({required this.cle, required this.a, required this.sujet, required this.corps, required this.le, this.avant, this.erreur = ''});
  factory EnAttente.fromJson(Json j) => EnAttente(
      cle: texte(j['cle']), a: {for (final x in objet(j['a']).entries) x.key: texte(x.value)}, sujet: texte(j['sujet']), corps: texte(j['corps']), le: texte(j['le']), avant: (j['avant'] as List?)?.cast<int>().toSet(), erreur: texte(j['erreur']));

  final String cle, sujet, corps, le;

  /// Adresse → nom.
  final Map<String, String> a;

  /// Messages connus juste avant un envoi resté sans réponse ; null : jamais envoyé. Sert à retrouver un message parti malgré la coupure.
  final Set<int>? avant;

  /// Refus du serveur : le message attend une décision de la personne.
  final String erreur;
  String get destinataires => [for (final x in a.entries) x.value.isEmpty ? x.key : x.value].join(', ');
  EnAttente avec({Set<int>? avant, String? erreur}) => EnAttente(cle: cle, a: a, sujet: sujet, corps: corps, le: le, avant: avant ?? this.avant, erreur: erreur ?? this.erreur);
  Json toJson() => {'cle': cle, 'a': a, 'sujet': sujet, 'corps': corps, 'le': le, 'avant': avant?.toList(), 'erreur': erreur};
}

/// Vrai si ce message, aux mêmes personnes, figure parmi les envoyés sans y être avant.
bool dejaParti(Messagerie b, Set<int> avant, Iterable<String> a, String sujet, String corps) {
  Set<String> bas(Iterable<String> l) => {for (final x in l) x.trim().toLowerCase()};
  return b.tous.any((m) => m.envoye && !avant.contains(m.id) && m.sujet == sujet && m.corps == corps && setEquals(bas(m.a), bas(a)));
}

/// Messages en attente du compte connecté. Ils partent un par un au retour du réseau, chacun une seule fois.
class FileMessages extends AsyncNotifier<List<EnAttente>> {
  Future<void>? _enCours;
  String? _cle, _moi;

  @override
  Future<List<EnAttente>> build() async {
    final u = ref.watch(moiProvider.select((u) => u == null ? null : (u.id, u.email)));
    ref.listen(retourProvider, (_, _) => partir());
    _enCours = null; // l'envoi d'un autre compte s'arrête de lui-même
    _cle = u == null ? null : 'messages-${u.$1}';
    _moi = u?.$2;
    if (u == null) return const [];
    final api = ref.read(apiProvider), t = await api.coffre.lireSecours(_cle!);
    if (t == null) return const [];
    try {
      final l = [for (final x in liste(jsonDecode(t))) EnAttente.fromJson(x)];
      Future(() {
        if (ref.mounted && !api.coupe) partir();
      });
      return l;
    } on FormatException {
      return const [];
    }
  }

  Future<void> _garder(List<EnAttente> l) async {
    final cle = _cle;
    if (cle == null) return;
    state = AsyncData(l);
    await ref.read(apiProvider).coffre.ecrireSecours(cle, l.isEmpty ? null : jsonEncode(l));
  }

  Future<void> ajouter(Map<String, String> a, String sujet, String corps, {Set<int>? avant}) async {
    final l = await future, n = DateTime.now();
    await _garder([...l, EnAttente(cle: '${n.microsecondsSinceEpoch}', a: a, sujet: sujet, corps: corps, le: n.toIso8601String(), avant: avant)]);
    // Le réseau est peut-être déjà revenu.
    if (!ref.read(apiProvider).coupe) partir().ignore();
  }

  Future<void> retirer(String cle) async => _garder([for (final x in await future) if (x.cle != cle) x]);
  Future<void> _remplacer(EnAttente m) async => _garder([for (final x in await future) x.cle == m.cle ? m : x]);

  /// Remet en route un message refusé.
  Future<void> relancer(EnAttente m) async {
    await _remplacer(m.avec(erreur: ''));
    await partir();
  }

  Future<void> partir() {
    if (_enCours case final f?) return f;
    late final Future<void> f;
    f = _tout().whenComplete(() {
      if (identical(_enCours, f)) _enCours = null;
    });
    return _enCours = f;
  }

  Future<void> _tout() async {
    final api = ref.read(apiProvider), no = api.session, moi = _moi;
    var parti = false;
    try {
      final vus = <String>{};
      while (true) {
        // La liste est relue à chaque tour : un message a pu être ajouté ou retiré pendant l'envoi du précédent.
        final l = await future;
        if (!ref.mounted || moi == null || api.session != no) return;
        final m = l.where((x) => x.erreur.isEmpty && !vus.contains(x.cle)).firstOrNull;
        if (m == null) return;
        vus.add(m.cle);
        try {
          final b = Messagerie(await api.get('/messages/sync/') as Json, moi);
          if (api.session != no) return;
          if (m.avant == null || !dejaParti(b, m.avant!, m.a.keys, m.sujet, m.corps)) {
            // Noté avant l'envoi : si l'application est fermée en route, le message sera cherché avant de repartir.
            await _remplacer(m.avec(avant: {for (final y in b.tous) y.id}));
            await api.post('/messages/', {'to': m.a.keys.toList(), 'subject': m.sujet, 'body': m.corps});
          }
          if (api.session != no) return;
          await retirer(m.cle);
          parti = true;
        } on ErreurApi catch (e) {
          if (api.session != no || incertain(e) || e.code == 401 || e.code == 429) return;
          await _remplacer(m.avec(erreur: e.message));
        }
      }
    } finally {
      if (parti && ref.mounted) ref.invalidate(messagesProvider);
    }
  }
}

final fileMessagesProvider = AsyncNotifierProvider<FileMessages, List<EnAttente>>(FileMessages.new, retry: (_, _) => null);
