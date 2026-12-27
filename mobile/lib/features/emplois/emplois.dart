import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart' show Ton;
import '../agenda/rendez_vous.dart';

/// Offres publiées, candidatures et rendez-vous du compte connecté (`GET /jobs/sync/`).
final emploisProvider = FutureProvider.autoDispose<Emplois>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return Emplois(const {});
  return Emplois(await ref.read(apiProvider).get('/jobs/sync/') as Json);
}, retry: (_, _) => null);

List<Json> liste(Object? l) => [for (final x in l as List? ?? const []) (x as Map).cast<String, dynamic>()];
Json objet(Object? m) => (m as Map? ?? const {}).cast<String, dynamic>();
String texte(Object? v) => '${v ?? ''}'.trim();
int? entier(Object? v) => (v as num?)?.toInt();

/// « 2026-12-27 », selon le téléphone.
String aujourdhui() => DateTime.now().toIso8601String().substring(0, 10);

/// Les types de contrat, dans l'ordre du site.
Map<String, String> contrats() => {'CDI': tr('CDI'), 'CDD': tr('CDD'), 'STAGE_ACA': tr('Stage académique'), 'STAGE_PRO': tr('Stage professionnel'), 'PREMIER': tr('Premier emploi')};

class Emplois {
  Emplois(Json j)
      : _offres = [for (final x in liste(j['offers'])) Offre(x)],
        candidatures = [for (final x in liste(j['applications'])) Candidature(x)]..sort((a, b) => b.envoyeeLe.compareTo(a.envoyeeLe)),
        rendezVous = [for (final x in liste(j['appointments'])) RendezVous(x)]..sort((a, b) => a.debut.compareTo(b.debut));
  final List<Offre> _offres;
  final List<Candidature> candidatures;
  final List<RendezVous> rendezVous;

  /// Offres ouvertes. Le serveur envoie aussi celles, clôturées, de ses propres candidatures.
  List<Offre> get offres => [for (final o in _offres) if (o.ouverte) o];
  Offre? offre(String id) => _offres.where((o) => o.id == id).firstOrNull;
  Candidature? candidature(String id) => candidatures.where((a) => a.id == id).firstOrNull;

  /// Candidature en cours sur une offre : une candidature retirée n'empêche pas de postuler à nouveau.
  Candidature? pour(String offre) => candidatures.where((a) => a.offreId == offre && !a.retiree).firstOrNull;
  int get aCompleter => candidatures.where((a) => a.aCompleter).length;

  /// Dernier rendez-vous d'une candidature, confirmé de préférence.
  RendezVous? rendezVousDe(Candidature a) {
    final l = rendezVous.where((r) => r.candidatureId == a.id);
    return l.where((r) => r.id == a.rendezVousId).firstOrNull ?? l.where((r) => !r.annule).lastOrNull ?? l.lastOrNull;
  }
}

class Offre {
  Offre(this.j);
  final Json j;
  String get id => texte(j['id']);
  String get reference => texte(j['ref']);
  String get titre => texte(j['titre']);
  String get contrat => texte(j['contrat']);
  String get nomContrat => contrats()[contrat] ?? contrat;
  String get description => texte(j['desc']);
  String get profil => texte(j['profil']);
  String get niveauMin => texte(j['niveau_min']);
  List<String> get filieres => [for (final f in j['filieres'] as List? ?? const []) texte(f)];
  String get ville => texte(j['ville']);
  String get pays => texte(j['pays']);
  String get limite => texte(j['limite']);
  String get salaire => texte(j['salaire']);
  int? get entrepriseId => entier(objet(j['_entreprise'])['srv']);
  String get entreprise => switch (texte(objet(j['_entreprise'])['name'])) { '' => tr('Entreprise partenaire'), final n => n };
  bool get stageAcademique => contrat == 'STAGE_ACA';
  bool get ouverte => texte(j['statut']) == 'publiee' && (limite.isEmpty || limite.compareTo(aujourdhui()) >= 0);
  late final recherche = normaliser([titre, entreprise, ville, nomContrat, reference, ...filieres].join(' '));
}

/// Offres d'un type de contrat (vide : tous) qui contiennent tous les mots cherchés.
List<Offre> filtrerOffres(List<Offre> l, {String contrat = '', String mots = ''}) {
  final m = normaliser(mots.trim()).split(RegExp(r'\s+')).where((x) => x.isNotEmpty);
  return [for (final o in l) if ((contrat.isEmpty || o.contrat == contrat) && m.every(o.recherche.contains)) o];
}

/// Où en est une candidature, vue par l'étudiant. [etape] : rang dans [etapesCandidature].
typedef EtatCandidature = ({String libelle, Ton ton, int etape, bool echec});

List<String> etapesCandidature() => [tr('Envoyée'), tr('Vérification par la Coordination'), tr('Transmise à l’entreprise'), tr('Examen du dossier'), tr('Entretien'), tr('Décision')];

class Candidature {
  Candidature(this.j);
  final Json j;
  String get id => texte(j['id']);
  int get srv => entier(j['srv']) ?? 0;
  String get reference => texte(j['ref']);
  String get offreId => texte(j['offer_id']);
  String get entreprise => switch (texte(objet(j['_entreprise'])['name'])) { '' => tr('Entreprise partenaire'), final n => n };
  String get lettre => texte(j['letter']);
  String get envoyeeLe => texte(j['submitted_at']);
  bool get retiree => j['withdrawn'] == true;
  String get codeStage => texte(j['stage_code_text']);
  String get verification => texte(objet(j['coord'])['status']);
  String get motif => texte(objet(j['coord'])['motif']);
  String get suivi => texte(objet(j['ent'])['status']);
  Json get entretien => objet(objet(j['ent'])['interview']);
  String get rendezVousId => texte(objet(j['ent'])['appointment_id']);
  List<Json> get historique => liste(j['history']);

  /// Retirée par le système : une autre entreprise a validé le stage académique.
  bool get cloturee => retiree && motif.startsWith('Clôturée');
  bool get aCompleter => !retiree && verification == 'complement';
  bool get retirable => !retiree && verification != 'refusee' && suivi != 'retenue' && suivi != 'non_retenue';

  EtatCandidature get etat {
    EtatCandidature e(String l, Ton t, int n, [bool x = false]) => (libelle: l, ton: t, etape: n, echec: x);
    if (retiree) return e(cloturee ? tr('Clôturée (code de stage verrouillé)') : tr('Retirée'), Ton.info, 0);
    return switch (verification) {
      'a_examiner' => e(tr('En vérification par la Coordination'), Ton.attente, 1),
      'complement' => e(tr('Complément demandé'), Ton.attente, 1),
      'refusee' => e(tr('Non transmise'), Ton.erreur, 1, true),
      _ => switch (suivi) {
          'examen' => e(tr('En cours d’examen'), Ton.info, 3),
          'entretien' => e(tr('Entretien planifié'), Ton.info, 4),
          'retenue' => e(tr('Retenue'), Ton.ok, 5),
          'non_retenue' => e(tr('Non retenue'), Ton.erreur, 5, true),
          _ => e(tr('Transmise à l’entreprise'), Ton.ok, 2),
        },
    };
  }
}
