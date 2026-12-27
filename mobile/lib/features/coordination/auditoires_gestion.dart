import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';

/// Auditoires de l'année en cours, vus par la Coordination (`GET /auditoires/admin/`).
final auditoiresGestionProvider = FutureProvider.autoDispose<AuditoiresGestion>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return AuditoiresGestion(const {});
  return lireAuditoires(ref.read(apiProvider));
}, retry: (_, _) => null);

Future<AuditoiresGestion> lireAuditoires(Api api) async => AuditoiresGestion(await api.get('/auditoires/admin/') as Json);

class AuditoiresGestion {
  AuditoiresGestion(Json j)
      : annee = texte(j['year']),
        candidatures = [for (final x in liste(j['candidatures'])) CandidatureChef(x)],
        auditoires = [for (final x in liste(j['auditoires'])) AuditoireGere(x)],
        retards = liste(j['late_requests']),
        cloture = objet(j['closure']),
        historique = liste(j['history']);
  final String annee;
  final List<CandidatureChef> candidatures;
  final List<AuditoireGere> auditoires;

  /// Demandes d'adhésion restées 14 jours sans réponse du chef.
  final List<Json> retards;
  final Json cloture;
  final List<Json> historique;
}

class CandidatureChef {
  CandidatureChef(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['name']);
  String get matricule => texte(j['matricule']);
  String get email => texte(j['email']);
  String get motivation => texte(j['motivation']);
  String get promotion => texte(j['promotion']);
  String get date => texte(j['created_at']);
}

class AuditoireGere {
  AuditoireGere(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['name']);
  String get universite => texte(j['university']);
  String get chef => texte(objet(j['chef'])['name']);
  String get matriculeChef => texte(objet(j['chef'])['matricule']);
  int get membres => nombre(j['members']);
  int get demandes => nombre(j['pending']);
  List<String> get adjoints => [for (final x in j['adjoints'] as List? ?? const []) '$x'];
}
