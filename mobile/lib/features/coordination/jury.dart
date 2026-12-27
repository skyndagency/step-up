import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart' show Ton;
import '../cohorte/cohorte.dart' show Dossier, aLEtranger;

/// Comité de sélection de la Cohorte (backend/cohorte/flow.py).
/// Dossiers déposés d'une cohorte ; null : celle qui accepte les dépôts, sinon la dernière.
final juryProvider = FutureProvider.autoDispose.family<Jury, int?>((ref, numero) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return Jury(const {});
  final api = ref.read(apiProvider);
  Future<Jury> lire(int? n) async => Jury(await api.get('/cohorte/sync/', q: {'cohorte': ?n}) as Json);
  final j = await lire(numero);
  // Sans cohorte ouverte, le serveur propose la dernière créée, même vide et en préparation : on préfère celle dont la sélection court.
  if (numero != null || texte(j.cohorte?['state']) != 'preparation') return j;
  final n = j.cohortes.where((c) => texte(c['state']) != 'preparation').map((c) => nombre(c['number'])).fold(0, (a, b) => a > b ? a : b);
  return n == 0 ? j : lire(n);
}, retry: (_, _) => null);

/// Une de ces tâches suffit pour lire les dossiers.
bool voitJury(Utilisateur u) => const ['view', 'eval', 'advance', 'decide'].any((t) => u.peut('coord.coh.$t'));

class Jury {
  Jury(Json j)
      : cohortes = liste(j['cohorts']),
        choisie = entier(j['selected']),
        dossiers = [for (final d in liste(j['list'])) if (d['form'] is Map && d['srv'] is num) DossierJury(d)];
  final List<Json> cohortes;
  final int? choisie;
  final List<DossierJury> dossiers;
  Json? get cohorte => cohortes.where((c) => entier(c['number']) == choisie).firstOrNull;
  DossierJury? dossier(int id) => dossiers.where((d) => d.id == id).firstOrNull;
  int get aTraiter => dossiers.where((d) => d.aTraiter).length;
}

enum Vue { traiter, entretien, deliberation, admis, attente, sortis, tous }

String nomVue(Vue v) => switch (v) {
      Vue.traiter => tr('À traiter'),
      Vue.entretien => tr('Entretien & test'),
      Vue.deliberation => tr('Délibération'),
      Vue.admis => tr('Admis'),
      Vue.attente => tr('Liste d’attente'),
      Vue.sortis => tr('Non retenus'),
      Vue.tous => tr('Tous'),
    };

(String, Ton) etapeJury(String statut) => switch (statut) {
      'deposee' => (tr('Dossier déposé'), Ton.info),
      'preselection' => (tr('Présélection documentaire'), Ton.attente),
      'entretien' => (tr('Entretien & test pratique'), Ton.info),
      'deliberation' => (tr('Délibération'), Ton.attente),
      'admis' => (tr('Admis(e)'), Ton.ok),
      'attente' => (tr('Liste d’attente'), Ton.attente),
      'elimine' => (tr('Éliminé (critères de base)'), Ton.erreur),
      _ => (tr('Non retenu'), Ton.erreur),
    };

/// Un critère de la grille sur 100.
typedef Critere = ({String id, String nom, int max, String aide});
List<Critere> criteres() => [
      (id: 'c1', nom: tr('Parcours académique et rigueur'), max: 20, aide: tr('Régularité du cursus, résultats récents, sérieux, cohérence entre la filière et le volet choisi.')),
      (id: 'c2', nom: tr('Motivation, clarté du projet et engagement'), max: 25, aide: tr('Motivation pertinente, objectifs du programme compris, attentes réalistes.')),
      (id: 'c3', nom: tr('Compétences pratiques, numériques et langues'), max: 20, aide: tr('Bureautique et numérique, expression écrite et orale, langues utiles.')),
      (id: 'c4', nom: tr('Expérience, initiative et vie associative'), max: 20, aide: tr('Activités étudiantes, associatives, bénévoles ou professionnelles ; travail en équipe.')),
      (id: 'c5', nom: tr('Posture professionnelle (entretien)'), max: 15, aide: tr('Ponctualité, présentation, écoute, analyse, éthique. Se note lors de l’entretien.')),
    ];
Map<String, String> eliminatoires() => {
      'statut': tr('Statut académique vérifiable (carte, attestation ou relevé authentifiable)'),
      'integrite': tr('Dossier intègre : aucune fausse déclaration ni pièce falsifiée'),
      'disponibilite': tr('Disponibilité minimale pour le Training, le mentorat et le stage ou l’emploi'),
    };
Map<String, String> mobilite() => {
      'excellence': tr('Excellence académique et discipline irréprochable'),
      'langues': tr('Maîtrise linguistique adaptée à la destination'),
      'interculturel': tr('Compétences interculturelles et adaptabilité (vérifiées en entretien)'),
      'passeport': tr('Passeport valide ou calendrier réaliste pour l’obtenir'),
      'conformite': tr('Capacité à respecter visa, assurance santé et hébergement'),
      'financement': tr('Faisabilité financière démontrée'),
      'accueil': tr('Adéquation avec une place d’accueil confirmée'),
    };

typedef Notes = Map<String, double>;
double total(Notes n) => n.values.fold(0, (a, b) => a + b);
bool complete(Notes n) => criteres().every((c) => n.containsKey(c.id));

/// « 72,5 », « 72 »
String points(num n) => (n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(1)).replaceAll('.', langueActuelle == 'fr' ? ',' : '.');

