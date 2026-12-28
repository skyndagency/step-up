import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/modeles.dart';
import '../core/session.dart';
import '../features/activites/ecran_activite.dart';
import '../features/activites/ecran_activites.dart';
import '../features/actualites/ecran_actualite.dart';
import '../features/actualites/ecran_actualites.dart';
import '../features/agenda/ecran_agenda.dart';
import '../features/auditoire/ecran_auditoire.dart';
import '../features/campagnes/ecran_campagne.dart';
import '../features/campagnes/ecran_campagnes.dart';
import '../features/carte/ecran_carte.dart';
import '../features/cohorte/ecran_cohorte.dart';
import '../features/cv/ecran_cv.dart';
import '../features/coordination/ecran_activations.dart';
import '../features/coordination/ecran_activite_geree.dart';
import '../features/coordination/ecran_activites_gestion.dart';
import '../features/coordination/ecran_auditoires_gestion.dart';
import '../features/coordination/ecran_candidatures.dart';
import '../features/coordination/ecran_coordination.dart';
import '../features/coordination/ecran_election_geree.dart';
import '../features/coordination/ecran_elections_gestion.dart';
import '../features/coordination/ecran_equipe.dart';
import '../features/coordination/ecran_inscriptions.dart';
import '../features/coordination/ecran_jury.dart';
import '../features/coordination/ecran_pilotage.dart';
import '../features/coordination/ecran_rendez_vous.dart';
import '../features/elections/ecran_election.dart';
import '../features/elections/ecran_elections.dart';
import '../features/emplois/ecran_emplois.dart';
import '../features/entree/ecran_bienvenue.dart';
import '../features/entree/ecran_connexion.dart';
import '../features/entree/ecran_mot_de_passe.dart';
import '../features/entree/ecran_web_seulement.dart';
import '../features/inscription/ecran_completer.dart';
import '../features/inscription/ecran_inscription.dart';
import '../features/menu/cadre.dart';
import '../features/messages/ecran_messages.dart';
import '../features/notifications/ecran_notifications.dart';
import '../features/paiement/ecran_paiement.dart';
import '../features/parcours/ecran_accueil.dart';
import '../features/points/ecran_points.dart';
import '../features/points/gestion/ecran_gestion.dart';
import '../features/profil/ecran_profil.dart';
import '../features/scanner/ecran_scanner.dart';
import '../features/stage/ecran_stage.dart';
import '../features/valve/ecran_valve.dart';
import 'demarrage.dart';

/// Adresses de l'application.
abstract final class R {
  static const demarrage = '/', bienvenue = '/bienvenue', connexion = '/connexion', motDePasse = '/mot-de-passe', inscription = '/inscription';
  static const completer = '/completer', corriger = '/corriger', accueil = '/accueil', carte = '/carte', web = '/web', cohorte = '/cohorte', cv = '/cv';
  static const emplois = '/emplois', stage = '/stage', rendezVous = '/rendez-vous', points = '/points', profil = '/profil', changerMotDePasse = '/profil/mot-de-passe';
  static const actualites = '/actualites', valve = '/valve', activites = '/activites', notifications = '/notifications', elections = '/elections', messages = '/messages', auditoire = '/auditoire', campagneVide = '/campagne';
  static const coord = '/coord', inscriptions = '/coord/inscriptions', activations = '/coord/activations', pilotage = '/coord/pilotage', jury = '/coord/cohorte', candidatures = '/coord/candidatures', activitesGestion = '/coord/activites', campagnes = '/coord/campagnes', electionsGestion = '/coord/elections', auditoiresGestion = '/coord/auditoires', pointsGestion = '/coord/points';
  static const scanner = '/scanner', agendaCoord = '/coord/rendez-vous', equipe = '/coord/equipe';
  static String pointsOu(String partie) => '$points?tab=$partie';
  static String actualite(String id) => '/actualites/$id';
  static String activite(String code) => '/activites/$code';
  static String activiteGeree(String code) => '/coord/activites/$code';
  static String pointsGestionOu(String partie) => '$pointsGestion?tab=$partie';
  static String electionGeree(String id) => '/coord/elections/$id';
  static String election(String id) => '/elections/$id';
  static String campagne(String code) => '/campagne/$code';
  static String payer(String code) => '/payer/$code';
}

const _publiques = {R.bienvenue, R.connexion, R.motDePasse, R.inscription};

/// Écrans communs à l'étudiant et à la Coordination.
const _communs = [R.messages, R.notifications, R.actualites, R.valve, R.scanner];

/// L'espace de cette personne contient-il cet écran ?
bool accessible(Utilisateur u, String lieu) {
  bool dans(String base) => lieu == base || lieu.startsWith('$base/');
  if (u.coordination) return dans(R.coord) || _communs.any(dans);
  return u.etudiant && !dans(R.coord);
}

