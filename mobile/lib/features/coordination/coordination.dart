import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../emplois/emplois.dart' show Offre;
import 'candidatures.dart';
import 'jury.dart';

int? _compte(Ref ref) => ref.watch(moiProvider.select((u) => u?.id));

// ── Inscriptions (backend/accounts/inscriptions.py) ──

typedef Recherche = ({String statut, String q});
const enAttente = (statut: 'attente', q: '');

final inscriptionsProvider = FutureProvider.autoDispose.family<Inscriptions, Recherche>((ref, r) async {
  if (_compte(ref) == null) return Inscriptions(const {});
  return Inscriptions(await ref.read(apiProvider).get('/auth/inscriptions/', q: {'statut': r.statut, if (r.q.isNotEmpty) 'q': r.q}) as Json);
}, retry: (_, _) => null);

class Inscriptions {
  Inscriptions(Json j)
      : liste_ = [for (final x in liste(j['results'])) Inscrit(x)],
        attente = nombre(objet(j['counts'])['attente']),
        refusees = nombre(objet(j['counts'])['refusee']);

  /// 300 au plus : le serveur ne renvoie pas davantage.
  final List<Inscrit> liste_;
  final int attente, refusees;
}

class Inscrit {
  Inscrit(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['name']).isEmpty ? email : texte(j['name']);
  String get email => texte(j['email']);
  String get tel => texte(j['telephone']);
  String get universite => texte(j['universite']);
  String get statut => texte(j['inscription']);
  String get motif => texte(j['note']);
  String get matricule => texte(j['matricule']);
  String get photo => texte(j['photo']);
  String get par => texte(j['by']);
  bool get parCampagne => j['source'] == 'campagne';
  bool get profilComplet => j['profile_completed'] != false;
  DateTime? get inscritLe => lireDate(j['date_joined']);
  DateTime? get traiteLe => lireDate(j['at']);

  /// Déjà refusée une fois : l'étudiant a corrigé son profil et redemande l'examen. Le serveur garde l'ancien motif.
  bool get reexamen => statut == 'attente' && motif.isNotEmpty;

  /// Début de l'attente. Pour un nouvel examen, le serveur ne donne que la date du refus.
  DateTime? get attendDepuis => reexamen ? traiteLe ?? inscritLe : inscritLe;

  /// « Économie · L1 / G1 · Jour · Kinshasa »
  String etudes(Reference? ref) => [
        texte(j['filiere']),
        if (texte(j['niveau']).isNotEmpty) tr(ref?.nomNiveau(texte(j['niveau'])) ?? texte(j['niveau'])),
        switch (j['vacation']) { 'jour' => tr('Jour'), 'soir' => tr('Soir'), _ => '' },
        texte(j['ville']),
      ].where((x) => x.isNotEmpty).join(' · ');
}

/// Accepte l'inscription, ou la refuse si [motif] est donné. Renvoie l'étudiant à jour.
/// Réponse perdue : on relit le serveur avant de laisser recommencer.
Future<Inscrit> decider(Api api, Inscrit u, {String? motif}) async {
  try {
    return Inscrit(await api.post('/auth/inscriptions/${u.id}/', {'action': motif == null ? 'accepter' : 'refuser', 'note': ?motif}) as Json);
  } on ErreurApi catch (e) {
    if (!e.reseau && e.code < 500) rethrow;
    final l = Inscriptions(await _relire(api, '/auth/inscriptions/', e, {'statut': motif == null ? 'validee' : 'refusee', 'q': u.email}));
    final fait = l.liste_.where((x) => x.id == u.id && (motif == null || x.motif == motif)).firstOrNull;
    if (fait == null) rethrow;
    return fait;
  }
}

/// Accepte plusieurs inscriptions. Renvoie le nombre d'inscriptions validées.
Future<int> accepterLot(Api api, List<int> ids) async {
  try {
    return nombre(((await api.post('/auth/inscriptions/lot/', {'ids': ids})) as Json)['done']);
  } on ErreurApi catch (e) {
    if (!e.reseau && e.code < 500) rethrow;
    final l = Inscriptions(await _relire(api, '/auth/inscriptions/', e, {'statut': 'attente'}));
    final restent = l.liste_.map((x) => x.id).toSet();
    // Au-delà de 300 inscriptions en attente, la liste relue peut ne pas toutes les contenir : on ne conclut pas.
    if (l.attente > l.liste_.length || ids.any(restent.contains)) rethrow;
    return ids.length;
  }
}

Future<Json> _relire(Api api, String chemin, ErreurApi origine, [Map<String, dynamic>? q]) async {
  try {
    return await api.get(chemin, q: q) as Json;
  } on ErreurApi {
    throw origine;
  }
}

// ── Demandes d'activation (backend/campagnes/views.py, ActivationAdminView) ──

final activationsProvider = FutureProvider.autoDispose<Activations>((ref) async {
  if (_compte(ref) == null) return Activations(const {});
  return Activations(await ref.read(apiProvider).get('/campagnes/activation/admin/') as Json);
}, retry: (_, _) => null);

