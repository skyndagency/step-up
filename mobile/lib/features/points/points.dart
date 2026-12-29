import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart' show Ton;

/// Points de l'étudiant (backend/points, docs/points.md). Un point n'a pas de prix fixe : le montant se décide à chaque échange.
const _base = '/points/espace';
const cheminPoints = '$_base/points/', cheminInvitations = '$_base/invitations/', cheminMissions = '$_base/missions/', cheminEvenements = '$_base/evenements-payants/', cheminOpportunites = '$_base/opportunites/', cheminEchanges = '$_base/paiements-points/', cheminParrain = '$_base/parrain/';

Future<T> _lire<T>(Ref ref, String chemin, T Function(Object? d) f) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return f(null);
  return f(await lireGarde(ref, chemin));
}

final pointsProvider = FutureProvider.autoDispose((ref) => _lire(ref, cheminPoints, (d) => MesPoints(objet(d))), retry: (_, _) => null);
final invitationsProvider = FutureProvider.autoDispose((ref) => _lire(ref, cheminInvitations, (d) => Invitations(objet(d))), retry: (_, _) => null);
final missionsProvider = FutureProvider.autoDispose((ref) => _lire(ref, cheminMissions, (d) => [for (final x in liste(d)) Mission(x)]), retry: (_, _) => null);
final evenementsProvider = FutureProvider.autoDispose((ref) => _lire(ref, cheminEvenements, (d) => (solde: nombre(objet(d)['solde']), liste: liste(objet(d)['evenements']))), retry: (_, _) => null);
final opportunitesProvider = FutureProvider.autoDispose((ref) => _lire(ref, cheminOpportunites, (d) => (solde: nombre(objet(d)['solde']), liste: [for (final x in liste(objet(d)['opportunites'])) Opportunite(x)])), retry: (_, _) => null);
final echangesProvider = FutureProvider.autoDispose((ref) => _lire(ref, cheminEchanges, (d) => Echanges(objet(d))), retry: (_, _) => null);

String francs(Object? n) => montant(n, 'FC');
String pts(int n) => tr('{n} point(s)', {'n': n});

class MesPoints {
  MesPoints(this.j);
  final Json j;
  int get solde => nombre(j['solde']);
  int get reserve => nombre(j['reserve']);
  int get cumul => nombre(j['cumul']);
  int get mois => nombre(j['mois']);
  int get attente => nombre(j['attente']);
  int get score => nombre(j['score']);
  String get niveau => texte(j['niveau']);
  Json get suivant => objet(j['suivant']);
  Json get detail => objet(j['detail_score']);
  String get parrain => texte(j['parrain']);

  /// Niveaux et points gagnés qu'ils demandent.
  List<(String, int)> get niveaux => [for (final n in j['niveaux'] as List? ?? const []) (texte((n as List)[0]), nombre(n[1]))];
  late final historique = liste(j['historique']);

  /// Part du chemin parcouru entre le niveau actuel et le suivant.
  double get avance {
    if (suivant.isEmpty) return 1;
    final debut = niveaux.where((n) => n.$1 == niveau).firstOrNull?.$2 ?? 0, fin = cumul + nombre(suivant['manque']);
    return fin <= debut ? 0 : ((cumul - debut) / (fin - debut)).clamp(0, 1);
  }
}

String nomMouvement(String type) => switch (type) {
      'MISSION' => tr('Mission'),
      'INFORMATION' => tr('Information'),
      'PRESENCE' => tr('Présence'),
      'SONDAGE' => tr('Sondage'),
      'RECOMMANDATION' => tr('Invitation'),
      'ADHESION' => tr('Bienvenue'),
      'AJUSTEMENT' => tr('Ajustement'),
      'RECOMPENSE' => tr('Récompense'),
      'OPPORTUNITE' => tr('Opportunité'),
      'CONVERSION' => tr('Échange'),
      'EVENEMENT' => tr('Événement payant'),
      _ => type,
    };

class Invitations {
  Invitations(this.j);
  final Json j;
  String get code => texte(j['code']);
  String get lien => '$siteUrl/app.html#/inscription?invite=$code';
  int get parPersonne => nombre(j['points_par_invitation']);
  int get rouges => nombre(j['rouges']);
  int get verts => nombre(j['verts']);
  int get verses => nombre(j['verses']);
  late final camarades = liste(j['camarades']);
}

