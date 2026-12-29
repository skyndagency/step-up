import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart' show Ton;

/// Sondages à plusieurs questions, réponses anonymes (backend/sondages, docs/sondages.md).
/// Le petit sondage à une question des Actualités reste dans `features/actualites`.
final sondagesProvider = FutureProvider.autoDispose<List<Sondage>>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  return [for (final x in liste((await lireGarde(ref, '/sondages/') as Json)['sondages'])) Sondage(x)];
}, retry: (_, _) => null);

/// La copie gardée pour la lecture hors ligne vient du serveur : elle dit « a répondu », jamais ce qui a été répondu.
final sondageProvider = FutureProvider.autoDispose.family<Sondage, String>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Sondage(await lireGarde(ref, '/sondages/$id/') as Json);
}, retry: (_, _) => null);

enum EtatSondage {
  brouillon,
  aVenir,
  ouvert,
  clos,
  annule;

  static EtatSondage lire(String s) => switch (s) { 'a_venir' => aVenir, 'ouvert' => ouvert, 'clos' => clos, 'annule' => annule, _ => brouillon };
  String get nom => switch (this) { brouillon => tr('Brouillon'), aVenir => tr('À venir'), ouvert => tr('Ouvert'), clos => tr('Clos'), annule => tr('Annulé') };
  Ton get ton => switch (this) { ouvert => Ton.ok, brouillon => Ton.attente, annule => Ton.erreur, _ => Ton.info };
}

class Sondage {
  Sondage(this.j);
  final Json j;
  String get id => '${j['id']}';
  String get titre => texte(j['titre']);
  String get description => texte(j['description']);
  String get public => texte(j['scope_label']);
  EtatSondage get etat => EtatSondage.lire(texte(j['etat']));
  DateTime? get debut => lireDate(j['debut']);
  DateTime? get fin => lireDate(j['fin']);
  int get points => nombre(j['points']);
  bool get resultatsDirect => j['resultats_direct'] == true;
  bool get repondu => j['repondu'] == true;
  int get participants => nombre(j['participants']);
  int get nombreQuestions => entier(j['questions_count']) ?? questions.length;

  // Détail seulement.
  bool get resultatsVisibles => j['resultats_visibles'] == true;
  late final questions = [for (final x in liste(j['questions'])) Question(x)];

  /// La date qui compte. Un sondage clos avant l'heure n'affiche pas sa fin prévue.
  String get periode {
    final d = debut, f = fin;
    if (etat == EtatSondage.aVenir && d != null) return tr('Ouvre le {x}', {'x': isole(_quand(d))});
    if (f == null || etat == EtatSondage.annule) return '';
    if (etat == EtatSondage.clos) return f.isAfter(DateTime.now()) ? '' : tr('Terminé le {x}', {'x': isole(_quand(f))});
    return tr('Jusqu’au {x}', {'x': isole(_quand(f))});
  }

  static String _quand(DateTime d) => '${jour(d)} · ${heure(d)}';
}

typedef ChoixPossible = ({int id, String texte, int voix, int part});

class Question {
  Question(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get enonce => texte(j['texte']);
  bool get multiple => j['multiple'] == true;

  /// Une réponse « Autre » peut être écrite.
  bool get autre => j['autre'] == true;
  late final List<ChoixPossible> choix = [for (final x in liste(j['choix'])) (id: nombre(x['id']), texte: texte(x['texte']), voix: nombre(x['voix']), part: nombre(x['part']))];

  /// Résultats : une ligne par réponse, « Autre » en dernier. La part est celle des participants, le total peut dépasser 100.
  List<ChoixPossible> get lignes {
    final a = objet(j['autre_resultat']);
    return [...choix, if (a.isNotEmpty) (id: 0, texte: tr('Autre'), voix: nombre(a['voix']), part: nombre(a['part']))];
  }

  /// Réponses écrites, sans auteur ni date : la Coordination seule les reçoit.
  List<String> get textes => [for (final x in j['textes'] as List? ?? const []) texte(x)];
}

/// Réponses en préparation. Elles restent en mémoire, dans l'écran de réponse : ni copie de secours, ni journal.
class Reponses {
  final Map<int, Set<int>> _choix = {};

  /// Questions où « Autre » est coché, avec le texte écrit.
  final Map<int, String> _autres = {};

  bool get vide => _choix.values.every((x) => x.isEmpty) && _autres.isEmpty;
  bool choisi(Question q, int c) => _choix[q.id]?.contains(c) ?? false;
  bool autreChoisi(Question q) => _autres.containsKey(q.id);

  void basculer(Question q, int c) {
    final l = _choix.putIfAbsent(q.id, () => {});
    if (q.multiple) {
      if (!l.remove(c)) l.add(c);
    } else {
      l
        ..clear()
        ..add(c);
      _autres.remove(q.id);
    }
  }

  void basculerAutre(Question q) {
    if (_autres.remove(q.id) != null) return;
    _autres[q.id] = '';
    if (!q.multiple) _choix.remove(q.id);
  }

  void ecrire(Question q, String t) {
    if (autreChoisi(q)) _autres[q.id] = t;
  }

  /// Ce qui empêche l'envoi pour cette question ; null : elle est complète.
  String? faute(Question q) {
    if (autreChoisi(q)) return _autres[q.id]!.trim().isEmpty ? tr('Écrivez votre réponse, ou décochez « Autre ».') : null;
    return (_choix[q.id] ?? const {}).isEmpty ? tr('Réponse obligatoire') : null;
  }

  Json corps(Sondage s) => {
        'reponses': [for (final q in s.questions) {'question': q.id, 'choix': (_choix[q.id] ?? const <int>{}).toList(), 'autre': (_autres[q.id] ?? '').trim()}],
      };

  void effacer() {
    _choix.clear();
    _autres.clear();
  }
}
