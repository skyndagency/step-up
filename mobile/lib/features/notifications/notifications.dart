import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/lecture.dart';
import '../../core/modeles.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';

/// Les 50 dernières notifications et le nombre de non lues (`GET /notifications/`).
final notificationsProvider = FutureProvider.autoDispose<Notifications>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return Notifications(const {});
  return Notifications(await lireGarde(ref, '/notifications/') as Json);
}, retry: (_, _) => null);

/// Nombre de notifications non lues. En cas de panne, le compteur n'est simplement pas montré.
final nonLuesProvider = Provider.autoDispose<int>((ref) => ref.watch(notificationsProvider).value?.nonLues ?? 0);

class Notifications {
  Notifications(Json j)
      : nonLues = nombre(j['unread']),
        toutes = [for (final x in liste(j['results'])) Notif(x)];
  final int nonLues;
  final List<Notif> toutes;
}

class Notif {
  Notif(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get titre => texte(j['title']);
  String get corps => texte(j['body']);
  String get lien => texte(j['link']);
  String get date => texte(j['created_at']);
  bool get lue => j['read'] == true;
}

/// Écran de l'application qui correspond à un lien du site (« #/payer/ABC »). null : la page n'existe que sur le site.
/// [u] : la même page n'a pas la même adresse pour un étudiant et pour une organisation.
String? adresseDe(String lien, [Utilisateur? u]) {
  if (!lien.startsWith('#/')) return null;
  final a = Uri.tryParse(lien.substring(1));
  if (a == null || a.pathSegments.isEmpty) return null;
  final s = a.pathSegments, id = a.queryParameters['id'] ?? '';
  if (u?.pro ?? false) {
    final vers = switch (s) {
      ['offres', ...] || ['emplois', ...] => R.proOffres,
      ['candidatures', ...] => R.proCandidatures,
      ['agenda', ...] => R.proAgenda,
      ['rendez-vous', ...] => R.audiencePro,
      ['stagiaires', ...] => R.proStagiaires,
      ['stages', 'messages', ...] => R.proFils,
      ['universite', 'codes', ...] => R.proCodes,
      ['universite', 'cotations', ...] => R.proCotations,
      ['universite', ...] => R.pro,
      ['equipe', ...] => R.proEquipe,
      ['tableau', ...] => R.pro,
      _ => null,
    };
    if (vers != null) return vers;
  }
  return switch (s.first) {
    'actualites' => id.isEmpty ? R.actualites : R.actualite(id.replaceFirst('sn-', '')),
    'e-valve' => a.queryParameters['t'] == 'auditoire' ? R.auditoire : R.valve,
    'elections' => id.isEmpty ? R.elections : R.election(id),
    'sondages' => int.tryParse(id) == null ? R.sondages : R.sondage(id),
    'messages' => R.messages,
    'payer' => s.length > 1 ? R.activite(s[1]) : R.activites,
    'paiements' => R.activites,
    'emplois' || 'candidatures' => R.emplois,
    'stage-academique' => R.stage,
    'agenda' => R.rendezVous,
    'rendez-vous' => u?.coordination ?? false ? R.audienceCoord : R.audiences,
    'cohorte' => R.cohorte,
    'cv' => R.cv,
    'points' => R.pointsOu(a.queryParameters['tab'] ?? 'points'),
    'profil' => R.profil,
    'tableau' => R.accueil,
    'scan' => R.scanner,
    'equipe' => R.equipe,
    'admin' => switch (s.elementAtOrNull(1)) { 'utilisateurs' => R.utilisateurs, 'securite' => R.securite, 'journal' || 'audit' => R.journal, _ => null },
    'invitation' => '${R.invitation}?t=${a.queryParameters['t'] ?? ''}',
    'coord' => switch (s.elementAtOrNull(1)) { 'inscriptions' => R.inscriptions, 'activations' => R.activations, 'cohorte' => R.jury, 'candidatures' => R.candidatures, 'activites' => R.activitesGestion, 'elections' => int.tryParse(id) == null ? R.electionsGestion : R.electionGeree(id), 'sondages' => int.tryParse(id) == null ? R.sondagesGestion : R.sondageGere(id), 'auditoires' => R.auditoiresGestion, 'signalements' => R.signalements, 'points' => a.queryParameters.containsKey('tab') ? R.pointsGestionOu(a.queryParameters['tab']!) : R.pointsGestion, _ => null },
    'c' => s.length > 1 ? R.campagne(s[1]) : null,
    _ => null,
  };
}