class Mission {
  Mission(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get titre => texte(j['titre']);
  String get description => texte(j['description']);
  int get points => nombre(j['points_base']);
  bool get ouverte => texte(j['statut']) == 'OUVERTE';
  String get monStatut => texte(j['mon_statut']);
  bool get inscrit => monStatut.isNotEmpty && monStatut != 'RETIRE';
  String get note => texte(j['ma_note']);
  int get mesPoints => nombre(j['mes_points']);
  String get lieuEtDates => [
        texte(j['lieu']),
        if (lireDate(j['date_debut']) case final d?) tr('du {x}', {'x': jour(d)}),
        if (lireDate(j['date_fin']) case final d?) tr('au {x}', {'x': jour(d)}),
        if (nombre(j['places']) > 0) tr('{n} place(s)', {'n': j['places']}),
      ].where((x) => x.isNotEmpty).join(' · ');

  (String, Ton)? get etat => switch (monStatut) {
        'INSCRIT' => (tr('Inscrit(e) : l’administration va choisir les participants'), Ton.attente),
        'RETENU' => (tr('Retenu(e) pour cette mission'), Ton.ok),
        'NON_RETENU' => (tr('Non retenu(e) cette fois'), Ton.erreur),
        _ => null,
      };
}

String nomNote(String n) => switch (n) { 'ABSENT' => tr('Absent'), 'PARTIEL' => tr('Présence partielle'), 'CONFORME' => tr('Travail conforme'), 'EXCELLENT' => tr('Travail excellent'), _ => n };

class Opportunite {
  Opportunite(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get titre => texte(j['titre']);
  String get description => texte(j['description']);
  String get genre => switch (texte(j['type'])) { 'EMPLOI' => tr('Emploi'), 'RECRUTEMENT' => tr('Recrutement'), 'STAGE' => tr('Stage'), _ => tr('Opportunité') };
  int get seuil => nombre(j['seuil']);
  int get mise => nombre(j['mise']);
  int get manque => nombre(j['manque']);
  bool get accessible => j['accessible'] == true;
  bool get ouverte => texte(j['statut']) == 'OUVERTE';
  String get candidature => switch (texte(j['ma_candidature'])) { 'RETIREE' => '', final c => c };
  String get detail => [
        texte(j['partenaire']),
        texte(j['lieu']),
        if (lireDate(j['date_limite']) case final d?) tr('avant le {x}', {'x': jour(d)}),
        if (nombre(j['places']) > 0) tr('{n} place(s)', {'n': j['places']}),
      ].where((x) => x.isNotEmpty).join(' · ');

  (String, Ton)? get etat => switch (candidature) {
        'EN_COURS' => (tr('Candidature envoyée : points en réserve jusqu’à la décision'), Ton.attente),
        'RETENU' => (tr('Retenu(e) !'), Ton.ok),
        'NON_RETENU' => (tr('Non retenu(e) : vos points vous ont été rendus'), Ton.erreur),
        'ANNULEE' => (tr('Opportunité annulée : points rendus'), Ton.erreur),
        _ => null,
      };
}

class Echanges {
  Echanges(Json j)
      : seances = [for (final x in liste(j['seances'])) Seance(x)],
        paiements = liste(j['conversions']),
        numero = texte(objet(j['mobile_money'])['numero']),
        operateur = texte(objet(j['mobile_money'])['operateur']);
  final List<Seance> seances;
  final List<Json> paiements;
  final String numero, operateur;
}

/// Un échange ouvert : par paquets (« 2 points contre 20 000 FC »), ou un montant par point.
class Seance {
  Seance(this.j);
  final Json j;
  int get id => nombre(j['id']);
  String get titre => texte(j['titre']);
  bool get paquet => texte(j['mode_echange']) == 'PAQUET';
  int get taux => nombre(j['taux']);
  int get pointsPaquet => nombre(j['paquet_points']);
  int get montantPaquet => nombre(j['paquet_montant']);
  int get echangeables => nombre(j['echangeables']);
  int get deja => nombre(j['deja']);
  bool get enAttente => j['attente'] == true;
  bool get enLigne => j['en_ligne'] == true;
  bool get auSiege => j['au_siege'] == true;
  String get lieu => texte(j['lieu']);
  String get source => texte(j['source']);
  bool get designe => texte(j['beneficiaires']) == 'DESIGNES';
  String get motif => texte(j['motif_designation']);

  /// Plus petite et plus grande quantité que l'on peut demander : des paquets, ou des points.
  int get min => paquet ? 1 : nombre(j['min_points']);
  int get max {
    if (paquet) return nombre(j['paquets_possibles']);
    final m = nombre(j['max_points']);
    return m > 0 && m < echangeables ? m : echangeables;
  }

  int points(int n) => paquet ? n * pointsPaquet : n;
  int montantDe(int n) => paquet ? n * montantPaquet : n * taux;

  String get offre => paquet ? tr('{n} point(s) contre {m}', {'n': pointsPaquet, 'm': francs(montantPaquet)}) : tr('1 point contre {m}', {'m': francs(taux)});
  String get conditions => [
        if (paquet && nombre(j['paquets_max']) > 0) tr('{n} échange(s) par personne', {'n': j['paquets_max']}),
        if (!paquet) tr('minimum {n} point(s), une seule fois', {'n': min}),
        if (!paquet && nombre(j['max_points']) > 0) tr('maximum {n} point(s)', {'n': j['max_points']}),
        if (lireDate(j['date_fin']) case final d?) tr('jusqu’au {x}', {'x': jour(d)}),
        tr('{n} point(s) échangeable(s)', {'n': echangeables}),
      ].join(' · ');

  /// Limites rappelées au guichet, où les points du membre sont relus.
  String? get conditionsGuichet => paquet
      ? (nombre(j['paquets_max']) > 0 ? tr('{n} échange(s) par personne', {'n': j['paquets_max']}) : null)
      : [tr('minimum {n} point(s), une seule fois', {'n': min}), if (nombre(j['max_points']) > 0) tr('maximum {n} point(s)', {'n': j['max_points']})].join(' · ');

  /// Ce qui empêche de demander en ligne ; null : la demande est possible.
  String? get obstacle {
    if (enAttente) return tr('Vous avez une demande en attente pour cet échange.');
    if (paquet) return max >= 1 ? null : echangeables < pointsPaquet ? tr('Il vous faut {n} point(s) échangeable(s).', {'n': pointsPaquet}) : tr('Cet échange n’est plus possible pour vous.');
    if (deja > 0) return tr('Vous avez déjà utilisé cet échange.');
    return max < min ? tr('Il vous faut {n} point(s) échangeable(s).', {'n': min}) : null;
  }
}