/// Types de demande, du plus bloquant au moins bloquant, dans l'ordre du site.
String natureActivation(String genre) => switch (genre) {
      'universite' => tr('Université absente'),
      'stage' => tr('Sans représentant des stages'),
      _ => tr('CP pas encore enregistré'),
    };

class Activations {
  Activations(Json j)
      : ouvertes = [for (final x in liste(j['open'])) Demande(x)],
        traitees = [for (final x in liste(j['history'])) Demande(x)];
  final List<Demande> ouvertes, traitees;
  Demande? trouver(String genre, String cle) => ouvertes.where((d) => d.genre == genre && d.cle == cle).firstOrNull;
}

/// Demandes de plusieurs étudiants pour le même établissement ou la même promotion.
class Demande {
  Demande(this.j) : etudiants = liste(j['students']);
  final Json j;
  final List<Json> etudiants;
  String get genre => texte(j['kind']);
  String get icone => switch (genre) { 'universite' => 'globe', 'stage' => 'key', _ => 'users' };
  String get cle => texte(j['key']);
  String get libelle => texte(j['label']);
  String get universite => texte(j['university']).isEmpty ? libelle : texte(j['university']);
  String get note => texte(j['note']);
  DateTime? get depuis => lireDate(j['since']);
  DateTime? get traiteeLe => lireDate(j['done_at']);

  /// Étudiants qui correspondent à la recherche ; tous si elle désigne l'établissement ou la promotion.
  List<Json> correspondants(String q) => trouve(q, [libelle, universite, note])
      ? etudiants
      : [for (final s in etudiants) if (trouve(q, [texte(s['name']), texte(s['email']), texte(s['telephone'])], [texte(s['matricule'])])) s];
}

/// Marque la demande comme traitée et prévient les étudiants.
Future<int> traiter(Api api, Demande d, String note) async {
  try {
    return nombre(((await api.post('/campagnes/activation/admin/', {'kind': d.genre, 'key': d.cle, 'note': note})) as Json)['done']);
  } on ErreurApi catch (e) {
    if (!e.reseau && e.code < 500) rethrow;
    final a = Activations(await _relire(api, '/campagnes/activation/admin/', e));
    if (a.trouver(d.genre, d.cle) != null) rethrow;
    return d.etudiants.length;
  }
}

// ── File « À traiter » ──

enum Urgence { haute, jour, basse }

/// Une demande en attente depuis plus de 48 h est urgente.
Urgence urgence(DateTime? depuis, {DateTime? maintenant}) => depuis != null && (maintenant ?? DateTime.now()).difference(depuis) > const Duration(hours: 48) ? Urgence.haute : Urgence.jour;

/// « 12 min », « 5 h », « 3 j »
String age(DateTime? depuis, {DateTime? maintenant}) {
  if (depuis == null) return '';
  final d = (maintenant ?? DateTime.now()).difference(depuis);
  return d.inMinutes < 60 ? tr('{n} min', {'n': d.inMinutes < 1 ? 1 : d.inMinutes}) : d.inHours < 48 ? tr('{n} h', {'n': d.inHours}) : tr('{n} j', {'n': d.inDays});
}

String initiales(String nom) => nom.split(RegExp(r'\s+')).where((m) => m.isNotEmpty).take(2).map((m) => String.fromCharCode(m.runes.first)).join().toUpperCase();

class Tache {
  const Tache({required this.titre, required this.detail, required this.depuis, required this.urgence, required this.source});
  final String titre, detail;
  final DateTime? depuis;
  final Urgence urgence;

  /// [Inscrit], [Demande], [DossierJury] ou [CandidatureRecue] : ce que la rangée ouvre.
  final Object source;
}

/// Demandes triées par urgence, puis de la plus ancienne à la plus récente.
List<Tache> file(Iterable<Inscrit> inscrits, Iterable<Demande> demandes, {Iterable<DossierJury> dossiers = const [], Recrutement? recrutement}) {
  final l = [
    for (final u in inscrits)
      Tache(
          titre: u.nom,
          detail: u.profilComplet ? [u.reexamen ? tr('Nouvel examen demandé') : tr('Inscription à valider'), if (u.universite.isNotEmpty) isole(u.universite)].join(' · ') : tr('Inscription · profil à compléter'),
          depuis: u.attendDepuis,
          urgence: u.profilComplet ? urgence(u.attendDepuis) : Urgence.basse,
          source: u),
    for (final d in demandes) Tache(titre: d.libelle, detail: [natureActivation(d.genre), tr('Étudiants : {n}', {'n': d.etudiants.length})].join(' · '), depuis: d.depuis, urgence: urgence(d.depuis), source: d),
    // La sélection de la Cohorte dure des semaines : un dossier n'est jamais « urgent » au bout de 48 heures.
    for (final d in dossiers) if (d.aTraiter) Tache(titre: d.nom, detail: [d.statut == 'deposee' ? tr('Dossier Cohorte à ouvrir') : tr('Présélection à terminer'), sens(d.reference)].join(' · '), depuis: d.deposeLe, urgence: Urgence.jour, source: d),
    if (recrutement != null)
      for (final a in recrutement.recues) if (a.aExaminer) Tache(titre: a.nom, detail: [tr('Candidature à examiner'), if (recrutement.offre(a.offreId) case final o?) isole(o.titre)].join(' · '), depuis: a.attendDepuis, urgence: urgence(a.attendDepuis), source: a),
  ];
  final loin = DateTime(9999);
  return l..sort((a, b) => a.urgence != b.urgence ? a.urgence.index - b.urgence.index : (a.depuis ?? loin).compareTo(b.depuis ?? loin));
}

