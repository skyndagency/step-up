import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/features/coordination/coordination.dart';
import 'package:stepup_mobile/features/coordination/ecran_pilotage.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';

import 'vie_etudiante_test.dart' hide main;

Json inscrit(int n, String nom, {int jours = 0, bool complet = true, String statut = 'attente', String motif = '', String? matricule}) => {
      'id': n, 'name': nom, 'email': 'e$n@exemple.test', 'telephone': '+243820111222', 'universite': 'Université de Kinshasa', 'filiere': 'Économie', 'niveau': 'bac1', 'vacation': 'jour', 'ville': 'Kinshasa', 'pays': 'CD',
      'date_joined': iso(-jours), 'profile_completed': complet, 'inscription': statut, 'note': motif, 'at': statut == 'attente' ? null : iso(0), 'source': 'coordination', 'matricule': matricule, 'by': '',
    };
Json demande(String genre, String cle, String libelle, {int jours = 1}) => {
      'kind': genre, 'key': cle, 'label': libelle, 'university': genre == 'auditoire' ? 'Université de Kinshasa' : '', 'since': iso(-jours), 'count': 1,
      'students': [{'name': 'Paul Tshala', 'email': 'paul@exemple.test', 'at': iso(-jours), 'message': 'Notre université manque.', 'detail': '', 'telephone': '0820111222', 'matricule': 'ETU-26-2222222-B'}],
    };
Json candidature(int n, String coord, {String ent = '', bool retiree = false, int jours = 0}) => {'srv': n, 'withdrawn': retiree, 'submitted_at': iso(-jours), 'coord': {'status': coord}, 'ent': {'status': ent}};