class DossierJury extends Dossier {
  DossierJury(super.j);
  @override
  String get nomCohorte => cohorte == null ? '' : nomDe(cohorte!);
  Json get etudiant => objet(j['student']);
  String get nom => texte(etudiant['name']).isEmpty ? tr('Candidat') : texte(etudiant['name']);
  String get email => texte(etudiant['email']);
  String get matricule => texte(etudiant['matricule']);
  String get universite => texte(j['university_name']);
  List<String> get voletsVises => [for (final k in ['volet1', 'volet2']) if (texte(objet(formulaire['C'])[k]).isNotEmpty) texte(objet(formulaire['C'])[k])];
  double get score => (objet(j['score'])['total'] as num? ?? 0).toDouble();
  int get grillesCompletes => nombre(objet(j['score'])['complete']);
  int get jures => nombre(objet(j['score'])['jurors']);
  int get seuil => entier(cohorte?['seuil']) ?? 65;
  int get seuilEtranger => entier(cohorte?['seuil_etranger']) ?? 80;
  bool get etranger => aLEtranger({...formulaire, 'C': objet(formulaire['C'])});
  bool get eligible => j['eligible_abroad'] == true;
  Json? get cv => j['cv'] is Map ? objet(j['cv']) : null;
  bool get final_ => const {'admis', 'attente', 'non_retenu', 'elimine'}.contains(statut);
  bool get aTraiter => statut == 'deposee' || statut == 'preselection';
  Json get decision => objet(j['decision']);
  bool coche(String genre, String cle) => objet(j[genre])[cle] == true;
  bool get criteresDeBase => eliminatoires().keys.every((k) => coche('elim', k));

  Notes _notes(Object? e) => {for (final c in criteres()) if (double.tryParse(texte(objet(objet(e)['scores'])[c.id])) case final double n) c.id: n};
  Notes notesDe(int? compte) => _notes(objet(j['evals'])['srv-u$compte']);
  String commentaireDe(int? compte) => texte(objet(objet(j['evals'])['srv-u$compte'])['comment']);

  /// Grilles des autres jurés : (nom, total, complète, commentaire).
  List<(String, double, bool, String)> autres(int? moi) => [
        for (final e in objet(j['evals']).entries)
          if (e.key != 'srv-u$moi') (texte(objet(e.value)['juror']), total(_notes(e.value)), complete(_notes(e.value)), texte(objet(e.value)['comment'])),
      ];

  bool dans(Vue v) => switch (v) {
        Vue.traiter => aTraiter,
        Vue.entretien => statut == 'entretien',
        Vue.deliberation => statut == 'deliberation',
        Vue.admis => statut == 'admis',
        Vue.attente => statut == 'attente',
        Vue.sortis => statut == 'non_retenu' || statut == 'elimine',
        Vue.tous => true,
      };
  bool correspond(String q) => trouve(q, [nom, email, universite, reference], [matricule, reference]);
}

/// Relit le dossier après une réponse perdue. La panne d'origine est rendue si la relecture échoue aussi.
Future<DossierJury?> _relire(Api api, DossierJury d, ErreurApi origine) async {
  if (!origine.reseau && origine.code < 500) throw origine;
  try {
    return Jury(await api.get('/cohorte/sync/', q: {'cohorte': ?entier(d.cohorte?['number'])}) as Json).dossier(d.id);
  } on ErreurApi {
    throw origine;
  }
}

/// Enregistre ma grille ; une note absente reste « à noter ».
Future<void> enregistrerGrille(Api api, DossierJury d, int moi, Notes notes, String commentaire) async {
  try {
    await api.post('/cohorte/${d.id}/', {'action': 'eval', 'scores': {for (final c in criteres()) c.id: notes[c.id] ?? ''}, 'comment': commentaire});
  } on ErreurApi catch (e) {
    final r = await _relire(api, d, e);
    final n = r?.notesDe(moi) ?? const {};
    if (r == null || r.commentaireDe(moi) != commentaire || n.length != notes.length || notes.entries.any((x) => n[x.key] != x.value)) rethrow;
  }
}

/// Coche ou décoche un critère ([genre] : elim ou mobilite). Peut être renvoyé sans risque.
Future<void> controler(Api api, DossierJury d, String genre, String cle, bool valeur) => api.post('/cohorte/${d.id}/', {'action': 'checks', 'kind': genre, 'values': {cle: valeur}});

/// Fait passer le dossier à l'étape [vers] ; le candidat est prévenu par le serveur.
Future<void> avancer(Api api, DossierJury d, String vers, {String motif = ''}) async {
  try {
    await api.post('/cohorte/${d.id}/', {'action': 'advance', 'to': vers, 'motif': motif});
  } on ErreurApi catch (e) {
    final r = await _relire(api, d, e);
    if (r?.statut != vers || motif.isNotEmpty && r!.motif != motif) rethrow;
  }
  // L'écran suit aussitôt, même si la relecture qui suit échoue.
  d.j['status'] = vers;
  if (motif.isNotEmpty) d.j['decision'] = {...d.decision, 'motif': motif};
}

/// « du 1 octobre 2026 au 31 janvier 2027 »
String periodeDepots(Json c) {
  final a = lireDate(c['apply_open']), b = lireDate(c['apply_close']);
  return a == null || b == null ? '' : tr('Dépôts du {a} au {b}', {'a': jour(a), 'b': jour(b)});
}

String nomDe(Json c) => tr('Cohorte {n}', {'n': nombre(c['number'])});

String etatCohorte(Json c) => switch (texte(c['state'])) {
      'preparation' => tr('En préparation'),
      'candidatures' => tr('Candidatures ouvertes'),
      'selection' => tr('Sélection en cours'),
      'parcours' => tr('Parcours en cours'),
      'cloturee' => tr('Clôturée'),
      _ => texte(c['state_label']),
    };