// ── Pilotage : candidatures aux offres (backend/jobs) et comptes (backend/dashboard) ──

final candidaturesProvider = FutureProvider.autoDispose<Recrutement>((ref) async {
  if (_compte(ref) == null) return Recrutement(const {});
  return Recrutement(await ref.read(apiProvider).get('/jobs/sync/') as Json);
}, retry: (_, _) => null);

/// Comptes par rôle : réservé à l'administrateur.
/// Inscriptions par jour, sur 90 jours (administrateur).
final inscritsParJourProvider = FutureProvider.autoDispose<List<(DateTime, DateTime, int)>>((ref) async {
  if (_compte(ref) == null) return const [];
  return [for (final x in liste((await ref.read(apiProvider).get('/dashboard/?days=90') as Json)['signups'])) if (lireDate(x['date']) case final d?) (d, d, nombre(x['value']))];
}, retry: (_, _) => null);

/// Regroupe les [jours] derniers jours : un par colonne, une semaine au-delà de 30 jours.
List<(DateTime, DateTime, int)> regrouper(List<(DateTime, DateTime, int)> s, int jours) {
  final l = s.length > jours ? s.sublist(s.length - jours) : s, pas = jours > 30 ? 7 : 1;
  return [
    for (var fin = l.length - ((l.length - 1) ~/ pas) * pas; fin <= l.length; fin += pas)
      () {
        final x = l.sublist(fin - pas < 0 ? 0 : fin - pas, fin);
        return (x.first.$1, x.last.$2, x.fold(0, (n, y) => n + y.$3));
      }()
  ];
}

final comptesProvider = FutureProvider.autoDispose<Json>((ref) async {
  if (_compte(ref) == null) return const {};
  return objet((await ref.read(apiProvider).get('/dashboard/') as Json)['users']);
}, retry: (_, _) => null);

/// Candidatures non retirées et offres publiées, comptées comme sur le tableau de bord du site.
class Recrutement {
  Recrutement(Json j)
      : apps = [for (final a in liste(j['applications'])) if (a['withdrawn'] != true) a],
        recues = [for (final a in liste(j['applications'])) CandidatureRecue(a)],
        _offres = [for (final o in liste(j['offers'])) Offre(o)],
        offresOuvertes = liste(j['offers']).where((o) => o['statut'] == 'publiee').length;
  final List<Json> apps;

  /// Toutes les candidatures, retirées comprises.
  final List<CandidatureRecue> recues;
  final List<Offre> _offres;
  Offre? offre(String id) => _offres.where((o) => o.id == id).firstOrNull;
  CandidatureRecue? recue(String id) => recues.where((a) => a.id == id).firstOrNull;
  final int offresOuvertes;
  static String _coord(Json a) => texte(objet(a['coord'])['status']);
  static String _ent(Json a) => texte(objet(a['ent'])['status']);
  int get aExaminer => apps.where((a) => _coord(a) == 'a_examiner').length;
  int get transmises => apps.where((a) => _coord(a) == 'validee').length;
  int get entretiens => apps.where((a) => const {'entretien', 'retenue'}.contains(_ent(a))).length;
  int get retenues => apps.where((a) => _ent(a) == 'retenue').length;
  int get taux => apps.isEmpty ? 0 : (transmises * 100 / apps.length).round();

  /// Candidatures reçues par période : (début, fin incluse, nombre). Un jour par colonne, une semaine au-delà de 30 jours.
  List<(DateTime, DateTime, int)> serie(int jours, {DateTime? maintenant}) => serieDe([for (final a in apps) ?lireDate(a['submitted_at'])], jours, maintenant: maintenant);

  static List<(DateTime, DateTime, int)> serieDe(List<DateTime> dates, int jours, {DateTime? maintenant}) {
    final n = maintenant ?? DateTime.now(), pas = jours > 30 ? 7 : 1, colonnes = (jours / pas).ceil();
    DateTime recul(int j) => DateTime(n.year, n.month, n.day - j);
    return [
      for (var i = colonnes - 1; i >= 0; i--)
        () {
          final debut = recul(i * pas + pas - 1), fin = recul(i * pas), apres = DateTime(fin.year, fin.month, fin.day + 1);
          return (debut, fin, dates.where((d) => !d.isBefore(debut) && d.isBefore(apres)).length);
        }()
    ];
  }
}
