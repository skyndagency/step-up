import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart' show Ton;
import '../emplois/emplois.dart';

/// Stage académique du compte connecté (`GET /stages/sync/`) : demandes, codes, stages, entreprises ouvertes.
final stageProvider = FutureProvider.autoDispose<EtatStage>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return EtatStage(const {});
  return EtatStage(await lireGarde(ref, '/stages/sync/') as Json);
}, retry: (_, _) => null);

class EtatStage {
  EtatStage(this.j)
      : codes = [for (final x in liste(j['codes'])) CodeStage(x)]..sort((a, b) => b.creeLe.compareTo(a.creeLe)),
        demandes = [for (final x in liste(j['requests'])) DemandeStage(x)]..sort((a, b) => b.creeLe.compareTo(a.creeLe)),
        stages = [for (final x in liste(j['internships'])) Stage(x)]..sort((a, b) => b.debut.compareTo(a.debut)),
        entreprises = liste(j['available']),
        contexte = objet(j['context']);
  final Json j;
  final List<CodeStage> codes;
  final List<DemandeStage> demandes;
  final List<Stage> stages;
  final List<Json> entreprises;
  final Json contexte;
  bool get peutDemander => contexte['can_request'] == true;

  /// Pourquoi une demande est impossible, avec les mots du serveur.
  String get blocage => texte(contexte['block']);
  bool get enAttente => demandes.any((d) => d.statut == 'pending_department');
}

/// Réponse d'une entreprise à un code.
(String, Ton) nomReponse(String r) => switch (r) {
      'validee' => (tr('Stage validé'), Ton.ok),
      'declinee' => (tr('Déclinée'), Ton.erreur),
      'cloturee' => (tr('Clôturée'), Ton.info),
      _ => (tr('En attente de réponse'), Ton.attente),
    };

typedef EntrepriseStage = ({int? id, String nom, String ville, String reponse, String motif});

class CodeStage {
  CodeStage(this.j);
  final Json j;
  String get id => texte(j['id']);
  String get code => texte(j['code']);
  String get statut => texte(j['status']);
  String get creeLe => texte(j['created_at']);
  String get expireLe => texte(j['expires_at']);
  Json get lettre => objet(j['letter']);
  Json get etudiant => objet(j['student']);
  String get etablissement => texte(objet(j['university'])['name']);
  String get sigle => texte(objet(j['university'])['sigle']);
  String get motifRevocation => texte(j['revoke_motif']);
  int get maximum => entier(j['max_uses']) ?? 2;
  List<Json> get utilisations => liste(j['uses']);
  List<EntrepriseStage> get entreprises {
    final motifs = objet(j['company_motifs']);
    return [for (final e in liste(j['companies'])) (id: entier(e['srv']), nom: texte(e['name']), ville: texte(e['ville']), reponse: texte(e['response']), motif: texte(motifs[e['id']]))];
  }

  bool get actif => statut == 'active' && (expireLe.isEmpty || expireLe.compareTo(aujourdhui()) >= 0);
  (String, Ton) get etat => switch (statut) {
        'validated_and_locked' => (tr('Validé et verrouillé'), Ton.info),
        'revoked' => (tr('Révoqué'), Ton.erreur),
        'active' when actif => (tr('Actif'), Ton.ok),
        _ => (tr('Expiré'), Ton.attente),
      };
}

/// Code à joindre à une candidature, ou la raison pour laquelle il n'y en a pas (mêmes règles que backend/stages/flow.py, verify).
({CodeStage? code, String raison}) codePour(Offre o, List<CodeStage> codes, List<Candidature> candidatures) {
  ({CodeStage? code, String raison}) non(String r) => (code: null, raison: r);
  final actifs = codes.where((c) => c.actif);
  if (actifs.isEmpty) {
    return non(codes.any((c) => c.statut == 'validated_and_locked')
        ? tr('Code définitivement verrouillé : une entreprise a déjà validé votre admission en stage.')
        : tr('Pour postuler à un stage académique, il faut un code d’autorisation. Demandez-le à votre établissement depuis « Stage académique ».'));
  }
  var raison = '';
  for (final c in actifs) {
    final noms = c.entreprises;
    if (noms.isNotEmpty && !noms.any((e) => e.id == o.entrepriseId)) {
      raison = tr('Votre code n’est valable qu’auprès de {x}.', {'x': noms.map((e) => e.nom).join(' · ')});
      continue;
    }
    final servi = {for (final u in c.utilisations) entier(u['entreprise'])};
    if (servi.length >= c.maximum && !servi.contains(o.entrepriseId)) {
      raison = tr('Quota atteint : ce code a déjà été utilisé auprès de {n} entreprises.', {'n': c.maximum});
      continue;
    }
    if (c.utilisations.any((u) => entier(u['entreprise']) == o.entrepriseId && candidatures.any((a) => a.srv == entier(u['application']) && !a.retiree))) {
      raison = tr('Ce code est déjà utilisé auprès de cette entreprise.');
      continue;
    }
    return (code: c, raison: '');
  }
  return non(raison);
}

class DemandeStage {
  DemandeStage(this.j);
  final Json j;
  String get id => texte(j['id']);
  String get statut => texte(j['status']);
  String get creeLe => texte(j['created_at']);
  String get annee => texte(j['academic_year']);
  String get debut => texte(objet(j['desired_period'])['debut']);
  String get fin => texte(objet(j['desired_period'])['fin']);
  String get motif => texte(j['rejection_reason']);
  String get etablissement => texte(objet(j['university'])['name']);
  List<({String nom, String ville})> get entreprises => [for (final k in ['company_1', 'company_2']) (nom: texte(objet(j[k])['name']), ville: texte(objet(j[k])['ville']))];
  (String, Ton) get etat => switch (statut) {
        'approved' => (tr('Validée'), Ton.ok),
        'rejected' => (tr('Refusée'), Ton.erreur),
        _ => (tr('En attente'), Ton.attente),
      };
}

/// Critères de la cotation et leur maximum (backend/stages/flow.py, CRIT).
List<(String, String, int)> criteres() => [
      ('savoir_etre', tr('Savoir-être / Discipline'), 8),
      ('competences', tr('Compétences techniques / Exécution'), 8),
      ('initiative', tr('Initiative / Autonomie'), 4),
    ];

String nomRecommandation(String k) => switch (k) {
      'embauche' => tr('Recommandé pour une embauche'),
      'prolongation' => tr('Prolongation / nouveau stage souhaité'),
      'recommande' => tr('Recommandé sans réserve'),
      'reserve' => tr('Recommandé avec réserves'),
      'non' => tr('Non recommandé'),
      _ => '',
    };

class Stage {
  Stage(this.j);
  final Json j;
  String get id => texte(j['id']);
  String get reference => texte(j['ref']);
  String get intitule => texte(j['intitule']);
  String get entreprise => texte(objet(j['entreprise'])['name']);
  String get debut => texte(j['debut']);
  String get fin => texte(j['fin']);
  Json get maitre => objet(j['maitre']);
  Json get _cotation => objet(j['cotation']);

  /// La cotation n'est montrée qu'une fois validée par l'établissement : avant, elle peut encore changer.
  Json? get cotation => objet(_cotation['univ'])['status'] == 'validee' && _cotation['total'] != null ? _cotation : null;
}

/// Même jour [mois] mois plus tard, ou le dernier jour du mois.
DateTime plusMois(DateTime d, int mois) {
  final dernier = DateTime(d.year, d.month + mois + 1, 0).day;
  return DateTime(d.year, d.month + mois, d.day > dernier ? dernier : d.day);
}