/// Où envoyer la personne selon sa session ; null : l'écran demandé convient.
String? aiguiller(AsyncValue<Utilisateur?> s, String lieu) {
  if (s.isLoading && !s.hasValue || s.hasError && !s.hasValue) return lieu == R.demarrage ? null : R.demarrage;
  final u = s.value, public = _publiques.contains(lieu);
  if (u == null) return public ? null : R.bienvenue;
  if (u.coordination && u.profilComplet) return accessible(u, lieu) ? null : R.coord;
  if (!u.etudiant) return lieu == R.web ? null : R.web;
  if (!u.profilComplet) return lieu == R.completer ? null : R.completer;
  if (public || lieu == R.demarrage || lieu == R.completer || lieu == R.web || !accessible(u, lieu)) return R.accueil;
  if (lieu == R.corriger && u.inscription != 'refusee') return R.accueil;
  return null;
}

final routeurProvider = Provider<GoRouter>((ref) {
  final signal = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => signal.value++);
  final r = GoRouter(
    initialLocation: R.demarrage,
    refreshListenable: signal,
    redirect: (_, etat) => aiguiller(ref.read(sessionProvider), etat.matchedLocation),
    routes: [
      GoRoute(path: R.demarrage, builder: (_, _) => const EcranDemarrage()),
      GoRoute(path: R.bienvenue, builder: (_, _) => const EcranBienvenue()),
      GoRoute(path: R.connexion, builder: (_, _) => const EcranConnexion()),
      GoRoute(path: R.motDePasse, builder: (_, _) => const EcranMotDePasse()),
      GoRoute(path: R.inscription, builder: (_, _) => const EcranInscription()),
      GoRoute(path: R.completer, builder: (_, _) => const EcranCompleter()),
      GoRoute(path: R.corriger, builder: (_, _) => const EcranCompleter(correction: true)),
      GoRoute(path: R.web, builder: (_, _) => const EcranWebSeulement()),
      GoRoute(path: R.coord, builder: (_, _) => const EcranCoordination()),
      GoRoute(path: R.inscriptions, builder: (_, _) => const EcranInscriptions()),
      GoRoute(path: R.activations, builder: (_, _) => const EcranActivations()),
      GoRoute(path: R.pilotage, builder: (_, _) => const EcranPilotage()),
      GoRoute(path: R.jury, builder: (_, _) => const EcranJury()),
      GoRoute(path: R.candidatures, builder: (_, _) => const EcranCandidatures()),
      GoRoute(path: R.activitesGestion, builder: (_, _) => const EcranActivitesGestion()),
      GoRoute(path: '/coord/activites/:code', builder: (_, e) => EcranActiviteGeree(e.pathParameters['code']!)),
      GoRoute(path: R.electionsGestion, builder: (_, _) => const EcranElectionsGestion()),
      GoRoute(path: '/coord/elections/:id', builder: (_, e) => EcranElectionGeree(e.pathParameters['id']!)),
      GoRoute(path: R.auditoiresGestion, builder: (_, _) => const EcranAuditoiresGestion()),
      GoRoute(path: R.pointsGestion, builder: (_, e) => EcranGestionPoints(onglet: e.uri.queryParameters['tab'] ?? '')),
      GoRoute(path: R.agendaCoord, builder: (_, _) => const EcranRendezVous()),
      GoRoute(path: R.equipe, builder: (_, _) => const EcranEquipe()),
      GoRoute(path: R.campagnes, builder: (_, _) => const EcranCampagnes()),
      routeMenu(R.scanner, const EcranScanner()),
      routeMenu(R.accueil, const EcranAccueil()),
      GoRoute(path: R.profil, builder: (_, _) => const EcranProfil()),
      GoRoute(path: R.changerMotDePasse, builder: (_, _) => const EcranChangerMotDePasse()),
      GoRoute(path: R.carte, builder: (_, _) => const EcranCarte()),
      routeMenu(R.points, Builder(builder: (context) => EcranPoints(onglet: GoRouterState.of(context).uri.queryParameters['tab'] ?? ''))),
      routeMenu(R.cohorte, const EcranCohorte()),
      routeMenu(R.cv, const EcranCv()),
      routeMenu(R.emplois, const EcranEmplois()),
      routeMenu(R.stage, const EcranStage()),
      routeMenu(R.rendezVous, const EcranAgenda()),
      GoRoute(path: '/payer/:code', builder: (_, e) => EcranPaiement(code: e.pathParameters['code']!, retour: e.uri.queryParameters['retour'] == '1')),
      GoRoute(path: R.notifications, builder: (_, _) => const EcranNotifications()),
      routeMenu(R.actualites, const EcranActualites()),
      GoRoute(path: '/actualites/:id', builder: (_, e) => EcranActualite(int.tryParse(e.pathParameters['id']!) ?? 0)),
      routeMenu(R.valve, const EcranValve()),
      routeMenu(R.auditoire, const EcranAuditoire()),
      routeMenu(R.activites, const EcranActivites()),
      GoRoute(path: '/activites/:code', builder: (_, e) => EcranActivite(e.pathParameters['code']!)),
      routeMenu(R.elections, const EcranElections()),
      GoRoute(path: '/elections/:id', builder: (_, e) => EcranElection(e.pathParameters['id']!)),
      routeMenu(R.messages, const EcranMessages()),
      routeMenu(R.campagneVide, const EcranCampagne()),
      GoRoute(path: '/campagne/:code', builder: (_, e) => EcranCampagne(code: e.pathParameters['code']!)),
    ],
  );
  ref.onDispose(() {
    r.dispose();
    signal.dispose();
  });
  return r;
});
