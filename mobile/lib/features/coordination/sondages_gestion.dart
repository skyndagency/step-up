import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../points/gestion/gestion.dart' show gestionProvider;
import '../sondages/sondages.dart';
import 'elections_gestion.dart' show AuditoireRef;

const cheminSondages = '/sondages/admin/';
const maxQuestions = 30, maxChoix = 20, maxPoints = 1000;

/// Tous les sondages, vus par la Coordination (`GET /sondages/admin/`).
final sondagesGestionProvider = FutureProvider.autoDispose<SondagesGestion>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return SondagesGestion(const {});
  return SondagesGestion(await ref.read(apiProvider).get(cheminSondages) as Json);
}, retry: (_, _) => null);

/// Un sondage avec ses questions et ses résultats. Les textes « Autre » qu'il contient ne sont pas gardés sur le téléphone.
final sondageGereProvider = FutureProvider.autoDispose.family<SondageGere, String>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return lireSondage(ref.read(apiProvider), id);
}, retry: (_, _) => null);

Future<SondageGere> lireSondage(Api api, String id) async => SondageGere(await api.get('$cheminSondages$id/') as Json);

void actualiserSondages(ProviderContainer k, [String? id]) {
  k.invalidate(sondagesGestionProvider);
  k.invalidate(gestionProvider); // la liste du conseil montre aussi les sondages
  id == null ? k.invalidate(sondageGereProvider) : k.invalidate(sondageGereProvider(id));
}

class SondagesGestion {
  SondagesGestion(Json j)
      : sondages = [for (final x in liste(j['sondages'])) SondageGere(x)],
        auditoires = [for (final x in liste(j['auditoires'])) (id: nombre(x['id']), nom: texte(x['name']), universite: texte(x['university']))];
  final List<SondageGere> sondages;
  final List<AuditoireRef> auditoires;
}

class SondageGere extends Sondage {
  SondageGere(super.j);

  /// BROUILLON | PUBLIE | CLOS | ANNULEE. L'état affiché tient aussi compte des dates.
  String get statut => texte(j['statut']);
  bool get brouillon => statut == 'BROUILLON';
  bool get publie => statut == 'PUBLIE';

  /// tous | universite | auditoire, et l'université (nom) ou l'auditoire (numéro) visé.
  String get portee => texte(j['scope']);
  String get porteeValeur => texte(j['scope_value']);

  /// Signatures du conseil ; vide pour un sondage sans points.
  Json get conseil => objet(j['conseil']);
  bool get auConseil => brouillon && conseil['conseil'] == 'PROPOSE';
  bool get aProposer => brouillon && conseil['a_proposer'] == true;

  // Détail seulement.
  int get concernes => nombre(j['concernes']);
  bool get budgetPret => j['budget_pret'] != false;
  double get participation => concernes == 0 ? 0 : (participants / concernes).clamp(0, 1).toDouble();
}

/// Une question en cours de rédaction.
class QuestionSaisie {
  const QuestionSaisie({this.enonce = '', this.multiple = false, this.autre = false, this.choix = const []});
  QuestionSaisie.de(Question q) : enonce = q.enonce, multiple = q.multiple, autre = q.autre, choix = [for (final x in q.choix) x.texte];
  final String enonce;
  final bool multiple, autre;
  final List<String> choix;
  Json get corps => {'texte': enonce, 'multiple': multiple, 'autre': autre, 'choix': choix};

  /// Mêmes règles que le serveur (`sondages/services.py`, lire).
  String? get fauteEnonce => enonce.length < 3 ? tr('Écrivez la question.') : null;
  String? get fauteChoix => choix.length < (autre ? 1 : 2)
      ? (autre ? tr('Écrivez au moins une réponse, en plus de « Autre ».') : tr('Écrivez au moins deux réponses.'))
      : {for (final x in choix) x.toLowerCase()}.length < choix.length
          ? tr('Deux réponses sont identiques.')
          : null;
}

/// Espaces en trop retirés, comme sur le serveur.
String serrer(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