/// Serveur vu par la Coordination. Le filtre par statut et par e-mail suit celui du vrai serveur.
class ServeurCoord extends Serveur {
  ServeurCoord({List<String>? taches, String role = 'coordination', List<String> retirees = const []}) {
    moi = {'id': 9, 'role': role, 'email': 'coord@exemple.test', 'first_name': 'Aline', 'last_name': 'Mukendi', 'profile_completed': true, 'team_of': taches == null ? null : 1, 'tasks': taches ?? [], 'disabled_tasks': retirees, 'fonction': taches == null ? '' : 'Assistante'};
    reponses['/auth/inscriptions/'] = {'results': [inscrit(1, 'Grâce Mbuyi', jours: 3), inscrit(2, 'Jonas Kabeya')], 'counts': {'attente': 2, 'refusee': 1}};
    reponses['/campagnes/activation/admin/'] = {'open': [demande('universite', 'isp', 'ISP Gombe')], 'history': [{...demande('stage', 'upc', 'UPC'), 'note': 'Département inscrit', 'done_at': iso(-1)}]};
    reponses['/jobs/sync/'] = {'offers': [{'statut': 'publiee'}, {'statut': 'cloturee'}], 'applications': [candidature(1, 'a_examiner'), candidature(2, 'validee', ent: 'retenue', jours: 2), candidature(3, 'validee', ent: 'nouvelle', jours: 40), candidature(4, 'a_examiner', retiree: true)]};
    reponses['/cohorte/sync/'] = {'cohorts': [], 'list': [], 'selected': null};
    reponses['/dashboard/?days=90'] = {'signups': [for (var i = 89; i >= 0; i--) {'date': DateTime.now().subtract(Duration(days: i)).toIso8601String().substring(0, 10), 'value': i == 0 ? 3 : i == 60 ? 5 : 0}]};
    reponses['/dashboard/'] = {'users': {'total': 12, 'by_role': {'etudiant': 8}, 'by_statut': {'en_attente': 2}}};
    envois['POST /auth/inscriptions/1/'] = (c) {
      final u = inscrit(1, 'Grâce Mbuyi', statut: c['action'] == 'accepter' ? 'validee' : 'refusee', motif: texte(c['note']), matricule: c['action'] == 'accepter' ? 'ETU-26-1234567-Z' : null);
      reponses['/auth/inscriptions/'] = {'results': [u], 'counts': {'attente': 1, 'refusee': 1}};
      return u;
    };
    envois['POST /campagnes/activation/admin/'] = (_) {
      reponses['/campagnes/activation/admin/'] = {'open': [], 'history': []};
      return {'done': 1};
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  group('données', () {
    test('droits : compte principal, tâche retirée, membre d’équipe', () {
      const u = Utilisateur(id: 1, role: 'coordination');
      expect(u.peut('coord.insc.view'), isTrue);
      expect(u.copyWith(tachesRetirees: ['coord.insc.view']).peut('coord.insc.view'), isFalse);
      final m = u.copyWith(membreDe: 4, taches: ['coord.act.view']);
      expect(m.peut('coord.act.view'), isTrue);
      expect(m.peut('coord.insc.view'), isFalse);
      expect(Utilisateur.fromJson({'id': 1, 'tasks': null, 'disabled_tasks': null}).taches, isEmpty);
    });
    test('file : urgent d’abord, puis le plus ancien ; profil incomplet en dernier', () {
      final l = file([Inscrit(inscrit(1, 'A', jours: 1)), Inscrit(inscrit(2, 'B', jours: 9)), Inscrit(inscrit(3, 'C', jours: 20, complet: false))], [Demande(demande('stage', 'x', 'D', jours: 4))]);
      expect(l.map((t) => t.titre), ['B', 'D', 'A', 'C']);
      expect(l.map((t) => t.urgence), [Urgence.haute, Urgence.haute, Urgence.jour, Urgence.basse]);
    });
    test('âge et initiales', () {
      final n = DateTime(2026, 12, 27, 12);
      expect(age(n.subtract(const Duration(seconds: 5)), maintenant: n), '1 min');
      expect(age(n.subtract(const Duration(hours: 47)), maintenant: n), '47 h');
      expect(age(n.subtract(const Duration(days: 3)), maintenant: n), '3 j');
      expect(initiales('Grâce  Mbuyi Ilunga'), 'GM');
      expect(initiales(''), '');
    });
    test('recherche : mots sans accents, matricule sans tirets', () {
      expect(trouve('grace kin', ['Grâce Mbuyi', 'Kinshasa']), isTrue);
      expect(trouve('etu26 1111', ['Grâce'], ['ETU-26-1111111-A']), isTrue);
      expect(trouve('zz', ['Grâce'], ['ETU-26-1111111-A']), isFalse);
      final d = Demande(demande('universite', 'isp', 'ISP Gombe'));
      expect(d.correspondants('gombe').length, 1);
      expect(d.correspondants('tshala').length, 1);
      expect(d.correspondants('inconnu'), isEmpty);
    });
    test('pilotage : candidatures retirées exclues, périodes sans trou', () {
      final r = Recrutement((ServeurCoord().reponses['/jobs/sync/']! as Map).cast<String, dynamic>());
      expect((r.apps.length, r.aExaminer, r.transmises, r.retenues, r.taux, r.offresOuvertes), (3, 1, 2, 1, 67, 1));
      expect(r.serie(7).length, 7);
      expect(r.serie(7).fold(0, (n, x) => n + x.$3), 2);
      final s = r.serie(90);
      expect(s.length, 13);
      expect(s.fold(0, (n, x) => n + x.$3), 3);
      for (var i = 1; i < s.length; i++) {
        expect(DateTime(s[i].$1.year, s[i].$1.month, s[i].$1.day - 1), s[i - 1].$2);
      }
    });
    test('liens des notifications', () {
      expect(adresseDe('#/coord/inscriptions'), R.inscriptions);
      expect(adresseDe('#/coord/activations'), R.activations);
      expect(adresseDe('#/coord/cohorte?id=sd-3'), R.jury);
      expect(adresseDe('#/coord/candidatures'), R.candidatures);
      expect(adresseDe('#/coord/points'), R.pointsGestion);
      expect(adresseDe('#/coord/points?tab=conseil'), R.pointsGestionOu('conseil'));
      expect(adresseDe('#/equipe'), R.equipe);
      expect(adresseDe('#/admin/inconnu'), isNull);
    });
  });

  testWidgets('À traiter : la file, puis valider une inscription', (t) async {
    final s = ServeurCoord();
    await ouvrir(t, s, R.accueil);
    expect(vu('Bonjour Aline.'), findsOneWidget);
    expect(contient('plus de 48 heures : 1'), findsOneWidget);
    expect(vu('ISP Gombe'), findsOneWidget);
    await toucher(t, 'Grâce Mbuyi');
    expect(contient('+243 820 111 222'), findsOneWidget);
    await toucher(t, 'Accepter et attribuer le matricule');
    expect(s.corps['POST /auth/inscriptions/1/'], {'action': 'accepter'});
    expect(contient('ETU-26-1234567-Z'), findsWidgets);
    expect(vu('Accepter et attribuer le matricule'), findsNothing);
    await passer(t);
  });

  testWidgets('refus : motif obligatoire ; réponse perdue mais enregistrée', (t) async {
    final s = ServeurCoord()..perdus.add('POST /auth/inscriptions/1/');
    await ouvrir(t, s, R.inscriptions);
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Refuser');
    await toucher(t, 'Refuser l’inscription');
    expect(s.corps, isEmpty);
    await saisir(t, 'Motif du refus', 'Nom incomplet');
    await toucher(t, 'Refuser l’inscription');
    expect(s.corps['POST /auth/inscriptions/1/'], {'action': 'refuser', 'note': 'Nom incomplet'});
    expect(contient('L’étudiant est prévenu'), findsWidgets);
    await passer(t);
  });

  testWidgets('réponse perdue et rien d’enregistré : l’écran reste, avec l’erreur', (t) async {
    final s = ServeurCoord()..perdus.add('POST /auth/inscriptions/1/');
    s.envois.remove('POST /auth/inscriptions/1/');
    s.reponses['/auth/inscriptions/'] = {'results': [inscrit(1, 'Grâce Mbuyi')], 'counts': {'attente': 1, 'refusee': 0}};
    await ouvrir(t, s, R.inscriptions);
    await toucher(t, 'Grâce Mbuyi');
    // Le faux serveur ignore le statut demandé : la relecture ne doit pas trouver l'étudiant.
    s.reponses['/auth/inscriptions/'] = {'results': [], 'counts': {}};
    await toucher(t, 'Accepter et attribuer le matricule');
    expect(contient('Serveur injoignable'), findsWidgets);
    expect(vu('Accepter et attribuer le matricule'), findsOneWidget);
  });

  testWidgets('inscription déjà validée par quelqu’un d’autre', (t) async {
    final s = ServeurCoord()..envois['POST /auth/inscriptions/1/'] = (_) => (409, 'Cette inscription est déjà validée.');
    await ouvrir(t, s, R.inscriptions);
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Accepter et attribuer le matricule');
    expect(vu('Cette inscription est déjà validée.'), findsWidgets);
    expect(vu('Appeler l’étudiant'), findsNothing);
    await passer(t);
  });

  testWidgets('validation par lot, après confirmation', (t) async {
    final s = ServeurCoord()..envois['POST /auth/inscriptions/lot/'] = (_) => {'done': 2};
    await ouvrir(t, s, R.inscriptions);
    await toucher(t, 'Tout sélectionner (2)');
    await toucher(t, 'Accepter la sélection (2)');
    expect(s.corps, isEmpty);
    await toucher(t, 'Accepter la sélection');
    expect(s.corps['POST /auth/inscriptions/lot/'], {'ids': [1, 2]});
    expect(contient('Inscriptions validées : 2'), findsWidgets);
    await passer(t);
  });

  testWidgets('la recherche part au serveur et garde le champ affiché', (t) async {
    final s = ServeurCoord();
    await ouvrir(t, s, R.inscriptions);
    s.reponses['/auth/inscriptions/'] = {'results': [inscrit(2, 'Jonas Kabeya')], 'counts': {'attente': 2, 'refusee': 1}};
    await saisir(t, 'Rechercher un étudiant', 'jonas');
    await t.pump(const Duration(milliseconds: 500));
    await attendre(t);
    expect(find.text('Grâce Mbuyi'), findsNothing); // l'accueil, derrière, garde sa propre liste
    expect(find.text('Jonas Kabeya'), findsOneWidget);
    expect(vu('jonas'), findsOneWidget);
  });

  testWidgets('demande d’activation : filtrer, répondre, réponse perdue', (t) async {
    final s = ServeurCoord()..perdus.add('POST /campagnes/activation/admin/');
    await ouvrir(t, s, R.activations);
    await saisir(t, 'Rechercher', 'inconnu');
    expect(find.text('ISP Gombe'), findsNothing);
    await saisir(t, 'Rechercher', '2222222');
    await toucher(t, 'ISP Gombe');
    expect(contient('Notre université manque.'), findsOneWidget);
    await saisir(t, 'Message aux étudiants', 'C’est fait.');
    await toucher(t, 'Marquer comme traitée');
    await toucher(t, 'Marquer et prévenir');
    expect(s.corps['POST /campagnes/activation/admin/'], {'kind': 'universite', 'key': 'isp', 'note': 'C’est fait.'});
    expect(contient('Étudiants prévenus : 1'), findsWidgets);
    await passer(t);
  });

  testWidgets('membre d’équipe : seulement ses tâches, sans appel interdit', (t) async {
    final s = ServeurCoord(taches: ['coord.act.view']);
    await ouvrir(t, s, R.accueil);
    expect(vu('ISP Gombe'), findsOneWidget);
    expect(vu('Grâce Mbuyi'), findsNothing);
    expect(s.journal.where((x) => x.contains('/auth/inscriptions/')), isEmpty);
    await toucher(t, 'ISP Gombe');
    expect(vu('Marquer comme traitée'), findsNothing);
    expect(vu('Message aux étudiants'), findsNothing);
  });

  testWidgets('onglets : messages, plus, pilotage de l’administrateur', (t) async {
    final s = ServeurCoord(role: 'superadmin');
    await ouvrir(t, s, R.accueil);
    await toucher(t, 'Messages');
    expect(vu('Écrire un message'), findsOneWidget);
    await toucher(t, 'Plus');
    await toucher(t, 'Pilotage');
    expect(vu('67 %'), findsOneWidget);
    expect(vu('Comptes à valider'), findsOneWidget);
    await t.ensureVisible(find.text('7 jours', skipOffstage: false).first);
    await attendre(t);
    await t.tap(find.text('7 jours').first);
    await attendre(t);
    expect(vu('Total de la période : 2'), findsOneWidget);
    await t.ensureVisible(find.byType(Colonnes).first);
    await t.tapAt(t.getBottomRight(find.byType(Colonnes).first) - const Offset(4, 60));
    await attendre(t);
    expect(contient(' : 1'), findsWidgets);
    // Inscriptions de l'administrateur : 3 sur 7 jours, 8 sur 90.
    await approcher(t, find.text('Nouvelles inscriptions'));
    expect(find.text('Total de la période : 3', skipOffstage: false), findsOneWidget);
    await toucher(t, '90 jours');
    expect(find.text('Total de la période : 8', skipOffstage: false), findsOneWidget);
  });

  testWidgets('nouvel examen : l’ancien refus est rappelé et l’attente part du refus', (t) async {
    final s = ServeurCoord();
    s.reponses['/auth/inscriptions/'] = {'results': [{...inscrit(1, 'Grâce Mbuyi', jours: 90, motif: 'Nom incomplet'), 'at': iso(-1)}], 'counts': {'attente': 1, 'refusee': 0}};
    await ouvrir(t, s, R.accueil);
    expect(contient('Nouvel examen demandé'), findsOneWidget);
    expect(contient('plus de 48 heures'), findsNothing);
    await toucher(t, 'Grâce Mbuyi');
    expect(contient('Nom incomplet'), findsOneWidget);
  });

  testWidgets('e-Valve et actualités partagées : ni auditoire, ni partage d’un brouillon', (t) async {
    final s = ServeurCoord(retirees: ['coord.pay.view']);
    s.reponses['/news/sync/'] = {'news': [{...actualite(), 'status': 'brouillon', 'published_at': null}], 'can_publish': true};
    await ouvrir(t, s, R.valve);
    expect(vu('Calendrier des stages'), findsOneWidget);
    expect(vu('Mon auditoire'), findsNothing);
    await toucher(t, 'Atelier de rédaction du CV');
    expect(vu('Ouvrir sur le site ?'), findsOneWidget);
    await toucher(t, 'Annuler');
    await ouvrir(t, s, R.actualites);
    await toucher(t, 'Bourses d’été ouvertes');
    expect(contient('seule la Coordination'), findsOneWidget);
    expect(vu('Partager'), findsNothing);
    expect(contient('Votre commentaire'), findsNothing);
  });

  testWidgets('une panne laisse l’autre liste utilisable ; nuit', (t) async {
    final s = ServeurCoord()..interdits.add('/auth/inscriptions/');
    await ouvrir(t, s, R.accueil, mode: Brightness.dark);
    expect(vu('ISP Gombe'), findsOneWidget);
    expect(vu('Réessayer'), findsOneWidget);
  });
}
