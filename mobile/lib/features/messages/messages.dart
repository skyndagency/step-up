import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

/// Expéditeur des messages automatiques de STEP-Up : on n'y répond pas.
const _systeme = 'notifications@stepup.example';

/// Messages du compte (`GET /messages/sync/`).
final messagesProvider = FutureProvider.autoDispose<Messagerie>((ref) async {
  final moi = ref.watch(moiProvider.select((u) => u?.email));
  if (moi == null) return Messagerie(const {}, '');
  return Messagerie(await lireGarde(ref, '/messages/sync/') as Json, moi);
}, retry: (_, _) => null);

enum Dossier { recus, envoyes, corbeille }

class Messagerie {
  Messagerie(Json j, String moi) : tous = [for (final x in liste(j['messages'])) Courrier(x, moi)]..sort((a, b) => b.date.compareTo(a.date));
  final List<Courrier> tous;
  int get nonLus => dans(Dossier.recus).where((m) => !m.lu).length;

  /// Un message écrit à soi-même est à la fois reçu et envoyé.
  List<Courrier> dans(Dossier d) => [
        for (final m in tous)
          if (switch (d) { Dossier.corbeille => m.jete, Dossier.envoyes => !m.jete && m.envoye, Dossier.recus => !m.jete && m.recu }) m
      ];

  /// Personnes déjà croisées dans les messages : adresse et nom.
  Map<String, String> get contacts => {for (final m in tous) for (final p in m.personnes) if (texte(p['email']).isNotEmpty && texte(p['email']) != _systeme && !_meme(texte(p['email']), m.moi)) texte(p['email']): _nom(p)};
}

bool _meme(String a, String b) => a.toLowerCase() == b.toLowerCase();
String _nom(Json p) => [texte(p['name']), texte(p['org'])].where((x) => x.isNotEmpty).join(' · ');

class Courrier {
  Courrier(this.j, this.moi);
  final Json j;
  final String moi;
  int get id => nombre(j['srv']);
  String get de => texte(j['from']);
  List<String> get a => [for (final x in j['to'] as List? ?? const []) texte(x)];
  List<Json> get personnes => liste(j['people']);
  String get sujet => texte(j['subject']);
  String get corps => '${j['body'] ?? ''}'.trim();
  String get date => texte(j['date']);
  bool _contient(String k) => (j[k] as List? ?? const []).any((x) => _meme('$x', moi));
  bool get lu => envoye && !recu || _contient('read');
  bool get jete => _contient('trash');
  bool get envoye => _meme(de, moi);
  bool get recu => a.any((x) => _meme(x, moi));
  bool get automatique => de == _systeme;
  String nomDe(String email) {
    if (email == _systeme) return 'STEP-Up';
    if (_meme(email, de) && texte(j['from_name']).isNotEmpty) return texte(j['from_name']);
    final n = personnes.where((p) => _meme(texte(p['email']), email)).map(_nom).firstOrNull ?? '';
    return n.isEmpty ? email : n;
  }

  String get expediteur => nomDe(de);
  String get destinataires => a.map(nomDe).join(', ');
  /// Matricule d'un étudiant du message, quand le serveur le donne (Coordination).
  String matriculeDe(String email) => personnes.where((p) => _meme(texte(p['email']), email)).map((p) => texte(p['matricule'])).firstOrNull ?? '';
  bool correspond(String q) => trouve(q, [sujet, corps, expediteur, destinataires, de, ...a], [for (final p in personnes) if (texte(p['matricule']).isNotEmpty) texte(p['matricule'])]);
}

/// Adresse d'un correspondant, contrôlée avant l'envoi.
bool adresseValide(String s) => RegExp(r'^[^@\s,;]+@[^@\s,;]+\.[^@\s,;]{2,}$').hasMatch(s);
