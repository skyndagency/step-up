import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/design/composants.dart';

import 'vie_etudiante_test.dart' hide main;

Json mesPoints({String parrain = ''}) => {
      'solde': 62, 'reserve': 20, 'attente': 3, 'cumul': 110, 'mois': 14, 'score': 71, 'niveau': 'Actif', 'suivant': {'niveau': 'Engagé', 'manque': 90}, 'parrain': parrain, 'matricule': 'ETU-26-3635634-X',
      'detail_score': {'recents': 40, 'fiabilite': 90, 'infos_notees': 3, 'assiduite': 80, 'missions_notees': 2}, 'niveaux': [['Membre', 0], ['Actif', 50], ['Engagé', 200], ['Élite', 500]],
      'historique': [for (var i = 0; i < 12; i++) {'id': i, 'type': i == 1 ? 'OPPORTUNITE' : 'MISSION', 'points': i == 1 ? -20 : 10, 'motif': 'Accueil des nouveaux $i', 'cree_le': iso(-i)}],
    };
Json mission({String? statut, String etat = 'OUVERTE', String? note}) => {'id': 4, 'titre': 'Accueil des nouveaux', 'description': 'Orienter les étudiants.', 'lieu': 'Campus de Gombe', 'date_debut': iso(3), 'date_fin': iso(4), 'places': 12, 'points_base': 20, 'statut': etat, 'mon_statut': statut, 'ma_note': note, 'mes_points': note == null ? null : 25};
Json opportunite({String? candidature, bool accessible = true}) => {'id': 8, 'titre': 'Assistant comptable', 'partenaire': 'Banque du Fleuve', 'type': 'EMPLOI', 'lieu': 'Gombe', 'description': 'Contrat de six mois.', 'date_limite': iso(9), 'places': 2, 'seuil': 50, 'mise': 20, 'statut': 'OUVERTE', 'ma_candidature': candidature, 'ma_mise': null, 'accessible': accessible, 'manque': accessible ? 0 : 12};
Json seance({bool attente = false}) => {'id': 6, 'titre': 'Échange de janvier', 'mode_echange': 'PAQUET', 'taux': 0, 'paquet_points': 10, 'paquet_montant': 20000, 'paquets_max': 3, 'min_points': 0, 'max_points': null, 'beneficiaires': 'TOUS', 'au_siege': false, 'en_ligne': true, 'lieu': '', 'date_fin': iso(9), 'source': '', 'deja': 0, 'attente': attente, 'echangeables': 40, 'paquets_possibles': attente ? 0 : 3};
Json paiement(String statut) => {'reference': 'ECH-AAAA', 'points': 20, 'montant': 40000, 'mode': 'EN_LIGNE', 'statut': statut, 'numero_mm': '+243820111222', 'operateur': 'M-Pesa', 'transaction_ref': '', 'motif': '', 'demande_le': iso(0)};

