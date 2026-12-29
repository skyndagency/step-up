import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart';

/// Rendez-vous des étudiants avec la coordination (backend/rendezvous, docs/rendez-vous.md).
/// Les heures sont celles du bureau, à Kinshasa : elles s'affichent telles que le serveur les donne.
class Personne {
  Personne(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get nom => texte(j['nom']);
  String get fonction => texte(j['fonction']);
  String get photo => texte(j['photo']);
  String get bureau => texte(j['bureau']);
  bool get premier => nombre(j['rang']) == 1;
  bool get recoit => j['recoit'] == true;
}

class Audience {
  Audience(this.j);
  final Json j;
  int get id => nombre(j['id']);
  int get responsable => nombre(j['responsable']);
  String get nom => texte(j['nom']);
  String get fonction => texte(j['fonction']);
  String get bureau => texte(j['bureau']);
  String get lieu => texte(j['lieu']);
  String get motif => texte(j['motif']);
  String get jour => texte(j['jour']);
  String get heure => texte(j['heure']);
  int get duree => nombre(j['duree']);
  String get etat => texte(j['etat']);
  String get raison => texte(j['raison']);
  int get numero => nombre(j['numero']);
  String get demande => texte(j['created_at']);
  Json get _e => objet(j['etudiant']);
  String get etudiant => texte(_e['nom']);
  String get matricule => texte(_e['matricule']);
  String get telephone => texte(_e['telephone']);
  String get promotion => texte(_e['promotion']);
  bool get ouvert => etat == 'attente' || etat == 'valide';
  String get cle => '$jour $heure';
}

/// Numéro du jour : « 002 ».
String numeroJeton(int n) => '$n'.padLeft(3, '0');

/// « Lundi 28 décembre 2026 »
String jourDit(String j) => switch (DateTime.tryParse(j)) { final d? => jourComplet(d), null => j };

(String, Ton) etatAudience(String e) => switch (e) {
      'attente' => (tr('En attente de l’accord'), Ton.attente),
      'valide' => (tr('Accordé'), Ton.ok),
      'refuse' => (tr('Pas accordé'), Ton.erreur),
      'annule' => (tr('Annulé'), Ton.info),
      'expire' => (tr('Sans réponse à temps'), Ton.info),
      'venu' => (tr('Reçu'), Ton.ok),
      'manque' => (tr('Manqué'), Ton.erreur),
      _ => (e, Ton.info),
    };

class MesAudiences {
  MesAudiences(Json j)
      : personnes = [for (final x in liste(j['responsables'])) Personne(x)],
        copie = texte(j['copie']),
        miennes = [for (final x in liste(j['mes'])) Audience(x)];
  final List<Personne> personnes;

  /// Nom du CP qui reçoit la copie ; vide : aucun.
  final String copie;
  final List<Audience> miennes;
  Audience? get enCours => miennes.where((x) => x.ouvert).firstOrNull;
}

/// Personnes à rencontrer et demandes de l'étudiant.
final audiencesProvider = FutureProvider.autoDispose<MesAudiences>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return MesAudiences(await lireGarde(ref, '/rendez-vous/') as Json);
}, retry: (_, _) => null);

/// Le jeton reste lisible sans réseau, une fois ouvert.
final jetonProvider = FutureProvider.autoDispose.family<Json, int>((ref, id) async => await lireGarde(ref, '/rendez-vous/$id/jeton/') as Json, retry: (_, _) => null);

/// Copie des demandes de la promotion, pour le CP et son adjoint.
final copiesProvider = FutureProvider.autoDispose<List<Audience>>((ref) async => [for (final x in liste((await lireGarde(ref, '/rendez-vous/copie/') as Json)['results'])) Audience(x)], retry: (_, _) => null);

/// Direction présentée en tête de l'e-Valve.
typedef Direction = ({List<Personne> etablissement, List<Personne> stepup, bool gere});
final directionProvider = FutureProvider.autoDispose<Direction>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  final j = await lireGarde(ref, '/rendez-vous/direction/') as Json;
  List<Personne> l(String k) => [for (final x in liste(j[k])) Personne(x)];
  return (etablissement: l('etablissement'), stepup: l('stepup'), gere: j['gere'] == true);
}, retry: (_, _) => null);

/// Le bureau : demandes reçues et réglages des personnes qui reçoivent.
class Bureau {
  Bureau(Json j)
      : demandes = [for (final x in liste(j['demandes'])) Audience(x)],
        personnes = liste(j['responsables']),
        coordination = j['coordination'] == true;
  final List<Audience> demandes;
  final List<Json> personnes;
  final bool coordination;
}

final bureauProvider = FutureProvider.autoDispose<Bureau>((ref) async {
  ref.watch(moiProvider.select((u) => u?.id));
  return Bureau(await lireGarde(ref, '/rendez-vous/gestion/') as Json);
}, retry: (_, _) => null);
