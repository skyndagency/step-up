import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../design/composants.dart';
import '../coordination/candidatures.dart' show CandidatureRecue;
import '../emplois/emplois.dart';
import '../points/gestion/gestion.dart' show agir;
import '../stage/stage.dart';

/// Espaces Entreprise et Université : mêmes règles et mêmes adresses du serveur que le site (backend/jobs, backend/stages).

/// Compte au nom duquel la personne agit : le compte principal pour un membre d'équipe.
int compteDe(Utilisateur u) => u.membreDe ?? u.id;
bool peutUne(Utilisateur u, List<String> taches) => taches.any(u.peut);

/// Mes offres, la dernière modifiée d'abord.
List<Offre> mesOffres(Emplois e, Utilisateur u) =>
    [for (final x in liste(e.j['offers'])) if (entier(objet(x['_entreprise'])['srv']) == compteDe(u)) Offre(x)]..sort((a, b) => texte(b.j['updated_at']).compareTo(texte(a.j['updated_at'])));

/// Candidatures transmises à l'entreprise.
List<CandidatureRecue> recues(Emplois e) => [for (final x in liste(e.j['applications'])) CandidatureRecue(x)]..sort((a, b) => '${b.traiteeLe ?? b.recueLe}'.compareTo('${a.traiteeLe ?? a.recueLe}'));

/// Statuts donnés par l'entreprise, dans l'ordre du site.
Map<String, (String, Ton)> suivis() => {
      'nouvelle': (tr('Nouvelle'), Ton.info),
      'examen': (tr('En examen'), Ton.attente),
      'entretien': (tr('Entretien'), Ton.info),
      'retenue': (tr('Retenue'), Ton.ok),
      'non_retenue': (tr('Non retenue'), Ton.erreur),
    };

/// Statut d'une offre.
(String, Ton) etatOffre(Offre o) => switch (texte(o.j['statut'])) {
      'publiee' when !o.ouverte => (tr('Date limite dépassée'), Ton.attente),
      'publiee' => (tr('Publiée'), Ton.ok),
      'cloturee' => (tr('Clôturée'), Ton.erreur),
      _ => (tr('Brouillon'), Ton.info),
    };

/// Action sur les stages (`POST /stages/<action>/`), puis relecture.
Future<bool> agirStage(BuildContext context, WidgetRef ref, String action, Json corps, {String? dit, String Function(Json r)? resultat}) async {
  final k = ProviderScope.containerOf(context, listen: false);
  final ok = await agir(context, ref, (api) => api.post('/stages/$action/', corps), dit: dit, resultat: resultat == null ? null : (r) => resultat(objet(r)));
  k.invalidate(stageProvider);
  return ok;
}

/// Action sur les offres, candidatures et rendez-vous, puis relecture.
Future<bool> agirEmploi(BuildContext context, WidgetRef ref, Future<dynamic> Function(Api) envoi, {String? dit}) async {
  final k = ProviderScope.containerOf(context, listen: false);
  final ok = await agir(context, ref, envoi, dit: dit);
  k.invalidate(emploisProvider);
  return ok;
}

/// Stage vu par l'entreprise ou l'établissement : la cotation est lisible avant sa validation.
class StageSuivi extends Stage {
  StageSuivi(super.j);
  Json get etudiant => objet(j['student']);
  String get nom => texte(etudiant['name']);
  String get etablissement => texte(objet(j['university'])['name']);
  Json get note => objet(j['cotation']);
  String get statut => texte(note['status']);
  bool get notee => note['total'] != null;
  bool get validee => texte(objet(note['univ'])['status']) == 'validee';
  bool get aValider => statut == 'transmitted_locked' && !validee;
  Json? get rectification => j['pending_rect'] is Map ? objet(j['pending_rect']) : null;
  bool get rectifiable => statut == 'transmitted_locked' && !liste(j['rectifications']).any((r) => const {'en_attente', 'approuvee'}.contains(r['status']));
  Json get lot => objet(j['batch']);
  List<Json> get journal => liste(j['audit']);
  late final recherche = normaliser([nom, entreprise, etablissement, intitule, reference, texte(etudiant['filiere'])].join(' '));

  (String, Ton) get etat => switch (statut) {
        'unlocked' => (tr('En rectification'), Ton.attente),
        'transmitted_locked' when validee => (tr('Validée par l’établissement'), Ton.ok),
        'transmitted_locked' => (tr('Transmise, à valider'), Ton.info),
        'brouillon' => (tr('Brouillon, à envoyer'), Ton.attente),
        _ => (tr('À noter'), Ton.attente),
      };
}

List<StageSuivi> stagesDe(EtatStage e, String cle) => [for (final x in liste(e.j[cle])) StageSuivi(x)];

Map<String, String> motifsRectification() => {
      'saisie': tr('Erreur de saisie'),
      'oubli': tr('Élément d’évaluation omis'),
      'periode': tr('Réévaluation sur la fin de période'),
      'contestation': tr('Contestation justifiée de l’étudiant'),
      'autre': tr('Autre'),
    };

/// Même barème que le serveur (backend/stages/flow.py, mention).
String mentionDe(double t) => t >= 18 ? 'La plus grande distinction' : t >= 16 ? 'Grande distinction' : t >= 14 ? 'Distinction' : t >= 10 ? 'Satisfaction' : 'Ajourné';
