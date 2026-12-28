import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../activites/activites.dart';
import '../scanner/scanner.dart';

/// Activités vues par la Coordination (`GET /paiements/admin/`).
final gestionProvider = FutureProvider.autoDispose<GestionActivites>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return GestionActivites(const {});
  return GestionActivites(await ref.read(apiProvider).get('/paiements/admin/') as Json);
}, retry: (_, _) => null);

/// Une activité avec ses paiements (`GET /paiements/admin/<id>/`).
final activiteGereeProvider = FutureProvider.autoDispose.family<ActiviteGeree, int>((ref, id) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return ActiviteGeree(await ref.read(apiProvider).get('/paiements/admin/$id/') as Json);
}, retry: (_, _) => null);

class GestionActivites {
  GestionActivites(Json j)
      : activites = [for (final x in liste(j['activities'])) ActiviteGeree(x)],
        test = j['test_mode'] == true,
        retablissables = [for (final x in j['unlockable'] as List? ?? const []) '$x'],
        auditoires = [for (final x in liste(j['auditoires'])) (id: nombre(x['id']), nom: texte(x['name']), universite: texte(x['university']))];
  final List<ActiviteGeree> activites;

  /// Vrai tant que les paiements en ligne sont simulés.
  final bool test;

  /// Tâches d'étudiant qu'un paiement peut rétablir.
  final List<String> retablissables;
  int get ouvertes => activites.where((a) => a.etat == 'open').length;
  int get participations => activites.fold(0, (n, a) => n + a.payes);
  String encaisse(String devise) => montant(activites.where((a) => texte(a.j['currency']) == devise).fold<num>(0, (n, a) => n + (num.tryParse('${a.j['collected']}') ?? 0)), devise);
  bool aEncaisse(String devise) => activites.any((a) => texte(a.j['currency']) == devise && (num.tryParse('${a.j['collected']}') ?? 0) > 0);
  final List<({int id, String nom, String universite})> auditoires;
}

/// Rythmes de rappel acceptés par le serveur, en heures.
const rythmes = [0, 24, 48, 72];

class ActiviteGeree extends Activite {
  ActiviteGeree(super.j);
  int get id => nombre(j['id']);
  String get etat => texte(j['state']);
  bool get academique => j['academic'] == true;
  int get payes => nombre(j['paid']);
  int get enAttente => nombre(j['pending']);
  int get entres => nombre(j['entered']);
  String get encaisse => montant(j['collected'], texte(j['currency']));
  List<Json> get accueil => liste(j['scanners']);
  Json get diffusion => objet(j['diffusion']);
  List<String> get universites => [for (final u in diffusion['universites'] as List? ?? const []) texte(u)];
  List<int> get auditoires => [for (final a in diffusion['auditoires'] as List? ?? const []) nombre(a)];
  bool get diffusee => diffusion['actualites'] == true || diffusion['publique'] == true || universites.isNotEmpty || auditoires.isNotEmpty;
  List<String> get retablies => [for (final x in j['unlock_tasks'] as List? ?? const []) '$x'];
  int get partages => nombre(j['shares']);

  /// « WhatsApp 12 · Facebook 3 »
  String get partagesPar => [for (final e in objet(objet(j['shares_detail'])['by_network']).entries) if (nombre(e.value) > 0) '${e.key} ${e.value}'].join(' · ');
  int get rappel => nombre(j['reminder_hours']);
  String get dernierRappel => texte(j['last_reminder_at']);
  String get clotureeLe => texte(j['cv_closed_at']);
  int get cvProposes => nombre(j['cv_proposed']);
  int get cvAcceptes => nombre(j['cv_accepted']);
  List<PaiementRecu> get paiements => [for (final p in liste(j['payments'])) PaiementRecu(p)];

  /// Le serveur refuse de changer le montant dès qu'un paiement existe.
  bool get prixFige => payes + enAttente > 0;
  bool get passee {
    final d = fin ?? debut?.add(const Duration(hours: 12));
    return d != null && d.isBefore(DateTime.now());
  }

  (String, Ton) get etatLu => switch (etat) {
        'cancelled' => (tr('Annulée'), Ton.erreur),
        'closed' => (tr('Inscriptions fermées'), Ton.attente),
        _ => complete ? (tr('Complet'), Ton.attente) : (tr('Ouverte'), Ton.ok),
      };
}

class PaiementRecu {
  PaiementRecu(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get reference => texte(j['reference']);
  String get statut => texte(j['status']);
  String get note => texte(j['note']);
  String get creeLe => texte(j['created_at']);
  String get confirmeLe => texte(j['confirmed_at']);
  String get tel => texte(j['phone']);
  bool get gratuit => j['method'] == 'gratuit';
  bool get virement => j['method'] == 'virement';
  String get prix => gratuit ? tr('Gratuit') : montant(j['amount'], texte(j['currency']));

  /// « Mobile Money · M-Pesa (Vodacom) »
  String get moyen => [tr(texte(j['method_label'])), texte(j['operator_label'])].where((x) => x.isNotEmpty).join(' · ');
  Json get _u => objet(j['user']);
  String get nom => texte(_u['name']);
  String get email => texte(_u['email']);
  String get universite => texte(_u['university']);
  Json get _t => objet(j['ticket']);
  String get billet => texte(_t['code']);
  String get entreLe => texte(_t['scanned_at']);

  /// Seul un virement se confirme à la main : les autres paiements le sont par l'opérateur.
  bool get aConfirmer => virement && (statut == 'pending' || statut == 'failed');
  (String, Ton) get statutLu => switch (statut) {
        'confirmed' => (gratuit ? tr('Inscrit') : tr('Confirmé'), Ton.ok),
        'pending' => (tr('En attente'), Ton.attente),
        'refunded' => (tr('Annulé'), Ton.erreur),
        _ => (tr('Non abouti'), Ton.erreur),
      };
}

/// À relire après une modification : la liste, la fiche, et ce que voient les étudiants.
void actualiserGestion(ProviderContainer k, [int? id]) {
  k.invalidate(gestionProvider);
  if (id != null) k.invalidate(activiteGereeProvider(id));
  k.invalidate(diffusionProvider);
  k.invalidate(entreesProvider);
}

/// Champs de [apres] qui diffèrent de [avant] : ce qu'un collègue vient de changer ailleurs n'est pas écrasé.
Json differences(Json avant, Json apres) => {for (final e in apres.entries) if ('${avant[e.key]}' != '${e.value}') e.key: e.value};

/// Envoie une action sur une activité. Réponse perdue : la fiche est relue, et [fait] dit si l'action est déjà passée.
Future<void> agir(Api api, int id, Future<dynamic> Function() envoi, bool Function(ActiviteGeree) fait) async {
  try {
    await envoi();
  } on ErreurApi catch (e) {
    if (!e.reseau && e.code < 500) rethrow;
    final ActiviteGeree a;
    try {
      a = ActiviteGeree(await api.get('/paiements/admin/$id/') as Json);
    } on ErreurApi {
      throw e;
    }
    if (!fait(a)) rethrow;
  }
}
