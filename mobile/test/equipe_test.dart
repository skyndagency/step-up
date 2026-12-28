import 'package:flutter_test/flutter_test.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/features/coordination/equipe.dart';

import 'gestion_points_test.dart' show premier, serveurGestion;
import 'vie_etudiante_test.dart' hide main;

Json rdv(int i, {int jours = 2, String statut = 'confirme'}) => {
      'id': 'sr-$i', 'srv': i, 'kind': 'entretien', 'application_id': 'sa-$i', 'student': i == 1 ? 'Grâce Mbuyi' : 'Jonas Kabeya', 'entreprise': 'Horizon Finance', 'offer': 'Assistant', 'ref': 'CAN-$i',
      'date': iso(jours).substring(0, 10), 'start': '09:00', 'end': '09:45', 'mode': 'presentiel', 'lieu': {'adresse': 'Gombe'}, 'note': '', 'status': statut, 'cancel_motif': '',
    };
Json cohorte(int n, String etat) => {'id': n, 'number': n, 'name': 'Cohorte $n', 'year': '2027', 'state': etat, 'state_label': etat, 'apply_open': '2026-10-01', 'apply_close': '2027-01-31', 'selection_end': null, 'launch': null, 'journey_end': null, 'closing': null, 'seuil': 70, 'seuil_etranger': 80, 'places': null, 'dossiers': 4};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  test('chaque tâche du serveur a un nom', () {
    final d = Equipe(objet(serveurGestion().reponses['/auth/team/']));
    for (final t in d.catalogue) {
      expect(nomTache(t), isNot(t), reason: t);
    }
    expect(fonctions(false, d.catalogue).every((f) => d.catalogue.toSet().containsAll(f.taches)), isTrue);
  });

  testWidgets('inviter : fonction prête à l’emploi, lien à transmettre', (t) async {
    final s = serveurGestion(role: 'coordination');
    s.envois['POST /auth/team/'] = (c) => {'id': 5, 'first_name': c['first_name'], 'last_name': c['last_name'], 'email': c['email'], 'fonction': c['fonction'], 'tasks': c['tasks'], 'token': 'jeton-essai', 'expired': false, 'mailed': false};
    await ouvrir(t, s, R.equipe);
    expect(vu('Jean Kasongo'), findsOneWidget);
    await t.tap(find.text('Inviter un membre'));
    await attendre(t);
    await t.tap(find.text('Créer l’invitation'));
    await attendre(t);
    expect(s.corps, isEmpty);
    await saisir(t, 'Prénom', 'Ruth');
    await saisir(t, 'Nom', 'Ilunga');
    await saisir(t, 'E-mail professionnel', 'Ruth@stepup.example');
    await toucher(t, 'Personnalisée');
    await toucher(t, 'Chargé des auditoires');
    await t.tap(find.text('Créer l’invitation'));
    await attendre(t);
    expect(s.corps['POST /auth/team/'], {'email': 'ruth@stepup.example', 'first_name': 'Ruth', 'last_name': 'Ilunga', 'fonction': 'Chargé des auditoires', 'preset': 'auditoires', 'tasks': ['coord.aud.view', 'coord.aud.chefs']});
    expect(contient('#/invitation?t=jeton-essai'), findsOneWidget);
    expect(find.text('Partager le lien'), findsOneWidget);
  });

  testWidgets('modifier les tâches, suspendre après confirmation, annuler une invitation', (t) async {
    final s = serveurGestion(role: 'coordination');
    await ouvrir(t, s, R.equipe);
    await toucher(t, 'Modifier ses tâches');
    await toucher(t, 'Valider ou refuser une inscription (attribue le matricule)');
    await t.tap(find.text('Enregistrer'));
    await attendre(t);
    expect(s.corps['PATCH /auth/team/42/'], {'fonction': 'Chargé des inscriptions', 'tasks': ['coord.insc.view']});
    await passer(t);
    s.corps.clear();
    await toucher(t, 'Suspendre');
    expect(s.corps, isEmpty);
    await t.tap(find.text('Suspendre').last);
    await attendre(t);
    expect(s.corps['PATCH /auth/team/42/'], {'statut': 'suspendu'});
    await passer(t);
    await toucher(t, 'Annuler l’invitation');
    await t.tap(find.text('Annuler l’invitation').last);
    await attendre(t);
    expect(s.journal, contains('DELETE /auth/team/invites/1/'));
  });

  testWidgets('un membre ne donne que ses propres tâches', (t) async {
    final s = serveurGestion(role: 'coordination', taches: ['team.manage', 'coord.aud.view']);
    objet(s.reponses['/auth/team/'])['mine'] = ['team.manage', 'coord.aud.view'];
    await ouvrir(t, s, R.equipe);
    await t.tap(find.text('Inviter un membre'));
    await attendre(t);
    await approcher(t, find.text('Consulter les auditoires, les chefs et les demandes en retard'));
    expect(vu('Consulter les auditoires, les chefs et les demandes en retard'), findsOneWidget);
    expect(contient('Clôturer l’année académique'), findsNothing);
    expect(contient('Consulter les candidatures'), findsNothing);
  });

  testWidgets('rendez-vous : recherche, annulation avec motif', (t) async {
    final s = serveurGestion(role: 'coordination');
    s.reponses['/jobs/sync/'] = {'offers': [], 'applications': [], 'appointments': [rdv(1), rdv(2, jours: 3), rdv(3, jours: -4)]};
    await ouvrir(t, s, R.agendaCoord);
    await saisir(t, 'Rechercher un rendez-vous', 'jonas');
    expect(find.text('Grâce Mbuyi'), findsNothing);
    await toucher(t, 'Annuler le rendez-vous');
    await toucher(t, 'L’entreprise n’est plus disponible à cette date.');
    await t.tap(find.text('Annuler le rendez-vous').last);
    await attendre(t);
    expect(s.corps['POST /jobs/rendez-vous/2/annuler/'], {'motif': 'L’entreprise n’est plus disponible à cette date.'});
  });

  testWidgets('rendez-vous : sans la tâche, consultation seulement', (t) async {
    final s = serveurGestion(role: 'coordination', taches: ['coord.agenda.view']);
    s.reponses['/jobs/sync/'] = {'offers': [], 'applications': [], 'appointments': [rdv(1)]};
    await ouvrir(t, s, R.agendaCoord);
    expect(vu('Grâce Mbuyi'), findsOneWidget);
    expect(vu('Annuler le rendez-vous'), findsNothing);
    expect(vu('Voir la candidature'), findsNothing);
  });

  testWidgets('cohortes : calendrier, ouverture des candidatures, préparation de la suivante', (t) async {
    final s = serveurGestion(role: 'coordination');
    s.reponses['/cohorte/sync/'] = {'cohorts': [cohorte(1, 'selection'), cohorte(2, 'preparation')], 'list': [], 'selected': 1};
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Gérer les cohortes');
    // Une seule cohorte en préparation à la fois.
    expect(contient('Préparer la'), findsNothing);
    await premier(t, 'Modifier le calendrier');
    await approcher(t, find.text('Nombre de places'));
    await saisir(t, 'Nombre de places', '120');
    await t.tap(find.text('Enregistrer le calendrier'));
    await attendre(t);
    final c = s.corps['PATCH /cohorte/cohortes/2/']!;
    expect((c['places'], c['seuil'], c['apply_close'], c['launch']), (120, 70, '2027-01-31', null));
    await passer(t);
    s.corps.clear();
    await toucher(t, 'Ouvrir les candidatures');
    expect(s.corps, isEmpty);
    await t.tap(find.text('Ouvrir les candidatures').last);
    await attendre(t);
    expect(s.corps['PATCH /cohorte/cohortes/2/'], {'state': 'candidatures'});
    await passer(t);

    s.reponses['/cohorte/sync/'] = {'cohorts': [cohorte(1, 'selection')], 'list': [], 'selected': 1};
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Gérer les cohortes');
    await t.tap(find.text('Préparer la cohorte suivante'));
    await attendre(t);
    await t.tap(find.text('Préparer la cohorte'));
    await attendre(t);
    expect(s.journal, contains('POST /cohorte/cohortes/'));
  });
}
