import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

/// Ma promotion, mon auditoire ou ma demande en cours (`GET /auditoires/me/`).
final auditoireProvider = FutureProvider.autoDispose<MonAuditoire>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return MonAuditoire(const {});
  return MonAuditoire(await lireGarde(ref, '/auditoires/me/') as Json);
}, retry: (_, _) => null);

final communiquesProvider = FutureProvider.autoDispose<Communiques>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Communiques(await lireGarde(ref, '/auditoires/communiques/') as Json);
}, retry: (_, _) => null);

/// Communiqués arrivés à la fin de leur durée : toujours lisibles.
final archivesProvider = FutureProvider.autoDispose<Communiques>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Communiques(await lireGarde(ref, '/auditoires/communiques/', q: {'archives': '1'}) as Json);
}, retry: (_, _) => null);

/// Demandes et membres, pour le CP et son adjoint.
final gestionProvider = FutureProvider.autoDispose<Gestion>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Gestion(await ref.read(apiProvider).get('/auditoires/manage/') as Json);
}, retry: (_, _) => null);

/// Campagne de 72 heures du CP ; null : aucune pour l'instant.
final campagneCpProvider = FutureProvider.autoDispose<Json?>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  final c = (await ref.read(apiProvider).get('/auditoires/campagne/') as Json)['campaign'];
  return c == null ? null : objet(c);
}, retry: (_, _) => null);

Map<String, String> vacations() => {'jour': tr('Vacation jour'), 'soir': tr('Vacation soir')};

enum Role {
  membre,
  adjoint,
  chef;

  String get nom => switch (this) { membre => tr('Membre'), adjoint => tr('CP adjoint'), chef => tr('Chef de promotion') };
}

Role _role(Object? v) => Role.values.asNameMap()[texte(v)] ?? Role.membre;

class MonAuditoire {
  MonAuditoire(this.j);
  final Json j;
  String get annee => texte(j['year']);
  String get matricule => texte(j['matricule']);
  Json get _p => objet(j['profile']);
  String get universite => texte(_p['university']);
  String get filiere => texte(_p['filiere']);
  String get promotion => texte(_p['promotion']);
  String get groupe => texte(_p['groupe']);
  String get vacation => texte(_p['vacation']);

  /// Promotion proposée pour la nouvelle année.
  String get suggestion => _p['suggestion'] is Map ? texte(objet(_p['suggestion'])['promotion']) : texte(_p['suggestion']);
  bool get aConfirmer => _p['confirmed'] != true || !diplome && (_p['missing'] as List? ?? const []).isNotEmpty;
  bool get diplome => promotion == 'dip';
  Map<String, String> get promotions => {for (final x in objet(j['promotions']).entries) x.key: texte(x.value), 'dip': tr('J’ai terminé mes études')};
  String nomPromotion(String code) => promotions[code] ?? code;

  /// « L2 / G2 Informatique · Vacation jour · Groupe A »
  String get maPromotion => ['${nomPromotion(promotion)} $filiere'.trim(), if (vacation.isNotEmpty) vacations()[vacation] ?? vacation, if (groupe.isNotEmpty) groupe].join(' · ');
  Adhesion? get adhesion => j['membership'] == null ? null : Adhesion(objet(j['membership']));
  Json? get demande => j['pending_request'] == null ? null : objet(j['pending_request']);
  Json? get refus => j['last_declined'] == null ? null : objet(j['last_declined']);
  /// La promotion n'a pas encore de CP : l'accueil propose de se porter candidat.
  bool get cpLibre => j['cp_open'] == true;
  Json? get candidature => j['candidature'] == null ? null : objet(j['candidature']);
}

class Adhesion {
  Adhesion(this.j);
  final Json j;
  String get nom => texte(j['name']);
  String get universite => texte(j['university']);
  Role get role => _role(j['role']);
  bool get gere => role != Role.membre;
  int get membres => nombre(j['members']);
  String get adjoint => texte(j['adjoint']);
  Contact? get cp => Contact.lire(j['cp']);
  Contact? get cpa => Contact.lire(j['cpa']);

  /// Mon numéro est montré aux membres (CP et adjoint).
  bool get telVisible => j['tel_visible'] != false;
  bool get staff => j['in_staff'] == true;
  int get staffNonLus => nombre(j['staff_unread']);
  String get chef => j['chef'] is Map ? texte(objet(j['chef'])['name']) : texte(j['chef']);
  String get matriculeChef => j['chef'] is Map ? texte(objet(j['chef'])['matricule']) : '';
}

/// CP ou adjoint, tel que les membres le voient.
class Contact {
  Contact(this.j);
  static Contact? lire(Object? v) => v is Map ? Contact(objet(v)) : null;
  final Json j;
  String get nom => texte(j['name']);
  String get matricule => texte(j['matricule']);
  String get telephone => texte(j['phone']);
  String get photo => texte(j['photo']);
  bool get moi => j['me'] == true;
  bool get enLigne => j['online'] == true;
}

class Communiques {
  Communiques(Json j)
      : tous = [for (final x in liste(j['results'])) Communique(x)],
        membres = nombre(j['members']),
        archives = nombre(j['archives']);
  final List<Communique> tous;
  final int membres, archives;
}

class Communique {
  Communique(this.j);
  final Json j;
  int get id => nombre(j['id']);
  bool get postit => j['kind'] == 'postit';
  String get titre => texte(j['title']);
  String get contenu => texte(j['text']);
  String get couleur => texte(j['color']);
  bool get epingle => j['pinned'] == true;
  String get date => texte(j['created_at']);
  String get expire => texte(j['expires_at']);
  String get categorie => texte(j['category']);

  /// Date de mise aux archives ; vide : à l'affiche.
  String get archive => texte(j['archived_at']);

  /// Sa durée d'affichage est finie.
  bool get fini => archive.isEmpty && (lireDate(expire)?.isBefore(DateTime.now()) ?? false);
  String get auteur => texte(j['author']);
  bool get lu => j['read'] == true;
  bool get mien => j['mine'] == true;
  int? get lectures => entier(j['reads']);

  /// Lecteurs attendus : les membres, sans l'auteur.
  int? get public => entier(j['audience']);
  String get signe => texte(j['reaction']);
  Map<String, int> get signes => {for (final x in objet(j['reactions']).entries) x.key: nombre(x.value)};
  bool get pdf => j['file_kind'] == 'pdf';
  String get fichier => texte(j['file_name']);
  int get taille => nombre(j['file_size']);
  String get chemin => '/auditoires/communiques/$id/';
}

class Gestion {
  Gestion(Json j)
      : role = _role(j['role']),
        demandes = liste(j['requests']),
        membres = liste(j['members']);
  final Role role;
  final List<Json> demandes, membres;
}

Role roleDe(Json membre) => _role(membre['role']);
