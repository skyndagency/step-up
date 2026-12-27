import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart' show Ton;

/// Élections qui concernent le compte (`GET /elections/`).
final electionsProvider = FutureProvider.autoDispose<List<Election>>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  return [for (final x in liste((await lireGarde(ref, '/elections/') as Json)['elections'])) Election(x)];
}, retry: (_, _) => null);

final electionProvider = FutureProvider.autoDispose.family<Election, String>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Election(await lireGarde(ref, '/elections/$id/') as Json);
}, retry: (_, _) => null);

final urneProvider = FutureProvider.autoDispose.family<Urne, String>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Urne(await ref.read(apiProvider).get('/elections/$id/urne/') as Json);
}, retry: (_, _) => null);

enum Phase {
  preparation,
  candidatures,
  campagne,
  vote,
  resultats;

  String get nom => switch (this) {
        preparation => tr('En préparation'),
        candidatures => tr('Dépôt des candidatures'),
        campagne => tr('Campagne électorale'),
        vote => tr('Vote en cours'),
        resultats => tr('Résultats'),
      };
  Ton get ton => switch (this) { vote => Ton.ok, resultats => Ton.info, _ => Ton.attente };
}

class Election {
  Election(this.j);
  final Json j;
  String get id => '${j['id']}';
  String get titre => texte(j['title']);
  String get description => texte(j['description']);
  String get public => texte(j['scope_label']);
  Phase get phase => Phase.values.asNameMap()[texte(j['phase'])] ?? Phase.preparation;
  DateTime? get debutDepot => lireDate(j['cand_start']);
  DateTime? get finDepot => lireDate(j['cand_end']);
  DateTime? get debutVote => lireDate(j['vote_start']);
  DateTime? get finVote => lireDate(j['vote_end']);

  // Liste seulement.
  bool get ouverte => j['open'] == true;
  bool get enroleListe => j['enrolled'] == true;
  bool get aVoteListe => j['voted'] == true;

  // Détail seulement.
  List<Poste> get postes => [for (final x in liste(j['posts'])) Poste(x)];
  int get candidats => postes.fold(0, (s, p) => s + p.candidats.length);
  bool get gratuite => j['free'] == true;
  String get prix => montant(j['enrol_price'], texte(j['currency']));
  String get codePaiement => texte(j['pay_code']);
  String get chaine => texte(j['youtube_channel']);
  Json get _moi => objet(j['me']);
  bool get concerne => _moi['eligible'] == true;
  bool get enrole => _moi['enrolled'] == true;
  bool get aVote => _moi['voted'] == true;
  bool get inscriptionValidee => _moi['inscription_ok'] != false;

  /// Jeton de vote : montré une seule fois, tant que la personne n'a pas dit l'avoir noté. Jamais rangé sur le téléphone.
  String get jeton => texte(_moi['token']);
  MaCandidature? get candidature {
    final l = liste(_moi['candidatures']);
    return l.isEmpty ? null : MaCandidature(l.first);
  }

  int get electeurs => nombre(objet(j['stats'])['voters']);
  int get bulletins => nombre(objet(j['stats'])['ballots']);
  int? get concernes => entier(objet(j['stats'])['eligible']);
  List<Json> get resultats => liste(j['results']);
}

class Poste {
  Poste(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get titre => texte(j['title']);
  int get sieges => nombre(j['seats']) < 1 ? 1 : nombre(j['seats']);
  bool get blancPermis => j['allow_blank'] == true;
  List<String> get conditions => lignes(j['conditions']);
  List<Candidat> get candidats => [for (final x in liste(j['candidates'])) Candidat(x)];
}

List<String> lignes(Object? t) => [for (final l in texte(t).split(RegExp(r'\n+'))) if (l.trim().isNotEmpty) l.trim()];

class Candidat {
  Candidat(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['name']);
  String get universite => texte(j['university']);
  String get promotion => texte(j['promotion']);
  String get slogan => texte(j['slogan']);
  List<String> get programme => lignes(j['programme']);
  String get video => texte(j['youtube_id']);
  bool get photo => j['photo'] == true || j['photo'] is String && texte(j['photo']).isNotEmpty;
  String get initiales => nom.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).take(2).map((x) => x[0].toUpperCase()).join();
}

class MaCandidature extends Candidat {
  MaCandidature(super.j);
  int get poste => nombre(j['post']);
  String get statut => texte(j['status']);
  String get note => texte(j['note']);
  String get corrigerAvant => texte(j['correct_until']);
  bool get modifiable => j['can_edit'] == true;
  bool get retirable => j['can_withdraw'] == true;
  (String, Ton) get etat => switch (statut) {
        'approved' => (tr('Validée'), Ton.ok),
        'rejected' => (tr('Refusée'), Ton.erreur),
        'withdrawn' => (tr('Retirée'), Ton.info),
        _ => (tr('En attente'), Ton.attente),
      };
}

/// Identifiant d'une vidéo YouTube, depuis un lien ou l'identifiant seul.
String? videoYoutube(String s) => (RegExp(r'(?:v=|youtu\.be/|embed/|shorts/|live/)([A-Za-z0-9_-]{11})').firstMatch(s) ?? RegExp(r'^([A-Za-z0-9_-]{11})$').firstMatch(s.trim()))?.group(1);

/// Bulletin en préparation. Il reste en mémoire, dans l'écran de vote : ni copie de secours, ni journal.
class Bulletin {
  final Map<int, List<int>> choix = {};
  List<int> pour(Poste p) => choix[p.id] ?? const [];

  /// Coche ou décoche. Faux : le nombre de sièges est déjà atteint.
  bool basculer(Poste p, int candidat) {
    final l = [...pour(p)];
    if (l.remove(candidat)) {
      choix[p.id] = l;
    } else if (p.sieges == 1) {
      choix[p.id] = [candidat];
    } else if (l.length >= p.sieges) {
      return false;
    } else {
      choix[p.id] = [...l, candidat];
    }
    return true;
  }

  List<Poste> manquants(Election e) => [for (final p in e.postes) if (!p.blancPermis && pour(p).isEmpty) p];
  Json corps(Election e) => {for (final p in e.postes) '${p.id}': pour(p)};
}

class Urne {
  Urne(this.j);
  final Json j;
  bool get close => j['closed'] == true;
  bool get intacte => j['valid'] == true;
  int? get rupture => entier(j['broken_at']);
  int get total => nombre(j['total']);
  List<Json> get bulletins => liste(j['ballots']);
  Json? cherche(String recu) => bulletins.where((b) => texte(b['receipt']).toUpperCase() == recu.trim().toUpperCase()).firstOrNull;

  static String _canon(Json o) => '{${(o.keys.toList()..sort()).map((k) => '${jsonEncode(k)}:${jsonEncode(o[k])}').join(',')}}';

  /// Refait la chaîne des empreintes sur ce téléphone. null : aucune rupture ; sinon, le numéro du bulletin en cause.
  int? verifier() {
    var avant = texte(j['genesis']);
    for (final b in bulletins) {
      final n = nombre(b['seq']), h = texte(b['hash']);
      if (texte(b['prev_hash']) != avant) return n;
      if (b['choices'] != null && sha256.convert(utf8.encode('${j['election']}|$n|$avant|${b['receipt']}|${_canon(objet(b['choices']))}')).toString() != h) return n;
      avant = h;
    }
    return null;
  }
}
