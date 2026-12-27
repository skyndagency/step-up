import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/composants.dart' show Ton;
import '../emplois/emplois.dart' show Candidature;

/// Candidature aux offres, vue par la Coordination (backend/jobs/flow.py : review, coord_note).
class CandidatureRecue extends Candidature {
  CandidatureRecue(super.j);
  Json get etudiant => objet(j['_student']);
  String get nom => texte(etudiant['name']).isEmpty ? tr('Candidat') : texte(etudiant['name']);
  String get email => texte(etudiant['email']);
  String get tel => texte(etudiant['tel']);
  String get universite => texte(etudiant['univ']);
  String get matricule => texte(etudiant['matricule']);
  Json get _coord => objet(j['coord']);
  String get note => texte(_coord['note']);
  String get mot => texte(_coord['message_entreprise']);
  String get traiteePar => texte(_coord['reviewed_by']);
  DateTime? get traiteeLe => lireDate(_coord['reviewed_at']);
  DateTime? get recueLe => lireDate(j['submitted_at']);
  Map<String, bool> get grille => {for (final k in controles().keys) k: objet(_coord['checklist'])[k] == true};
  Json? get cv => j['cv'] is Map ? objet(j['cv']) : null;
  bool get aExaminer => !retiree && verification == 'a_examiner';

  /// Attente depuis le dernier envoi : le complément renvoyé par l'étudiant compte comme un nouvel envoi.
  DateTime? get attendDepuis => lireDate(historique.where((h) => texte(h['action']) == 'Complément envoyé').lastOrNull?['at']) ?? recueLe;
  (String, Ton) get verificationLue => retiree
      ? (tr('Retirée'), Ton.info)
      : switch (verification) {
          'a_examiner' => (tr('À examiner'), Ton.attente),
          'complement' => (tr('Complément demandé'), Ton.info),
          'validee' => (tr('Transmise à l’entreprise'), Ton.ok),
          _ => (tr('Non transmise'), Ton.erreur),
        };

  /// Suivi par l'entreprise, une fois la candidature transmise.
  String get suiviLu => verification != 'validee'
      ? ''
      : switch (suivi) {
          'nouvelle' => tr('Pas encore ouverte'),
          'examen' => tr('En cours d’examen'),
          'entretien' => tr('Entretien planifié'),
          'retenue' => tr('Retenue'),
          'non_retenue' => tr('Non retenue'),
          _ => '',
        };
}

Map<String, String> controles() => {
      'profil': tr('Profil conforme à l’offre'),
      'cv': tr('CV complet et à jour'),
      'lettre': tr('Lettre de motivation pertinente'),
      'eligibilite': tr('Éligibilité vérifiée (statut, matricule)'),
    };

Future<CandidatureRecue?> _relire(Api api, CandidatureRecue a, ErreurApi origine) async {
  if (!origine.reseau && origine.code < 500) throw origine;
  try {
    return [for (final x in liste((await api.get('/jobs/sync/') as Json)['applications'])) CandidatureRecue(x)].where((x) => x.id == a.id).firstOrNull;
  } on ErreurApi {
    throw origine;
  }
}

/// [decision] : validee (transmettre), complement ou refusee. L'étudiant est prévenu par le serveur.
/// [grille] et [note] : null si elles n'ont pas été modifiées ici ; celles du serveur sont alors gardées.
Future<void> examiner(Api api, CandidatureRecue a, String decision, {Map<String, bool>? grille, String? note, String motif = '', String mot = ''}) async {
  // Le serveur accepterait une seconde décision après un refus ou une demande de complément : on vérifie d'abord que rien n'est décidé.
  final x = [for (final x in liste((await api.get('/jobs/sync/') as Json)['applications'])) CandidatureRecue(x)].where((x) => x.id == a.id).firstOrNull;
  if (x == null || !x.aExaminer) throw const ErreurApi('Cette candidature a déjà été traitée ou retirée.', code: 409);
  grille ??= x.grille;
  note ??= x.note;
  try {
    await api.post('/jobs/candidatures/${a.srv}/', {'action': 'review', 'decision': decision, 'checklist': grille, 'note': note, 'motif': motif, 'message': mot});
  } on ErreurApi catch (e) {
    final r = await _relire(api, a, e);
    if (r?.verification != decision || r!.motif != motif) rethrow;
  }
  a.j['coord'] = {...a._coord, 'status': decision, 'motif': motif, 'note': note, 'checklist': grille};
}

/// Note interne et grille, sans décision. Peut être renvoyé sans risque.
Future<void> annoter(Api api, CandidatureRecue a, String note, Map<String, bool> grille) => api.post('/jobs/candidatures/${a.srv}/', {'action': 'note', 'note': note, 'checklist': grille});