const p = '/points/espace';
Serveur serveurPoints() => Serveur()
  ..reponses.addAll({
    '$p/points/': mesPoints(),
    '$p/invitations/': {
      'code': 'GRACE26', 'points_par_invitation': 1, 'rouges': 1, 'verts': 1, 'verses': 4,
      'camarades': [
        {'id': 1, 'nom': 'Paul Tshala', 'etat': 'ROUGE', 'points': 1, 'inscrit_le': iso(-2), 'semaines': 0, 'participe': false, 'actif': false, 'utilisable_le': null},
        {'id': 2, 'nom': 'Ruth Mbala', 'etat': 'VERT', 'points': 1, 'inscrit_le': iso(-20), 'semaines': 2, 'participe': true, 'actif': false, 'utilisable_le': iso(10)},
      ],
    },
    '$p/missions/': [mission()],
    '$p/evenements-payants/': {
      'solde': 62,
      'evenements': [
        {'id': 2, 'titre': 'Soirée culturelle', 'lieu': 'Halle de la Gombe', 'date_evt': iso(12), 'description': '', 'places': 100, 'ouvert': true, 'inscrits': 5, 'participe': false, 'tarifs': [{'code': 'POINTS', 'points': 10, 'argent': 2000, 'possible': true, 'manque': 0}, {'code': 'ARGENT', 'points': 0, 'argent': 10000, 'possible': true, 'manque': 0}]},
      ],
    },
    '$p/opportunites/': {'solde': 62, 'opportunites': [opportunite()]},
    '$p/paiements-points/': {'solde': 62, 'seances': [seance()], 'mobile_money': {'numero': '+243820111222', 'operateur': 'M-Pesa'}, 'conversions': []},
  });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  testWidgets('mes points : solde, niveau, score, historique complet', (t) async {
    await ouvrir(t, serveurPoints(), R.points);
    expect(vu('62'), findsOneWidget);
    expect(vu('Niveau : Actif'), findsOneWidget);
    expect(vu('Encore 90 point(s) pour le niveau «\u00a0Engagé\u00a0».'), findsOneWidget);
    expect(contient('3 point(s) en attente'), findsOneWidget);
    expect(vu('Mon score : 71'), findsOneWidget);
    expect(contient('Accueil des nouveaux 11'), findsNothing);
    await toucher(t, 'Voir tout l’historique');
    expect(contient('Accueil des nouveaux 11'), findsOneWidget);
    expect(vu('-20'), findsOneWidget);
  });

  testWidgets('qui m’a invité : demandé une fois, erreur du serveur affichée', (t) async {
    final s = serveurPoints();
    s.envois['POST $p/parrain/'] = (_) => (404, 'Aucun membre avec ce matricule');
    await ouvrir(t, s, R.points);
    await toucher(t, 'Enregistrer');
    expect(vu('Saisissez son matricule.'), findsOneWidget);
    await saisir(t, 'Son matricule', 'etu-26-1111111-a');
    await toucher(t, 'Enregistrer');
    await toucher(t, 'Confirmer');
    expect(s.corps['POST $p/parrain/'], {'matricule': 'ETU-26-1111111-A'});
    expect(vu('Aucun membre avec ce matricule'), findsOneWidget);
    s.envois['POST $p/parrain/'] = (_) => {'parrain': (s.reponses['$p/points/'] = mesPoints(parrain: 'Aline Mukendi'))['parrain']};
    await toucher(t, 'Enregistrer');
    await toucher(t, 'Confirmer');
    expect(vu('Aline Mukendi'), findsOneWidget);
    expect(vu('Son matricule'), findsNothing);
    await passer(t);
  });

  testWidgets('inviter : états des points de chaque camarade', (t) async {
    await ouvrir(t, serveurPoints(), R.pointsOu('inviter'));
    expect(vu('Inviter par WhatsApp'), findsOneWidget);
    expect(vu('En attente du CP'), findsOneWidget);
    expect(contient('Connecté 2 semaine(s)'), findsOneWidget);
  });

  testWidgets('mission : participer malgré une réponse perdue, puis se retirer', (t) async {
    final s = serveurPoints();
    s.envois['POST $p/missions/4/participer/'] = (_) => s.reponses['$p/missions/'] = [mission(statut: 'INSCRIT')];
    s.envois['DELETE $p/missions/4/participer/'] = (_) => s.reponses['$p/missions/'] = [mission(statut: 'RETIRE')];
    s.perdus.add('POST $p/missions/4/participer/');
    await ouvrir(t, s, R.pointsOu('missions'));
    await toucher(t, 'Je participe');
    expect(contient('l’administration va choisir'), findsOneWidget);
    expect(s.journal.where((x) => x.startsWith('POST $p/missions')), hasLength(1));
    await passer(t); // le message bref couvre le bas de l'écran
    await toucher(t, 'Me retirer');
    expect(vu('Je participe'), findsOneWidget);
    await passer(t);
  });

  testWidgets('mission notée : note et points gagnés, sans bouton', (t) async {
    final s = serveurPoints()..reponses['$p/missions/'] = [mission(statut: 'RETENU', etat: 'TERMINEE', note: 'EXCELLENT')];
    await ouvrir(t, s, R.pointsOu('missions'));
    expect(vu('Travail excellent'), findsOneWidget);
    expect(vu('+25'), findsOneWidget);
    expect(vu('Je participe'), findsNothing);
    expect(vu('Me retirer'), findsNothing);
  });

  testWidgets('événements payants : les deux tarifs', (t) async {
    await ouvrir(t, serveurPoints(), R.pointsOu('payants'));
    expect(vu('2\u00a0000\u00a0FC + 10 point(s)'), findsOneWidget);
    expect(vu('10\u00a0000\u00a0FC'), findsOneWidget);
  });

  testWidgets('opportunité : la mise est annoncée avant de postuler', (t) async {
    final s = serveurPoints();
    s.envois['POST $p/opportunites/8/postuler/'] = (_) => s.reponses['$p/opportunites/'] = {'solde': 42, 'opportunites': [opportunite(candidature: 'EN_COURS')]};
    await ouvrir(t, s, R.pointsOu('opportunites'));
    await toucher(t, 'Postuler');
    expect(contient('20 point(s) sont mis en réserve'), findsOneWidget);
    expect(s.journal.where((x) => x.startsWith('POST $p/')), isEmpty);
    await toucher(t, 'Postuler');
    expect(contient('points en réserve jusqu’à la décision'), findsOneWidget);
    expect(vu('Retirer ma candidature'), findsOneWidget);
    await passer(t);
  });

  testWidgets('opportunité hors de portée : ce qui manque, sans bouton', (t) async {
    final s = serveurPoints()..reponses['$p/opportunites/'] = {'solde': 38, 'opportunites': [opportunite(accessible: false)]};
    await ouvrir(t, s, R.pointsOu('opportunites'));
    expect(vu('Il vous manque 12 point(s)'), findsOneWidget);
    expect(vu('Postuler'), findsNothing);
  });

  testWidgets('échange : limites, récapitulatif, réponse perdue sans doublon, puis annulation', (t) async {
    final s = serveurPoints(), chemin = '$p/paiements-points/';
    Json etat(bool attente, List<Json> c) => {'seances': [seance(attente: attente)], 'mobile_money': {'numero': '+243820111222', 'operateur': 'M-Pesa'}, 'conversions': c};
    s.envois['POST $chemin'] = (_) => s.reponses[chemin] = etat(true, [paiement('EN_ATTENTE')]);
    s.envois['DELETE ${chemin}ECH-AAAA/'] = (_) => s.reponses[chemin] = etat(false, [paiement('ANNULEE')]);
    s.perdus.add('POST $chemin');
    await ouvrir(t, s, R.pointsOu('echanger'));
    await saisir(t, 'Nombre d’échanges (1 à 3)', '9');
    await toucher(t, 'Demander l’échange');
    expect(vu('Entre 1 et 3.'), findsOneWidget);
    await saisir(t, 'Nombre d’échanges (1 à 3)', '2');
    expect(vu('40\u00a0000\u00a0FC'), findsOneWidget);
    await toucher(t, 'Demander l’échange');
    expect(contient('Vous donnez 20 point(s) et recevez 40'), findsOneWidget);
    await toucher(t, 'Demander');
    expect(s.corps['POST $chemin'], {'seance': 6, 'paquets': 2, 'numero': '+243820111222', 'operateur': 'M-Pesa'});
    expect(vu('En attente de paiement'), findsOneWidget);
    expect(vu('Demander l’échange'), findsNothing);
    expect(s.journal.where((x) => x == 'POST $chemin'), hasLength(1));
    await passer(t);
    await toucher(t, 'Annuler ma demande');
    await toucher(t, 'Annuler ma demande');
    expect(vu('Annulé'), findsOneWidget);
    await passer(t);
  });

  testWidgets('les six parties tiennent sur un petit écran, de nuit', (t) async {
    await ouvrir(t, serveurPoints(), R.points, mode: Brightness.dark);
    for (final x in ['Inviter', 'Missions', 'Événements payants', 'Opportunités', 'Échanger']) {
      final f = find.descendant(of: find.byType(BandeOnglets), matching: find.text(x));
      await t.ensureVisible(f);
      await t.tap(f);
      await attendre(t);
      expect(t.takeException(), isNull, reason: x);
      expect(vu('Contenu indisponible'), findsNothing, reason: x);
    }
  });

  group('profil', () {
    testWidgets('nom et téléphone enregistrés, études en lecture seule', (t) async {
      final s = Serveur();
      s.moi = {...s.moi, 'pays': 'CD', 'ville': 'Kinshasa', 'telephone': '+243820111222'};
      s.envois['PATCH /auth/me/'] = (c) => s.moi = {...s.moi, ...c};
      await ouvrir(t, s, R.profil);
      expect(vu('Université de Kinshasa'), findsOneWidget);
      await saisir(t, 'Nom', '');
      await toucher(t, 'Enregistrer');
      expect(vu('Indiquez votre nom.'), findsOneWidget);
      await saisir(t, 'Nom', 'Mbuyi Ilunga');
      await saisir(t, 'Téléphone', '990 111 333');
      await toucher(t, 'Enregistrer');
      final c = s.corps['PATCH /auth/me/']!;
      expect(c['last_name'], 'Mbuyi Ilunga');
      expect(c['telephone'], '+243990111333');
      expect(c.keys, isNot(contains('universite')));
      expect(vu('Profil enregistré'), findsWidgets);
      await passer(t);
    });

    testWidgets('mot de passe : contrôles, erreur du serveur, puis changé', (t) async {
      final s = Serveur();
      await ouvrir(t, s, R.accueil);
      await t.tap(find.bySemanticsLabel('Mon compte').first);
      await attendre(t);
      await toucher(t, 'Changer le mot de passe');
      await saisir(t, 'Nouveau mot de passe', 'court');
      await saisir(t, 'Confirmer le mot de passe', 'autre');
      await toucher(t, 'Enregistrer');
      expect(vu('Saisissez votre mot de passe actuel.'), findsOneWidget);
      expect(vu('Les mots de passe ne correspondent pas.'), findsOneWidget);
      expect(s.journal.where((x) => x.contains('/auth/password/')), isEmpty);
      await saisir(t, 'Mot de passe actuel', 'essai-ancien-1');
      await saisir(t, 'Nouveau mot de passe', 'essai-nouveau-2');
      await saisir(t, 'Confirmer le mot de passe', 'essai-nouveau-2');
      s.envois['POST /auth/password/'] = (_) => (400, 'Mot de passe actuel incorrect.');
      await toucher(t, 'Enregistrer');
      expect(vu('Mot de passe actuel incorrect.'), findsOneWidget);
      s.envois.remove('POST /auth/password/');
      await toucher(t, 'Enregistrer');
      expect(s.corps['POST /auth/password/']!.keys, ['old_password', 'new_password', 'new_password_confirm']);
      expect(vu('Mot de passe modifié'), findsOneWidget);
      expect(vu('Nouveau mot de passe'), findsNothing);
      await passer(t);
    });

    testWidgets('compte Google : définit un mot de passe sans donner l’ancien', (t) async {
      final s = Serveur();
      s.moi = {...s.moi, 'has_password': false};
      await ouvrir(t, s, R.changerMotDePasse);
      expect(vu('Mot de passe actuel'), findsNothing);
      await saisir(t, 'Nouveau mot de passe', 'essai-nouveau-2');
      await saisir(t, 'Confirmer le mot de passe', 'essai-nouveau-2');
      await toucher(t, 'Enregistrer');
      expect(s.corps['POST /auth/password/']!.keys, ['new_password', 'new_password_confirm']);
      await passer(t);
    });
  });
}
