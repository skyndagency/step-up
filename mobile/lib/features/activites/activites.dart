import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

/// Où une activité est annoncée.
enum Lieu { actualites, publique, universite, auditoire }

/// Activités annoncées à un endroit (`GET /paiements/diffusion/`).
final diffusionProvider = FutureProvider.autoDispose.family<List<Activite>, Lieu>((ref, lieu) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return const [];
  final d = await lireGarde(ref, '/paiements/diffusion/', q: {'lieu': lieu.name}) as Json;
  return [for (final x in liste(d['activities'])) Activite(x)];
}, retry: (_, _) => null);

/// Toutes les activités qui me concernent, chacune une seule fois.
final activitesProvider = FutureProvider.autoDispose<List<Activite>>((ref) async {
  final l = await Future.wait([for (final x in Lieu.values) ref.watch(diffusionProvider(x).future)]);
  final vues = <String>{};
  return [for (final a in l.expand((x) => x)) if (vues.add(a.code)) a]..sort((a, b) => (a.debut ?? DateTime(9999)).compareTo(b.debut ?? DateTime(9999)));
}, retry: (_, _) => null);

final activiteProvider = FutureProvider.autoDispose.family<Activite, String>((ref, code) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Activite(await lireGarde(ref, '/paiements/a/${Uri.encodeComponent(code)}/') as Json);
}, retry: (_, _) => null);

/// Mes billets et mes paiements (`GET /paiements/mine/`).
final billetsProvider = FutureProvider.autoDispose<MesBillets>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return MesBillets(const {});
  return MesBillets(await lireGarde(ref, '/paiements/mine/') as Json);
}, retry: (_, _) => null);

/// À relire après une réservation ou un paiement.
void actualiserActivites(WidgetRef ref) {
  ref.invalidate(diffusionProvider);
  ref.invalidate(activiteProvider);
  ref.invalidate(billetsProvider);
}

Map<String, String> naturesActivite() => {
      'evenement': tr('Événement'),
      'formation': tr('Formation'),
      'atelier': tr('Atelier'),
      'seance': tr('Séance de travail'),
      'autre_aca': tr('Autre activité académique'),
      'carte': tr('Carte de membre'),
    };

class Activite {
  Activite(this.j);
  final Json j;
  String get code => texte(j['code']);
  String get titre => texte(j['title']);
  String get description => texte(j['description']);
  String get lieu => texte(j['place']);
  DateTime? get debut => lireDate(j['starts_at']);
  DateTime? get fin => lireDate(j['ends_at']);
  String get nature => naturesActivite()[texte(j['kind'])] ?? texte(j['kind_label']);
  bool get carte => j['kind'] == 'carte';
  bool get gratuite => j['free'] == true;
  String get prix => gratuite ? tr('Gratuit') : montant(j['price'], texte(j['currency']));
  bool get affiche => j['poster'] == true;
  List<Json> get photos => liste(j['photos']);
  List<String> get modules => [for (final m in j['modules'] as List? ?? const []) texte(m)];
  num? get heures => j['hours'] as num?;
  int get participants => nombre(j['participants']);

  /// null : nombre de places non limité.
  int? get places => entier(j['capacity']);
  int? get restantes => entier(j['remaining']);
  bool get complete => restantes != null && restantes! <= 0;
  bool get annulee => j['state'] == 'cancelled';
  bool get ouverte => j['state'] == 'open' && !complete;
  Billet? get billet {
    final t = objet(j['mine'])['ticket'];
    return t == null ? null : Billet(objet(t));
  }

  bool get paiementEnAttente => objet(objet(j['mine'])['last_payment'])['status'] == 'pending';
}

class Billet {
  Billet(this.j);
  final Json j;
  String get code => texte(j['code']);

  /// Code de la carte de membre, accepté aussi à l'entrée.
  String get carte => texte(j['card']);
  bool get valable => j['valid'] == true;
  String get entree => texte(j['scanned_at']);
  Json get _a => objet(j['activity']);
  String get activite => texte(_a['code']);
  String get titre => texte(_a['title']);
  String get lieu => texte(_a['place']);
  DateTime? get debut => lireDate(_a['starts_at']);
}

class MesBillets {
  MesBillets(Json j)
      : billets = [for (final x in liste(j['tickets'])) Billet(x)],
        paiements = liste(j['payments']);
  final List<Billet> billets;
  final List<Json> paiements;
}

/// « 28 décembre 2026 · 14:05 », ou « Date à venir ».
String quand(DateTime? d) => d == null ? tr('Date à venir') : '${jour(d)} · ${heure(d)}';
